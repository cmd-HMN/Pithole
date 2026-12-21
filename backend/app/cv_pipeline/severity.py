"""Rule-based severity scoring and mask-vs-ring relative depth contrast."""

from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path

import cv2
import numpy as np
import yaml

DEFAULT_CLASS_SCORES = {"D40": 1.0, "D20": 0.8, "D10": 0.5, "D00": 0.4}


@dataclass(frozen=True)
class SeverityResult:
    label: str
    score: float
    confidence: float
    needs_manual_review: bool
    area_score: float
    depth_score: float
    class_score: float


def compute_mask_ring_depth_score(depth_map: np.ndarray, mask: np.ndarray) -> float:
    """Compare plane-detrended relative depth inside damage mask vs surrounding road ring.

    Depth Anything V2 outputs relative inverse depth (closer/higher = larger value,
    deeper pothole depression = smaller value). Subtracting a smooth Gaussian road
    plane first removes camera perspective slope so masks near the bottom border or
    on tilted roads do not get cancelled out, while signed (d_ring - d_mask) still
    isolates depressions below the road plane rather than raised bumps/curbs.
    """
    if mask.sum() == 0:
        return 0.0
    d = depth_map.astype(np.float32)
    if d.shape[:2] != mask.shape[:2]:
        d = cv2.resize(d, (mask.shape[1], mask.shape[0]), interpolation=cv2.INTER_LINEAR)
    h, w = mask.shape[:2]
    max_radius = max(3, min(31, int(round(0.08 * min(h, w)))))
    radius = max(3, min(max_radius, int(round(0.15 * np.sqrt(float(mask.sum()))))))
    kernel = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * radius + 1, 2 * radius + 1))
    ring = np.logical_and(cv2.dilate(mask.astype(np.uint8), kernel) > 0, mask == 0)
    spread = float(np.percentile(d, 95) - np.percentile(d, 5)) + 1e-6
    if ring.sum() == 0:
        # Full-frame mask has no external road ring; use normalized internal relief.
        return float(np.clip(float(np.std(d[mask > 0])) / spread * 2.0, 0.0, 1.0))
    sigma = max(15.0, min(h, w) * 0.045)
    plane = cv2.GaussianBlur(d, (0, 0), sigmaX=sigma, sigmaY=sigma)
    detrended = d - plane
    d_mask = float(np.median(detrended[mask > 0]))
    d_ring = float(np.median(detrended[ring]))
    local_spread = float(np.percentile(detrended, 95) - np.percentile(detrended, 5)) + 1e-6
    denom = min(spread, max(local_spread * 3.0, spread * 0.15))
    # Signed depression on detrended road surface: deeper cavity -> d_mask < d_ring -> positive.
    depression = max(0.0, d_ring - d_mask) / denom
    return float(np.clip(depression * 3.0, 0.0, 1.0))


def load_severity_config(config_path: Path | None = None) -> dict:
    if config_path and config_path.exists():
        return yaml.safe_load(config_path.read_text())
    return {
        "weights": {"area": 0.4, "depth": 0.3, "class": 0.3},
        "class_scores": DEFAULT_CLASS_SCORES,
        "area_saturation_pct": 15.0,
        "thresholds": {"low_max": 0.33, "medium_max": 0.66},
        "manual_review_conf": 0.50,
    }


def compute_severity(
    area_pct: float,
    depth_score: float,
    detected_classes: list[str],
    confidences: list[float],
    config: dict | None = None,
) -> SeverityResult:
    """Compute S = 0.4 * AreaScore + 0.3 * DepthScore + 0.3 * ClassScore with <0.5 review flag."""
    cfg = config or load_severity_config()
    weights = cfg["weights"]
    cls_map = cfg["class_scores"]
    area_score = float(np.clip(area_pct / float(cfg["area_saturation_pct"]), 0.0, 1.0))
    depth_clamped = float(np.clip(depth_score, 0.0, 1.0))
    class_score = max((float(cls_map.get(c, 0.4)) for c in detected_classes), default=0.0)

    if not detected_classes:
        return SeverityResult("Low", 0.0, 0.0, True, 0.0, 0.0, 0.0)

    score = (
        float(weights["area"]) * area_score
        + float(weights["depth"]) * depth_clamped
        + float(weights["class"]) * class_score
    )
    score = float(np.clip(score, 0.0, 1.0))
    if score < float(cfg["thresholds"]["low_max"]):
        label = "Low"
    elif score <= float(cfg["thresholds"]["medium_max"]):
        label = "Medium"
    else:
        label = "High"

    mean_conf = float(np.mean(confidences)) if confidences else 0.0
    needs_review = mean_conf < float(cfg["manual_review_conf"])
    return SeverityResult(
        label=label,
        score=round(score, 4),
        confidence=round(mean_conf, 4),
        needs_manual_review=needs_review,
        area_score=round(area_score, 4),
        depth_score=round(depth_clamped, 4),
        class_score=round(class_score, 4),
    )
