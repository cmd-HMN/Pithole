# Pithole

[[`Notebook`](cv/notebooks/setup.ipynb)] [[`RDD2022 Paper`](https://arxiv.org/abs/2209.08538)] [[`Citation`](#citation)]

A computer vision and Flutter system that detects and prioritizes road damage.

Pithole (AI Road Damage Intelligence & Maintenance Prioritization) is a combined Computer Vision and Mobile Application Development project at COMSATS University Islamabad by Hafiz Muhammad Noor and Ahmad. The repository is being built **CV-first** in a single reproducible notebook ([`cv/notebooks/setup.ipynb`](cv/notebooks/setup.ipynb)) before packaging the FastAPI + LangGraph backend and Flutter mobile app.

## Prerequisites

- **Python:** `>=3.11, <3.14` (verified on Python `3.13.12`)
- **Package manager:** [`uv`](https://docs.astral.sh/uv/)
- **Hardware:** CPU works for data prep and EDA; an NVIDIA CUDA GPU is recommended for model runs (verified locally on NVIDIA GeForce RTX 3050 Laptop GPU, `3790 MiB` VRAM, CUDA `13.2`; heavy multi-model training targets Google Colab Free T4 `15 GiB` VRAM)
- **Disk:** ~`4 GiB` for the Python/CUDA `.venv` + ~`160 MiB` for the local 1,000-image RDD2022 subset

## Setup

```sh
git clone https://github.com/cmd-HMN/Pithole.git
cd Pithole
uv sync
cp .env.example .env
```

> **Non-obvious constraints:**
> - Raw datasets (`data/`), model weights (`*.pt`, `*.pth`, `*.onnx`, `*.safetensors`), secrets (`.env`, Firebase keys), and private notes (`d/`) are gitignored and never committed.
> - In the Hugging Face RDD2022 mirror (`ashmeera/rdd2022-yolo`), `India/data.yaml` uses non-contiguous class IDs (`0: D00, 3: D10, 5: D20, 6: D40`), while `Japan`, `Czech`, and `China_MotorBike` use `0..3`. Labels are always mapped by **class name** (`cv/configs/classes.yaml`).

## Usage

Run the full CV notebook headlessly from the repository root:

```sh
uv run jupyter nbconvert --to notebook --execute --inplace \
  --ExecutePreprocessor.timeout=300 \
  --ExecutePreprocessor.kernel_name=python3 \
  cv/notebooks/setup.ipynb
```

Expected output (verified on RTX 3050 4 GB, local 1,000-image subset):

```text
CUDA available : True | CUDA 13.2
GPU            : NVIDIA GeForce RTX 3050 Laptop GPU
FP32 matmul: ~51 ms | peak VRAM: 56.1 MiB | PASS
FP16 matmul: ~130 ms | peak VRAM: 32.1 MiB | PASS
Images: 1000 | Annotations: 1248 | Disk: 157.2 MiB | PASS
Corrupt: 0 | Valid boxes: 1248 | Invalid boxes: 0
Unique clusters: 987 | Multi-image near-dup clusters: 9 | Flagged pairs (d<=6): 14
Zero-leakage assertions (filename, SHA-256, pHash cluster): PASS
```

To inspect charts and run cells interactively:

```sh
uv run jupyter lab cv/notebooks/setup.ipynb
```

## Data

The notebook downloads a seeded (`seed=42`) subset from [`ashmeera/rdd2022-yolo`](https://huggingface.co/datasets/ashmeera/rdd2022-yolo) (RDD2022) and exports canonical 4-class YOLO `.txt` and COCO `.json` annotations.

| Artifact | Scope | Size | Splits / Notes |
|---|---|---|---|
| RDD2022 local subset (`India`, `Japan`, `Czech`, `China_MotorBike`) | `1,000` images (`250`/country), `1,248` boxes (`D00: 516`, `D10: 283`, `D20: 258`, `D40: 191`) | `157.2 MiB` | pHash cluster-grouped (`d<=6`): `train 698` / `val 147` / `test 155`; checksums in [`cv/configs/split_checksums.json`](cv/configs/split_checksums.json) |
| RDD2022 Colab subset | Auto-scales to `2,000`/country when `IN_COLAB=True` | ~`1.2 GiB` | Same seeded sampler & name-based class filter |

## Repository layout

```text
.
├── cv/
│   ├── notebooks/setup.ipynb         # Single consolidated CV notebook (setup, download, EDA, splits)
│   ├── configs/classes.yaml          # Canonical 4-class mapping (D00, D10, D20, D40)
│   ├── configs/split_checksums.json  # Locked SHA-256 split fingerprints
│   └── results/                      # Experiment metric CSVs (populated during training)
├── backend/                          # Planned: packaged CV pipeline, FastAPI, LangGraph agent
├── app/                              # Planned: Flutter mobile app (Citizen & Admin, flutter_map/OSM)
├── firebase/                         # Planned: Firestore & Storage security rules
├── pyproject.toml                    # Shared uv Python environment (CV + Backend)
├── uv.lock                           # Locked Python dependency graph
└── .env.example                      # Environment variable template
```

## Status

Actively developed (last updated `2026-12-17`).

- [x] Repository scaffold, `uv` environment (`pyproject.toml` + `uv.lock`), and RTX 3050 CUDA / FP16 verification
- [x] Seeded RDD2022 download, name-based 4-class filtering, and YOLO + COCO conversion
- [x] Comprehensive EDA (corrupt/box audit, class/country balance, co-occurrence, spatial centers, aspect geometry, RGB/blur stats, sample grids)
- [x] Exact SHA-256 + perceptual hash (`pHash`) near-duplicate clustering and locked zero-leakage stratified splits
- [ ] Road-safe augmentation, unified `pycocotools` evaluator, and 4-family detector comparison (`SSDLite320`, `YOLO11s`, `RT-DETR`, `Faster R-CNN`)
- [ ] Pakistani road dataset domain-gap experiment, box-prompted SAM, Depth Anything V2, severity scoring, and error analysis
- [ ] FastAPI backend + LangGraph prioritization agent (Groq free tier + OpenStreetMap Overpass) + ReportLab PDF + FCM
- [ ] Flutter mobile application (Flat + Neumorphism UI, WCAG AA, Light/Dark, `flutter_map` + OSM)

## Citation

If you use the RDD2022 dataset referenced by this repository, cite the original dataset paper:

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
- **Code:** No `LICENSE` file has been added to this repository yet (all rights reserved by default until a license is selected).
