"""Automatic downloader for required CV model weights (gitignored in runs/weights/)."""

from __future__ import annotations

import logging
import shutil
from pathlib import Path

from huggingface_hub import hf_hub_download

logger = logging.getLogger(__name__)

DETECTOR_HF_REPO = "rezzzq/yolo12s-road-damage-rdd2022"
DETECTOR_FILENAME = "yolo12s_RDD2022_best.pt"
SAM_FILENAME = "mobile_sam.pt"
DEPTH_MODEL_ID = "depth-anything/Depth-Anything-V2-Small-hf"


def ensure_detector_weights(dest: Path) -> Path:
    """Ensure YOLO road-damage detector weights exist at `dest`, downloading from HF if missing."""
    dest = Path(dest)
    if dest.exists() and dest.stat().st_size > 0:
        return dest
    dest.parent.mkdir(parents=True, exist_ok=True)
    if dest.name != DETECTOR_FILENAME:
        raise FileNotFoundError(
            f"Custom detector weights not found at {dest}. "
            f"Place your weights there or set DETECTOR_WEIGHTS_PATH=runs/weights/{DETECTOR_FILENAME}."
        )
    logger.info("Downloading %s from Hugging Face (%s)...", DETECTOR_FILENAME, DETECTOR_HF_REPO)
    downloaded = Path(
        hf_hub_download(
            repo_id=DETECTOR_HF_REPO,
            filename=DETECTOR_FILENAME,
            local_dir=str(dest.parent),
        )
    )
    if downloaded.resolve() != dest.resolve():
        shutil.copy2(downloaded, dest)
    return dest


def ensure_sam_weights(dest: Path) -> Path:
    """Ensure MobileSAM weights exist at `dest`, downloading via Ultralytics assets if missing."""
    dest = Path(dest)
    if dest.exists() and dest.stat().st_size > 0:
        return dest
    dest.parent.mkdir(parents=True, exist_ok=True)
    logger.info("Downloading %s via Ultralytics asset downloader...", dest.name)
    from ultralytics.utils.downloads import attempt_download_asset

    downloaded = Path(attempt_download_asset(dest))
    if downloaded.exists() and downloaded.resolve() != dest.resolve():
        shutil.copy2(downloaded, dest)
    if not dest.exists() or dest.stat().st_size == 0:
        raise FileNotFoundError(f"Failed to download SAM weights to {dest}.")
    return dest


def ensure_all_weights(detector_path: Path, sam_path: Path) -> tuple[Path, Path]:
    """Ensure both detector and MobileSAM weights exist locally before loading models."""
    det = ensure_detector_weights(detector_path)
    sam = ensure_sam_weights(sam_path)
    return det, sam
