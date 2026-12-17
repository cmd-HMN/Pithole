"""FastAPI backend exposing /health, /analyze, /prioritize, and /report/{id}."""

from __future__ import annotations

import asyncio
from pathlib import Path
from typing import Any

import torch
from fastapi import Depends, FastAPI, HTTPException, Response, status

from .agent.graph import build_prioritization_graph, make_groq_drafter
from .auth import AuthUser, get_current_user
from .config import settings
from .cv_pipeline import RoadDamageCVPipeline
from .firebase_client import FirebaseService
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
gpu_semaphore = asyncio.Semaphore(1)

_firebase: FirebaseService | None = None
_pipeline: RoadDamageCVPipeline | None = None
_pdf_cache: dict[str, bytes] = {}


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


@app.get("/report/{report_id}")
async def get_report_pdf(
    report_id: str,
    user: AuthUser = Depends(get_current_user),
    fb: FirebaseService = Depends(get_firebase),
) -> Response:
    report = fb.get_report(report_id)
    if not report:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Report not found.")
    _authorize_report_access(report, user)
    pdf_bytes = _pdf_cache.get(report_id) or generate_repair_report_pdf(report)
    return Response(content=pdf_bytes, media_type="application/pdf")
