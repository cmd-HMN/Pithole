"""Authentication dependencies: Firebase Bearer JWT + LiveStore session token verification."""

from __future__ import annotations

import asyncio
import logging
import threading
from dataclasses import dataclass

from fastapi import Header, HTTPException, status

logger = logging.getLogger(__name__)
_fb_init_lock = threading.Lock()


@dataclass(frozen=True)
class AuthUser:
    uid: str
    email: str | None = None
    role: str = "citizen"


def ensure_firebase_initialized(service_account_path: str, storage_bucket: str) -> bool:
    """Thread-safe Firebase Admin initialization so auth never fails on cold start."""
    from pathlib import Path

    import firebase_admin
    from firebase_admin import credentials

    if firebase_admin._apps:
        return True
    if not service_account_path or not Path(service_account_path).exists():
        return False
    with _fb_init_lock:
        if firebase_admin._apps:
            return True
        cred = credentials.Certificate(service_account_path)
        opts = {"storageBucket": storage_bucket} if storage_bucket else {}
        firebase_admin.initialize_app(cred, opts)
        return True


def verify_firebase_bearer_token(token: str) -> AuthUser:
    """Verify Firebase ID token via firebase_admin.auth (ensuring app is initialized first)."""
    from firebase_admin import auth as fb_auth

    from .config import settings

    ensure_firebase_initialized(settings.firebase_service_account_path, settings.firebase_storage_bucket)
    try:
        decoded = fb_auth.verify_id_token(token)
    except Exception as exc:
        logger.warning("Firebase ID token verification failed: %s", type(exc).__name__)
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired authentication token.",
        ) from exc
    return AuthUser(
        uid=str(decoded["uid"]),
        email=decoded.get("email"),
        role=str(decoded.get("role", "citizen")),
    )


async def get_current_user(authorization: str | None = Header(default=None)) -> AuthUser:
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Missing Bearer authorization header.",
        )
    token = authorization.removeprefix("Bearer ").strip()
    if not token:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Empty authentication token.",
        )
    return await asyncio.to_thread(verify_firebase_bearer_token, token)
