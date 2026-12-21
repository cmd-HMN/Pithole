"""FastAPI backend exposing CV inference, LangGraph prioritization, PDF reports, auth, and live WebSocket sync."""

from __future__ import annotations

import asyncio
import base64
import logging
import math
import threading
import uuid
from collections import OrderedDict
from contextlib import asynccontextmanager
from datetime import datetime, timezone
from typing import Any

import torch
from fastapi import Body, Depends, FastAPI, File, Form, Header, HTTPException, Response, UploadFile, WebSocket, WebSocketDisconnect, status
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse
from PIL import UnidentifiedImageError

from .agent.graph import build_prioritization_graph, make_groq_drafter
from .agent.tools import encode_geohash, query_overpass_sensitive_poi
from .auth import AuthUser, get_current_user
from .config import settings
from .cv_pipeline import RoadDamageCVPipeline
from .cv_pipeline.pipeline import transcode_to_h264_bytes
from .firebase_client import FirebaseService
from .live_store import LiveStore, sanitize_account, verify_password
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

logger = logging.getLogger(__name__)
MAX_IMAGE_UPLOAD_BYTES = 15 * 1024 * 1024
MAX_VIDEO_UPLOAD_BYTES = 50 * 1024 * 1024
MAX_PDF_CACHE_ENTRIES = 50
ALLOWED_ROAD_TYPES = {"main road", "collector", "street"}

gpu_semaphore = asyncio.Semaphore(1)
_init_lock = threading.Lock()
_firebase: FirebaseService | None = None
_pipeline: RoadDamageCVPipeline | None = None
_pdf_cache: OrderedDict[str, bytes] = OrderedDict()
_live_store = LiveStore(settings.repo_root / "data" / "live_store")
_ws_clients: set[WebSocket] = set()


@asynccontextmanager
async def lifespan(_app: FastAPI):
    if settings.firebase_service_account_path:
        _live_store.enable_firebase(
            settings.firebase_service_account_path,
            settings.firebase_storage_bucket,
        )
    _live_store.ensure_default_admin(settings.default_admin_email, settings.default_admin_password)
    yield


app = FastAPI(title="Pithole Road Damage AI Backend", version="1.1.0", lifespan=lifespan)
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_origin_list,
    allow_methods=["GET", "POST", "PATCH", "DELETE", "OPTIONS"],
    allow_headers=["Authorization", "Content-Type", "X-Session-Token"],
)


def _cache_pdf(report_id: str, pdf_bytes: bytes) -> None:
    _pdf_cache[report_id] = pdf_bytes
    _pdf_cache.move_to_end(report_id)
    while len(_pdf_cache) > MAX_PDF_CACHE_ENTRIES:
        _pdf_cache.popitem(last=False)


def _validate_geo_and_road(road_type: str, latitude: float, longitude: float) -> str:
    rt = road_type.strip().lower()
    if rt not in ALLOWED_ROAD_TYPES:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail=f"Invalid road_type: {road_type!r}")
    if not (math.isfinite(latitude) and -90.0 <= latitude <= 90.0):
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="Invalid latitude.")
    if not (math.isfinite(longitude) and -180.0 <= longitude <= 180.0):
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="Invalid longitude.")
    return rt


async def _read_upload_capped(file: UploadFile, max_bytes: int, label: str) -> bytes:
    chunks: list[bytes] = []
    total = 0
    while True:
        chunk = await file.read(1024 * 1024)
        if not chunk:
            break
        total += len(chunk)
        if total > max_bytes:
            raise HTTPException(
                status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE,
                detail=f"{label} exceeds maximum allowed size ({max_bytes // (1024 * 1024)} MB).",
            )
        chunks.append(chunk)
    raw = b"".join(chunks)
    if not raw:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail=f"Empty {label.lower()} upload.")
    return raw


def _require_session(x_session_token: str | None = Header(default=None)) -> dict[str, str]:
    if not x_session_token:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Missing session token.")
    session = _live_store.get_session(x_session_token)
    if not session:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid or expired session token.")
    return session


def _require_admin_session(session: dict[str, str] = Depends(_require_session)) -> dict[str, str]:
    if session.get("role") != "admin":
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Admin role required.")
    return session


async def _send_ws_safe(ws: WebSocket, payload: dict[str, Any]) -> WebSocket | None:
    try:
        await asyncio.wait_for(ws.send_json(payload), timeout=3.0)
        return None
    except Exception:
        return ws


def _list_active_reports_excluding_banned() -> list[dict[str, Any]]:
    accounts = _live_store.list_accounts(include_cnic=False)
    banned_uids = {str(a.get("uid", "")) for a in accounts if a.get("isBanned")}
    reports = _live_store.list_reports()
    if not banned_uids:
        return reports
    return [r for r in reports if str(r.get("userId", "")) not in banned_uids]


async def _broadcast_live(topic: str) -> None:
    if not _ws_clients:
        return
    payload: dict[str, Any] = {"type": topic}
    if topic == "reports":
        payload["reports"] = await asyncio.to_thread(_list_active_reports_excluding_banned)
    elif topic == "accounts":
        payload["accounts"] = await asyncio.to_thread(_live_store.list_accounts, include_cnic=False)
    elif topic == "notifications":
        payload["notifications"] = await asyncio.to_thread(_live_store.list_notifications)
    elif topic == "tickets":
        payload["tickets"] = await asyncio.to_thread(_live_store.list_support_tickets)
    results = await asyncio.gather(*(_send_ws_safe(ws, payload) for ws in list(_ws_clients)), return_exceptions=True)
    for dead in results:
        if isinstance(dead, WebSocket):
            _ws_clients.discard(dead)


async def _broadcast_session_revoked(uid: str, active_token: str = "") -> None:
    if not _ws_clients or not uid:
        return
    payload = {"type": "session_revoked", "uid": uid, "activeToken": active_token}
    results = await asyncio.gather(*(_send_ws_safe(ws, payload) for ws in list(_ws_clients)), return_exceptions=True)
    for dead in results:
        if isinstance(dead, WebSocket):
            _ws_clients.discard(dead)


@app.websocket("/ws/live")
async def live_websocket(websocket: WebSocket) -> None:
    await websocket.accept()
    _ws_clients.add(websocket)
    try:
        reports, accounts, notifications, tickets = await asyncio.gather(
            asyncio.to_thread(_list_active_reports_excluding_banned),
            asyncio.to_thread(_live_store.list_accounts, include_cnic=False),
            asyncio.to_thread(_live_store.list_notifications),
            asyncio.to_thread(_live_store.list_support_tickets),
        )
        await asyncio.wait_for(
            websocket.send_json(
                {
                    "type": "snapshot",
                    "reports": reports,
                    "accounts": accounts,
                    "notifications": notifications,
                    "tickets": tickets,
                }
            ),
            timeout=5.0,
        )
        while True:
            await websocket.receive_text()
    except (WebSocketDisconnect, Exception):
        _ws_clients.discard(websocket)


def get_firebase() -> FirebaseService:
    global _firebase
    if _firebase is None:
        with _init_lock:
            if _firebase is None:
                _firebase = FirebaseService(settings.firebase_service_account_path, settings.firebase_storage_bucket)
    return _firebase


def get_pipeline() -> RoadDamageCVPipeline:
    global _pipeline
    if _pipeline is None:
        with _init_lock:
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
                    conf_threshold=settings.detector_conf_threshold,
                )
    return _pipeline


def _authorize_report_access(report: dict[str, Any], user: AuthUser) -> None:
    if user.role != "admin" and report.get("userId") != user.uid:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Access denied for this report.")


def _overpass_with_settings(lat: float, lon: float) -> tuple[int, bool]:
    return query_overpass_sensitive_poi(
        lat,
        lon,
        overpass_url=settings.overpass_url,
        timeout_s=settings.overpass_timeout_seconds,
    )


def _run_live_prioritization(report_dict: dict[str, Any], existing_reports: list[dict[str, Any]]) -> dict[str, Any]:
    drafter = make_groq_drafter(settings.groq_api_key, settings.groq_model)
    graph = build_prioritization_graph(
        load_report_fn=lambda _rid: report_dict,
        query_nearby_fn=lambda _prefixes: existing_reports,
        overpass_fn=_overpass_with_settings,
        llm_draft_fn=drafter,
    )
    final_state = graph.invoke({"report_id": str(report_dict["id"])})
    f = final_state["formula"]
    return {
        "score": f["P"],
        "reasoning": final_state["reasoning"],
        "suggestedAction": final_state["suggested_action"],
        "nearbyCount": len(final_state.get("nearby_reports", [])),
        "isDuplicate": bool(final_state.get("is_duplicate", False)),
        "duplicateOf": final_state.get("duplicate_of"),
        "osmLookupFailed": bool(final_state.get("osm_failed", False)),
        "llmFailed": bool(final_state.get("llm_failed", False)),
        "breakdown": f,
    }


@app.get("/health", response_model=HealthResponse)
async def health() -> HealthResponse:
    return HealthResponse(
        status="ok",
        gpu_available=torch.cuda.is_available(),
        models_loaded=_pipeline is not None,
        storage_mode=_live_store.storage_mode,
    )


@app.post("/analyze", response_model=AnalyzeResponse)
async def analyze_report(
    req: AnalyzeRequest,
    user: AuthUser = Depends(get_current_user),
    fb: FirebaseService = Depends(get_firebase),
    pipe: RoadDamageCVPipeline = Depends(get_pipeline),
) -> AnalyzeResponse:
    report = await asyncio.to_thread(fb.get_report, req.reportId)
    if not report:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Report not found.")
    _authorize_report_access(report, user)

    img_url = req.imageUrl or report.get("imageUrl")
    if not img_url:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="Report has no imageUrl.")

    try:
        raw_bytes = await asyncio.to_thread(fb.download_bytes, str(img_url))
    except ValueError as exc:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail=str(exc)) from exc
    except Exception as exc:
        logger.warning("Failed to download imageUrl for %s: %s", req.reportId, exc)
        raise HTTPException(status_code=status.HTTP_502_BAD_GATEWAY, detail="Failed to download report image.") from exc

    async with gpu_semaphore:
        try:
            result = await asyncio.to_thread(pipe.analyze, raw_bytes)
        except (UnidentifiedImageError, ValueError) as exc:
            raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail=f"Invalid image: {exc}") from exc

    uid = str(report.get("userId", user.uid))
    ann_url = await asyncio.to_thread(fb.upload_bytes, f"reports/{uid}/{req.reportId}/annotated.jpg", result.annotated_jpeg, "image/jpeg")
    depth_url = await asyncio.to_thread(fb.upload_bytes, f"reports/{uid}/{req.reportId}/depth.jpg", result.depth_jpeg, "image/jpeg")

    dets_json = [d.to_dict() for d in result.detections]
    sev_schema = SeveritySchema(
        label=result.severity.label,  # type: ignore[arg-type]
        score=result.severity.score,
        confidence=result.severity.confidence,
        needsManualReview=result.severity.needs_manual_review,
    )
    await asyncio.to_thread(
        fb.update_report,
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
    token = await asyncio.to_thread(fb.get_user_fcm_token, uid)
    await asyncio.to_thread(
        fb.send_fcm_notification,
        token,
        "Road Damage Analyzed",
        f"Severity: {sev_schema.label} (area {result.area_percent:.1f}%)",
        {"reportId": req.reportId, "status": "Analyzed"},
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
    report = await asyncio.to_thread(fb.get_report, req.reportId)
    if not report:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Report not found.")
    _authorize_report_access(report, user)

    drafter = make_groq_drafter(settings.groq_api_key, settings.groq_model)
    graph = build_prioritization_graph(
        load_report_fn=lambda rid: fb.get_report(rid) or report,
        query_nearby_fn=fb.query_reports_by_geohash_prefixes,
        overpass_fn=_overpass_with_settings,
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
    pdf_bytes = await asyncio.to_thread(generate_repair_report_pdf, report_with_pri)
    _cache_pdf(req.reportId, pdf_bytes)
    uid = str(report.get("userId", user.uid))
    pdf_url = await asyncio.to_thread(fb.upload_bytes, f"reports/{uid}/{req.reportId}/repair_report.pdf", pdf_bytes, "application/pdf")

    await asyncio.to_thread(fb.update_report, req.reportId, {"priority": priority_payload, "reportPdfUrl": pdf_url})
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
    """Direct multipart upload running 4-stage CV pipeline + LangGraph prioritization + PDF persistence."""
    rt = _validate_geo_and_road(road_type, latitude, longitude)
    raw_bytes = await _read_upload_capped(file, MAX_IMAGE_UPLOAD_BYTES, "Image")

    report_id = f"ISB-{uuid.uuid4().hex[:6].upper()}"
    async with gpu_semaphore:
        try:
            result = await asyncio.to_thread(pipe.analyze, raw_bytes)
        except (UnidentifiedImageError, ValueError) as exc:
            raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail=f"Invalid image file: {exc}") from exc

    dets_json = [d.to_dict() for d in result.detections]
    sev_dict = {
        "label": result.severity.label,
        "score": result.severity.score,
        "confidence": result.severity.confidence,
        "needsManualReview": result.severity.needs_manual_review,
    }
    created_iso = datetime.now(timezone.utc).isoformat()
    report_dict: dict[str, Any] = {
        "id": report_id,
        "userId": user_id,
        "latitude": latitude,
        "longitude": longitude,
        "location": {"latitude": latitude, "longitude": longitude},
        "geohash": encode_geohash(latitude, longitude, 7),
        "roadType": rt,
        "status": "Analyzed",
        "createdAt": created_iso,
        "detections": dets_json,
        "areaPercent": result.area_percent,
        "depthScore": result.depth_score,
        "severity": sev_dict,
    }
    existing = await asyncio.to_thread(_live_store.list_reports)
    report_dict["priority"] = await asyncio.to_thread(_run_live_prioritization, report_dict, existing)

    pdf_bytes = await asyncio.to_thread(
        generate_repair_report_pdf,
        report_dict,
        original_img_bytes=raw_bytes,
        annotated_img_bytes=result.annotated_jpeg,
        depth_img_bytes=result.depth_jpeg,
    )
    _cache_pdf(report_id, pdf_bytes)
    await asyncio.to_thread(
        _live_store.save_artifacts,
        report_id,
        original=raw_bytes,
        annotated=result.annotated_jpeg,
        depth=result.depth_jpeg,
        pdf=pdf_bytes,
    )
    live_record = {
        **report_dict,
        "imageUrl": f"/artifacts/{report_id}/original",
        "annotatedImageUrl": f"/artifacts/{report_id}/annotated",
        "depthImageUrl": f"/artifacts/{report_id}/depth",
        "reportPdfUrl": f"/artifacts/{report_id}/pdf",
        "adminRemarks": "",
        "isFlaggedFake": False,
        "confirmedBy": [],
        "pointsAwardedStages": ["submitted"] if dets_json else [],
    }
    await asyncio.to_thread(_live_store.upsert_report, live_record)
    if dets_json:
        await asyncio.to_thread(_live_store.adjust_account_points, user_id, 10)
        await _broadcast_live("accounts")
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
    """Per-frame video road damage detection + Depth Anything V2 + peak-frame SAM + LangGraph + PDF."""
    rt = _validate_geo_and_road(road_type, latitude, longitude)
    raw_bytes = await _read_upload_capped(file, MAX_VIDEO_UPLOAD_BYTES, "Video")

    report_id = f"VID-{uuid.uuid4().hex[:6].upper()}"
    async with gpu_semaphore:
        try:
            v_res = await asyncio.to_thread(pipe.analyze_video, raw_bytes, 45, transcode_h264=False)
        except ValueError as exc:
            raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail=str(exc)) from exc

    # Transcode CPU-bound H.264 OUTSIDE gpu_semaphore so other CV requests are not blocked.
    h264_mp4 = await asyncio.to_thread(transcode_to_h264_bytes, v_res.annotated_video_mp4)

    result = v_res.peak_result
    dets_json = [d.to_dict() for d in result.detections]
    sev_dict = {
        "label": result.severity.label,
        "score": result.severity.score,
        "confidence": result.severity.confidence,
        "needsManualReview": result.severity.needs_manual_review,
    }
    created_iso = datetime.now(timezone.utc).isoformat()
    report_dict: dict[str, Any] = {
        "id": report_id,
        "userId": user_id,
        "latitude": latitude,
        "longitude": longitude,
        "location": {"latitude": latitude, "longitude": longitude},
        "geohash": encode_geohash(latitude, longitude, 7),
        "roadType": rt,
        "status": "Analyzed",
        "createdAt": created_iso,
        "detections": dets_json,
        "areaPercent": result.area_percent,
        "depthScore": result.depth_score,
        "severity": sev_dict,
    }
    existing = await asyncio.to_thread(_live_store.list_reports)
    priority = await asyncio.to_thread(_run_live_prioritization, report_dict, existing)
    priority["reasoning"] = (
        f"[Video: {v_res.frames_analyzed} frames @ {v_res.avg_fps:.1f} FPS, "
        f"{v_res.total_detections} total detections, peak frame #{v_res.peak_frame_idx}] {priority['reasoning']}"
    )
    report_dict["priority"] = priority

    pdf_bytes = await asyncio.to_thread(
        generate_repair_report_pdf,
        report_dict,
        original_img_bytes=v_res.peak_frame_jpeg,
        annotated_img_bytes=result.annotated_jpeg,
        depth_img_bytes=result.depth_jpeg,
    )
    _cache_pdf(report_id, pdf_bytes)
    await asyncio.to_thread(
        _live_store.save_artifacts,
        report_id,
        original=v_res.peak_frame_jpeg,
        annotated=result.annotated_jpeg,
        depth=result.depth_jpeg,
        pdf=pdf_bytes,
        video=h264_mp4,
    )
    live_record = {
        **report_dict,
        "imageUrl": f"/artifacts/{report_id}/original",
        "annotatedImageUrl": f"/artifacts/{report_id}/annotated",
        "depthImageUrl": f"/artifacts/{report_id}/depth",
        "reportPdfUrl": f"/artifacts/{report_id}/pdf",
        "annotatedVideoUrl": f"/artifacts/{report_id}/video",
        "adminRemarks": "",
        "isFlaggedFake": False,
        "confirmedBy": [],
        "pointsAwardedStages": ["submitted"] if dets_json else [],
    }
    await asyncio.to_thread(_live_store.upsert_report, live_record)
    if dets_json:
        await asyncio.to_thread(_live_store.adjust_account_points, user_id, 10)
        await _broadcast_live("accounts")
    await _broadcast_live("reports")
    return {
        "reportId": report_id,
        "detections": dets_json,
        "areaPercent": result.area_percent,
        "depthScore": result.depth_score,
        "severity": sev_dict,
        "priority": priority,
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


# --- Server-Side Live Auth (PBKDF2 + Session Tokens; no plaintext passwords sent to clients) ---
@app.post("/live/auth/register")
async def live_register(payload: dict[str, Any] = Body(...)) -> dict[str, Any]:
    name = str(payload.get("name", "")).strip()
    email = str(payload.get("email", "")).strip().lower()
    password = str(payload.get("password", ""))
    if len(name) < 2 or "@" not in email or len(password) < 8:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="Invalid name, email, or password (min 8 chars).")
    if await asyncio.to_thread(_live_store.get_account_by_email_raw, email):
        raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail="An account with this email already exists.")
    cnic_b64 = payload.get("cnicBase64")
    if not cnic_b64 or not isinstance(cnic_b64, str) or len(cnic_b64) > 8_000_000:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="CNIC image required (max ~5 MB).")
    uid = f"citizen-{int(datetime.now(timezone.utc).timestamp() * 1000)}"
    account_rec = {
        "uid": uid,
        "name": name,
        "email": email,
        "role": "citizen",
        "password": password,
        "dateOfBirth": payload.get("dateOfBirth"),
        "cnicBase64": cnic_b64,
        "avatarBase64": None,
        "verificationStatus": "pending",
        "isBanned": False,
        "strikes": [],
        "points": 0,
    }
    user_clean = await asyncio.to_thread(_live_store.upsert_account, account_rec, hash_plaintext=True)
    token = await asyncio.to_thread(_live_store.create_session, uid, "citizen")
    await _broadcast_live("accounts")
    return {"token": token, "user": user_clean}


@app.post("/live/auth/login")
async def live_login(payload: dict[str, Any] = Body(...)) -> dict[str, Any]:
    email = str(payload.get("email", "")).strip().lower()
    password = str(payload.get("password", ""))
    raw = await asyncio.to_thread(_live_store.get_account_by_email_raw, email)
    if not raw:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="No account found for this email.")
    stored_hash = str(raw.get("passwordHash") or raw.get("password") or "")
    if not verify_password(password, stored_hash):
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Incorrect email or password.")
    if raw.get("isBanned"):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Your account has been suspended due to repeated fake reports.")
    uid = str(raw["uid"])
    # Single-device session: revoke all older sessions for this user before issuing a new token.
    await asyncio.to_thread(_live_store.delete_sessions_for_user, uid)
    token = await asyncio.to_thread(_live_store.create_session, uid, str(raw.get("role", "citizen")))
    await _broadcast_session_revoked(uid, active_token=token)
    return {"token": token, "user": sanitize_account(raw, include_cnic=False)}


@app.post("/live/auth/logout")
async def live_logout(x_session_token: str | None = Header(default=None)) -> dict[str, bool]:
    if x_session_token:
        sess = await asyncio.to_thread(_live_store.get_session, x_session_token)
        await asyncio.to_thread(_live_store.delete_session, x_session_token)
        if sess and sess.get("uid"):
            uid = str(sess["uid"])
            await asyncio.to_thread(_live_store.delete_sessions_for_user, uid)
            await _broadcast_session_revoked(uid, active_token="")
    return {"ok": True}


@app.get("/live/reports")
async def list_live_reports() -> dict[str, Any]:
    return {"reports": await asyncio.to_thread(_list_active_reports_excluding_banned)}


def _civic_rank(points: int) -> str:
    if points >= 350:
        return "City Hero"
    if points >= 150:
        return "Civic Champion"
    if points >= 50:
        return "Road Guardian"
    return "Scout"


@app.patch("/live/reports/{report_id}")
async def update_live_report(
    report_id: str,
    payload: dict[str, Any] = Body(...),
    _admin: dict[str, str] = Depends(_require_admin_session),
) -> dict[str, Any]:
    existing = await asyncio.to_thread(_live_store.get_report, report_id)
    if not existing:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Report not found.")
    stages = list(existing.get("pointsAwardedStages") or [])
    new_status = str(payload.get("status", existing.get("status", "")))
    is_fake = bool(payload.get("isFlaggedFake", existing.get("isFlaggedFake", False)))
    reporter_uid = str(existing.get("userId", ""))
    delta = 0
    if (is_fake or new_status == "Rejected") and "rejected_penalty" not in stages:
        stages.append("rejected_penalty")
        delta -= 20
    else:
        if new_status in ("Verified", "Assigned") and "verified" not in stages:
            stages.append("verified")
            delta += 25
        if new_status == "Resolved" and "resolved" not in stages:
            stages.append("resolved")
            delta += 40
    patch_body = {**payload, "pointsAwardedStages": stages}
    rec = await asyncio.to_thread(_live_store.patch_report, report_id, patch_body)
    if not rec:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Report not found.")
    if delta != 0 and reporter_uid:
        await asyncio.to_thread(_live_store.adjust_account_points, reporter_uid, delta)
        await _broadcast_live("accounts")
    await _broadcast_live("reports")
    return rec


@app.post("/live/reports/{report_id}/confirm")
async def confirm_live_report(
    report_id: str,
    session: dict[str, str] = Depends(_require_session),
) -> dict[str, Any]:
    uid = str(session.get("uid", ""))
    existing = await asyncio.to_thread(_live_store.get_report, report_id)
    if not existing:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Report not found.")
    if str(existing.get("userId", "")) == uid:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="You cannot confirm your own report.")
    rec, added = await asyncio.to_thread(_live_store.confirm_report, report_id, uid)
    if not rec:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Report not found.")
    if added:
        await asyncio.to_thread(_live_store.adjust_account_points, uid, 5)
        await _broadcast_live("accounts")
        await _broadcast_live("reports")
    return {"report": rec, "added": added, "pointsAwarded": 5 if added else 0}


@app.get("/live/leaderboard")
async def get_civic_leaderboard() -> dict[str, Any]:
    accounts = await asyncio.to_thread(_live_store.list_accounts, include_cnic=False)
    reports = await asyncio.to_thread(_live_store.list_reports)
    reports_by_user: dict[str, int] = {}
    resolved_by_user: dict[str, int] = {}
    for r in reports:
        if r.get("isFlaggedFake") or r.get("status") == "Rejected":
            continue
        uid = str(r.get("userId", ""))
        reports_by_user[uid] = reports_by_user.get(uid, 0) + 1
        if r.get("status") == "Resolved":
            resolved_by_user[uid] = resolved_by_user.get(uid, 0) + 1
    entries = []
    for a in accounts:
        if a.get("role") == "admin" or a.get("isBanned"):
            continue
        uid = str(a.get("uid", ""))
        pts = int(a.get("points", 0) or 0)
        entries.append({
            "uid": uid,
            "name": str(a.get("name", "Citizen")),
            "points": pts,
            "rank": _civic_rank(pts),
            "reportsCount": reports_by_user.get(uid, 0),
            "resolvedCount": resolved_by_user.get(uid, 0),
        })
    entries.sort(key=lambda e: (e["points"], e["resolvedCount"], e["reportsCount"]), reverse=True)
    return {"leaderboard": entries[:25]}


# --- Help Center & Account Strike Appeals (POST is public so suspended users can appeal) ---
_ALLOWED_TICKET_CATEGORIES = {"strike_appeal", "cnic_issue", "technical", "other"}


@app.post("/live/support/tickets")
async def create_support_ticket(payload: dict[str, Any] = Body(...)) -> dict[str, Any]:
    email = str(payload.get("email", "")).strip().lower()
    category = str(payload.get("category", "strike_appeal")).strip().lower()
    message = str(payload.get("message", "")).strip()
    if "@" not in email or len(email) > 120:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="Please enter a valid account email.")
    if category not in _ALLOWED_TICKET_CATEGORIES:
        category = "other"
    if len(message) < 10 or len(message) > 2000:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="Please describe your issue (10 to 2000 characters).",
        )
    matched = await asyncio.to_thread(_live_store.get_account_by_email_raw, email)
    tid = f"TKT-{uuid.uuid4().hex[:6].upper()}"
    now_iso = datetime.now(timezone.utc).isoformat()
    ticket = {
        "id": tid,
        "email": email,
        "category": category,
        "message": message,
        "status": "open",
        "adminReply": "",
        "createdAt": now_iso,
        "resolvedAt": None,
        "accountUid": str(matched["uid"]) if matched else None,
        "accountName": str(matched.get("name", "")) if matched else "",
        "accountIsBanned": bool(matched.get("isBanned", False)) if matched else False,
        "accountStrikeCount": len(matched.get("strikes") or []) if matched else 0,
        "messages": [
            {
                "id": f"msg-{uuid.uuid4().hex[:8]}",
                "sender": "citizen",
                "senderName": str(matched.get("name", "")) if matched else email,
                "text": message,
                "sentAt": now_iso,
            }
        ],
    }
    await asyncio.to_thread(_live_store.create_support_ticket, ticket)
    await asyncio.to_thread(
        _live_store.create_notification,
        {
            "id": f"ntf-tkt-{tid}",
            "userId": "admin-default",
            "title": "New Help Center Appeal" if category == "strike_appeal" else "New Support Ticket",
            "body": f"{email} ({category.replace('_', ' ')}): {message[:90]}",
            "type": "strike" if category == "strike_appeal" else "new_signup",
            "createdAt": now_iso,
            "isRead": False,
            "requiresPopup": False,
            "actionRoute": "/admin/support",
            "actionLabel": "Open Support",
        },
    )
    await _broadcast_live("tickets")
    await _broadcast_live("notifications")
    return ticket


@app.get("/live/support/tickets/by-email")
async def list_support_tickets_by_email(email: str) -> dict[str, Any]:
    """Allow logged-out/suspended citizens to check their own support & appeal chat threads."""
    normalized = email.strip().lower()
    if "@" not in normalized:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="Valid email required.")
    return {"tickets": await asyncio.to_thread(_live_store.list_support_tickets_by_email, normalized)}


@app.post("/live/support/tickets/{ticket_id}/messages")
async def post_support_ticket_message(
    ticket_id: str,
    payload: dict[str, Any] = Body(...),
    x_session_token: str | None = Header(default=None),
) -> dict[str, Any]:
    """Live chat reply on a support ticket from either Admin or the Citizen who opened it."""
    text = str(payload.get("text", "")).strip()
    if not text or len(text) > 2000:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="Message must be 1 to 2000 characters.")
    ticket = await asyncio.to_thread(_live_store.get_support_ticket, ticket_id)
    if not ticket:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Support ticket not found.")

    session = await asyncio.to_thread(_live_store.get_session, x_session_token) if x_session_token else None
    is_admin = bool(session and session.get("role") == "admin")
    if is_admin:
        sender = "admin"
        sender_name = "Municipal Support"
    else:
        # Verify citizen owns this ticket either by logged-in session UID or matching email.
        claimed_email = str(payload.get("email", "")).strip().lower()
        ticket_email = str(ticket.get("email", "")).strip().lower()
        owns_by_session = bool(session and ticket.get("accountUid") and session.get("uid") == ticket.get("accountUid"))
        owns_by_email = bool(claimed_email and claimed_email == ticket_email)
        if not (owns_by_session or owns_by_email):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Not authorized to reply to this ticket.")
        sender = "citizen"
        sender_name = str(ticket.get("accountName") or ticket_email)

    now_iso = datetime.now(timezone.utc).isoformat()
    msg = {
        "id": f"msg-{uuid.uuid4().hex[:8]}",
        "sender": sender,
        "senderName": sender_name,
        "text": text,
        "sentAt": now_iso,
    }
    updated = await asyncio.to_thread(_live_store.append_support_message, ticket_id, msg, reopen=(sender == "citizen"))
    if sender == "admin" and ticket.get("accountUid"):
        await asyncio.to_thread(
            _live_store.create_notification,
            {
                "id": f"ntf-chat-{msg['id']}",
                "userId": str(ticket["accountUid"]),
                "title": f"Support Reply ({ticket_id})",
                "body": text[:120],
                "type": "approved",
                "createdAt": now_iso,
                "isRead": False,
                "requiresPopup": False,
            },
        )
    elif sender == "citizen":
        await asyncio.to_thread(
            _live_store.create_notification,
            {
                "id": f"ntf-chat-{msg['id']}",
                "userId": "admin-default",
                "title": f"Support Chat ({ticket_id})",
                "body": f"{sender_name}: {text[:100]}",
                "type": "new_signup",
                "createdAt": now_iso,
                "isRead": False,
                "requiresPopup": False,
                "actionRoute": "/admin/support",
                "actionLabel": "Reply",
            },
        )
    await _broadcast_live("tickets")
    await _broadcast_live("notifications")
    return updated or ticket


@app.get("/live/support/tickets")
async def list_support_tickets(_admin: dict[str, str] = Depends(_require_admin_session)) -> dict[str, Any]:
    return {"tickets": await asyncio.to_thread(_live_store.list_support_tickets)}


@app.patch("/live/support/tickets/{ticket_id}")
async def patch_support_ticket(
    ticket_id: str,
    payload: dict[str, Any] = Body(...),
    _admin: dict[str, str] = Depends(_require_admin_session),
) -> dict[str, Any]:
    tickets = await asyncio.to_thread(_live_store.list_support_tickets)
    target = next((t for t in tickets if t.get("id") == ticket_id), None)
    if not target:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Support ticket not found.")
    updates: dict[str, Any] = {}
    if "status" in payload and str(payload["status"]) in ("open", "resolved", "dismissed"):
        updates["status"] = str(payload["status"])
        if updates["status"] in ("resolved", "dismissed"):
            updates["resolvedAt"] = datetime.now(timezone.utc).isoformat()
    if "adminReply" in payload:
        updates["adminReply"] = str(payload["adminReply"]).strip()[:1000]
    rec = await asyncio.to_thread(_live_store.patch_support_ticket, ticket_id, updates)
    if payload.get("unbanAccount") and target.get("accountUid"):
        uid = str(target["accountUid"])
        raw_acc = await asyncio.to_thread(_live_store.get_account_raw, uid)
        if raw_acc:
            strikes = list(raw_acc.get("strikes") or [])
            # Clear the most recent strike on successful appeal so user is below 3 strikes.
            if strikes:
                strikes = strikes[1:]
            await asyncio.to_thread(_live_store.patch_account, uid, {"isBanned": False, "strikes": strikes})
            await _broadcast_live("accounts")
    await _broadcast_live("tickets")
    return rec or target


@app.get("/live/accounts")
async def list_live_accounts() -> dict[str, Any]:
    return {"accounts": await asyncio.to_thread(_live_store.list_accounts, include_cnic=False)}


@app.get("/live/accounts/{uid}/cnic")
async def get_account_cnic(uid: str, session: dict[str, str] = Depends(_require_session)) -> dict[str, Any]:
    if session.get("role") != "admin" and session.get("uid") != uid:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Access denied.")
    raw = await asyncio.to_thread(_live_store.get_account_raw, uid)
    if not raw or not raw.get("cnicBase64"):
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="CNIC image not found.")
    return {"uid": uid, "cnicBase64": raw["cnicBase64"]}


@app.patch("/live/accounts/{uid}")
async def patch_live_account(
    uid: str,
    payload: dict[str, Any] = Body(...),
    session: dict[str, str] = Depends(_require_session),
) -> dict[str, Any]:
    is_admin = session.get("role") == "admin"
    is_owner = session.get("uid") == uid
    if not (is_admin or is_owner):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Access denied.")
    allowed_keys = {"name", "email", "avatarBase64"}
    if is_admin:
        allowed_keys |= {"verificationStatus", "strikes", "isBanned"}
    filtered = {k: v for k, v in payload.items() if k in allowed_keys}
    if "avatarBase64" in filtered and isinstance(filtered["avatarBase64"], str):
        if len(filtered["avatarBase64"]) > 4_000_000:
            raise HTTPException(status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE, detail="Avatar image too large.")
        try:
            base64.b64decode(filtered["avatarBase64"], validate=True)
        except Exception as exc:
            raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="Invalid avatarBase64.") from exc
    rec = await asyncio.to_thread(_live_store.patch_account, uid, filtered)
    if not rec:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Account not found.")
    if filtered.get("isBanned") is True:
        removed = await asyncio.to_thread(_live_store.delete_reports_for_user, uid)
        if removed > 0:
            await _broadcast_live("reports")
    await _broadcast_live("accounts")
    return rec


@app.get("/live/notifications")
async def list_live_notifications() -> dict[str, Any]:
    return {"notifications": await asyncio.to_thread(_live_store.list_notifications)}


@app.post("/live/notifications")
async def create_live_notification(payload: dict[str, Any] = Body(...)) -> dict[str, Any]:
    nid = str(payload.get("id", "")).strip()
    if nid:
        await asyncio.to_thread(_live_store.create_notification, payload)
        await _broadcast_live("notifications")
    return payload


@app.patch("/live/notifications/{nid}")
async def patch_live_notification(nid: str, payload: dict[str, Any] = Body(...)) -> dict[str, Any]:
    rec = await asyncio.to_thread(_live_store.patch_notification, nid, payload)
    if not rec:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Notification not found.")
    await _broadcast_live("notifications")
    return rec


@app.delete("/live/notifications/{nid}")
async def delete_live_notification(nid: str) -> dict[str, Any]:
    await asyncio.to_thread(_live_store.delete_notification, nid)
    await _broadcast_live("notifications")
    return {"deleted": nid}


@app.post("/live/notifications/user/{user_id}/read-all")
async def read_all_live_notifications(user_id: str) -> dict[str, Any]:
    await asyncio.to_thread(_live_store.mark_all_read, user_id)
    await _broadcast_live("notifications")
    return {"ok": True}


@app.delete("/live/notifications/user/{user_id}")
async def clear_user_live_notifications(user_id: str) -> dict[str, Any]:
    await asyncio.to_thread(_live_store.clear_user_notifications, user_id)
    await _broadcast_live("notifications")
    return {"cleared": user_id}


@app.get("/artifacts/{report_id}/{kind}")
async def get_artifact(report_id: str, kind: str) -> Response:
    if kind == "video":
        vpath = await asyncio.to_thread(_live_store.artifact_path, report_id, "video")
        if vpath is not None:
            return FileResponse(vpath, media_type="video/mp4", filename=f"{vpath.parent.name}_analyzed.mp4")
    blob = await asyncio.to_thread(_live_store.load_artifact, report_id, kind)
    if blob is not None:
        media = "application/pdf" if kind == "pdf" else ("video/mp4" if kind == "video" else "image/jpeg")
        return Response(content=blob, media_type=media)
    if kind == "pdf":
        stored = await asyncio.to_thread(_live_store.get_report, report_id)
        if stored:
            pdf_bytes = await asyncio.to_thread(generate_repair_report_pdf, stored)
            return Response(content=pdf_bytes, media_type="application/pdf")
    raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Artifact not found.")


@app.get("/report/{report_id}")
async def get_report_pdf(
    report_id: str,
    user: AuthUser = Depends(get_current_user),
    fb: FirebaseService = Depends(get_firebase),
) -> Response:
    # Always fetch report & authorize BEFORE serving cached PDF (prevents IDOR).
    report = await asyncio.to_thread(fb.get_report, report_id)
    if not report:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Report not found.")
    _authorize_report_access(report, user)
    cached = _pdf_cache.get(report_id)
    if cached is not None:
        _pdf_cache.move_to_end(report_id)
        return Response(content=cached, media_type="application/pdf")
    pdf_bytes = await asyncio.to_thread(generate_repair_report_pdf, report)
    _cache_pdf(report_id, pdf_bytes)
    return Response(content=pdf_bytes, media_type="application/pdf")
