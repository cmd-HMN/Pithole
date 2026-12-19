"""SQLite + filesystem persistence for live reports, accounts, notifications, and artifacts."""

from __future__ import annotations

import json
import sqlite3
import threading
from pathlib import Path
from typing import Any


class LiveStore:
    """Thread-safe local SQLite + artifact persistence under data/live_store/."""

    def __init__(self, root_dir: Path) -> None:
        self.root_dir = root_dir
        self.artifacts_dir = root_dir / "artifacts"
        self.root_dir.mkdir(parents=True, exist_ok=True)
        self.artifacts_dir.mkdir(parents=True, exist_ok=True)
        self.db_path = root_dir / "state.db"
        self._lock = threading.Lock()
        self._init_db()

    def _connect(self) -> sqlite3.Connection:
        conn = sqlite3.connect(self.db_path, check_same_thread=False)
        conn.execute("PRAGMA journal_mode=WAL;")
        return conn

    def _init_db(self) -> None:
        with self._lock, self._connect() as conn:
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
                """
            )

    def _next_seq(self, conn: sqlite3.Connection, table: str) -> int:
        row = conn.execute(f"SELECT COALESCE(MAX(seq), 0) + 1 FROM {table}").fetchone()
        return int(row[0]) if row else 1

    # --- Reports ---
    def list_reports(self) -> list[dict[str, Any]]:
        with self._lock, self._connect() as conn:
            rows = conn.execute("SELECT data_json FROM reports ORDER BY seq DESC").fetchall()
        return [json.loads(r[0]) for r in rows]

    def upsert_report(self, record: dict[str, Any]) -> dict[str, Any]:
        rid = str(record["id"])
        with self._lock, self._connect() as conn:
            existing = conn.execute("SELECT seq FROM reports WHERE id = ?", (rid,)).fetchone()
            seq = int(existing[0]) if existing else self._next_seq(conn, "reports")
            conn.execute(
                "INSERT OR REPLACE INTO reports (id, seq, data_json) VALUES (?, ?, ?)",
                (rid, seq, json.dumps(record)),
            )
        return record

    def patch_report(self, report_id: str, updates: dict[str, Any]) -> dict[str, Any] | None:
        with self._lock, self._connect() as conn:
            row = conn.execute("SELECT seq, data_json FROM reports WHERE id = ?", (report_id,)).fetchone()
            if not row:
                return None
            seq, raw = int(row[0]), row[1]
            rec = json.loads(raw)
            for key in ("status", "adminRemarks", "isFlaggedFake"):
                if key in updates:
                    rec[key] = updates[key]
            conn.execute(
                "UPDATE reports SET data_json = ? WHERE id = ?",
                (json.dumps(rec), report_id),
            )
            return rec

    # --- Accounts ---
    def list_accounts(self) -> list[dict[str, Any]]:
        with self._lock, self._connect() as conn:
            rows = conn.execute("SELECT data_json FROM accounts ORDER BY seq DESC").fetchall()
        return [json.loads(r[0]) for r in rows]

    def upsert_account(self, record: dict[str, Any]) -> dict[str, Any]:
        uid = str(record["uid"])
        with self._lock, self._connect() as conn:
            existing = conn.execute("SELECT seq FROM accounts WHERE uid = ?", (uid,)).fetchone()
            seq = int(existing[0]) if existing else self._next_seq(conn, "accounts")
            conn.execute(
                "INSERT OR REPLACE INTO accounts (uid, seq, data_json) VALUES (?, ?, ?)",
                (uid, seq, json.dumps(record)),
            )
        return record

    def patch_account(self, uid: str, updates: dict[str, Any]) -> dict[str, Any]:
        with self._lock, self._connect() as conn:
            row = conn.execute("SELECT seq, data_json FROM accounts WHERE uid = ?", (uid,)).fetchone()
            if row:
                seq, rec = int(row[0]), json.loads(row[1])
            else:
                seq, rec = self._next_seq(conn, "accounts"), {"uid": uid}
            for key in ("name", "email", "avatarBase64", "verificationStatus", "strikes", "isBanned"):
                if key in updates:
                    rec[key] = updates[key]
            conn.execute(
                "INSERT OR REPLACE INTO accounts (uid, seq, data_json) VALUES (?, ?, ?)",
                (uid, seq, json.dumps(rec)),
            )
            return rec

    # --- Notifications ---
    def list_notifications(self) -> list[dict[str, Any]]:
        with self._lock, self._connect() as conn:
            rows = conn.execute("SELECT data_json FROM notifications ORDER BY seq DESC").fetchall()
        return [json.loads(r[0]) for r in rows]

    def create_notification(self, record: dict[str, Any]) -> dict[str, Any]:
        nid = str(record.get("id", "")).strip()
        uid = str(record.get("userId", "")).strip()
        if not nid:
            return record
        with self._lock, self._connect() as conn:
            existing = conn.execute("SELECT 1 FROM notifications WHERE id = ?", (nid,)).fetchone()
            if existing:
                return record
            seq = self._next_seq(conn, "notifications")
            conn.execute(
                "INSERT INTO notifications (id, user_id, seq, data_json) VALUES (?, ?, ?, ?)",
                (nid, uid, seq, json.dumps(record)),
            )
        return record

    def patch_notification(self, nid: str, updates: dict[str, Any]) -> dict[str, Any]:
        with self._lock, self._connect() as conn:
            row = conn.execute("SELECT data_json FROM notifications WHERE id = ?", (nid,)).fetchone()
            if not row:
                return {"id": nid}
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

    # --- Binary artifacts (images & PDF) ---
    @staticmethod
    def _artifact_filename(kind: str) -> str | None:
        return {
            "original": "original.jpg",
            "annotated": "annotated.jpg",
            "depth": "depth.jpg",
            "pdf": "report.pdf",
            "video": "analyzed.mp4",
        }.get(kind)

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
        safe_id = Path(report_id).name
        target = self.artifacts_dir / safe_id
        target.mkdir(parents=True, exist_ok=True)
        (target / "original.jpg").write_bytes(original)
        (target / "annotated.jpg").write_bytes(annotated)
        (target / "depth.jpg").write_bytes(depth)
        (target / "report.pdf").write_bytes(pdf)
        if video:
            (target / "analyzed.mp4").write_bytes(video)

    def artifact_path(self, report_id: str, kind: str) -> Path | None:
        fname = self._artifact_filename(kind)
        if not fname:
            return None
        safe_id = Path(report_id).name
        path = self.artifacts_dir / safe_id / fname
        return path if path.exists() else None

    def load_artifact(self, report_id: str, kind: str) -> bytes | None:
        path = self.artifact_path(report_id, kind)
        return path.read_bytes() if path is not None else None
