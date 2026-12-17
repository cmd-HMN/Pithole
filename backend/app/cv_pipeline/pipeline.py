"""Unified 4 GB VRAM-safe CV pipeline: Detector -> MobileSAM -> Depth Anything V2 -> Severity."""

from __future__ import annotations

import time
from dataclasses import dataclass, field
from pathlib import Path

import numpy as np
import torch
from PIL import Image
from transformers import AutoImageProcessor, AutoModelForDepthEstimation
from ultralytics import SAM, YOLO

from .preprocessing import cap_max_dimension, load_image_rgb_exif_safe
from .render import render_annotated_overlay, render_depth_heatmap
from .severity import SeverityResult, compute_mask_ring_depth_score, compute_severity, load_severity_config

TARGET_CLASS_NAMES = {"D00", "D10", "D20", "D40"}


@dataclass(frozen=True)
class DetectionItem:
    cls_name: str
    bbox: list[float]
    confidence: float

    def to_dict(self) -> dict:
        return {"class": self.cls_name, "bbox": [round(v, 2) for v in self.bbox], "confidence": round(self.confidence, 4)}


@dataclass
class AnalysisResult:
    detections: list[DetectionItem]
    area_percent: float
    depth_score: float
    severity: SeverityResult
    annotated_jpeg: bytes
    depth_jpeg: bytes
    timings_ms: dict[str, float] = field(default_factory=dict)
    peak_vram_mb: float = 0.0


class RoadDamageCVPipeline:
    """Executes all 4 CV stages in FP16 with optional sequential GPU offload for 4 GB VRAM."""

    def __init__(
        self,
        detector_weights: Path,
        sam_weights: Path,
        depth_model_id: str = "depth-anything/Depth-Anything-V2-Small-hf",
        severity_config_path: Path | None = None,
        low_vram_sequential: bool = True,
        max_image_dim: int = 1024,
        conf_threshold: float = 0.25,
    ) -> None:
        self.device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
        self.use_fp16 = self.device.type == "cuda"
        self.low_vram_sequential = low_vram_sequential and self.device.type == "cuda"
        self.max_image_dim = max_image_dim
        self.conf_threshold = conf_threshold
        self.severity_cfg = load_severity_config(severity_config_path)

        self.detector = YOLO(str(detector_weights))
        self.sam = SAM(str(sam_weights))
        self.depth_processor = AutoImageProcessor.from_pretrained(depth_model_id)
        dtype = torch.float16 if self.use_fp16 else torch.float32
        self.depth_model = AutoModelForDepthEstimation.from_pretrained(depth_model_id, torch_dtype=dtype).eval()
        if not self.low_vram_sequential:
            self.depth_model = self.depth_model.to(self.device)

    def _run_detector(self, rgb: np.ndarray) -> list[DetectionItem]:
        res = self.detector.predict(
            rgb,
            imgsz=640,
            conf=self.conf_threshold,
            device=0 if self.device.type == "cuda" else "cpu",
            verbose=False,
        )[0]
        items: list[DetectionItem] = []
        if res.boxes is None:
            return items
        for box, conf, cid in zip(
            res.boxes.xyxy.cpu().numpy(),
            res.boxes.conf.cpu().numpy(),
            res.boxes.cls.cpu().numpy().astype(int),
        ):
            name = str(self.detector.names.get(cid, ""))
            if name in TARGET_CLASS_NAMES:
                items.append(DetectionItem(cls_name=name, bbox=box.tolist(), confidence=float(conf)))
        return items

    def _run_sam(self, rgb: np.ndarray, detections: list[DetectionItem]) -> np.ndarray:
        h, w = rgb.shape[:2]
        if not detections:
            return np.zeros((h, w), dtype=np.uint8)
        bboxes = [d.bbox for d in detections]
        res = self.sam.predict(
            rgb,
            bboxes=bboxes,
            device=0 if self.device.type == "cuda" else "cpu",
            half=self.use_fp16,
            verbose=False,
        )[0]
        if res.masks is None or len(res.masks.data) == 0:
            return np.zeros((h, w), dtype=np.uint8)
        return (res.masks.data.cpu().numpy() > 0.5).any(axis=0).astype(np.uint8)

    @torch.inference_mode()
    def _run_depth(self, rgb: np.ndarray) -> np.ndarray:
        if self.low_vram_sequential:
            self.depth_model.to(self.device)
        inputs = self.depth_processor(images=Image.fromarray(rgb), return_tensors="pt").to(self.device)
        if self.use_fp16:
            inputs = {k: v.to(torch.float16) if v.is_floating_point() else v for k, v in inputs.items()}
        depth = self.depth_model(**inputs).predicted_depth.squeeze().float().cpu().numpy()
        if self.low_vram_sequential:
            self.depth_model.to("cpu")
            torch.cuda.empty_cache()
        return depth

    def analyze(self, source: Path | bytes) -> AnalysisResult:
        if self.device.type == "cuda":
            torch.cuda.reset_peak_memory_stats()

        rgb = cap_max_dimension(load_image_rgb_exif_safe(source), self.max_image_dim)

        t0 = time.perf_counter()
        detections = self._run_detector(rgb)
        t1 = time.perf_counter()
        union_mask = self._run_sam(rgb, detections)
        t2 = time.perf_counter()
        depth_map = self._run_depth(rgb)
        t3 = time.perf_counter()

        area_pct = round(float(union_mask.mean() * 100.0), 2)
        depth_score = round(compute_mask_ring_depth_score(depth_map, union_mask), 4)
        severity = compute_severity(
            area_pct=area_pct,
            depth_score=depth_score,
            detected_classes=[d.cls_name for d in detections],
            confidences=[d.confidence for d in detections],
            config=self.severity_cfg,
        )
        annotated_jpeg = render_annotated_overlay(rgb, [d.to_dict() for d in detections], union_mask)
        depth_jpeg = render_depth_heatmap(depth_map, rgb.shape[:2])
        peak_vram = torch.cuda.max_memory_allocated() / (1024**2) if self.device.type == "cuda" else 0.0

        return AnalysisResult(
            detections=detections,
            area_percent=area_pct,
            depth_score=depth_score,
            severity=severity,
            annotated_jpeg=annotated_jpeg,
            depth_jpeg=depth_jpeg,
            timings_ms={
                "detect_ms": round((t1 - t0) * 1000, 1),
                "sam_ms": round((t2 - t1) * 1000, 1),
                "depth_ms": round((t3 - t2) * 1000, 1),
                "total_ms": round((t3 - t0) * 1000, 1),
            },
            peak_vram_mb=round(peak_vram, 1),
        )
