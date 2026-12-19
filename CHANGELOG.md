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

### Commit 1.2 & 1.3 — Backend Security, Auth, SQLite, ReportLab, Firebase Rules & LangGraph Agent
- **`backend/app/auth.py` (CRITICAL)**
  - **Bug:** Cold-start `get_current_user` called `fb_auth.verify_id_token` before `FirebaseService.__init__` initialized `firebase_admin`, causing permanent HTTP 401 on fresh servers; sync call blocked the event loop.
  - **Fix:** Added thread-safe `ensure_firebase_initialized`, ran verification in `asyncio.to_thread`, and logged failures cleanly.
- **`backend/app/main.py` (CRITICAL)**
  - **Bug:** `GET /report/{id}` returned `_pdf_cache` before `_authorize_report_access` (IDOR); `/live/accounts` and `/ws/live` exposed plaintext passwords and CNIC photos with zero auth; wildcard CORS; unbounded upload RAM buffering; `ffmpeg` held `gpu_semaphore`; `/artifacts/{id}/pdf` forged PDFs from query params; `/analyze-upload` & `/analyze-video` bypassed LangGraph/Overpass/Groq.
  - **Fix:** Authorized before cache lookup + LRU cap (50 entries); added `POST /live/auth/{register,login,logout}` with salted PBKDF2 hashing + session tokens; gated admin/owner writes and CNIC endpoint behind `X-Session-Token`; stripped secrets from WS/account lists; added streaming 15 MB/50 MB upload caps (HTTP 413); validated lat/lon/road_type; moved `ffmpeg` outside `gpu_semaphore`; wired LangGraph agent into both live upload routes; replaced wildcard CORS with configurable origins; removed forged query-param PDF fallback; wrapped blocking I/O in `asyncio.to_thread` + concurrent WS broadcasts with 3s timeout.
- **`backend/app/live_store.py` (HIGH)**
  - **Bug:** `sqlite3.Connection` handles were never closed on exit; missing notifications index; `Path("..").name` path-traversal edge case; non-atomic artifact writes.
  - **Fix:** Closed every connection in `contextlib.closing` with `busy_timeout=15000`, added `idx_notifications_user`, added strict ID regex + `.resolve().is_relative_to(...)`, atomic `.tmp` + `os.replace`, salted PBKDF2 hashing, and `sessions` table.
- **`backend/app/firebase_client.py` & `firebase/{firestore,storage}.rules` (HIGH)**
  - **Bug:** `blob.make_public()` contradicted `storage.rules`; `imageUrl` lacked SSRF protection; Firestore allowed citizens to mutate arbitrary profile/report fields; Storage allowed overwriting backend artifacts.
  - **Fix:** Replaced `make_public()` with 24h signed URLs; added `validate_safe_image_url` (HTTPS-only, blocks private/loopback/link-local/reserved IPs, 15 MB streaming cap); locked down Firestore `affectedKeys()` / `keys().hasOnly(...)` and Storage allowed filenames.
- **`backend/app/pdf_generator.py` (MEDIUM-HIGH)**
  - **Bug:** Unescaped dynamic strings caused ReportLab XML injection / HTTP 500 crashes.
  - **Fix:** Escaped all dynamic values with `xml.sax.saxutils.escape`.
- **`backend/app/agent/tools.py` & `backend/app/agent/graph.py` (HIGH)**
  - **Bug:** `NaN` severity promoted to `1.0` in `compute_priority_formula`; `extract_lat_lon` ignored top-level `LiveStore` lat/lon; `geohash_neighbors` ignored precision/`cos(lat)`; Overpass cache was unbounded and ignored `settings`; `validate_llm_numbers` ignored `area_pct` and false-matched `"D40"` for `P=40`; `ChatGroq` lacked timeout/retries and fragile case-sensitive parser.
  - **Fix:** Guarded `NaN`/`Inf` with `math.isfinite`, supported nested + top-level lat/lon, scaled/clamped `geohash_neighbors`, added TTL+size-bounded Overpass cache with `User-Agent` and `relation` queries, hardened `validate_llm_numbers` with word boundaries & area check, added `timeout=15.0, max_retries=1` + markdown-tolerant `parse_llm_response` + `llm_failed` logging.
- **Evidence:** `PYTHONPATH=. uv run pytest backend/tests/ -v` (20 passed covering IDOR, SSRF, PDF XML escaping, `NaN` formula, `"D40"` validator regression, PBKDF2 hashing, sessions, and path traversal).

### Commit 1.4 — Flutter App Auth, Offline Banner, GPS, Upload Validation & State Fixes
- **`app/lib/core/network/api_client.dart` & `app/lib/core/state/app_providers.dart` (CRITICAL/HIGH)**
  - **Bug:** Hardcoded admin password shipped inside client state; no `X-Session-Token` interceptor or server login/register/logout flow; failed fetches silently returned empty lists and wiped notifications; `localImageBytes` kept in RAM alongside `imageUrl`; notification IDs collided within the same millisecond; theme/onboarding/transparency preferences reset on restart.
  - **Fix:** Removed hardcoded admin credentials from client state; added `ApiException`, `sendTimeout`, `X-Session-Token` header interceptor, `loginLive()`/`registerLive()`/`logoutLive()`, and on-demand `fetchAccountCnicBase64()`; returned `null` on failed fetches so cached data persists; released `localImageBytes` once `imageUrl` loads; generated unique notification IDs; persisted `themeModeProvider`, `onboardingDoneProvider`, and `reduceTransparencyProvider` via `SharedPreferences`; awaited all account/report mutations.
- **`app/lib/core/network/live_socket.dart` & `app/lib/core/router/app_router.dart` (HIGH)**
  - **Bug:** WebSocket reconnected with fixed delay and no status indicator; `GoRouter` rebuilt inside `ref.watch`, dropping navigation state; banned or unapproved users were not consistently redirected.
  - **Fix:** Added `LiveConnectionState` enum with exponential backoff (2s→4s→8s→15s cap) and `onStatusChanged`; switched router to `_RouterRefreshNotifier` (`refreshListenable`), cleared session on ban, and gated `/report/new` to approved citizens.
- **`app/lib/features/*`, `app/lib/core/widgets/*`, `app/lib/core/utils/safe_launcher.dart`, `app/android/app/src/main/AndroidManifest.xml` (MEDIUM-HIGH)**
  - **Bug:** `admin_report_detail_screen.dart` crashed on `'Rejected'` status dropdown and initialized controllers inside `build()`; `my_reports_screen.dart` leaked all reports when `user == null`; `new_report_screen.dart` lacked GPS auto-pin, upload size/extension validation, and `ApiException` surfacing; `onboarding_screen.dart` accessed protected `.state` on `PersistedBoolNotifier`; notification popup triggered inside `build()`; `Image.network` lacked `loadingBuilder`/`errorBuilder`; amber banners failed contrast; `AndroidManifest.xml` lacked cleartext traffic and `<queries>` for URL launching; external URLs launched unsafely.
  - **Fix:** Added `'Rejected'` handling across `StatusTimeline`, `admin_dashboard_screen`, `admin_users_screen`, `admin_report_detail_screen`, and `my_reports_screen`; moved controller init to `initState()` and notification popups to `ref.listen`; wired `geolocator` auto-GPS + "Use GPS" button, pre-read size/extension caps (10 MB img / 25 MB video / 5 MB CNIC & profile), `OfflineBanner`, `openExternalUrlSafely`, `cacheWidth` decoding hints, `48x48` map markers, high-contrast `#92400E` amber banners, detections (`d.damageClass`) & `S/R/N/A/L` breakdown chips, `AndroidManifest.xml` cleartext + `<queries>`, and `onboardingDoneProvider.notifier.set(true)`.
- **Evidence:** `cd app && flutter analyze --no-fatal-infos && flutter test` (0 errors, 0 warnings, 20 Flutter 3.50 `material.dart` info notices; 5/5 tests passed including `StatusTimeline('Rejected')`, `OfflineBanner`, and local 3-strike auth flow).

---

## Branch `cv/optimize` — Phase 2: CV Methodology, Fairness, 4 GB VRAM & ONNX Benchmark

### Commit 2.1 — Notebook Fairness, Reproducibility, Class-Filter & Viva Documentation
- **`cv/notebooks/setup.ipynb` & `cv/notebooks/.ipynb_checkpoints/` (deleted stale checkpoints)**
  - **Seeding (Cell 7, 58, 69):** Added `PYTHONHASHSEED`, `cudnn.deterministic=True`, `cudnn.benchmark=False`, plus deterministic `seed_worker` and `torch.Generator` for DataLoaders.
  - **Augmentation & resolution parity (Cell 48, 68, 72):** Applied `road_safe_aug` to clean negative (0-box) images; added explicit `min_size=640, max_size=640` option to `build_faster_rcnn` and logged the existing checkpoint's native `800-1333 (native)` resize accurately; zeroed Ultralytics default `scale/translate/erasing` in `abl_yolo11s_no_aug`; fixed hardcoded `pretrained="COCO"` in Cell 63 so `abl_yolo11s_scratch` logs `None`.
  - **Repair-class leak & signed depth (Cell 80, 89):** Filtered external HF `yolo12s_RDD2022_best.pt` class `4: Repair` detections before SAM and video rendering; switched video residual depth to signed depression `max(0, plane - depth_norm)`.
  - **Confusion matrix (Cell 86):** Sorted predictions by descending confidence before greedy IoU matching.
  - **4 GB VRAM recipes & viva docs:** Added `nbs=16` gradient accumulation, `cos_lr=True` cosine schedule, backbone-freeze notes, `WeightedRandomSampler`/Focal Loss notes for `D40` (`2.70×` minority), cited "Why this, why not the alternatives" markdown sections with formulas, **Section 21** (ONNX FP32/INT8 export & benchmark), and **Section 22** (Viva Q&A Summary).

### Commit 2.2 — Re-Measured Fair Evaluation, Clean `abl_yolo11s_res512`, Stratified SAM/Depth & ONNX Benchmark
- **`abl_yolo11s_res512` retrained cleanly (5 full epochs, `cos_lr=True`):** Replaced aborted 1-epoch `90.5 MB` checkpoint (`val_map50=0.0174`) with complete 5-epoch `18.3 MB` checkpoint (`val_map50=0.0842`, `val_f1=0.1399`, `32.7 ms`, `79.1 MB` VRAM).
- **Unified `conf=0.001` COCO eval + per-model `val`-calibrated `opt_conf` + batch=1 latency (`cv/results/experiments.csv`, `cv/results/test_results_rdd2022.csv`, `cv/configs/best_detector_config.yaml`):**
  - `ssdlite320_mobilenet_v3_large` (Baseline, 320px, `opt_conf=0.35`): test `mAP@0.5=0.0764`, `mAP@0.5:0.95=0.0364`, `F1=0.1603`, `49.7 ms`, `30.4 MB` VRAM.
  - `yolo11s` (CNN, 640px, `opt_conf=0.05`): test `mAP@0.5=0.1153` (was `0.0555`), `mAP@0.5:0.95=0.0320`, `F1=0.1692` (was `0.0000` artifact), `ap_D40=0.0895` (was `0.0396`), `34.2 ms`, `87.2 MB` VRAM.
  - `rtdetr-l` (Transformer, 640px, `opt_conf=0.30`): test `mAP@0.5=0.1351`, `mAP@0.5:0.95=0.0637`, `F1=0.2249`, `82.0 ms`, `212.1 MB` VRAM.
  - `fasterrcnn_resnet50_fpn_v2` (Two-Stage CNN, `800-1333 native`, `opt_conf=0.80`): test `mAP@0.5=0.3504`, `mAP@0.5:0.95=0.1659`, `F1=0.4492` (was `0.2285`), `P=0.5984`, `R=0.3596`, `ap_D40=0.1294`, `211.3 ms`, `473.8 MB` VRAM.
  - External ref `yolo12s_rdd2022_hf` (0-shot, potential RDD2022 overlap, ref only): val `mAP@0.5=0.9809`, `F1=0.9402` at `opt_conf=0.40`.
- **Stratified 4-country SAM + signed-depression Depth (`cv/results/sam_mask_eval.csv`, `cv/results/depth_ablation.csv`):** 3 images each from China, Czech, India, Japan; 1 `Repair` detection filtered out; **3/12 images changed severity tier** with signed depression depth.
- **ONNX Export & Quantization Benchmark (`cv/results/onnx_export_benchmark.csv`, `yolo11s_ep5`, batch=1, 640px):**
  - PyTorch FP32 (RTX 3050 CUDA): `18.29 MB`, `38.79 ms` median (`p95=39.77 ms`).
  - PyTorch FP16 (RTX 3050 CUDA): `18.29 MB`, `40.33 ms` median (`p95=40.93 ms`).
  - ONNX Runtime CPU FP32: `36.14 MB`, `292.24 ms` median (`p95=296.91 ms`).
  - ONNX Runtime CPU INT8 (dynamic `QUInt8`): `9.39 MB` (−49% vs PyTorch, −74% vs ONNX FP32), `417.80 ms` median (`p95=422.42 ms`).

---

## Branch `docs/reading-list` — Phase 4: Verified `READING_LIST.md`
- **`READING_LIST.md`:** Merged 3 parallel research tracks covering all 9 required topic areas (Object Detection Foundations, YOLO Lineage, Transformer Detectors, Backbones & Transfer Learning, Training Techniques, Evaluation/SAM/Depth/RDD2022, Deployment & Serving, Flutter & Glass UI, and LangGraph/Groq/Geospatial/Firebase/Security).
- **Contents:** **120 unique direct URLs** + **90 Viva Questions & Short Answers** (10 per topic), tagged `MUST-READ` / `SHOULD-READ` / `OPTIONAL`, grounded in real repo files.
- **Verification:** Live HTTP `GET` + `<title>` verification passed on **119 / 120 URLs** (fixed 5 outdated/404/403 doc links; explicitly flagged `doi.org/10.1137/0330046` as HTTP 403 paywall/bot-check).

---

## Branch `ui/glass` — Phase 3: Reversible iOS "Liquid Glass" UI Redesign

> **Flutter UI only** — zero backend, API, or CV changes. Revert cleanly anytime with `git switch docs/reading-list` (or `git switch cv/optimize` / `git revert <commit>`).

### Before / After
- **Before (`cv/optimize`):** Flat opaque `NavigationBar`, solid rectangular buttons (`radius=12`), plain `Divider`-separated list rows, no ambient background depth, no "Reduce Transparency" toggle in Profile.
- **After (`ui/glass`):**
  - Centralized `GlassTokens` (`app/lib/core/theme/glass_theme.dart`) for light & dark frosted translucent fills, specular top/bottom gradients, thin light borders, blur sigmas (`14px` bars / `20px` sheets), continuous radii (`14/20/28/999`), spacing, and opaque high-contrast fallback tokens.
  - Zero-dependency custom primitives (`app/lib/core/widgets/glass_widgets.dart`): `GlassSurface` (`BackdropFilter` + `ImageFilter.blur` with automatic opaque fallback on `reduceTransparencyProvider` / `highContrast`), `GlassListTileSurface` (translucent, **no `BackdropFilter` inside scrolling lists** for 60 fps), `GlassAmbientBackground`, floating `GlassBottomNavBar`, and `GlassPillButton` (`minHeight: 48px`, WCAG AA).
  - Updated `AppTheme` (`app_theme.dart`), `SoftButton`/`SoftTextField` (`soft_widgets.dart`), floating frosted capsule nav & springy slide/fade route transitions (`app_router.dart`), floating frosted map severity chip bar (`home_map_screen.dart`), frosted login form (`login_screen.dart`), frosted headers + `GlassListTileSurface` rows (`admin_dashboard_screen.dart`, `admin_users_screen.dart`, `my_reports_screen.dart`), and **Reduce Transparency** accessibility switch (`profile_screen.dart`).
- **How to revert:**
  - Switch back keeping `READING_LIST.md`: `git switch docs/reading-list`
  - Switch back to pre-UI & pre-docs CV state: `git switch cv/optimize`
  - Or revert commit(s) if merged: `git revert <ui-glass-commit>`
- **Evidence:** `cd app && flutter analyze --no-fatal-infos && flutter test` (0 errors, 0 warnings; **7/7 tests passed** including Light/Dark `GlassTokens` WCAG AA contrast, `GlassSurface` reduced-transparency toggle removing `BackdropFilter`, and `GlassPillButton >= 44px` tap target).

