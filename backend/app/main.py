"""FastAPI backend exposing /health, /analyze, /prioritize, and /report/{id}."""

from __future__ import annotations

import asyncio
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

import torch
from fastapi import Body, Depends, FastAPI, File, Form, HTTPException, Response, UploadFile, WebSocket, WebSocketDisconnect, status
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse

from .agent.graph import build_prioritization_graph, deterministic_narrative, make_groq_drafter
from .agent.tools import compute_priority_formula, encode_geohash
from .auth import AuthUser, get_current_user
from .config import settings
from .cv_pipeline import RoadDamageCVPipeline
from .firebase_client import FirebaseService
from .live_store import LiveStore
from .pdf_generator import generate_repair_report_pdf
from .schemas import (
    AnalyzeRequest,
    AnalyzeResponse,
    HealthResponse,
    PrioritizeRequest,
    PrioritizeResponse,
    PriorityBreakdown,
    SeveritySchema,
)

app = FastAPI(title="Pithole Road Damage AI Backend", version="1.0.0")
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)
gpu_semaphore = asyncio.Semaphore(1)

_firebase: FirebaseService | None = None
_pipeline: RoadDamageCVPipeline | None = None
_pdf_cache: dict[str, bytes] = {}
_live_store = LiveStore(settings.repo_root / "data" / "live_store")
_ws_clients: set[WebSocket] = set()


async def _broadcast_live(topic: str) -> None:
    if not _ws_clients:
        return
    payload: dict[str, Any] = {"type": topic}
    if topic == "reports":
        payload["reports"] = _live_store.list_reports()
    elif topic == "accounts":
        payload["accounts"] = _live_store.list_accounts()
    elif topic == "notifications":
        payload["notifications"] = _live_store.list_notifications()
    dead: list[WebSocket] = []
    for ws in list(_ws_clients):
        try:
            await ws.send_json(payload)
        except Exception:
            dead.append(ws)
    for ws in dead:
        _ws_clients.discard(ws)


@app.websocket("/ws/live")
async def live_websocket(websocket: WebSocket) -> None:
    await websocket.accept()
    _ws_clients.add(websocket)
    try:
        await websocket.send_json(
            {
                "type": "snapshot",
                "reports": _live_store.list_reports(),
                "accounts": _live_store.list_accounts(),
                "notifications": _live_store.list_notifications(),
            }
        )
        while True:
            await websocket.receive_text()
    except (WebSocketDisconnect, Exception):
        _ws_clients.discard(websocket)


def get_firebase() -> FirebaseService:
    global _firebase
    if _firebase is None:
        _firebase = FirebaseService(settings.firebase_service_account_path, settings.firebase_storage_bucket)
    return _firebase


def get_pipeline() -> RoadDamageCVPipeline:
    global _pipeline
    if _pipeline is None:
        root = settings.repo_root
        det = root / settings.detector_weights_path
        sam = root / settings.sam_weights_path
        sev = root / settings.severity_config_path
        _pipeline = RoadDamageCVPipeline(
            detector_weights=det,
            sam_weights=sam,
            severity_config_path=sev if sev.exists() else None,
            low_vram_sequential=settings.low_vram_sequential,
            max_image_dim=settings.max_image_dim,
        )
    return _pipeline


def _authorize_report_access(report: dict[str, Any], user: AuthUser) -> None:
    if user.role != "admin" and report.get("userId") != user.uid:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Access denied for this report.")


@app.get("/health", response_model=HealthResponse)
async def health() -> HealthResponse:
    return HealthResponse(status="ok", gpu_available=torch.cuda.is_available(), models_loaded=_pipeline is not None)


@app.post("/analyze", response_model=AnalyzeResponse)
async def analyze_report(
    req: AnalyzeRequest,
    user: AuthUser = Depends(get_current_user),
    fb: FirebaseService = Depends(get_firebase),
    pipe: RoadDamageCVPipeline = Depends(get_pipeline),
) -> AnalyzeResponse:
    report = fb.get_report(req.reportId)
    if not report:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Report not found.")
    _authorize_report_access(report, user)

    img_url = req.imageUrl or report.get("imageUrl")
    if not img_url:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="Report has no imageUrl.")

    raw_bytes = await asyncio.to_thread(fb.download_bytes, str(img_url))
    async with gpu_semaphore:
        result = await asyncio.to_thread(pipe.analyze, raw_bytes)

    uid = str(report.get("userId", user.uid))
    ann_url = fb.upload_bytes(f"reports/{uid}/{req.reportId}/annotated.jpg", result.annotated_jpeg, "image/jpeg")
    depth_url = fb.upload_bytes(f"reports/{uid}/{req.reportId}/depth.jpg", result.depth_jpeg, "image/jpeg")

    dets_json = [d.to_dict() for d in result.detections]
    sev_schema = SeveritySchema(
        label=result.severity.label,  # type: ignore[arg-type]
        score=result.severity.score,
        confidence=result.severity.confidence,
        needsManualReview=result.severity.needs_manual_review,
    )
    fb.update_report(
        req.reportId,
        {
            "status": "Analyzed",
            "detections": dets_json,
            "areaPercent": result.area_percent,
            "depthScore": result.depth_score,
            "severity": sev_schema.model_dump(),
            "annotatedImageUrl": ann_url,
            "depthImageUrl": depth_url,
        },
    )
    token = fb.get_user_fcm_token(uid)
    fb.send_fcm_notification(
        token,
        title="Road Damage Analyzed",
        body=f"Severity: {sev_schema.label} (area {result.area_percent:.1f}%)",
        data={"reportId": req.reportId, "status": "Analyzed"},
    )
    return AnalyzeResponse(
        reportId=req.reportId,
        detections=dets_json,
        areaPercent=result.area_percent,
        depthScore=result.depth_score,
        severity=sev_schema,
        annotatedImageUrl=ann_url,
        depthImageUrl=depth_url,
        timingsMs=result.timings_ms,
    )


@app.post("/prioritize", response_model=PrioritizeResponse)
async def prioritize_report(
    req: PrioritizeRequest,
    user: AuthUser = Depends(get_current_user),
    fb: FirebaseService = Depends(get_firebase),
) -> PrioritizeResponse:
    report = fb.get_report(req.reportId)
    if not report:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Report not found.")
    _authorize_report_access(report, user)

    drafter = make_groq_drafter(settings.groq_api_key, settings.groq_model)
    graph = build_prioritization_graph(
        load_report_fn=lambda rid: fb.get_report(rid) or report,
        query_nearby_fn=fb.query_reports_by_geohash_prefixes,
        llm_draft_fn=drafter,
    )
    final_state = await asyncio.to_thread(graph.invoke, {"report_id": req.reportId})
    f = final_state["formula"]
    breakdown = PriorityBreakdown(
        S=f["S"],
        R=f["R"],
        N=f["N"],
        A=f["A"],
        L=f["L"],
        nearbyCount=len(final_state.get("nearby_reports", [])),
        isDuplicate=bool(final_state.get("is_duplicate", False)),
        duplicateOf=final_state.get("duplicate_of"),
        osmLookupFailed=bool(final_state.get("osm_failed", False)),
    )
    priority_payload = {
        "score": f["P"],
        "reasoning": final_state["reasoning"],
        "suggestedAction": final_state["suggested_action"],
        "nearbyCount": breakdown.nearbyCount,
        "isDuplicate": breakdown.isDuplicate,
        "duplicateOf": breakdown.duplicateOf,
        "breakdown": breakdown.model_dump(),
    }
    report_with_pri = {**report, "priority": priority_payload}
    pdf_bytes = generate_repair_report_pdf(report_with_pri)
    _pdf_cache[req.reportId] = pdf_bytes
    uid = str(report.get("userId", user.uid))
    pdf_url = fb.upload_bytes(f"reports/{uid}/{req.reportId}/repair_report.pdf", pdf_bytes, "application/pdf")

    fb.update_report(req.reportId, {"priority": priority_payload, "reportPdfUrl": pdf_url})
    return PrioritizeResponse(
        reportId=req.reportId,
        priorityScore=f["P"],
        reasoning=final_state["reasoning"],
        suggestedAction=final_state["suggested_action"],
        breakdown=breakdown,
        reportPdfUrl=pdf_url,
    )


@app.post("/analyze-upload")
async def analyze_uploaded_image(
    file: UploadFile = File(...),
    road_type: str = Form("main road"),
    latitude: float = Form(33.6844),
    longitude: float = Form(73.0479),
    user_id: str = Form("citizen-1"),
    pipe: RoadDamageCVPipeline = Depends(get_pipeline),
) -> dict[str, Any]:
    """Direct multipart upload endpoint for live local CV + Depth + SAM + PDF demo."""
    import uuid

    raw_bytes = await file.read()
    if not raw_bytes or len(raw_bytes) > 15 * 1024 * 1024:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="Invalid or oversized image.")

    report_id = f"ISB-{uuid.uuid4().hex[:6].upper()}"
    async with gpu_semaphore:
        result = await asyncio.to_thread(pipe.analyze, raw_bytes)

    dets_json = [d.to_dict() for d in result.detections]
    sev_dict = {
        "label": result.severity.label,
        "score": result.severity.score,
        "confidence": result.severity.confidence,
        "needsManualReview": result.severity.needs_manual_review,
    }
    formula = compute_priority_formula(
        severity_score=result.severity.score,
        road_type=road_type,
        nearby_count=0,
        days_unresolved=0.0,
        sensitive_poi_l=0,
    )
    report_dict = {
        "id": report_id,
        "location": {"latitude": latitude, "longitude": longitude},
        "geohash": encode_geohash(latitude, longitude, 7),
        "roadType": road_type,
        "status": "Analyzed",
        "detections": dets_json,
        "areaPercent": result.area_percent,
        "depthScore": result.depth_score,
        "severity": sev_dict,
    }
    reasoning, action = deterministic_narrative({"report": report_dict, "formula": formula, "nearby_reports": []})
    report_dict["priority"] = {
        "score": formula["P"],
        "reasoning": reasoning,
        "suggestedAction": action,
        "nearbyCount": 0,
    }
    pdf_bytes = generate_repair_report_pdf(
        report_dict,
        original_img_bytes=raw_bytes,
        annotated_img_bytes=result.annotated_jpeg,
        depth_img_bytes=result.depth_jpeg,
    )
    _pdf_cache[report_id] = pdf_bytes
    _live_store.save_artifacts(
        report_id,
        original=raw_bytes,
        annotated=result.annotated_jpeg,
        depth=result.depth_jpeg,
        pdf=pdf_bytes,
    )
    created_iso = datetime.now(timezone.utc).isoformat()
    live_record = {
        "id": report_id,
        "userId": user_id,
        "latitude": latitude,
        "longitude": longitude,
        "geohash": report_dict["geohash"],
        "roadType": road_type,
        "status": "Analyzed",
        "createdAt": created_iso,
        "detections": dets_json,
        "areaPercent": result.area_percent,
        "depthScore": result.depth_score,
        "severity": sev_dict,
        "priority": report_dict["priority"],
        "imageUrl": f"/artifacts/{report_id}/original",
        "annotatedImageUrl": f"/artifacts/{report_id}/annotated",
        "depthImageUrl": f"/artifacts/{report_id}/depth",
        "reportPdfUrl": f"/artifacts/{report_id}/pdf",
        "adminRemarks": "",
        "isFlaggedFake": False,
    }
    _live_store.upsert_report(live_record)
    await _broadcast_live("reports")
    return {
        "reportId": report_id,
        "detections": dets_json,
        "areaPercent": result.area_percent,
        "depthScore": result.depth_score,
        "severity": sev_dict,
        "priority": report_dict["priority"],
        "imageUrl": f"/artifacts/{report_id}/original",
        "annotatedImageUrl": f"/artifacts/{report_id}/annotated",
        "depthImageUrl": f"/artifacts/{report_id}/depth",
        "reportPdfUrl": f"/artifacts/{report_id}/pdf",
        "timingsMs": result.timings_ms,
    }


@app.post("/analyze-video")
async def analyze_uploaded_video(
    file: UploadFile = File(...),
    road_type: str = Form("main road"),
    latitude: float = Form(33.6844),
    longitude: float = Form(73.0479),
    user_id: str = Form("citizen-1"),
    pipe: RoadDamageCVPipeline = Depends(get_pipeline),
) -> dict[str, Any]:
    """Per-frame video road damage detection + Depth Anything V2 + peak-frame SAM & PDF."""
    import uuid

    raw_bytes = await file.read()
    if not raw_bytes or len(raw_bytes) > 50 * 1024 * 1024:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="Invalid or oversized video (max 50 MB).")

    report_id = f"VID-{uuid.uuid4().hex[:6].upper()}"
    async with gpu_semaphore:
        v_res = await asyncio.to_thread(pipe.analyze_video, raw_bytes)

    result = v_res.peak_result
    dets_json = [d.to_dict() for d in result.detections]
    sev_dict = {
        "label": result.severity.label,
        "score": result.severity.score,
        "confidence": result.severity.confidence,
        "needsManualReview": result.severity.needs_manual_review,
    }
    formula = compute_priority_formula(
        severity_score=result.severity.score,
        road_type=road_type,
        nearby_count=0,
        days_unresolved=0.0,
        sensitive_poi_l=0,
    )
    report_dict = {
        "id": report_id,
        "location": {"latitude": latitude, "longitude": longitude},
        "geohash": encode_geohash(latitude, longitude, 7),
        "roadType": road_type,
        "status": "Analyzed",
        "detections": dets_json,
        "areaPercent": result.area_percent,
        "depthScore": result.depth_score,
        "severity": sev_dict,
    }
    reasoning, action = deterministic_narrative({"report": report_dict, "formula": formula, "nearby_reports": []})
    reasoning = (
        f"[Video: {v_res.frames_analyzed} frames @ {v_res.avg_fps:.1f} FPS, "
        f"{v_res.total_detections} total detections, peak frame #{v_res.peak_frame_idx}] {reasoning}"
    )
    report_dict["priority"] = {
        "score": formula["P"],
        "reasoning": reasoning,
        "suggestedAction": action,
        "nearbyCount": 0,
    }
    pdf_bytes = generate_repair_report_pdf(
        report_dict,
        original_img_bytes=v_res.peak_frame_jpeg,
        annotated_img_bytes=result.annotated_jpeg,
        depth_img_bytes=result.depth_jpeg,
    )
    _pdf_cache[report_id] = pdf_bytes
    _live_store.save_artifacts(
        report_id,
        original=v_res.peak_frame_jpeg,
        annotated=result.annotated_jpeg,
        depth=result.depth_jpeg,
        pdf=pdf_bytes,
        video=v_res.annotated_video_mp4,
    )
    created_iso = datetime.now(timezone.utc).isoformat()
    live_record = {
        "id": report_id,
        "userId": user_id,
        "latitude": latitude,
        "longitude": longitude,
        "geohash": report_dict["geohash"],
        "roadType": road_type,
        "status": "Analyzed",
        "createdAt": created_iso,
        "detections": dets_json,
        "areaPercent": result.area_percent,
        "depthScore": result.depth_score,
        "severity": sev_dict,
        "priority": report_dict["priority"],
        "imageUrl": f"/artifacts/{report_id}/original",
        "annotatedImageUrl": f"/artifacts/{report_id}/annotated",
        "depthImageUrl": f"/artifacts/{report_id}/depth",
        "reportPdfUrl": f"/artifacts/{report_id}/pdf",
        "annotatedVideoUrl": f"/artifacts/{report_id}/video",
        "adminRemarks": "",
        "isFlaggedFake": False,
    }
    _live_store.upsert_report(live_record)
    await _broadcast_live("reports")
    return {
        "reportId": report_id,
        "detections": dets_json,
        "areaPercent": result.area_percent,
        "depthScore": result.depth_score,
        "severity": sev_dict,
        "priority": report_dict["priority"],
        "imageUrl": f"/artifacts/{report_id}/original",
        "annotatedImageUrl": f"/artifacts/{report_id}/annotated",
        "depthImageUrl": f"/artifacts/{report_id}/depth",
        "reportPdfUrl": f"/artifacts/{report_id}/pdf",
        "annotatedVideoUrl": f"/artifacts/{report_id}/video",
        "videoSummary": {
            "framesAnalyzed": v_res.frames_analyzed,
            "totalDetections": v_res.total_detections,
            "classCounts": v_res.class_counts,
            "avgFps": v_res.avg_fps,
            "peakFrameIdx": v_res.peak_frame_idx,
        },
        "timingsMs": result.timings_ms,
    }


@app.get("/live/reports")
async def list_live_reports() -> dict[str, Any]:
    return {"reports": _live_store.list_reports()}


@app.patch("/live/reports/{report_id}")
async def update_live_report(report_id: str, payload: dict[str, Any] = Body(...)) -> dict[str, Any]:
    rec = _live_store.patch_report(report_id, payload)
    if not rec:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Report not found.")
    await _broadcast_live("reports")
    return rec


@app.get("/live/accounts")
async def list_live_accounts() -> dict[str, Any]:
    return {"accounts": _live_store.list_accounts()}


@app.post("/live/accounts")
async def upsert_live_account(payload: dict[str, Any] = Body(...)) -> dict[str, Any]:
    uid = str(payload.get("uid", "")).strip()
    if not uid:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="uid required.")
    _live_store.upsert_account(payload)
    await _broadcast_live("accounts")
    return payload


@app.patch("/live/accounts/{uid}")
async def patch_live_account(uid: str, payload: dict[str, Any] = Body(...)) -> dict[str, Any]:
    rec = _live_store.patch_account(uid, payload)
    await _broadcast_live("accounts")
    return rec


@app.get("/live/notifications")
async def list_live_notifications() -> dict[str, Any]:
    return {"notifications": _live_store.list_notifications()}


@app.post("/live/notifications")
async def create_live_notification(payload: dict[str, Any] = Body(...)) -> dict[str, Any]:
    nid = str(payload.get("id", "")).strip()
    if nid:
        _live_store.create_notification(payload)
        await _broadcast_live("notifications")
    return payload


@app.patch("/live/notifications/{nid}")
async def patch_live_notification(nid: str, payload: dict[str, Any] = Body(...)) -> dict[str, Any]:
    rec = _live_store.patch_notification(nid, payload)
    await _broadcast_live("notifications")
    return rec


@app.delete("/live/notifications/{nid}")
async def delete_live_notification(nid: str) -> dict[str, Any]:
    _live_store.delete_notification(nid)
    await _broadcast_live("notifications")
    return {"deleted": nid}


@app.post("/live/notifications/user/{user_id}/read-all")
async def read_all_live_notifications(user_id: str) -> dict[str, Any]:
    _live_store.mark_all_read(user_id)
    await _broadcast_live("notifications")
    return {"ok": True}


@app.delete("/live/notifications/user/{user_id}")
async def clear_user_live_notifications(user_id: str) -> dict[str, Any]:
    _live_store.clear_user_notifications(user_id)
    await _broadcast_live("notifications")
    return {"cleared": user_id}


@app.get("/artifacts/{report_id}/{kind}")
async def get_artifact(
    report_id: str,
    kind: str,
    road_type: str = "main road",
    severity: str = "High",
    priority_score: float = 85.4,
    area_pct: float = 14.2,
    depth_score: float = 0.86,
    lat: float = 33.6844,
    lon: float = 73.0479,
) -> Response:
    if kind == "video":
        vpath = _live_store.artifact_path(report_id, "video")
        if vpath is not None:
            return FileResponse(vpath, media_type="video/mp4", filename=f"{report_id}_analyzed.mp4")
    blob = _live_store.load_artifact(report_id, kind)
    if blob is not None:
        media = (
            "application/pdf"
            if kind == "pdf"
            else ("video/mp4" if kind == "video" else "image/jpeg")
        )
        return Response(content=blob, media_type=media)
    if kind == "pdf":
        fallback_rep = {
            "id": report_id,
            "location": {"latitude": lat, "longitude": lon},
            "roadType": road_type,
            "status": "Analyzed",
            "detections": [{"class": "D40", "bbox": [40, 60, 220, 200], "confidence": 0.91}],
            "areaPercent": area_pct,
            "depthScore": depth_score,
            "severity": {"label": severity, "score": 0.85, "confidence": 0.91},
            "priority": {
                "score": priority_score,
                "reasoning": f"Priority score is {priority_score:.2f}/100 based on {severity} severity on a {road_type}.",
                "suggestedAction": "Dispatch municipal maintenance crew for field verification and repair.",
                "nearbyCount": 1,
            },
        }
        pdf_bytes = generate_repair_report_pdf(fallback_rep)
        return Response(content=pdf_bytes, media_type="application/pdf")
    raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Artifact not found.")


@app.get("/report/{report_id}")
async def get_report_pdf(
    report_id: str,
    user: AuthUser = Depends(get_current_user),
    fb: FirebaseService = Depends(get_firebase),
) -> Response:
    if report_id in _pdf_cache:
        return Response(content=_pdf_cache[report_id], media_type="application/pdf")
    report = fb.get_report(report_id)
    if not report:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Report not found.")
    _authorize_report_access(report, user)
    pdf_bytes = generate_repair_report_pdf(report)
    return Response(content=pdf_bytes, media_type="application/pdf")
