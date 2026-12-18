# Pithole

[[`CV Notebook`](cv/notebooks/setup.ipynb)] [[`RDD2022 Paper`](https://arxiv.org/abs/2209.08538)] [[`Citation`](#citation)]

A computer vision and Flutter system that detects and prioritizes road damage.

Pithole (AI Road Damage Intelligence & Maintenance Prioritization) is a combined Computer Vision and Mobile Application Development project at COMSATS University Islamabad by Hafiz Muhammad Noor and Ahmad. Citizens submit geo-tagged road photos in Flutter; a FastAPI backend runs a 4-stage CV pipeline (Detection → Box-Prompted SAM → Depth Anything V2 Small → Rule-Based Severity) and a LangGraph agent (deterministic priority formula + OpenStreetMap Overpass + Groq narrative writer with numeric validation + ReportLab PDF + FCM alerts).

## Prerequisites

- **Python:** `>=3.11, <3.14` (verified on Python `3.13.12`) with [`uv`](https://docs.astral.sh/uv/)
- **Flutter:** `>=3.5.0` Dart SDK (verified on Flutter `3.50.3` / Dart `3.14.3`)
- **Hardware:** NVIDIA CUDA GPU recommended for CV inference (verified on NVIDIA GeForce RTX 3050 Laptop GPU, `3790 MiB` VRAM, CUDA `13.2`; full 30-epoch multi-model training targets Google Colab Free T4 `15 GiB` VRAM)

## Setup

```sh
git clone https://github.com/cmd-HMN/Pithole.git
cd Pithole
uv sync
cp .env.example .env
cd app && flutter pub get && cd ..
```

> **Non-obvious constraints:**
> - Raw datasets (`data/`), model weights (`*.pt`, `*.pth`, `*.onnx`, `*.safetensors`), secrets (`.env`, Firebase keys, `google-services.json`, `firebase_options.dart`), and private notes (`d/`) are gitignored.
> - In `ashmeera/rdd2022-yolo`, `India/data.yaml` uses non-contiguous class IDs (`0: D00, 3: D10, 5: D20, 6: D40`), while `Japan`, `Czech`, and `China_MotorBike` use `0..3`. Labels are mapped by **class name** (`cv/configs/classes.yaml`).
> - Maps use free **`flutter_map` + OpenStreetMap tiles** and **OSM Overpass API** (zero billing card required, unlike `google_maps_flutter`).

## Usage

Run the full CV notebook (`cv/notebooks/setup.ipynb`):

```sh
uv run jupyter nbconvert --to notebook --execute --inplace \
  --ExecutePreprocessor.timeout=1200 \
  --ExecutePreprocessor.kernel_name=python3 \
  cv/notebooks/setup.ipynb
```

Run the FastAPI backend + LangGraph agent:

```sh
# Linux / macOS
PYTHONPATH=. uv run uvicorn backend.app.main:app --host 127.0.0.1 --port 8000
```

```powershell
# Windows (PowerShell)
$env:PYTHONPATH="."; uv run uvicorn backend.app.main:app --host 127.0.0.1 --port 8000
```

Run the Flutter app (Windows, Linux, or Android):

```sh
cd app
flutter run -d windows   # Windows desktop (requires Visual Studio "Desktop development with C++")
flutter run -d linux     # Linux desktop
flutter run              # Android emulator/device
```

Run automated test suites (Python CV/Backend + Flutter UI/WCAG/Geohash):

```sh
PYTHONPATH=. uv run pytest backend/tests/ -v
cd app && flutter test
```

Expected test output (verified):

```text
backend/tests/: 11 passed
app/test/app_suite_test.dart: +5: All tests passed!
```

## Measured Results (RTX 3050 4 GB Local Runs)

All numbers below come from our own logged runs in [`cv/results/`](cv/results/) (5-epoch local runs on `698` train / `147` val / `155` test pHash zero-leakage splits; auto-scales to 25–30 epochs on Colab Free T4):

| Model (RDD2022 Test, 5 ep local) | Family | Params | Test `mAP@0.5` | Test `mAP@0.5:0.95` | Test `F1` | `AP D40` | RTX 3050 Latency | Peak VRAM |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| `SSDLite320-MobileNetV3` | Baseline | `2.25 M` | `0.1292` | `0.0566` | `0.1615` | `0.0024` | `4.6 ms` | `836.1 MiB` |
| `YOLO11s` | Single-Stage CNN | `9.43 M` | `0.0555` | `0.0165` | `0.0000` | `0.0396` | `13.4 ms` | `634.0 MiB` |
| `RT-DETR-L` | Transformer | `32.81 M` | `0.1302` | `0.0619` | `0.1886` | `0.0026` | `45.3 ms` | `760.8 MiB` |
| `Faster R-CNN FPNv2` | Two-Stage CNN | `43.27 M` | `0.3503` | `0.1659` | `0.2285` | `0.1294` | `128.4 ms` | `1411.2 MiB` |

- **4 GB VRAM Segmentation (`cv/results/sam_mask_eval.csv`):** `MobileSAM` (`50.3 ms/img`, `885.7 MiB` VRAM) vs `SAM 2.1 Tiny` (`66.1 ms/img`, `999.0 MiB` VRAM).
- **End-to-End Packaged CV Pipeline (`cv/results/backend_speed_benchmark.csv`, 15 test images):** Detector + MobileSAM + Depth Anything V2 Small (FP16) + Severity + Overlays = **`128.7 ms/img` (`0.13 s/img`)**, **`228.0 MiB` max peak VRAM**.

## Repository layout

```text
.
├── cv/
│   ├── notebooks/setup.ipynb         # Consolidated CV notebook (setup, RDD2022, EDA, splits, 4 families, SAM, Depth, severity)
│   ├── configs/                      # classes.yaml, split_checksums.json, preprocessing.yaml, rdd2022.yaml, severity_config.yaml
│   └── results/                      # experiments.csv, test_results_rdd2022.csv, sam_mask_eval.csv, depth_ablation.csv, charts
├── backend/
│   ├── app/cv_pipeline/              # Packaged 4 GB-safe Detector + MobileSAM + Depth V2 + Severity + Renderer
│   ├── app/agent/                    # LangGraph prioritization workflow, geohash/Haversine, OSM Overpass, Groq validator
│   ├── app/                          # FastAPI server, Firebase JWT auth, ReportLab PDF generator, FCM notifications
│   ├── scripts/benchmark_pipeline.py # RTX 3050 end-to-end latency & VRAM benchmark
│   └── tests/                        # 10 pytest unit & API tests
├── app/                              # Flutter app (Android, Windows, Linux, Web; flutter_map/OSM; WebSocket live sync)
├── firebase/                         # Firestore & Storage least-privilege security rules + composite indexes
├── pyproject.toml & uv.lock          # Shared uv Python environment (CV + Backend)
└── .env.example                      # Environment variable template
```

## Status

Actively developed (`2026-12-17`).

- [x] Consolidated CV notebook: RDD2022 download/subset, EDA, pHash zero-leakage splits, road-safe augmentations, unified `pycocotools` evaluator, 4-family detector comparison, ablations, SAM, Depth Anything V2 Small, severity ablation, and confusion matrix
- [x] Packaged 4 GB-safe CV pipeline (`0.13 s/img`, `228 MiB` peak VRAM) + unit tests
- [x] Firebase Spark security rules, FastAPI backend, LangGraph agent (OSM Overpass + Groq numeric validator), ReportLab PDF, and FCM
- [x] Flutter mobile app (all 10 screens, Light/Dark Flat+Neumorphism WCAG AA tested, `flutter_map` + OSM, Riverpod + GoRouter)
- [ ] Run full 30-epoch Colab Free training pass & evaluate on self-collected 200–300 Islamabad/Rawalpindi Pakistani road photos (`data/pakistan/`)

## Citation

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

- **Dataset (RDD2022):** [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) (Arya et al., 2022).
- **Depth Anything V2 Small:** Apache-2.0.
- **Code:** No `LICENSE` file has been added to this repository yet.
