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


def test_overlay_resizes_mismatched_mask_shape():
    rgb = np.full((128, 128, 3), 120, dtype=np.uint8)
    mask_small = np.zeros((64, 64), dtype=np.uint8)
    mask_small[10:30, 10:30] = 1
    ann_jpg = render_annotated_overlay(rgb, [], mask_small)
    assert ann_jpg[:2] == b"\xff\xd8"


def test_signed_depression_ignores_raised_bumps_and_handles_full_mask():
    # Inverse depth: closer/raised bump has HIGHER depth value than surrounding road.
    bump_depth = np.full((64, 64), 10.0, dtype=np.float32)
    bump_depth[20:40, 20:40] = 14.0
    mask = np.zeros((64, 64), dtype=np.uint8)
    mask[20:40, 20:40] = 1
    assert compute_mask_ring_depth_score(bump_depth, mask) == 0.0

    # Full-frame mask has no external ring; must still return finite non-zero score when varied.
    full_mask = np.ones((64, 64), dtype=np.uint8)
    varied = np.linspace(0.0, 10.0, 64 * 64, dtype=np.float32).reshape(64, 64)
    full_score = compute_mask_ring_depth_score(varied, full_mask)
    assert 0.0 < full_score <= 1.0


def test_plane_detrended_depth_handles_sloped_road_and_bottom_edge():
    # Vertical camera perspective slope (0 at top/sky -> 100 at bottom/foreground road)
    yy = np.linspace(0.0, 100.0, 256, dtype=np.float32)[:, None]
    sloped_road = np.repeat(yy, 256, axis=1)

    # Flat crack on sloped road -> ~0 depression
    flat_mask = np.zeros((256, 256), dtype=np.uint8)
    flat_mask[160:185, 110:150] = 1
    assert compute_mask_ring_depth_score(sloped_road, flat_mask) < 0.05

    # Pothole near bottom edge -> must score clearly positive despite upward-only ring
    pothole_road = sloped_road.copy()
    pothole_road[225:252, 110:150] -= 3.0
    bot_mask = np.zeros((256, 256), dtype=np.uint8)
    bot_mask[225:252, 110:150] = 1
    assert compute_mask_ring_depth_score(pothole_road, bot_mask) > 0.25

    # Raised speed bump on sloped road -> 0.0
    bump_road = sloped_road.copy()
    bump_road[160:185, 110:150] += 3.0
    assert compute_mask_ring_depth_score(bump_road, flat_mask) == 0.0


def test_pipeline_passes_bgr_to_ultralytics_detector_and_sam():
    from types import SimpleNamespace
    from backend.app.cv_pipeline.pipeline import RoadDamageCVPipeline

    seen = {}

    class DummyDetector:
        names = {0: "D40"}

        def predict(self, img, **kwargs):
            seen["det_pixel"] = img[0, 0].tolist()
            return [SimpleNamespace(boxes=None)]

    class DummySam:
        def predict(self, img, **kwargs):
            seen["sam_pixel"] = img[0, 0].tolist()
            return [SimpleNamespace(masks=None)]

    pipe = object.__new__(RoadDamageCVPipeline)
    pipe.device = SimpleNamespace(type="cpu")
    pipe.use_fp16 = False
    pipe.low_vram_sequential = False
    pipe.conf_threshold = 0.25
    pipe.detector = DummyDetector()
    pipe.sam = DummySam()

    rgb = np.zeros((16, 16, 3), dtype=np.uint8)
    rgb[0, 0] = [255, 10, 20]  # R=255, G=10, B=20
    pipe._run_detector(rgb)
    from backend.app.cv_pipeline.pipeline import DetectionItem

    pipe._run_sam(rgb, [DetectionItem("D40", [1, 1, 8, 8], 0.9)])
    assert seen["det_pixel"] == [20, 10, 255]  # BGR
    assert seen["sam_pixel"] == [20, 10, 255]  # BGR


def test_fit_preserve_aspect_letterboxes_portrait_frame():
    from backend.app.cv_pipeline.pipeline import fit_preserve_aspect

    portrait = np.full((1080, 608, 3), 200, dtype=np.uint8)
    out = fit_preserve_aspect(portrait, 640, 360)
    assert out.shape == (360, 640, 3)
    # Left border must be black letterbox padding, center must be image content.
    assert out[180, 0].tolist() == [0, 0, 0]
    assert out[180, 320].tolist() == [200, 200, 200]


def test_ensure_weights_skips_when_present_and_downloads_when_missing(tmp_path, monkeypatch):
    from backend.app.cv_pipeline import weights as wmod

    det = tmp_path / "yolo12s_RDD2022_best.pt"
    sam = tmp_path / "mobile_sam.pt"
    det.write_bytes(b"fake-det")
    sam.write_bytes(b"fake-sam")

    called = {"hf": 0, "sam": 0}
    monkeypatch.setattr(wmod, "hf_hub_download", lambda **kw: called.__setitem__("hf", called["hf"] + 1))

    # Present -> zero downloads triggered
    out_det, out_sam = wmod.ensure_all_weights(det, sam)
    assert out_det == det and out_sam == sam
    assert called["hf"] == 0

    # Missing -> downloads into destination
    det.unlink()
    def _fake_hf(repo_id, filename, local_dir):
        p = tmp_path / filename
        p.write_bytes(b"downloaded-det")
        called["hf"] += 1
        return str(p)

    monkeypatch.setattr(wmod, "hf_hub_download", _fake_hf)
    out_det2 = wmod.ensure_detector_weights(det)
    assert out_det2.exists() and called["hf"] == 1
