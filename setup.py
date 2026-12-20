#!/usr/bin/env python3
"""One-command full project bootstrap after `git clone` (Linux, macOS, Windows).

Sets up everything needed to run Pithole out of the box:
  1. Creates required local directories (`runs/weights`, `runs/checkpoints`,
     `runs/exports`, `data/live_store`).
  2. Creates `.env` from `.env.example` if missing.
  3. Syncs Python dependencies with `uv sync` (unless `--skip-deps`).
  4. Downloads gitignored CV model weights:
       - runs/weights/yolo12s_RDD2022_best.pt
       - runs/weights/mobile_sam.pt
       - Hugging Face cache: depth-anything/Depth-Anything-V2-Small-hf
  5. Installs Flutter packages (`flutter pub get` in `app/`, unless `--skip-flutter`).
  6. Checks optional `ffmpeg` availability for H.264 video transcoding.

Usage:
    uv run python setup.py
    python setup.py --skip-depth
"""

from __future__ import annotations

import argparse
import os
import shutil
import subprocess
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent


def run_step(cmd: list[str], cwd: Path = REPO_ROOT) -> bool:
    print(f"[..] Running: {' '.join(cmd)}")
    proc = subprocess.run(cmd, cwd=str(cwd), check=False)
    return proc.returncode == 0


def ensure_directories() -> None:
    for rel in ("runs/weights", "runs/checkpoints", "runs/exports", "data/live_store"):
        (REPO_ROOT / rel).mkdir(parents=True, exist_ok=True)
        print(f"[ok] Directory ready: {rel}/")


def ensure_env_file() -> None:
    env_path = REPO_ROOT / ".env"
    example_path = REPO_ROOT / ".env.example"
    if not env_path.exists() and example_path.exists():
        shutil.copy2(example_path, env_path)
        print(f"[ok] Created {env_path.name} from {example_path.name}")
    elif env_path.exists():
        print(f"[ok] Found existing {env_path.name}")


def sync_python_deps() -> None:
    uv_bin = shutil.which("uv")
    if not uv_bin:
        print("[warn] `uv` not found on PATH. Install uv (https://docs.astral.sh/uv/) and run `uv sync`.")
        return
    if run_step([uv_bin, "sync"]):
        print("[ok] Python environment synced via `uv sync`")
    else:
        print("[warn] `uv sync` exited non-zero; continuing with current Python environment.")


def download_models(skip_depth: bool) -> None:
    if str(REPO_ROOT) not in sys.path:
        sys.path.insert(0, str(REPO_ROOT))

    from backend.app.config import settings
    from backend.app.cv_pipeline.weights import (
        DEPTH_MODEL_ID,
        ensure_detector_weights,
        ensure_sam_weights,
    )

    det_path = REPO_ROOT / settings.detector_weights_path
    sam_path = REPO_ROOT / settings.sam_weights_path

    print(f"[..] Checking/downloading {det_path.relative_to(REPO_ROOT)} ...")
    ensure_detector_weights(det_path)
    print(f"[ok] Detector weights ready ({det_path.stat().st_size / (1024**2):.1f} MB): {det_path.relative_to(REPO_ROOT)}")

    print(f"[..] Checking/downloading {sam_path.relative_to(REPO_ROOT)} ...")
    ensure_sam_weights(sam_path)
    print(f"[ok] MobileSAM weights ready ({sam_path.stat().st_size / (1024**2):.1f} MB): {sam_path.relative_to(REPO_ROOT)}")

    if not skip_depth:
        from transformers import AutoImageProcessor, AutoModelForDepthEstimation

        print(f"[..] Checking/downloading {DEPTH_MODEL_ID} ...")
        AutoImageProcessor.from_pretrained(DEPTH_MODEL_ID)
        AutoModelForDepthEstimation.from_pretrained(DEPTH_MODEL_ID)
        print(f"[ok] Depth model cached: {DEPTH_MODEL_ID}")


def setup_flutter() -> None:
    app_dir = REPO_ROOT / "app"
    if not app_dir.exists():
        return
    flutter_bin = shutil.which("flutter")
    if not flutter_bin:
        print("[warn] `flutter` not found on PATH — skipping `flutter pub get`.")
        return
    if run_step([flutter_bin, "pub", "get"], cwd=app_dir):
        print("[ok] Flutter dependencies installed (`app/`)")
    else:
        print("[warn] `flutter pub get` failed; run it manually inside `app/`.")


def check_ffmpeg() -> None:
    if shutil.which("ffmpeg"):
        print("[ok] ffmpeg found (H.264 browser-playable video export enabled)")
    else:
        print("[warn] ffmpeg not found on PATH (optional, recommended for browser-playable H.264 video export)")


def main() -> None:
    parser = argparse.ArgumentParser(description="Full Pithole project setup (env, deps, CV weights, Flutter).")
    parser.add_argument("--skip-deps", action="store_true", help="Skip running `uv sync`.")
    parser.add_argument("--skip-depth", action="store_true", help="Skip pre-caching Depth Anything V2 Small.")
    parser.add_argument("--skip-flutter", action="store_true", help="Skip running `flutter pub get`.")
    args = parser.parse_args()

    print("=== Pithole Full Project Setup ===")
    ensure_directories()
    ensure_env_file()
    if not args.skip_deps:
        sync_python_deps()
    download_models(skip_depth=args.skip_depth)
    if not args.skip_flutter:
        setup_flutter()
    check_ffmpeg()

    print("\nSetup complete! Run Pithole:")
    if os.name == "nt":
        print('  1) Backend:  $env:PYTHONPATH="."; uv run uvicorn backend.app.main:app --host 127.0.0.1 --port 8000')
        print("  2) Flutter:  cd app; flutter run -d windows")
    else:
        print("  1) Backend:  PYTHONPATH=. uv run uvicorn backend.app.main:app --host 127.0.0.1 --port 8000")
        print("  2) Flutter:  cd app && flutter run")


if __name__ == "__main__":
    main()
