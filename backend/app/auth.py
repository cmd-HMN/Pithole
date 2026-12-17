"""Firebase JWT Bearer authentication dependency for FastAPI routes."""

from __future__ import annotations

from dataclasses import dataclass

from fastapi import Header, HTTPException, status


@dataclass(frozen=True)
class AuthUser:
    uid: str
    email: str | None = None
    role: str = "citizen"


def verify_firebase_bearer_token(token: str) -> AuthUser:
    """Verify Firebase ID token via firebase_admin.auth."""
    from firebase_admin import auth as fb_auth

    try:
        decoded = fb_auth.verify_id_token(token)
    except Exception as exc:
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
    return verify_firebase_bearer_token(token)
