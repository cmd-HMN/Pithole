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
        if union_mask.shape[:2] != rgb.shape[:2]:
            union_mask = cv2.resize(
                union_mask.astype(np.uint8),
                (rgb.shape[1], rgb.shape[0]),
                interpolation=cv2.INTER_NEAREST,
            )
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


def compute_surface_residual_depth(
    depth_map: np.ndarray,
    target_hw: tuple[int, int],
    bgr_bg: np.ndarray | None = None,
) -> tuple[np.ndarray, np.ndarray]:
    """Subtract smooth road-plane perspective trend so potholes/cracks pop out vividly.

    Returns (residual_norm [H, W] in 0..1, colorized_bgr [H, W, 3]).
    """
    h, w = target_hw
    resized = cv2.resize(depth_map.astype(np.float32), (w, h), interpolation=cv2.INTER_CUBIC)
    d_min, d_max = float(resized.min()), float(resized.max())
    depth_norm = (resized - d_min) / max(d_max - d_min, 1e-6)

    # Remove global perspective slope (sky->foreground) via large Gaussian surface plane.
    # Depth Anything V2 outputs inverse depth (closer/higher = larger), so (plane - depth_norm) > 0
    # isolates depressions (potholes/cracks) below the road plane rather than raised speed bumps.
    sigma = max(15.0, min(h, w) * 0.045)
    plane = cv2.GaussianBlur(depth_norm, (0, 0), sigmaX=sigma, sigmaY=sigma)
    residual = np.maximum(plane - depth_norm, 0.0)
    if float(np.max(residual)) < 1e-5:
        residual = np.abs(plane - depth_norm)

    # Normalize strictly on the road ROI (lower-center) so sky/horizon/trees do not squash potholes
    roi = residual[int(h * 0.45) : int(h * 0.92), int(w * 0.15) : int(w * 0.85)]
    lo = float(np.percentile(roi, 15)) if roi.size else float(np.percentile(residual, 15))
    hi = float(np.percentile(roi, 98)) if roi.size else float(np.percentile(residual, 98))
    res_norm = np.clip((residual - lo) / max(hi - lo, 1e-6), 0.0, 1.0)

    # Local contrast enhancement (CLAHE) so subtle road depressions remain crisp
    clahe = cv2.createCLAHE(clipLimit=2.5, tileGridSize=(8, 8))
    res_u8 = clahe.apply(np.clip(res_norm * 255.0, 0, 255).astype(np.uint8))
    heat_bgr = cv2.applyColorMap(res_u8, cv2.COLORMAP_INFERNO)

    # Softly dim non-road upper sky region (top 32%) so attention stays on the pavement
    sky_h = int(h * 0.32)
    if sky_h > 0:
        heat_bgr[:sky_h] = (heat_bgr[:sky_h].astype(np.float32) * 0.45).astype(np.uint8)

    if bgr_bg is not None:
        bg_resized = cv2.resize(bgr_bg, (w, h)) if bgr_bg.shape[:2] != (h, w) else bgr_bg
        gray3 = cv2.cvtColor(cv2.cvtColor(bg_resized, cv2.COLOR_BGR2GRAY), cv2.COLOR_GRAY2BGR)
        heat_bgr = cv2.addWeighted(heat_bgr, 0.76, gray3, 0.24, 0)

    return res_u8.astype(np.float32) / 255.0, heat_bgr


def render_depth_heatmap(
    depth_map: np.ndarray,
    target_hw: tuple[int, int],
    rgb: np.ndarray | None = None,
) -> bytes:
    """Colorize road-surface residual depth heatmap at target (H, W)."""
    bgr_bg = cv2.cvtColor(rgb, cv2.COLOR_RGB2BGR) if rgb is not None else None
    _, bgr = compute_surface_residual_depth(depth_map, target_hw, bgr_bg=bgr_bg)
    ok, buf = cv2.imencode(".jpg", bgr, [int(cv2.IMWRITE_JPEG_QUALITY), 88])
    if not ok:
        raise RuntimeError("Failed to encode depth heatmap JPEG")
    return buf.tobytes()
