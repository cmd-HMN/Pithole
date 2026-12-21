<p align="center">
  <h1 align="center">Pithole</h1>
  <p align="center">
    <strong>AI Road Damage Intelligence &amp; Maintenance Prioritization</strong>
  </p>
  <p align="center">
    <a href="https://www.python.org/"><img src="https://img.shields.io/badge/Python-3.11--3.13-3776AB?logo=python&logoColor=white" alt="Python"></a>
    <a href="https://pytorch.org/"><img src="https://img.shields.io/badge/PyTorch-CUDA%2013.2-EE4C2C?logo=pytorch&logoColor=white" alt="PyTorch"></a>
    <a href="https://fastapi.tiangolo.com/"><img src="https://img.shields.io/badge/FastAPI-WebSocket%20%2B%20SQLite-009688?logo=fastapi&logoColor=white" alt="FastAPI"></a>
    <a href="https://flutter.dev/"><img src="https://img.shields.io/badge/Flutter-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-02569B?logo=flutter&logoColor=white" alt="Flutter"></a>
    <a href="https://arxiv.org/abs/2209.08538"><img src="https://img.shields.io/badge/Dataset-RDD2022%20(CC%20BY--SA%204.0)-blue" alt="RDD2022"></a>
  </p>
  <p align="center">
    <a href="#more-about-pithole">More About Pithole</a> •
    <a href="#required-files--credentials">Required Files</a> •
    <a href="#installation">Installation</a> •
    <a href="#quick-start">Quick Start</a> •
    <a href="#model-benchmarks">Model Benchmarks</a> •
    <a href="#testing">Testing</a> •
    <a href="#citation">Citation</a>
  </p>
</p>

---

**Pithole** is an end-to-end computer vision and cross-platform Flutter system for automated road damage detection, severity estimation, and municipal repair prioritization — developed for **Computer Vision** and **Mobile Application Development** at COMSATS University Islamabad by **Hafiz Muhammad Noor** and **Ahmad**.

## More About Pithole

Pithole combines two core components in one repository:

- **4-Stage 4 GB-VRAM Computer Vision Pipeline (`cv/` & `backend/app/cv_pipeline/`)** — Multi-family RDD2022 road damage detection (`D00` Longitudinal, `D10` Transverse, `D20` Alligator, `D40` Pothole), box-prompted `MobileSAM` segmentation, `Depth Anything V2 Small` relative depth estimation, and rule-based severity scoring ($S = 0.4\,\text{Area} + 0.3\,\text{Depth} + 0.3\,\text{Class}$).
- **Real-Time Civic & Municipal App (`app/` & `backend/app/`)** — Cross-platform Flutter app (Android, Windows, Linux, Web) with Liquid Glass UI, backed by FastAPI, WebSockets (`/ws/live`), **Firebase Firestore primary persistence with automatic SQLite fallback**, a LangGraph prioritization agent ($P = 100(0.40S + 0.20R + 0.20N + 0.10A + 0.10L)$), OpenStreetMap (`flutter_map` + Carto fallback + Overpass API), and ReportLab PDF generation.

Key capabilities:

- **Citizen Portal:** CNIC + Date of Birth signup, geo-tagged photo & video reporting, interactive Original / Mask / Depth / Compare viewer with fullscreen zoom, live repair timeline, PDF download, **Civic Points & Ranks** (`Scout` → `City Hero`) with **Community Leaderboard**, **Confirm Damage (+5 pts)** upvotes, **Login Help Center & Live Support Chat**, and single-device session security.
- **Admin Portal:** Priority-ranked maintenance queue (`Pending` / `Assigned` / `Resolved`), CNIC approval workflow, fake-image flagging with 3-strike automatic ban (auto-purging banned users' reports from the map), dedicated **Support & Appeals** tab with live chat + 1-tap **Unban & Resolve**, and real-time WebSocket notifications.

## Required Files & Credentials

| File / Asset | Required For | Committed to Git? | How to Get / Place It |
|---|---|---|---|
| `runs/weights/yolo12s_RDD2022_best.pt` | Road damage detection (`D00`–`D40`) | No (gitignored) | Auto-downloaded by `setup.py`, Colab, or FastAPI startup |
| `runs/weights/mobile_sam.pt` | Damage mask segmentation | No (gitignored) | Auto-downloaded by `setup.py`, Colab, or FastAPI startup |
| `Depth-Anything-V2-Small-hf` (HF cache) | Plane-detrended relative depth | No (HF cache) | Auto-downloaded on first run |
| `.env` | Backend host, confidence (`0.25`), optional Groq & Firebase paths | No (gitignored) | Auto-created from [`.env.example`](.env.example) by `setup.py` |
| `firebase-service-account.json` | Live **Firebase Firestore** primary persistence & Colab auto-URL sync | No (gitignored) | Firebase Console → *Project Settings → Service Accounts → Generate new private key*. Put in repo root (local) or `/content/` (Colab). *Optional: app falls back to local SQLite if omitted.* |
| `app/android/app/google-services.json` | Android Firebase SDK & automatic server URL discovery (`app_config/server`) | No (gitignored) | Firebase Console → *Project Settings → Android app* (`com.cmdhmn.pith0le`). Also add its JSON text as GitHub Secret `GOOGLE_SERVICES_JSON` for Release APKs. |
| `firebase/firestore.rules` | Public read-only `app_config/server` discovery | Yes | Publish in Firebase Console → *Firestore → Rules* |
| `ffmpeg` (system binary) | H.264 video transcoding for mobile playback | System package | `sudo apt install ffmpeg` / `sudo pacman -S ffmpeg` / `winget install Gyan.FFmpeg` |

## Installation

### Prerequisites

| Component | Requirement | Verified On |
|---|---|---|
| Python | `>= 3.11, < 3.14` with [`uv`](https://docs.astral.sh/uv/) | Python `3.13.12` |
| Flutter | Dart SDK `>= 3.5.0` | Flutter `3.50.3` / Dart `3.14.3` |
| GPU (recommended) | NVIDIA CUDA GPU (`>= 4 GB` VRAM) | RTX 3050 Laptop (`3790 MiB` VRAM, CUDA `13.2`) |
| Windows Desktop (optional) | Visual Studio 2022 (*Desktop development with C++*) | Windows 10/11 |

### Clone and Install Dependencies

**Linux / macOS:**

```bash
git clone https://github.com/cmd-HMN/Pithole.git
cd Pithole
uv sync
uv run python setup.py
```

**Windows (PowerShell):**

```powershell
git clone https://github.com/cmd-HMN/Pithole.git
cd Pithole
uv sync
uv run python setup.py
```

> **Note:** `setup.py` automatically creates `.env` (from `.env.example`), prepares `runs/` & `data/live_store/`, syncs Python deps (`uv sync`), downloads `yolo12s_RDD2022_best.pt`, `mobile_sam.pt`, and the `Depth-Anything-V2-Small-hf` cache, installs Flutter packages (`flutter pub get`), and checks `ffmpeg`. Even if skipped, the FastAPI backend also auto-downloads missing weights on first startup. Datasets (`data/`), model weights (`*.pt`, `*.pth`, `*.onnx`, `*.safetensors`), runtime SQLite storage (`data/live_store/`), and secrets (`.env`, Firebase keys) are gitignored and never committed.

## Quick Start

### Option A — Mobile Android APK + Google Colab Free T4 GPU (No Laptop Needed)

1. **Download the Android APK:** Open **GitHub → [Releases](https://github.com/cmd-HMN/Pithole/releases)** → download and install **`pithole-road-damage.apk`** (automatically built by [`.github/workflows/build-android-apk.yml`](.github/workflows/build-android-apk.yml)).
2. **Start the Cloud T4 GPU Backend:** Open [`colab_backend.ipynb`](https://colab.research.google.com/github/cmd-HMN/Pithole/blob/main/colab_backend.ipynb) in Google Colab:
   - Click **Runtime → Change runtime type → T4 GPU → Save**.
   - *(Recommended)* Upload `firebase-service-account.json` to `/content/` in Colab's Files sidebar so Firestore persists all data and auto-publishes the live URL to `app_config/server`.
   - Click **Runtime → Run all** — starts FastAPI + free Cloudflare HTTPS tunnel (`https://....trycloudflare.com`).
3. **Open the APK on your phone:** It auto-fetches the live Colab URL from Firebase on startup (or tap **Server URL → Sync Firebase** / paste the tunnel URL manually on the Login screen).

> **Default Admin Login:** `admin@gmail.com` / `12345678900900` (override via `DEFAULT_ADMIN_EMAIL` / `DEFAULT_ADMIN_PASSWORD` in `.env`).

### Option B — Run Locally (Laptop / Desktop)

**1. Start the FastAPI Backend:**

```bash
# Linux / macOS (use --host 0.0.0.0 if connecting a phone on the same Wi-Fi)
PYTHONPATH=. uv run uvicorn backend.app.main:app --host 0.0.0.0 --port 8000
```

```powershell
# Windows (PowerShell)
$env:PYTHONPATH="."; uv run uvicorn backend.app.main:app --host 0.0.0.0 --port 8000
```

*(Verify `http://127.0.0.1:8000/health` — shows `"storage_mode": "firebase+sqlite_fallback"` when Firebase is configured, or `"sqlite_local"` otherwise.)*

**2. Run the Flutter App:**

```bash
cd app
flutter run -d windows   # Windows desktop
flutter run -d linux     # Linux desktop
flutter run              # Android emulator or connected phone
```

### Option C — Execute the Computer Vision Research Notebook

All CV experiments, EDA, pHash zero-leakage splits, 4-family comparisons, SAM/Depth ablations, and confusion matrices live in [`cv/notebooks/setup.ipynb`](cv/notebooks/setup.ipynb):

```bash
uv run jupyter nbconvert --to notebook --execute --inplace \
  --ExecutePreprocessor.timeout=1200 \
  --ExecutePreprocessor.kernel_name=python3 \
  cv/notebooks/setup.ipynb
```

## Model Benchmarks

Measured on a local **NVIDIA GeForce RTX 3050 Laptop GPU (4 GB VRAM)** across `698` train / `147` val / `155` test pHash zero-leakage RDD2022 splits (5-epoch local runs; auto-scales to 25–30 epochs on Colab Free T4). Full logs are stored in [`cv/results/`](cv/results/).

| Model | Family | Params | Test `mAP@0.5` | Test `mAP@0.5:0.95` | Test `F1` | `AP D40` | Latency | Peak VRAM |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| `SSDLite320-MobileNetV3` | Baseline | 2.25 M | 0.1292 | 0.0566 | 0.1615 | 0.0024 | 4.6 ms | 836.1 MiB |
| `YOLO11s` | Single-Stage CNN | 9.43 M | 0.0555 | 0.0165 | 0.0000 | 0.0396 | 13.4 ms | 634.0 MiB |
| `RT-DETR-L` | Transformer | 32.81 M | 0.1302 | 0.0619 | 0.1886 | 0.0026 | 45.3 ms | 760.8 MiB |
| `Faster R-CNN FPNv2` | Two-Stage CNN | 43.27 M | 0.3503 | 0.1659 | 0.2285 | 0.1294 | 128.4 ms | 1411.2 MiB |

- **Box-Prompted Segmentation (`cv/results/sam_mask_eval.csv`):** `MobileSAM` (`50.3 ms/img`, `885.7 MiB` VRAM) vs `SAM 2.1 Tiny` (`66.1 ms/img`, `999.0 MiB` VRAM).
- **End-to-End Packaged Pipeline (`cv/results/backend_speed_benchmark.csv`, 15 images):** Detector + MobileSAM + Depth Anything V2 Small (FP16) + Severity + Overlays = **`128.7 ms/img` (`0.13 s/img`)**, **`228.0 MiB` max peak VRAM**.

## Testing

```bash
# Python CV, Agent, FastAPI, Firebase+SQLite Persistence & Auth (24 passed)
PYTHONPATH=. uv run pytest backend/tests/ -v

# Flutter Theme Contrast, Geohash Parity, Auth, Moderation & Liquid Glass (7 passed)
cd app && flutter test
```

## Citation

If you reference the underlying road damage dataset used in this project:

```bibtex
@article{arya2022rdd2022,
  title   = {RDD2022: A multi-national image dataset for automatic Road Damage Detection},
  author  = {Arya, Deeksha and Maeda, Hiroya and Ghosh, Sanjay Kumar and Toshniwal, Durga and Sekimoto, Yoshihide},
  journal = {arXiv preprint arXiv:2209.08538},
  year    = {2022},
  url     = {https://arxiv.org/abs/2209.08538}
}
```

## License

- **RDD2022 Dataset:** [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) (Arya et al., 2022).
- **Depth Anything V2 Small:** Apache-2.0.
- **Project Source:** No `LICENSE` file has been added yet.
