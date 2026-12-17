"""Firebase Admin SDK client for Firestore, Storage, and FCM push notifications."""

from __future__ import annotations

from pathlib import Path
from typing import Any

import httpx


class FirebaseService:
    """Thin wrapper over Firebase Admin SDK (Firestore, Storage, FCM)."""

    def __init__(self, service_account_path: str, storage_bucket: str) -> None:
        self._db = None
        self._bucket = None
        self._enabled = False
        if service_account_path and Path(service_account_path).exists():
            import firebase_admin
            from firebase_admin import credentials, firestore, storage

            if not firebase_admin._apps:
                cred = credentials.Certificate(service_account_path)
                opts = {"storageBucket": storage_bucket} if storage_bucket else {}
                firebase_admin.initialize_app(cred, opts)
            self._db = firestore.client()
            if storage_bucket:
                self._bucket = storage.bucket()
            self._enabled = True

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
        if not self._bucket:
            return f"local://{blob_path}"
        blob = self._bucket.blob(blob_path)
        blob.upload_from_string(content, content_type=content_type)
        blob.make_public()
        return str(blob.public_url)

    def download_bytes(self, url: str) -> bytes:
        resp = httpx.get(url, timeout=15.0)
        resp.raise_for_status()
        return resp.content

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
        except Exception:
            return False
