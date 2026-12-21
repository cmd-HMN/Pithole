"""Pydantic v2 request and response schemas for the FastAPI backend."""

from __future__ import annotations

from typing import Literal

from pydantic import BaseModel, Field


class HealthResponse(BaseModel):
    status: str = "ok"
    gpu_available: bool
    models_loaded: bool
    storage_mode: str = "sqlite_local"


class DetectionSchema(BaseModel):
    cls: str = Field(alias="class")
    bbox: list[float]
    confidence: float

    model_config = {"populate_by_name": True}


class SeveritySchema(BaseModel):
    label: Literal["Low", "Medium", "High"]
    score: float = Field(ge=0.0, le=1.0)
    confidence: float = Field(ge=0.0, le=1.0)
    needsManualReview: bool = False


class AnalyzeRequest(BaseModel):
    reportId: str = Field(min_length=1, max_length=128)
    imageUrl: str | None = None


class AnalyzeResponse(BaseModel):
    reportId: str
    detections: list[dict]
    areaPercent: float
    depthScore: float
    severity: SeveritySchema
    annotatedImageUrl: str | None = None
    depthImageUrl: str | None = None
    timingsMs: dict[str, float] = Field(default_factory=dict)


class PrioritizeRequest(BaseModel):
    reportId: str = Field(min_length=1, max_length=128)


class PriorityBreakdown(BaseModel):
    S: float
    R: float
    N: float
    A: float
    L: float
    nearbyCount: int
    isDuplicate: bool
    duplicateOf: str | None = None
    osmLookupFailed: bool = False


class PrioritizeResponse(BaseModel):
    reportId: str
    priorityScore: float
    reasoning: str
    suggestedAction: str
    breakdown: PriorityBreakdown
    reportPdfUrl: str | None = None
