"""Backend configuration loaded strictly from environment variables / .env."""

from __future__ import annotations

from pathlib import Path

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8", extra="ignore")

    groq_api_key: str = ""
    groq_model: str = "llama-3.3-70b-versatile"

    firebase_service_account_path: str = ""
    firebase_storage_bucket: str = ""

    backend_host: str = "0.0.0.0"
    backend_port: int = 8000
    low_vram_sequential: bool = True
    max_image_dim: int = 1024

    overpass_url: str = "https://overpass-api.de/api/interpreter"
    overpass_timeout_seconds: float = 5.0

    detector_weights_path: str = "runs/weights/yolo12s_RDD2022_best.pt"
    sam_weights_path: str = "runs/weights/mobile_sam.pt"
    severity_config_path: str = "cv/configs/severity_config.yaml"

    @property
    def repo_root(self) -> Path:
        return Path(__file__).resolve().parents[2]


settings = Settings()
