"""Canonical image preprocessing and short-video keyframe extraction."""

from __future__ import annotations

import io
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageOps


def load_image_rgb_exif_safe(source: Path | bytes) -> np.ndarray:
    """Load an image as RGB uint8 while honoring EXIF orientation metadata."""
    if isinstance(source, bytes):
        im = Image.open(io.BytesIO(source))
    else:
        im = Image.open(source)
    with im:
        return np.array(ImageOps.exif_transpose(im).convert("RGB"))


def cap_max_dimension(img: np.ndarray, max_dim: int = 1024) -> np.ndarray:
    """Downscale image proportionally if longest edge exceeds max_dim."""
    h, w = img.shape[:2]
    longest = max(h, w)
    if longest <= max_dim:
        return img
    scale = max_dim / longest
    return cv2.resize(img, (int(round(w * scale)), int(round(h * scale))), interpolation=cv2.INTER_AREA)


def letterbox_image(img: np.ndarray, size: int = 640, pad_val: int = 114) -> tuple[np.ndarray, float, int, int]:
    """Resize preserving aspect ratio into a square canvas with constant padding."""
    h, w = img.shape[:2]
    scale = min(size / w, size / h)
    nw, nh = int(round(w * scale)), int(round(h * scale))
    resized = cv2.resize(img, (nw, nh), interpolation=cv2.INTER_LINEAR)
    pad_x = (size - nw) // 2
    pad_y = (size - nh) // 2
    canvas = np.full((size, size, 3), pad_val, dtype=np.uint8)
    canvas[pad_y : pad_y + nh, pad_x : pad_x + nw] = resized
    return canvas, scale, pad_x, pad_y


def scale_boxes_to_letterbox(boxes_xyxy: np.ndarray, scale: float, pad_x: int, pad_y: int) -> np.ndarray:
    out = boxes_xyxy.astype(np.float64).copy()
    out[:, [0, 2]] = out[:, [0, 2]] * scale + pad_x
    out[:, [1, 3]] = out[:, [1, 3]] * scale + pad_y
    return out


def unletterbox_boxes(
    boxes_xyxy: np.ndarray, scale: float, pad_x: int, pad_y: int, orig_w: int, orig_h: int
) -> np.ndarray:
    out = boxes_xyxy.astype(np.float64).copy()
    out[:, [0, 2]] = np.clip((out[:, [0, 2]] - pad_x) / scale, 0, orig_w)
    out[:, [1, 3]] = np.clip((out[:, [1, 3]] - pad_y) / scale, 0, orig_h)
    return out


def extract_sharp_keyframes(video_path: Path, max_frames: int = 3, sample_fps: float = 1.0) -> list[np.ndarray]:
    """Sample a short video and return top-k sharpest RGB keyframes via Laplacian variance."""
    cap = cv2.VideoCapture(str(video_path))
    if not cap.isOpened():
        raise ValueError(f"Could not open video: {video_path}")
    fps = cap.get(cv2.CAP_PROP_FPS) or 24.0
    step = max(1, int(round(fps / sample_fps)))
    scored: list[tuple[float, np.ndarray]] = []
    idx = 0
    while True:
        ok, bgr = cap.read()
        if not ok:
            break
        if idx % step == 0:
            gray = cv2.cvtColor(bgr, cv2.COLOR_BGR2GRAY)
            sharpness = float(cv2.Laplacian(gray, cv2.CV_64F).var())
            scored.append((sharpness, cv2.cvtColor(bgr, cv2.COLOR_BGR2RGB)))
        idx += 1
    cap.release()
    scored.sort(key=lambda item: item[0], reverse=True)
    return [frame for _, frame in scored[:max_frames]]
