"""SQLite + filesystem persistence for live reports, accounts, sessions, notifications, and artifacts."""

from __future__ import annotations

import contextlib
import hashlib
import hmac
import json
import logging
import os
import re
import secrets
import sqlite3
import threading
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Iterator

logger = logging.getLogger(__name__)

_SAFE_ID_RE = re.compile(r"^[A-Za-z0-9_-]{1,64}$")
_PBKDF2_ITERATIONS = 120_000


def hash_password(password: str, salt: bytes | None = None) -> str:
    """Hash password with per-user salted PBKDF2-HMAC-SHA256."""
    use_salt = salt if salt is not None else secrets.token_bytes(16)
    dk = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), use_salt, _PBKDF2_ITERATIONS)
    return f"pbkdf2_sha256${_PBKDF2_ITERATIONS}${use_salt.hex()}${dk.hex()}"


def verify_password(password: str, stored_hash: str) -> bool:
    """Constant-time password check supporting legacy plaintext migration only when unhashed."""
    if not stored_hash:
        return False
    if stored_hash.startswith("pbkdf2_sha256$"):
        parts = stored_hash.split("$")
        if len(parts) != 4:
            return False
        iters = int(parts[1])
        salt = bytes.fromhex(parts[2])
        expected = bytes.fromhex(parts[3])
        candidate = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), salt, iters)
        return hmac.compare_digest(candidate, expected)
    return hmac.compare_digest(password, stored_hash)


def sanitize_account(rec: dict[str, Any], *, include_cnic: bool = False) -> dict[str, Any]:
    """Strip password hashes / plaintext passwords (and optionally CNIC images) before returning/broadcasting."""
    clean = {k: v for k, v in rec.items() if k not in ("password", "passwordHash")}
    clean["hasCnic"] = bool(rec.get("cnicBase64"))
    if not include_cnic:
        clean.pop("cnicBase64", None)
    return clean


def _validate_safe_id(raw_id: str, label: str = "id") -> str:
    val = str(raw_id).strip()
    if not _SAFE_ID_RE.fullmatch(val):
        raise ValueError(f"Invalid {label}: {val!r}")
    return val


class LiveStore:
    """Thread-safe local SQLite + artifact persistence under data/live_store/."""

    def __init__(self, root_dir: Path) -> None:
        self.root_dir = root_dir.resolve()
        self.artifacts_dir = (self.root_dir / "artifacts").resolve()
        self.root_dir.mkdir(parents=True, exist_ok=True)
        self.artifacts_dir.mkdir(parents=True, exist_ok=True)
        self.db_path = self.root_dir / "state.db"
        self._lock = threading.RLock()
        self._fs_db: Any = None
        self._fs_bucket: Any = None
        self.storage_mode: str = "sqlite_local"
        self._init_db()

    # --- Optional Firebase Primary (with automatic SQLite local fallback) ---
    def enable_firebase(
        self,
        service_account_path: str = "",
        storage_bucket: str = "",
        *,
        firestore_client: Any = None,
        storage_bucket_obj: Any = None,
    ) -> bool:
        """Enable Firebase Firestore (+ optional Storage) as primary persistence with SQLite fallback."""
        try:
            if firestore_client is not None:
                self._fs_db = firestore_client
                self._fs_bucket = storage_bucket_obj
            else:
                sa_path = Path(service_account_path).expanduser()
                if not service_account_path or not sa_path.exists():
                    return False
                import firebase_admin
                from firebase_admin import credentials, firestore, storage

                if not firebase_admin._apps:
                    opts = {"storageBucket": storage_bucket} if storage_bucket else None
                    firebase_admin.initialize_app(credentials.Certificate(str(sa_path)), opts)
                self._fs_db = firestore.client()
                self._fs_bucket = storage.bucket(storage_bucket) if storage_bucket else None
            self.storage_mode = "firebase+sqlite_fallback"
            self._bootstrap_from_firestore()
            logger.info("LiveStore running in %s mode.", self.storage_mode)
            return True
        except Exception as exc:
            logger.warning("Firebase init failed (%s) — falling back to local SQLite.", exc)
            self._fs_db = None
            self._fs_bucket = None
            self.storage_mode = "sqlite_local"
            return False

    def _fs_set(self, collection: str, doc_id: str, data: dict[str, Any]) -> None:
        if self._fs_db is None:
            return
        try:
            self._fs_db.collection(collection).document(doc_id).set(data)
        except Exception as exc:
            logger.warning("Firestore write %s/%s failed (kept in SQLite fallback): %s", collection, doc_id, exc)

    def _fs_delete(self, collection: str, doc_id: str) -> None:
        if self._fs_db is None:
            return
        try:
            self._fs_db.collection(collection).document(doc_id).delete()
        except Exception as exc:
            logger.warning("Firestore delete %s/%s failed (kept in SQLite fallback): %s", collection, doc_id, exc)

    def _bootstrap_from_firestore(self) -> None:
        """Hydrate local SQLite cache from Firestore on startup (survives Colab/container restarts)."""
        if self._fs_db is None:
            return
        mapping = [
            ("live_reports", "reports", "id"),
            ("live_accounts", "accounts", "uid"),
            ("live_notifications", "notifications", "id"),
            ("live_support_tickets", "support_tickets", "id"),
        ]
        try:
            with self._lock, self._connect() as conn:
                for fs_col, sql_table, id_key in mapping:
                    for doc in self._fs_db.collection(fs_col).stream():
                        rec = doc.to_dict() or {}
                        rec_id = str(rec.get(id_key) or doc.id)
                        if not rec_id:
                            continue
                        rec[id_key] = rec_id
                        seq = int(rec.pop("_seq", 0) or self._next_seq(conn, sql_table))
                        if sql_table == "notifications":
                            conn.execute(
                                "INSERT OR REPLACE INTO notifications (id, user_id, seq, data_json) VALUES (?, ?, ?, ?)",
                                (rec_id, str(rec.get("userId", "")), seq, json.dumps(rec)),
                            )
                        else:
                            col_id = "uid" if sql_table == "accounts" else "id"
                            conn.execute(
                                f"INSERT OR REPLACE INTO {sql_table} ({col_id}, seq, data_json) VALUES (?, ?, ?)",
                                (rec_id, seq, json.dumps(rec)),
                            )
                for doc in self._fs_db.collection("live_sessions").stream():
                    s = doc.to_dict() or {}
                    tok = str(s.get("token") or doc.id)
                    if tok and s.get("uid"):
                        conn.execute(
                            "INSERT OR REPLACE INTO sessions (token, uid, role, created_at) VALUES (?, ?, ?, ?)",
                            (tok, str(s["uid"]), str(s.get("role", "citizen")), str(s.get("createdAt", ""))),
                        )
        except Exception as exc:
            logger.warning("Firestore bootstrap failed (using local SQLite): %s", exc)

    @contextlib.contextmanager
    def _connect(self) -> Iterator[sqlite3.Connection]:
        """Open SQLite connection, commit/rollback on exit, and ALWAYS close the handle."""
        conn = sqlite3.connect(self.db_path, timeout=15.0, check_same_thread=False)
        try:
            conn.execute("PRAGMA busy_timeout=15000;")
            with conn:
                yield conn
        finally:
            conn.close()

    def _init_db(self) -> None:
        with self._lock, self._connect() as conn:
            conn.execute("PRAGMA journal_mode=WAL;")
            conn.executescript(
                """
                CREATE TABLE IF NOT EXISTS reports (
                    id TEXT PRIMARY KEY,
                    seq INTEGER NOT NULL,
                    data_json TEXT NOT NULL
                );
                CREATE TABLE IF NOT EXISTS accounts (
                    uid TEXT PRIMARY KEY,
                    seq INTEGER NOT NULL,
                    data_json TEXT NOT NULL
                );
                CREATE TABLE IF NOT EXISTS notifications (
                    id TEXT PRIMARY KEY,
                    user_id TEXT NOT NULL,
                    seq INTEGER NOT NULL,
                    data_json TEXT NOT NULL
                );
                CREATE INDEX IF NOT EXISTS idx_notifications_user ON notifications(user_id);
                CREATE TABLE IF NOT EXISTS sessions (
                    token TEXT PRIMARY KEY,
                    uid TEXT NOT NULL,
                    role TEXT NOT NULL,
                    created_at TEXT NOT NULL
                );
                CREATE TABLE IF NOT EXISTS support_tickets (
                    id TEXT PRIMARY KEY,
                    seq INTEGER NOT NULL,
                    data_json TEXT NOT NULL
                );
                """
            )

    def ensure_default_admin(self, email: str, password: str) -> dict[str, Any]:
        """Seed default admin account server-side with salted PBKDF2 password hash."""
        normalized = email.strip().lower()
        with self._lock, self._connect() as conn:
            row = conn.execute("SELECT seq, data_json FROM accounts WHERE uid = ?", ("admin-default",)).fetchone()
            if row:
                rec = json.loads(row[1])
                if not str(rec.get("passwordHash", "")).startswith("pbkdf2_sha256$"):
                    rec["passwordHash"] = hash_password(password)
                    rec.pop("password", None)
                    conn.execute("UPDATE accounts SET data_json = ? WHERE uid = ?", (json.dumps(rec), "admin-default"))
                return sanitize_account(rec)
            admin_rec = {
                "uid": "admin-default",
                "name": "Municipal Admin",
                "email": normalized,
                "role": "admin",
                "passwordHash": hash_password(password),
                "dateOfBirth": None,
                "cnicBase64": None,
                "avatarBase64": None,
                "verificationStatus": "approved",
                "isBanned": False,
                "strikes": [],
            }
            seq = self._next_seq(conn, "accounts")
            conn.execute(
                "INSERT INTO accounts (uid, seq, data_json) VALUES (?, ?, ?)",
                ("admin-default", seq, json.dumps(admin_rec)),
            )
            return sanitize_account(admin_rec)

    def _next_seq(self, conn: sqlite3.Connection, table: str) -> int:
        row = conn.execute(f"SELECT COALESCE(MAX(seq), 0) + 1 FROM {table}").fetchone()
        return int(row[0]) if row else 1

    # --- Sessions ---
    def create_session(self, uid: str, role: str) -> str:
        token = secrets.token_urlsafe(32)
        now_iso = datetime.now(timezone.utc).isoformat()
        with self._lock, self._connect() as conn:
            conn.execute(
                "INSERT INTO sessions (token, uid, role, created_at) VALUES (?, ?, ?, ?)",
                (token, uid, role, now_iso),
            )
        self._fs_set("live_sessions", token, {"token": token, "uid": uid, "role": role, "createdAt": now_iso})
        return token

    def get_session(self, token: str) -> dict[str, str] | None:
        if not token:
            return None
        with self._lock, self._connect() as conn:
            row = conn.execute("SELECT uid, role FROM sessions WHERE token = ?", (token,)).fetchone()
        if not row:
            return None
        return {"uid": str(row[0]), "role": str(row[1])}

    def delete_session(self, token: str) -> None:
        if not token:
            return
        with self._lock, self._connect() as conn:
            conn.execute("DELETE FROM sessions WHERE token = ?", (token,))
        self._fs_delete("live_sessions", token)

    def delete_sessions_for_user(self, uid: str) -> None:
        with self._lock, self._connect() as conn:
            rows = conn.execute("SELECT token FROM sessions WHERE uid = ?", (uid,)).fetchall()
            tokens = [str(r[0]) for r in rows]
            conn.execute("DELETE FROM sessions WHERE uid = ?", (uid,))
        for tok in tokens:
            self._fs_delete("live_sessions", tok)

    # --- Reports ---
    def list_reports(self) -> list[dict[str, Any]]:
        with self._lock, self._connect() as conn:
            rows = conn.execute("SELECT data_json FROM reports ORDER BY seq DESC").fetchall()
        return [json.loads(r[0]) for r in rows]

    def get_report(self, report_id: str) -> dict[str, Any] | None:
        with self._lock, self._connect() as conn:
            row = conn.execute("SELECT data_json FROM reports WHERE id = ?", (report_id,)).fetchone()
        return json.loads(row[0]) if row else None

    def upsert_report(self, record: dict[str, Any]) -> dict[str, Any]:
        rid = _validate_safe_id(str(record["id"]), "report_id")
        with self._lock, self._connect() as conn:
            existing = conn.execute("SELECT seq FROM reports WHERE id = ?", (rid,)).fetchone()
            seq = int(existing[0]) if existing else self._next_seq(conn, "reports")
            conn.execute(
                "INSERT OR REPLACE INTO reports (id, seq, data_json) VALUES (?, ?, ?)",
                (rid, seq, json.dumps(record)),
            )
        self._fs_set("live_reports", rid, {**record, "_seq": seq})
        return record

    def patch_report(self, report_id: str, updates: dict[str, Any]) -> dict[str, Any] | None:
        with self._lock, self._connect() as conn:
            row = conn.execute("SELECT seq, data_json FROM reports WHERE id = ?", (report_id,)).fetchone()
            if not row:
                return None
            seq = int(row[0])
            rec = json.loads(row[1])
            for key in ("status", "adminRemarks", "isFlaggedFake", "confirmedBy", "pointsAwardedStages"):
                if key in updates:
                    rec[key] = updates[key]
            conn.execute("UPDATE reports SET data_json = ? WHERE id = ?", (json.dumps(rec), report_id))
        self._fs_set("live_reports", report_id, {**rec, "_seq": seq})
        return rec

    def confirm_report(self, report_id: str, uid: str) -> tuple[dict[str, Any] | None, bool]:
        """Add uid to report.confirmedBy if not already present. Returns (report, added)."""
        with self._lock, self._connect() as conn:
            row = conn.execute("SELECT seq, data_json FROM reports WHERE id = ?", (report_id,)).fetchone()
            if not row:
                return None, False
            seq = int(row[0])
            rec = json.loads(row[1])
            confirmed = list(rec.get("confirmedBy") or [])
            if uid in confirmed:
                return rec, False
            confirmed.append(uid)
            rec["confirmedBy"] = confirmed
            conn.execute("UPDATE reports SET data_json = ? WHERE id = ?", (json.dumps(rec), report_id))
        self._fs_set("live_reports", report_id, {**rec, "_seq": seq})
        return rec, True

    def delete_reports_for_user(self, uid: str) -> int:
        """Delete all reports submitted by a banned user."""
        with self._lock, self._connect() as conn:
            rows = conn.execute("SELECT id, data_json FROM reports").fetchall()
            to_delete = [rid for rid, raw in rows if str(json.loads(raw).get("userId", "")) == uid]
            for rid in to_delete:
                conn.execute("DELETE FROM reports WHERE id = ?", (rid,))
        for rid in to_delete:
            self._fs_delete("live_reports", rid)
        return len(to_delete)

    # --- Accounts ---
    def list_accounts(self, *, include_cnic: bool = False) -> list[dict[str, Any]]:
        with self._lock, self._connect() as conn:
            rows = conn.execute("SELECT data_json FROM accounts ORDER BY seq DESC").fetchall()
        return [sanitize_account(json.loads(r[0]), include_cnic=include_cnic) for r in rows]

    def get_account_raw(self, uid: str) -> dict[str, Any] | None:
        with self._lock, self._connect() as conn:
            row = conn.execute("SELECT data_json FROM accounts WHERE uid = ?", (uid,)).fetchone()
        return json.loads(row[0]) if row else None

    def get_account_by_email_raw(self, email: str) -> dict[str, Any] | None:
        normalized = email.strip().lower()
        with self._lock, self._connect() as conn:
            rows = conn.execute("SELECT data_json FROM accounts").fetchall()
        for (raw,) in rows:
            rec = json.loads(raw)
            if str(rec.get("email", "")).strip().lower() == normalized:
                return rec
        return None

    def upsert_account(self, record: dict[str, Any], *, hash_plaintext: bool = True) -> dict[str, Any]:
        uid = _validate_safe_id(str(record["uid"]), "uid")
        stored = dict(record)
        if hash_plaintext and "password" in stored:
            raw_pw = str(stored.pop("password") or "")
            if raw_pw:
                stored["passwordHash"] = hash_password(raw_pw)
        with self._lock, self._connect() as conn:
            existing = conn.execute("SELECT seq, data_json FROM accounts WHERE uid = ?", (uid,)).fetchone()
            if existing:
                old = json.loads(existing[1])
                if "passwordHash" not in stored and "passwordHash" in old:
                    stored["passwordHash"] = old["passwordHash"]
                seq = int(existing[0])
            else:
                seq = self._next_seq(conn, "accounts")
            conn.execute(
                "INSERT OR REPLACE INTO accounts (uid, seq, data_json) VALUES (?, ?, ?)",
                (uid, seq, json.dumps(stored)),
            )
        self._fs_set("live_accounts", uid, {**stored, "_seq": seq})
        return sanitize_account(stored)

    def patch_account(self, uid: str, updates: dict[str, Any]) -> dict[str, Any] | None:
        with self._lock, self._connect() as conn:
            row = conn.execute("SELECT seq, data_json FROM accounts WHERE uid = ?", (uid,)).fetchone()
            if not row:
                return None
            seq = int(row[0])
            rec = json.loads(row[1])
            for key in ("name", "email", "avatarBase64", "verificationStatus", "strikes", "isBanned", "points"):
                if key in updates:
                    rec[key] = updates[key]
            conn.execute("UPDATE accounts SET data_json = ? WHERE uid = ?", (json.dumps(rec), uid))
        if updates.get("isBanned"):
            self.delete_sessions_for_user(uid)
        self._fs_set("live_accounts", uid, {**rec, "_seq": seq})
        return sanitize_account(rec)

    def adjust_account_points(self, uid: str, delta: int) -> dict[str, Any] | None:
        """Atomically add/subtract civic points on an account, floored at 0."""
        with self._lock, self._connect() as conn:
            row = conn.execute("SELECT seq, data_json FROM accounts WHERE uid = ?", (uid,)).fetchone()
            if not row:
                return None
            seq = int(row[0])
            rec = json.loads(row[1])
            current = int(rec.get("points", 0) or 0)
            rec["points"] = max(0, current + int(delta))
            conn.execute("UPDATE accounts SET data_json = ? WHERE uid = ?", (json.dumps(rec), uid))
        self._fs_set("live_accounts", uid, {**rec, "_seq": seq})
        return sanitize_account(rec)

    # --- Support / Appeal Tickets ---
    def list_support_tickets(self) -> list[dict[str, Any]]:
        with self._lock, self._connect() as conn:
            rows = conn.execute("SELECT data_json FROM support_tickets ORDER BY seq DESC").fetchall()
        return [json.loads(r[0]) for r in rows]

    def get_support_ticket(self, ticket_id: str) -> dict[str, Any] | None:
        with self._lock, self._connect() as conn:
            row = conn.execute("SELECT data_json FROM support_tickets WHERE id = ?", (ticket_id,)).fetchone()
        return json.loads(row[0]) if row else None

    def list_support_tickets_by_email(self, email: str) -> list[dict[str, Any]]:
        normalized = email.strip().lower()
        return [t for t in self.list_support_tickets() if str(t.get("email", "")).strip().lower() == normalized]

    def create_support_ticket(self, record: dict[str, Any]) -> dict[str, Any]:
        tid = _validate_safe_id(str(record["id"]), "ticket_id")
        with self._lock, self._connect() as conn:
            seq = self._next_seq(conn, "support_tickets")
            conn.execute(
                "INSERT OR REPLACE INTO support_tickets (id, seq, data_json) VALUES (?, ?, ?)",
                (tid, seq, json.dumps(record)),
            )
        self._fs_set("live_support_tickets", tid, {**record, "_seq": seq})
        return record

    def patch_support_ticket(self, ticket_id: str, updates: dict[str, Any]) -> dict[str, Any] | None:
        with self._lock, self._connect() as conn:
            row = conn.execute("SELECT seq, data_json FROM support_tickets WHERE id = ?", (ticket_id,)).fetchone()
            if not row:
                return None
            seq = int(row[0])
            rec = json.loads(row[1])
            for key in ("status", "adminReply", "resolvedAt", "messages"):
                if key in updates:
                    rec[key] = updates[key]
            conn.execute("UPDATE support_tickets SET data_json = ? WHERE id = ?", (json.dumps(rec), ticket_id))
        self._fs_set("live_support_tickets", ticket_id, {**rec, "_seq": seq})
        return rec

    def append_support_message(
        self,
        ticket_id: str,
        message: dict[str, Any],
        *,
        reopen: bool = False,
    ) -> dict[str, Any] | None:
        with self._lock, self._connect() as conn:
            row = conn.execute("SELECT seq, data_json FROM support_tickets WHERE id = ?", (ticket_id,)).fetchone()
            if not row:
                return None
            seq = int(row[0])
            rec = json.loads(row[1])
            msgs = list(rec.get("messages") or [])
            msgs.append(message)
            rec["messages"] = msgs
            if reopen and rec.get("status") != "open":
                rec["status"] = "open"
            conn.execute("UPDATE support_tickets SET data_json = ? WHERE id = ?", (json.dumps(rec), ticket_id))
        self._fs_set("live_support_tickets", ticket_id, {**rec, "_seq": seq})
        return rec

    # --- Notifications ---
    def list_notifications(self, user_id: str | None = None) -> list[dict[str, Any]]:
        with self._lock, self._connect() as conn:
            if user_id is not None:
                rows = conn.execute(
                    "SELECT data_json FROM notifications WHERE user_id = ? ORDER BY seq DESC",
                    (user_id,),
                ).fetchall()
            else:
                rows = conn.execute("SELECT data_json FROM notifications ORDER BY seq DESC").fetchall()
        return [json.loads(r[0]) for r in rows]

    def create_notification(self, record: dict[str, Any]) -> dict[str, Any]:
        nid = str(record.get("id", "")).strip()
        uid = str(record.get("userId", "")).strip()
        if not nid:
            return record
        with self._lock, self._connect() as conn:
            if conn.execute("SELECT 1 FROM notifications WHERE id = ?", (nid,)).fetchone():
                return record
            seq = self._next_seq(conn, "notifications")
            conn.execute(
                "INSERT INTO notifications (id, user_id, seq, data_json) VALUES (?, ?, ?, ?)",
                (nid, uid, seq, json.dumps(record)),
            )
        return record

    def patch_notification(self, nid: str, updates: dict[str, Any]) -> dict[str, Any] | None:
        with self._lock, self._connect() as conn:
            row = conn.execute("SELECT data_json FROM notifications WHERE id = ?", (nid,)).fetchone()
            if not row:
                return None
            rec = json.loads(row[0])
            for key in ("isRead", "requiresPopup"):
                if key in updates:
                    rec[key] = updates[key]
            conn.execute("UPDATE notifications SET data_json = ? WHERE id = ?", (json.dumps(rec), nid))
            return rec

    def delete_notification(self, nid: str) -> None:
        with self._lock, self._connect() as conn:
            conn.execute("DELETE FROM notifications WHERE id = ?", (nid,))

    def mark_all_read(self, user_id: str) -> None:
        with self._lock, self._connect() as conn:
            rows = conn.execute("SELECT id, data_json FROM notifications WHERE user_id = ?", (user_id,)).fetchall()
            for nid, raw in rows:
                rec = json.loads(raw)
                rec["isRead"] = True
                rec["requiresPopup"] = False
                conn.execute("UPDATE notifications SET data_json = ? WHERE id = ?", (json.dumps(rec), nid))

    def clear_user_notifications(self, user_id: str) -> None:
        with self._lock, self._connect() as conn:
            conn.execute("DELETE FROM notifications WHERE user_id = ?", (user_id,))

    # --- Binary artifacts (images, video & PDF) ---
    @staticmethod
    def _artifact_filename(kind: str) -> str | None:
        return {
            "original": "original.jpg",
            "annotated": "annotated.jpg",
            "depth": "depth.jpg",
            "pdf": "report.pdf",
            "video": "analyzed.mp4",
        }.get(kind)

    @staticmethod
    def _atomic_write(path: Path, content: bytes) -> None:
        tmp = path.with_suffix(path.suffix + ".tmp")
        tmp.write_bytes(content)
        os.replace(tmp, path)

    def _safe_report_dir(self, report_id: str) -> Path:
        safe_id = _validate_safe_id(report_id, "report_id")
        target = (self.artifacts_dir / safe_id).resolve()
        if not target.is_relative_to(self.artifacts_dir):
            raise ValueError(f"Path traversal blocked for report_id: {report_id!r}")
        return target

    def save_artifacts(
        self,
        report_id: str,
        *,
        original: bytes,
        annotated: bytes,
        depth: bytes,
        pdf: bytes,
        video: bytes | None = None,
    ) -> None:
        with self._lock:
            target = self._safe_report_dir(report_id)
            target.mkdir(parents=True, exist_ok=True)
            self._atomic_write(target / "original.jpg", original)
            self._atomic_write(target / "annotated.jpg", annotated)
            self._atomic_write(target / "depth.jpg", depth)
            self._atomic_write(target / "report.pdf", pdf)
            if video:
                self._atomic_write(target / "analyzed.mp4", video)

    def artifact_path(self, report_id: str, kind: str) -> Path | None:
        fname = self._artifact_filename(kind)
        if not fname:
            return None
        try:
            target = self._safe_report_dir(report_id)
        except ValueError:
            return None
        path = (target / fname).resolve()
        if not path.is_relative_to(self.artifacts_dir):
            return None
        return path if path.exists() else None

    def load_artifact(self, report_id: str, kind: str) -> bytes | None:
        path = self.artifact_path(report_id, kind)
        return path.read_bytes() if path is not None else None
