"""Backend configuration loaded strictly from environment variables / .env."""

from __future__ import annotations

from pathlib import Path

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=str(Path(__file__).resolve().parents[2] / ".env"),
        env_file_encoding="utf-8",
        extra="ignore",
    )

    groq_api_key: str = ""
    groq_model: str = "llama-3.3-70b-versatile"

    firebase_service_account_path: str = ""
    firebase_storage_bucket: str = ""

    backend_host: str = "127.0.0.1"
    backend_port: int = 8000
    cors_origins: str = (
        "http://localhost,http://127.0.0.1,http://localhost:8080,"
        "http://127.0.0.1:8080,http://localhost:3000,http://127.0.0.1:3000,"
        "http://10.0.2.2:8000"
    )
    low_vram_sequential: bool = True
    max_image_dim: int = 1024
    detector_conf_threshold: float = 0.25

    default_admin_email: str = "admin@gmail.com"
    default_admin_password: str = "12345678900900"

    overpass_url: str = "https://overpass-api.de/api/interpreter"
    overpass_timeout_seconds: float = 5.0

    detector_weights_path: str = "runs/weights/yolo12s_RDD2022_best.pt"
    sam_weights_path: str = "runs/weights/mobile_sam.pt"
    severity_config_path: str = "cv/configs/severity_config.yaml"

    @property
    def repo_root(self) -> Path:
        return Path(__file__).resolve().parents[2]

    @property
    def cors_origin_list(self) -> list[str]:
        return [o.strip() for o in self.cors_origins.split(",") if o.strip()]


settings = Settings()
