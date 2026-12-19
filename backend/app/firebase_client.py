"""Firebase Admin SDK client for Firestore, Storage, and FCM push notifications."""

from __future__ import annotations

import ipaddress
import logging
import socket
from datetime import timedelta
from pathlib import Path
from typing import Any
from urllib.parse import urlparse

import httpx

from .auth import ensure_firebase_initialized

logger = logging.getLogger(__name__)
MAX_REMOTE_IMAGE_BYTES = 15 * 1024 * 1024


def validate_safe_image_url(url: str) -> str:
    """Allow only public HTTPS URLs to prevent SSRF against internal/loopback/metadata hosts."""
    parsed = urlparse(url.strip())
    if parsed.scheme.lower() != "https" or not parsed.hostname:
        raise ValueError("imageUrl must use https:// with a valid hostname.")
    host = parsed.hostname
    try:
        infos = socket.getaddrinfo(host, parsed.port or 443, type=socket.SOCK_STREAM)
    except socket.gaierror as exc:
        raise ValueError(f"Could not resolve image host: {host}") from exc
    for info in infos:
        ip = ipaddress.ip_address(info[4][0])
        if ip.is_private or ip.is_loopback or ip.is_link_local or ip.is_multicast or ip.is_reserved:
            raise ValueError("imageUrl resolves to a disallowed private or internal IP address.")
    return url.strip()


class FirebaseService:
    """Thin wrapper over Firebase Admin SDK (Firestore, Storage, FCM)."""

    def __init__(self, service_account_path: str, storage_bucket: str) -> None:
        self._db = None
        self._bucket = None
        self._enabled = False
        if service_account_path and Path(service_account_path).exists():
            from firebase_admin import firestore, storage

            ensure_firebase_initialized(service_account_path, storage_bucket)
            self._db = firestore.client()
            if storage_bucket:
                self._bucket = storage.bucket()
            self._enabled = True
        else:
            logger.info("Firebase service account not configured; Firestore/Storage/FCM disabled.")

    @property
    def enabled(self) -> bool:
        return self._enabled

    def get_report(self, report_id: str) -> dict[str, Any] | None:
        if not self._db:
            return None
        doc = self._db.collection("reports").document(report_id).get()
        if not doc.exists:
            return None
        data = doc.to_dict() or {}
        data["id"] = doc.id
        return data

    def update_report(self, report_id: str, payload: dict[str, Any]) -> None:
        if not self._db:
            return
        self._db.collection("reports").document(report_id).set(payload, merge=True)

    def query_reports_by_geohash_prefixes(self, prefixes: list[str]) -> list[dict[str, Any]]:
        if not self._db:
            return []
        found: dict[str, dict[str, Any]] = {}
        for prefix in prefixes:
            q = (
                self._db.collection("reports")
                .where("geohash", ">=", prefix)
                .where("geohash", "<=", f"{prefix}\uf8ff")
                .limit(50)
            )
            for doc in q.stream():
                d = doc.to_dict() or {}
                d["id"] = doc.id
                found[doc.id] = d
        return list(found.values())

    def get_user_fcm_token(self, uid: str) -> str | None:
        if not self._db or not uid:
            return None
        doc = self._db.collection("users").document(uid).get()
        return (doc.to_dict() or {}).get("fcmToken") if doc.exists else None

    def upload_bytes(self, blob_path: str, content: bytes, content_type: str) -> str:
        """Upload privately (never make_public) and return a short-lived signed URL."""
        if not self._bucket:
            return f"local://{blob_path}"
        blob = self._bucket.blob(blob_path)
        blob.upload_from_string(content, content_type=content_type)
        try:
            return str(blob.generate_signed_url(version="v4", expiration=timedelta(hours=24), method="GET"))
        except Exception as exc:
            logger.warning("Signed URL generation failed for %s: %s", blob_path, exc)
            return f"gs://{self._bucket.name}/{blob_path}"

    def download_bytes(self, url: str) -> bytes:
        safe_url = validate_safe_image_url(url)
        chunks: list[bytes] = []
        total = 0
        with httpx.stream("GET", safe_url, timeout=15.0, follow_redirects=False) as resp:
            resp.raise_for_status()
            for chunk in resp.iter_bytes():
                total += len(chunk)
                if total > MAX_REMOTE_IMAGE_BYTES:
                    raise ValueError("Remote image exceeds 15 MB limit.")
                chunks.append(chunk)
        return b"".join(chunks)

    def send_fcm_notification(self, token: str | None, title: str, body: str, data: dict[str, str]) -> bool:
        if not self._enabled or not token:
            return False
        from firebase_admin import messaging

        try:
            msg = messaging.Message(
                notification=messaging.Notification(title=title, body=body),
                data=data,
                token=token,
            )
            messaging.send(msg)
            return True
        except Exception as exc:
            logger.warning("FCM notification failed: %s", exc)
            return False
