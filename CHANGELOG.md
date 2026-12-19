# Changelog

Running record of all fixes, CV optimizations, UI branches, and reading list additions.

## Branch `fix/logic` — Phase 1: Logic, Security & Correctness Fixes

### Commit 1.1 — CV Pipeline Channel Order, Config Parity, Depth Sign & Low-VRAM Safety
- **`backend/app/cv_pipeline/pipeline.py` (CRITICAL)**
  - **Bug:** Passed RGB NumPy arrays directly to Ultralytics `YOLO.predict` and `SAM.predict`, which assume OpenCV BGR order and reverse channels internally.
  - **Consequence:** Red/blue channels were swapped during production inference (and `benchmark_pipeline.py`), degrading detection confidence and SAM mask area/depth scores compared to the notebook.
  - **Fix:** Converted RGB to BGR (`cv2.cvtColor(rgb, cv2.COLOR_RGB2BGR)`) before calling `detector.predict` and `sam.predict` while keeping RGB for `Depth Anything V2` (`Image.fromarray`).
- **`backend/app/cv_pipeline/pipeline.py` (HIGH)**
  - **Bug:** `analyze_video` mutated `self.low_vram_sequential = False` on the shared singleton; `half=True` emitted Ultralytics deprecation warning; `ffmpeg` subprocess had no timeout and swallowed `stderr`; `total_frames <= 0` broke stride calculation; portrait frames were stretched to `640x360`; `VideoWriter.isOpened()` unchecked.
  - **Fix:** Passed thread-safe `keep_on_gpu=True` to `_run_depth`, removed deprecated `half=` arg from `sam.predict`, added `torch.cuda.empty_cache()` after SAM in sequential mode, added `timeout=60` + stderr logging inside `transcode_to_h264_bytes`, guarded `total_frames <= 0` and `writer.isOpened()`, and added `fit_preserve_aspect` letterboxing.
- **`backend/app/cv_pipeline/severity.py` & `backend/app/cv_pipeline/render.py` (MEDIUM)**
  - **Bug:** Unsigned `abs(d_ring - d_mask)` and `abs(plane - depth)` scored raised speed bumps/curbs identically to potholes; full-frame masks returned `depth_score = 0.0` with huge CPU dilation kernels; `render_annotated_overlay` crashed if `union_mask` shape differed from `rgb`.
  - **Fix:** Switched to signed depression contrast (`max(0, d_ring - d_mask)` and `np.maximum(plane - depth_norm, 0.0)` with zero-variance fallback), capped dilation radius (`[3, 31]`), added full-frame mask std fallback, and resized mismatched masks with `INTER_NEAREST`.
- **`backend/app/config.py` (MEDIUM)**
  - **Bug:** Relative `env_file=".env"` failed when launched outside repo root; default bind was `0.0.0.0`; wildcard CORS had no config; `detector_conf_threshold` and admin defaults weren't configurable.
  - **Fix:** Resolved `.env` against `Path(__file__).resolve().parents[2]`, defaulted `backend_host="127.0.0.1"`, added `cors_origins`, `detector_conf_threshold`, and server-side admin env settings.
- **Evidence:** `PYTHONPATH=. uv run pytest backend/tests/test_cv_pipeline.py -v` (9 passed including BGR parity, signed bump rejection, full-frame mask, mask resize, and portrait letterbox tests).
