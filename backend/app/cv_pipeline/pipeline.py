"""Unified 4 GB VRAM-safe CV pipeline: Detector -> MobileSAM -> Depth Anything V2 -> Severity."""

from __future__ import annotations

import logging
import shutil
import subprocess
import tempfile
import time
from dataclasses import dataclass, field
from pathlib import Path

import cv2
import numpy as np
import torch
from PIL import Image
from transformers import AutoImageProcessor, AutoModelForDepthEstimation
from ultralytics import SAM, YOLO

from .preprocessing import cap_max_dimension, load_image_rgb_exif_safe
from .render import compute_surface_residual_depth, render_annotated_overlay, render_depth_heatmap
from .severity import SeverityResult, compute_mask_ring_depth_score, compute_severity, load_severity_config
from .weights import ensure_all_weights

logger = logging.getLogger(__name__)
TARGET_CLASS_NAMES = {"D00", "D10", "D20", "D40"}


def fit_preserve_aspect(img: np.ndarray, target_w: int = 640, target_h: int = 360) -> np.ndarray:
    """Resize preserving aspect ratio with dark letterboxing so portrait videos are not stretched."""
    h, w = img.shape[:2]
    scale = min(target_w / max(w, 1), target_h / max(h, 1))
    nw, nh = max(1, int(round(w * scale))), max(1, int(round(h * scale)))
    resized = cv2.resize(img, (nw, nh), interpolation=cv2.INTER_AREA if scale < 1.0 else cv2.INTER_LINEAR)
    canvas = np.zeros((target_h, target_w, 3), dtype=np.uint8)
    ox, oy = (target_w - nw) // 2, (target_h - nh) // 2
    canvas[oy : oy + nh, ox : ox + nw] = resized
    return canvas


def transcode_to_h264_bytes(raw_mp4_bytes: bytes, timeout_sec: float = 60.0) -> bytes:
    """Transcode OpenCV mp4v bytes to browser-playable H.264 (yuv420p + faststart)."""
    ffmpeg_bin = shutil.which("ffmpeg")
    if not ffmpeg_bin or not raw_mp4_bytes:
        return raw_mp4_bytes
    with tempfile.TemporaryDirectory() as tmpdir:
        in_path = Path(tmpdir) / "raw.mp4"
        out_path = Path(tmpdir) / "h264.mp4"
        in_path.write_bytes(raw_mp4_bytes)
        try:
            proc = subprocess.run(
                [
                    ffmpeg_bin,
                    "-y",
                    "-i",
                    str(in_path),
                    "-c:v",
                    "libx264",
                    "-preset",
                    "veryfast",
                    "-crf",
                    "23",
                    "-pix_fmt",
                    "yuv420p",
                    "-movflags",
                    "+faststart",
                    str(out_path),
                ],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.PIPE,
                timeout=timeout_sec,
                check=False,
            )
        except subprocess.TimeoutExpired:
            logger.warning("ffmpeg transcode timed out after %.1fs; keeping raw MP4", timeout_sec)
            return raw_mp4_bytes
        if proc.returncode == 0 and out_path.exists() and out_path.stat().st_size > 0:
            return out_path.read_bytes()
        stderr_tail = (proc.stderr or b"").decode("utf-8", errors="replace")[-300:]
        logger.warning("ffmpeg transcode failed (rc=%s): %s", proc.returncode, stderr_tail)
        return raw_mp4_bytes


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


@dataclass
class VideoAnalysisResult:
    peak_result: AnalysisResult
    peak_frame_jpeg: bytes
    annotated_video_mp4: bytes
    frames_analyzed: int
    total_detections: int
    class_counts: dict[str, int]
    avg_fps: float
    peak_frame_idx: int


_VIDEO_CLASS_BGR = {
    "D00": (255, 190, 60),
    "D10": (60, 210, 255),
    "D20": (60, 140, 255),
    "D40": (70, 70, 255),
}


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

        detector_weights, sam_weights = ensure_all_weights(detector_weights, sam_weights)
        self.detector = YOLO(str(detector_weights))
        self.sam = SAM(str(sam_weights))
        self.depth_processor = AutoImageProcessor.from_pretrained(depth_model_id)
        dtype = torch.float16 if self.use_fp16 else torch.float32
        self.depth_model = AutoModelForDepthEstimation.from_pretrained(depth_model_id, torch_dtype=dtype).eval()
        if not self.low_vram_sequential:
            self.depth_model = self.depth_model.to(self.device)

    def _run_detector(self, rgb: np.ndarray) -> list[DetectionItem]:
        # Ultralytics expects OpenCV BGR order when given a NumPy array (internally flips to RGB).
        bgr = cv2.cvtColor(rgb, cv2.COLOR_RGB2BGR)
        res = self.detector.predict(
            bgr,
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
        # Ultralytics SAM predictor also assumes OpenCV BGR order for NumPy arrays.
        bgr = cv2.cvtColor(rgb, cv2.COLOR_RGB2BGR)
        bboxes = [d.bbox for d in detections]
        res = self.sam.predict(
            bgr,
            bboxes=bboxes,
            device=0 if self.device.type == "cuda" else "cpu",
            verbose=False,
        )[0]
        if res.masks is None or len(res.masks.data) == 0:
            return np.zeros((h, w), dtype=np.uint8)
        return (res.masks.data.cpu().numpy() > 0.5).any(axis=0).astype(np.uint8)

    @torch.inference_mode()
    def _run_depth(self, rgb: np.ndarray, *, keep_on_gpu: bool = False) -> np.ndarray:
        offload_after = self.low_vram_sequential and not keep_on_gpu
        if self.low_vram_sequential and not keep_on_gpu:
            self.depth_model.to(self.device)
        inputs = self.depth_processor(images=Image.fromarray(rgb), return_tensors="pt").to(self.device)
        if self.use_fp16:
            inputs = {k: v.to(torch.float16) if v.is_floating_point() else v for k, v in inputs.items()}
        depth = self.depth_model(**inputs).predicted_depth.squeeze().float().cpu().numpy()
        if offload_after:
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
        if self.low_vram_sequential and self.device.type == "cuda":
            torch.cuda.empty_cache()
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
        depth_jpeg = render_depth_heatmap(depth_map, rgb.shape[:2], rgb=rgb)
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

    @staticmethod
    def _box_depth_score(residual_norm: np.ndarray, bbox: list[float]) -> float:
        h, w = residual_norm.shape[:2]
        x1 = max(0, min(w - 1, int(bbox[0])))
        y1 = max(0, min(h - 1, int(bbox[1])))
        x2 = max(x1 + 1, min(w, int(bbox[2])))
        y2 = max(y1 + 1, min(h, int(bbox[3])))
        inner = residual_norm[y1:y2, x1:x2]
        if inner.size == 0:
            return 0.0
        # High-percentile local surface depression inside the damage bounding box
        return round(float(np.clip(np.percentile(inner, 85), 0.0, 1.0)), 2)

    @staticmethod
    def _draw_video_boxes(img_bgr: np.ndarray, items: list[tuple[DetectionItem, float]]) -> np.ndarray:
        canvas = img_bgr.copy()
        for det, d_score in items:
            color = _VIDEO_CLASS_BGR.get(det.cls_name, (70, 70, 255))
            x1, y1, x2, y2 = [int(v) for v in det.bbox]
            cv2.rectangle(canvas, (x1, y1), (x2, y2), color, 2)
            tag = f"{det.cls_name} {det.confidence:.2f} | d={d_score:.2f}"
            (tw, th), _ = cv2.getTextSize(tag, cv2.FONT_HERSHEY_SIMPLEX, 0.55, 2)
            ty1 = max(0, y1 - th - 10)
            cv2.rectangle(canvas, (x1, ty1), (x1 + tw + 10, ty1 + th + 8), color, -1)
            cv2.putText(canvas, tag, (x1 + 5, ty1 + th + 3), cv2.FONT_HERSHEY_SIMPLEX, 0.55, (15, 15, 15), 2, cv2.LINE_AA)
        return canvas

    def analyze_video(
        self,
        video_bytes: bytes,
        max_sampled_frames: int = 45,
        *,
        transcode_h264: bool = True,
    ) -> VideoAnalysisResult:
        with tempfile.TemporaryDirectory() as tmpdir:
            in_path = Path(tmpdir) / "input.mp4"
            out_path = Path(tmpdir) / "analyzed.mp4"
            in_path.write_bytes(video_bytes)

            cap = cv2.VideoCapture(str(in_path))
            if not cap.isOpened():
                raise ValueError("Could not decode uploaded video.")

            total_frames = int(cap.get(cv2.CAP_PROP_FRAME_COUNT))
            src_fps = float(cap.get(cv2.CAP_PROP_FPS) or 25.0)
            if total_frames <= 0:
                stride = 3
            else:
                stride = max(1, total_frames // max(1, max_sampled_frames))
            out_fps = max(2.0, src_fps / stride)
            writer = cv2.VideoWriter(str(out_path), cv2.VideoWriter_fourcc(*"mp4v"), out_fps, (1280, 360))
            if not writer.isOpened():
                cap.release()
                raise RuntimeError("Could not open video writer for annotated output.")

            class_counts = {"D00": 0, "D10": 0, "D20": 0, "D40": 0}
            frames_analyzed = 0
            total_dets = 0
            fps_samples: list[float] = []
            best_score = (-1, -1.0)
            best_frame_bgr: np.ndarray | None = None
            best_frame_idx = 0
            frame_idx = 0

            # Keep depth model on GPU during video loop without mutating instance flag (thread-safe).
            if self.low_vram_sequential and self.device.type == "cuda":
                self.depth_model.to(self.device)
            try:
                while True:
                    ok, frame_bgr = cap.read()
                    if not ok:
                        break
                    if frame_idx % stride == 0 and frames_analyzed < max_sampled_frames:
                        t0 = time.perf_counter()
                        rgb = cv2.cvtColor(frame_bgr, cv2.COLOR_BGR2RGB)
                        dets = self._run_detector(rgb)
                        depth_raw = self._run_depth(rgb, keep_on_gpu=True)
                        h, w = frame_bgr.shape[:2]
                        residual_norm, depth_color = compute_surface_residual_depth(depth_raw, (h, w), bgr_bg=frame_bgr)

                        paired = [(d, self._box_depth_score(residual_norm, d.bbox)) for d in dets]
                        for d, _ in paired:
                            if d.cls_name in class_counts:
                                class_counts[d.cls_name] += 1
                        total_dets += len(dets)
                        max_d = max((ds for _, ds in paired), default=0.0)
                        dt_ms = (time.perf_counter() - t0) * 1000.0
                        live_fps = 1000.0 / max(dt_ms, 1e-3)
                        fps_samples.append(live_fps)

                        left = fit_preserve_aspect(self._draw_video_boxes(frame_bgr, paired), 640, 360)
                        right = fit_preserve_aspect(self._draw_video_boxes(depth_color, paired), 640, 360)
                        comp = np.hstack([left, right])
                        cv2.rectangle(comp, (0, 0), (1280, 34), (15, 23, 42), -1)
                        hud = (
                            f"Frame {frame_idx:03d} | {live_fps:.1f} FPS | "
                            f"Dets: {len(dets)} | Peak Relief: {max_d:.2f}  "
                            "[LEFT: RGB + DXX]   [RIGHT: Surface Depression Depth]"
                        )
                        cv2.putText(comp, hud, (12, 23), cv2.FONT_HERSHEY_SIMPLEX, 0.52, (245, 248, 255), 1, cv2.LINE_AA)
                        writer.write(comp)

                        score_tuple = (len(dets), max_d)
                        if best_frame_bgr is None or score_tuple > best_score:
                            best_score = score_tuple
                            best_frame_bgr = frame_bgr.copy()
                            best_frame_idx = frame_idx
                        frames_analyzed += 1
                    frame_idx += 1
            finally:
                cap.release()
                writer.release()
                if self.low_vram_sequential and self.device.type == "cuda":
                    self.depth_model.to("cpu")
                    torch.cuda.empty_cache()

            if best_frame_bgr is None:
                raise ValueError("Video contained no readable frames.")

            ok_enc, enc_buf = cv2.imencode(".jpg", best_frame_bgr, [int(cv2.IMWRITE_JPEG_QUALITY), 90])
            if not ok_enc:
                raise ValueError("Failed to encode peak video frame.")
            peak_jpeg = enc_buf.tobytes()
            peak_result = self.analyze(peak_jpeg)

            raw_mp4 = out_path.read_bytes() if out_path.exists() else b""
            out_mp4 = transcode_to_h264_bytes(raw_mp4) if transcode_h264 else raw_mp4
            avg_fps = round(float(np.mean(fps_samples)), 2) if fps_samples else 0.0

            return VideoAnalysisResult(
                peak_result=peak_result,
                peak_frame_jpeg=peak_jpeg,
                annotated_video_mp4=out_mp4,
                frames_analyzed=frames_analyzed,
                total_detections=total_dets,
                class_counts=class_counts,
                avg_fps=avg_fps,
                peak_frame_idx=best_frame_idx,
            )
