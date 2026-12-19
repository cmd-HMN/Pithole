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

