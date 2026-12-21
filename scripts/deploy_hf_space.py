"""Deploy the Pithole FastAPI + CV backend to Hugging Face Spaces using an isolated deploy token.

Reads HF_DEPLOY_TOKEN from .env.hf_deploy (gitignored) so the user's global
~/.cache/huggingface/token is NEVER modified or overwritten.
"""

from __future__ import annotations

import os
import tempfile
from pathlib import Path

from huggingface_hub import HfApi

REPO_ROOT = Path(__file__).resolve().parents[1]
ENV_FILE = REPO_ROOT / ".env.hf_deploy"
SPACE_NAME = "pithole-api"

SPACE_README = """---
title: Pithole Road Damage Intelligence API
emoji: 🛣️
colorFrom: blue
colorTo: indigo
sdk: docker
app_port: 7860
pinned: false
---

# Pithole Road Damage Intelligence Backend

FastAPI + YOLO12s + MobileSAM + Depth Anything V2 + LangGraph municipal prioritization backend.

- Health check: `GET /health`
- Live WebSocket: `WS /ws/live`
- Photo analysis: `POST /analyze-upload`
- Video analysis: `POST /analyze-video`
"""


def load_isolated_token() -> str:
    tok = os.environ.get("HF_DEPLOY_TOKEN", "").strip()
    if tok:
        return tok
    if ENV_FILE.exists():
        for line in ENV_FILE.read_text().splitlines():
            line = line.strip()
            if line.startswith("HF_DEPLOY_TOKEN="):
                return line.split("=", 1)[1].strip().strip('"').strip("'")
    raise RuntimeError(
        f"HF_DEPLOY_TOKEN not found. Create gitignored {ENV_FILE.name} with HF_DEPLOY_TOKEN=hf_..."
    )


def main() -> None:
    token = load_isolated_token()
    api = HfApi(token=token)
    user = api.whoami()["name"]
    repo_id = f"{user}/{SPACE_NAME}"
    print(f"Deploying to Hugging Face Space: https://huggingface.co/spaces/{repo_id}")

    api.create_repo(
        repo_id=repo_id,
        repo_type="space",
        space_sdk="docker",
        exist_ok=True,
        private=False,
    )

    with tempfile.TemporaryDirectory() as tmp:
        stage = Path(tmp)
        (stage / "README.md").write_text(SPACE_README, encoding="utf-8")
        (stage / "Dockerfile").write_bytes((REPO_ROOT / "Dockerfile").read_bytes())
        (stage / "requirements-hf.txt").write_bytes((REPO_ROOT / "requirements-hf.txt").read_bytes())

        # Copy backend/ (excluding __pycache__ and tests)
        for src in (REPO_ROOT / "backend").rglob("*"):
            if src.is_dir() or "__pycache__" in src.parts or "tests" in src.parts or src.suffix == ".pyc":
                continue
            rel = src.relative_to(REPO_ROOT)
            dst = stage / rel
            dst.parent.mkdir(parents=True, exist_ok=True)
            dst.write_bytes(src.read_bytes())

        # Copy cv/configs/
        for src in (REPO_ROOT / "cv" / "configs").rglob("*"):
            if src.is_dir():
                continue
            rel = src.relative_to(REPO_ROOT)
            dst = stage / rel
            dst.parent.mkdir(parents=True, exist_ok=True)
            dst.write_bytes(src.read_bytes())

        api.upload_folder(
            folder_path=str(stage),
            repo_id=repo_id,
            repo_type="space",
            commit_message="Deploy Pithole FastAPI + CV Docker backend",
        )

    space_url = f"https://{user.lower()}-{SPACE_NAME}.hf.space"
    print(f"Deployed! Live API URL: {space_url}")
    print(f"Health endpoint:        {space_url}/health")


if __name__ == "__main__":
    main()
