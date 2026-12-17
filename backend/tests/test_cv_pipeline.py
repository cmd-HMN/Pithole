"""Unit tests for CV preprocessing parity, severity scoring, depth contrast, and overlay rendering."""

import numpy as np

from backend.app.cv_pipeline.preprocessing import (
    cap_max_dimension,
    letterbox_image,
    scale_boxes_to_letterbox,
    unletterbox_boxes,
)
from backend.app.cv_pipeline.render import render_annotated_overlay, render_depth_heatmap
from backend.app.cv_pipeline.severity import compute_mask_ring_depth_score, compute_severity


def test_letterbox_roundtrip_zero_error():
    for w, h in [(512, 512), (600, 600), (720, 720), (1280, 720)]:
        dummy = np.zeros((h, w, 3), dtype=np.uint8)
        boxes = np.array([[w * 0.1, h * 0.2, w * 0.6, h * 0.8]])
        canvas, scale, px, py = letterbox_image(dummy, size=640)
        assert canvas.shape == (640, 640, 3)
        recovered = unletterbox_boxes(scale_boxes_to_letterbox(boxes, scale, px, py), scale, px, py, w, h)
        assert np.abs(recovered - boxes).max() < 1e-6


def test_cap_max_dimension():
    img = np.zeros((2000, 1000, 3), dtype=np.uint8)
    out = cap_max_dimension(img, max_dim=1024)
    assert max(out.shape[:2]) == 1024


def test_severity_boundaries_and_review_flag():
    low = compute_severity(1.0, 0.1, ["D00"], [0.85])
    assert low.label == "Low" and not low.needs_manual_review

    med = compute_severity(5.0, 0.5, ["D10"], [0.42])
    assert med.label == "Medium" and med.needs_manual_review

    high = compute_severity(15.0, 0.9, ["D40"], [0.91])
    assert high.label == "High" and not high.needs_manual_review

    empty = compute_severity(0.0, 0.0, [], [])
    assert empty.label == "Low" and empty.needs_manual_review and empty.confidence == 0.0


def test_mask_ring_depth_contrast():
    depth = np.full((64, 64), 10.0, dtype=np.float32)
    depth[20:40, 20:40] = 6.0  # deeper cavity
    depth[0, 0] = 2.0
    depth[63, 63] = 18.0
    mask = np.zeros((64, 64), dtype=np.uint8)
    mask[20:40, 20:40] = 1
    score = compute_mask_ring_depth_score(depth, mask)
    assert 0.5 < score <= 1.0


def test_overlay_and_depth_jpeg_render():
    rgb = np.full((128, 128, 3), 120, dtype=np.uint8)
    mask = np.zeros((128, 128), dtype=np.uint8)
    mask[30:60, 30:60] = 1
    dets = [{"class": "D40", "bbox": [30, 30, 60, 60], "confidence": 0.88}]
    ann_jpg = render_annotated_overlay(rgb, dets, mask)
    dep_jpg = render_depth_heatmap(np.random.rand(64, 64).astype(np.float32), (128, 128))
    assert ann_jpg[:2] == b"\xff\xd8" and dep_jpg[:2] == b"\xff\xd8"
