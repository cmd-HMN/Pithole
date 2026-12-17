"""Render detection+mask overlay and relative depth heatmap JPEG bytes."""

from __future__ import annotations

import cv2
import numpy as np

CLASS_COLORS_RGB = {
    "D00": (37, 99, 235),
    "D10": (13, 148, 136),
    "D20": (217, 119, 6),
    "D40": (220, 38, 38),
}


def encode_rgb_jpeg(rgb: np.ndarray, quality: int = 88) -> bytes:
    bgr = cv2.cvtColor(rgb, cv2.COLOR_RGB2BGR)
    ok, buf = cv2.imencode(".jpg", bgr, [int(cv2.IMWRITE_JPEG_QUALITY), quality])
    if not ok:
        raise RuntimeError("Failed to encode JPEG image")
    return buf.tobytes()


def render_annotated_overlay(rgb: np.ndarray, detections: list[dict], union_mask: np.ndarray | None) -> bytes:
    """Draw semi-transparent SAM mask and labeled bounding boxes onto an RGB image."""
    canvas = rgb.copy()
    if union_mask is not None and union_mask.sum() > 0:
        mask_bool = union_mask > 0
        canvas[mask_bool] = (0.58 * canvas[mask_bool] + 0.42 * np.array([220, 38, 38])).astype(np.uint8)
    for det in detections:
        x1, y1, x2, y2 = [int(round(v)) for v in det["bbox"]]
        cls_name = det["class"]
        conf = det["confidence"]
        color = CLASS_COLORS_RGB.get(cls_name, (220, 38, 38))
        cv2.rectangle(canvas, (x1, y1), (x2, y2), color, 2)
        tag = f"{cls_name} {conf:.2f}"
        cv2.putText(canvas, tag, (x1, max(16, y1 - 6)), cv2.FONT_HERSHEY_SIMPLEX, 0.55, color, 2, cv2.LINE_AA)
    return encode_rgb_jpeg(canvas)


def render_depth_heatmap(depth_map: np.ndarray, target_hw: tuple[int, int]) -> bytes:
    """Colorize relative depth map with Turbo colormap at target (H, W)."""
    h, w = target_hw
    resized = cv2.resize(depth_map.astype(np.float32), (w, h), interpolation=cv2.INTER_LINEAR)
    norm = ((resized - resized.min()) / (resized.max() - resized.min() + 1e-6) * 255.0).astype(np.uint8)
    bgr = cv2.applyColorMap(norm, cv2.COLORMAP_TURBO)
    ok, buf = cv2.imencode(".jpg", bgr, [int(cv2.IMWRITE_JPEG_QUALITY), 88])
    if not ok:
        raise RuntimeError("Failed to encode depth heatmap JPEG")
    return buf.tobytes()
