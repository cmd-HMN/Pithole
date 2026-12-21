"""Unit and API tests for FastAPI endpoints, LangGraph agent, Overpass fallback, Groq validator, and PDF."""

from __future__ import annotations

from datetime import datetime, timezone

from fastapi.testclient import TestClient

from backend.app.agent.graph import build_prioritization_graph, validate_llm_numbers
from backend.app.agent.tools import (
    compute_priority_formula,
    encode_geohash,
    filter_nearby_and_duplicates,
    geohash_neighbors,
    haversine_m,
)
from backend.app.auth import AuthUser, get_current_user
from backend.app.cv_pipeline.pipeline import AnalysisResult, DetectionItem
from backend.app.cv_pipeline.severity import SeverityResult
from backend.app.main import app, get_firebase, get_pipeline
from backend.app.pdf_generator import generate_repair_report_pdf


class FakeFirebase:
    def __init__(self) -> None:
        self.reports = {
            "rep-1": {
                "id": "rep-1",
                "userId": "user-1",
                "imageUrl": "https://example.com/pothole.jpg",
                "location": {"latitude": 33.6844, "longitude": 73.0479},
                "geohash": encode_geohash(33.6844, 73.0479, 7),
                "roadType": "main road",
                "status": "Submitted",
                "createdAt": datetime.now(timezone.utc).isoformat(),
                "detections": [{"class": "D40", "bbox": [10, 10, 80, 80], "confidence": 0.89}],
                "areaPercent": 12.5,
                "depthScore": 0.82,
                "severity": {"label": "High", "score": 0.88, "confidence": 0.89, "needsManualReview": False},
            },
            "rep-nearby": {
                "id": "rep-nearby",
                "userId": "user-2",
                "location": {"latitude": 33.68445, "longitude": 73.04795},
                "geohash": encode_geohash(33.68445, 73.04795, 7),
                "roadType": "main road",
                "createdAt": datetime.now(timezone.utc).isoformat(),
                "detections": [{"class": "D40", "bbox": [10, 10, 80, 80], "confidence": 0.85}],
            },
        }
        self.notified: list[dict] = []

    def get_report(self, rid: str):
        return self.reports.get(rid)

    def update_report(self, rid: str, payload: dict):
        self.reports[rid].update(payload)

    def query_reports_by_geohash_prefixes(self, prefixes: list[str]):
        return list(self.reports.values())

    def get_user_fcm_token(self, uid: str):
        return "fake-fcm-token"

    def upload_bytes(self, blob_path: str, content: bytes, content_type: str) -> str:
        return f"https://storage.fake/{blob_path}"

    def download_bytes(self, url: str) -> bytes:
        return b"\xff\xd8\xff\xd9"

    def send_fcm_notification(self, token, title, body, data) -> bool:
        self.notified.append({"token": token, "title": title, "body": body, "data": data})
        return True


class FakePipeline:
    def analyze(self, source: bytes) -> AnalysisResult:
        return AnalysisResult(
            detections=[DetectionItem("D40", [10.0, 20.0, 120.0, 130.0], 0.91)],
            area_percent=11.2,
            depth_score=0.75,
            severity=SeverityResult("High", 0.82, 0.91, False, 0.75, 0.75, 1.0),
            annotated_jpeg=b"\xff\xd8\xff\xd9",
            depth_jpeg=b"\xff\xd8\xff\xd9",
            timings_ms={"total_ms": 120.0},
            peak_vram_mb=220.0,
        )


def test_priority_formula_exact():
    res = compute_priority_formula(severity_score=0.8, road_type="main road", nearby_count=5, days_unresolved=30, sensitive_poi_l=1)
    assert res["P"] == 92.0  # 100*(0.32 + 0.20 + 0.20 + 0.10 + 0.10)


def test_geohash_and_duplicate_detection():
    gh = encode_geohash(33.6844, 73.0479, 7)
    assert len(gh) == 7
    assert gh in geohash_neighbors(33.6844, 73.0479, 7)
    assert haversine_m(33.6844, 73.0479, 33.68445, 73.04795) < 10.0

    fb = FakeFirebase()
    nearby, is_dup, dup_of = filter_nearby_and_duplicates(fb.reports["rep-1"], list(fb.reports.values()))
    assert len(nearby) == 1 and is_dup and dup_of == "rep-nearby"


def test_langgraph_rejects_hallucinated_llm_numbers():
    fb = FakeFirebase()
    # Deliberately hallucinates wrong priority score 99.99 instead of computed score
    graph = build_prioritization_graph(
        load_report_fn=fb.get_report,
        query_nearby_fn=fb.query_reports_by_geohash_prefixes,
        overpass_fn=lambda lat, lon: (1, False),
        llm_draft_fn=lambda state: ("Priority score is 99.99 due to huge damage.", "Fix now."),
    )
    out = graph.invoke({"report_id": "rep-1"})
    assert "99.99" not in out["reasoning"]
    assert f"{out['formula']['P']:.2f}" in out["reasoning"]
    assert validate_llm_numbers(out["reasoning"], out["formula"], 12.5)


def test_pdf_generator_outputs_valid_pdf():
    fb = FakeFirebase()
    rep = {**fb.reports["rep-1"], "priority": {"score": 76.4, "reasoning": "High pothole severity.", "suggestedAction": "Patch within 24h.", "nearbyCount": 1}}
    pdf = generate_repair_report_pdf(rep)
    assert pdf.startswith(b"%PDF-1.") and len(pdf) > 1500


def test_fastapi_endpoints_and_auth():
    client = TestClient(app)
    assert client.get("/health").status_code == 200
    assert client.post("/analyze", json={"reportId": "rep-1"}).status_code == 401

    fb = FakeFirebase()
    app.dependency_overrides[get_current_user] = lambda: AuthUser(uid="user-1", role="citizen")
    app.dependency_overrides[get_firebase] = lambda: fb
    app.dependency_overrides[get_pipeline] = lambda: FakePipeline()
    try:
        r_an = client.post("/analyze", json={"reportId": "rep-1"})
        assert r_an.status_code == 200
        assert r_an.json()["severity"]["label"] == "High"
        assert len(fb.notified) == 1

        r_pri = client.post("/prioritize", json={"reportId": "rep-1"})
        assert r_pri.status_code == 200
        assert r_pri.json()["priorityScore"] > 50.0

        r_pdf = client.get("/report/rep-1")
        assert r_pdf.status_code == 200 and r_pdf.content.startswith(b"%PDF-1.")
    finally:
        app.dependency_overrides.clear()


def test_live_store_persists_across_restarts(tmp_path):
    from backend.app.live_store import LiveStore

    store1 = LiveStore(tmp_path / "live_store")
    store1.upsert_account({"uid": "c1", "name": "Ali", "email": "ali@example.com", "verificationStatus": "pending"})
    store1.upsert_report({"id": "ISB-1", "userId": "c1", "status": "Analyzed"})
    store1.create_notification({"id": "n1", "userId": "c1", "title": "Approved", "body": "Welcome"})
    store1.save_artifacts("ISB-1", original=b"orig", annotated=b"ann", depth=b"dep", pdf=b"%PDF-1.4", video=b"ftypmp42")

    # Simulate fresh process restart opening the same directory
    store2 = LiveStore(tmp_path / "live_store")
    assert len(store2.list_accounts()) == 1 and store2.list_accounts()[0]["uid"] == "c1"
    assert len(store2.list_reports()) == 1 and store2.list_reports()[0]["id"] == "ISB-1"
    assert len(store2.list_notifications()) == 1 and store2.list_notifications()[0]["id"] == "n1"
    assert store2.load_artifact("ISB-1", "depth") == b"dep"
    assert store2.load_artifact("ISB-1", "pdf") == b"%PDF-1.4"
    assert store2.load_artifact("ISB-1", "video") == b"ftypmp42"


def test_idor_blocked_on_cached_report_pdf():
    from backend.app.main import _cache_pdf, _pdf_cache

    client = TestClient(app)
    fb = FakeFirebase()
    _cache_pdf("rep-1", b"%PDF-1.4 secret")
    app.dependency_overrides[get_current_user] = lambda: AuthUser(uid="other-user", role="citizen")
    app.dependency_overrides[get_firebase] = lambda: fb
    try:
        resp = client.get("/report/rep-1")
        assert resp.status_code == 403
    finally:
        app.dependency_overrides.clear()
        _pdf_cache.pop("rep-1", None)


def test_ssrf_blocks_http_and_loopback():
    import pytest
    from backend.app.firebase_client import validate_safe_image_url

    with pytest.raises(ValueError):
        validate_safe_image_url("http://127.0.0.1:8000/secret")
    with pytest.raises(ValueError):
        validate_safe_image_url("https://127.0.0.1/internal")
    with pytest.raises(ValueError):
        validate_safe_image_url("file:///etc/passwd")


def test_pdf_generator_escapes_xml_injection():
    rep = {
        "id": "<b>BAD</b>",
        "latitude": 33.68,
        "longitude": 73.04,
        "roadType": "main road <unclosed",
        "status": "Analyzed",
        "detections": [{"class": "D40<x>", "confidence": 0.9}],
        "severity": {"label": "High", "score": 0.9, "confidence": 0.9},
        "priority": {
            "score": 80.0,
            "reasoning": "Score 80.00/100 with <font color='red'>malicious</font> & unclosed <b>tag",
            "suggestedAction": "Inspect <now> & repair",
            "nearbyCount": 0,
        },
    }
    pdf = generate_repair_report_pdf(rep)
    assert pdf.startswith(b"%PDF-1.") and len(pdf) > 1000


def test_nan_formula_and_validator_d40_regression():
    from backend.app.agent.graph import parse_llm_response
    from backend.app.agent.tools import extract_lat_lon

    f = compute_priority_formula(float("nan"), "main road", 0, float("nan"), 0)
    assert f["S"] == 0.0 and f["A"] == 0.0 and f["P"] == 20.0

    # P=40 must NOT falsely match "D40" when the score is wrong or missing
    formula_40 = {"P": 40.0, "S": 0.5, "R": 0.6, "N": 0.0, "A": 0.0, "L": 0.0}
    assert not validate_llm_numbers("Detected class D40 pothole with severe crack damage.", formula_40, 12.0)
    assert not validate_llm_numbers("Priority score is 40.00/100 with affected area 99.0%.", formula_40, 12.0)
    assert validate_llm_numbers("Priority score is 40.00/100 with affected area 12.0%.", formula_40, 12.0)

    r_txt, a_txt = parse_llm_response("**Reasoning:** Score is 40.00/100.\n**Action:** Patch within 48h.")
    assert "40.00/100" in r_txt and "Patch" in a_txt

    # Top-level LiveStore lat/lon extraction
    assert extract_lat_lon({"latitude": 33.68, "longitude": 73.04}) == (33.68, 73.04)


def test_livestore_hashing_sessions_and_path_traversal(tmp_path):
    import pytest
    from backend.app.live_store import LiveStore, verify_password

    store = LiveStore(tmp_path / "live_store")
    admin = store.ensure_default_admin("admin@test.com", "supersecret123")
    assert "passwordHash" not in admin and "password" not in admin

    raw = store.get_account_by_email_raw("admin@test.com")
    assert raw is not None and raw["passwordHash"].startswith("pbkdf2_sha256$")
    assert verify_password("supersecret123", raw["passwordHash"])
    assert not verify_password("wrong", raw["passwordHash"])

    tok = store.create_session(admin["uid"], "admin")
    assert store.get_session(tok) == {"uid": admin["uid"], "role": "admin"}
    store.delete_sessions_for_user(admin["uid"])
    assert store.get_session(tok) is None

    # Path traversal blocked
    assert store.artifact_path("../../etc/passwd", "pdf") is None
    with pytest.raises(ValueError):
        store.save_artifacts("../escape", original=b"x", annotated=b"x", depth=b"x", pdf=b"x")


def test_points_confirmations_leaderboard_and_support_appeals(tmp_path, monkeypatch):
    from backend.app import main as main_mod
    from backend.app.live_store import LiveStore

    store = LiveStore(tmp_path / "live_store")
    admin = store.ensure_default_admin("admin@test.com", "adminpass123")
    c1 = store.upsert_account(
        {
            "uid": "cit-1",
            "name": "Ali",
            "email": "ali@test.com",
            "role": "citizen",
            "password": "password123",
            "verificationStatus": "approved",
            "isBanned": False,
            "strikes": [],
            "points": 10,
        }
    )
    c2 = store.upsert_account(
        {
            "uid": "cit-2",
            "name": "Sara",
            "email": "sara@test.com",
            "role": "citizen",
            "password": "password123",
            "verificationStatus": "approved",
            "isBanned": True,
            "strikes": [{"reportId": "R-0", "reason": "fake", "issuedAt": "2026-01-01T00:00:00Z"}],
            "points": 0,
        }
    )
    store.upsert_report(
        {
            "id": "REP-1",
            "userId": c1["uid"],
            "status": "Analyzed",
            "confirmedBy": [],
            "pointsAwardedStages": ["submitted"],
        }
    )
    monkeypatch.setattr(main_mod, "_live_store", store)

    admin_tok = store.create_session(admin["uid"], "admin")
    c1_tok = store.create_session(c1["uid"], "citizen")
    c2_tok = store.create_session(c2["uid"], "citizen")
    client = TestClient(app)

    # Admin verifies (+25) then resolves (+40); repeat resolve does not double-award.
    r1 = client.patch("/live/reports/REP-1", json={"status": "Verified"}, headers={"X-Session-Token": admin_tok})
    assert r1.status_code == 200
    r2 = client.patch("/live/reports/REP-1", json={"status": "Resolved"}, headers={"X-Session-Token": admin_tok})
    assert r2.status_code == 200
    r3 = client.patch("/live/reports/REP-1", json={"status": "Resolved"}, headers={"X-Session-Token": admin_tok})
    assert r3.status_code == 200
    assert store.get_account_raw("cit-1")["points"] == 75  # 10 + 25 + 40

    # Confirm damage: self-confirm blocked; other user gets +5 once.
    assert client.post("/live/reports/REP-1/confirm", headers={"X-Session-Token": c1_tok}).status_code == 400
    cf1 = client.post("/live/reports/REP-1/confirm", headers={"X-Session-Token": c2_tok})
    assert cf1.status_code == 200 and cf1.json()["added"] is True and cf1.json()["pointsAwarded"] == 5
    cf2 = client.post("/live/reports/REP-1/confirm", headers={"X-Session-Token": c2_tok})
    assert cf2.status_code == 200 and cf2.json()["added"] is False

    # Leaderboard returns non-banned citizens sorted by points
    lb = client.get("/live/leaderboard")
    assert lb.status_code == 200
    rows = lb.json()["leaderboard"]
    assert len(rows) == 1 and rows[0]["uid"] == "cit-1" and rows[0]["points"] == 75 and rows[0]["rank"] == "Road Guardian"

    # Banned user submits strike appeal WITHOUT auth token
    tkt = client.post(
        "/live/support/tickets",
        json={"email": "sara@test.com", "category": "strike_appeal", "message": "My photo was a real pothole, please review my strike."},
    )
    assert tkt.status_code == 200
    tid = tkt.json()["id"]
    assert tkt.json()["accountUid"] == "cit-2" and tkt.json()["accountIsBanned"] is True

    # Non-admin blocked from listing tickets; admin can list & unban via ticket resolution
    assert client.get("/live/support/tickets", headers={"X-Session-Token": c1_tok}).status_code == 403
    lst = client.get("/live/support/tickets", headers={"X-Session-Token": admin_tok})
    assert lst.status_code == 200 and len(lst.json()["tickets"]) == 1

    res = client.patch(
        f"/live/support/tickets/{tid}",
        json={"status": "resolved", "adminReply": "Strike removed after review.", "unbanAccount": True},
        headers={"X-Session-Token": admin_tok},
    )
    assert res.status_code == 200 and res.json()["status"] == "resolved"
    sara = store.get_account_raw("cit-2")
    assert sara is not None and sara["isBanned"] is False and len(sara["strikes"]) == 0

    # Live chat reply from Admin + Citizen lookup by email + Citizen follow-up reply
    m_admin = client.post(
        f"/live/support/tickets/{tid}/messages",
        json={"text": "Hi Sara, your account is reinstated."},
        headers={"X-Session-Token": admin_tok},
    )
    assert m_admin.status_code == 200 and len(m_admin.json()["messages"]) == 2
    by_email = client.get("/live/support/tickets/by-email", params={"email": "sara@test.com"})
    assert by_email.status_code == 200 and len(by_email.json()["tickets"]) == 1
    m_cit = client.post(
        f"/live/support/tickets/{tid}/messages",
        json={"text": "Thank you!", "email": "sara@test.com"},
    )
    assert m_cit.status_code == 200 and len(m_cit.json()["messages"]) == 3

    # Banning cit-1 automatically deletes all of cit-1's reports
    assert len(store.list_reports()) == 1
    ban_res = client.patch("/live/accounts/cit-1", json={"isBanned": True}, headers={"X-Session-Token": admin_tok})
    assert ban_res.status_code == 200 and len(store.list_reports()) == 0

    # Single-device session: second login revokes first device token; logout revokes active token
    login1 = client.post("/live/auth/login", json={"email": "sara@test.com", "password": "password123"})
    assert login1.status_code == 200
    tok1 = login1.json()["token"]
    login2 = client.post("/live/auth/login", json={"email": "sara@test.com", "password": "password123"})
    assert login2.status_code == 200
    tok2 = login2.json()["token"]
    assert tok1 != tok2
    assert store.get_session(tok1) is None
    assert store.get_session(tok2) is not None
    # Logout revokes active session
    lo = client.post("/live/auth/logout", headers={"X-Session-Token": tok2})
    assert lo.status_code == 200 and store.get_session(tok2) is None


def test_firebase_primary_with_sqlite_fallback(tmp_path):
    from backend.app.live_store import LiveStore

    class _FakeDoc:
        def __init__(self, doc_id: str, data: dict):
            self.id = doc_id
            self._data = data

        def to_dict(self):
            return dict(self._data)

    class _FakeDocRef:
        def __init__(self, col: dict, doc_id: str, fail_flag: list[bool]):
            self._col = col
            self._id = doc_id
            self._fail = fail_flag

        def set(self, data: dict):
            if self._fail[0]:
                raise RuntimeError("Simulated Firestore offline")
            self._col[self._id] = dict(data)

        def delete(self):
            if self._fail[0]:
                raise RuntimeError("Simulated Firestore offline")
            self._col.pop(self._id, None)

    class _FakeColRef:
        def __init__(self, col: dict, fail_flag: list[bool]):
            self._col = col
            self._fail = fail_flag

        def document(self, doc_id: str):
            return _FakeDocRef(self._col, doc_id, self._fail)

        def stream(self):
            return [_FakeDoc(k, v) for k, v in self._col.items()]

    class _FakeFirestore:
        def __init__(self):
            self.data: dict[str, dict] = {}
            self.fail = [False]

        def collection(self, name: str):
            return _FakeColRef(self.data.setdefault(name, {}), self.fail)

    fs = _FakeFirestore()
    store1 = LiveStore(tmp_path / "run1")
    assert store1.enable_firebase(firestore_client=fs) is True
    assert store1.storage_mode == "firebase+sqlite_fallback"

    store1.upsert_account({"uid": "cit-fb", "name": "Hafiz", "email": "hafiz@test.com", "role": "citizen", "points": 45})
    store1.upsert_report({"id": "REP-FB", "userId": "cit-fb", "status": "Verified"})
    assert "cit-fb" in fs.data["live_accounts"] and "REP-FB" in fs.data["live_reports"]

    # Simulate Colab restart with brand-new empty SQLite dir -> hydrates from Firestore!
    store2 = LiveStore(tmp_path / "run2_after_restart")
    assert store2.enable_firebase(firestore_client=fs) is True
    assert store2.get_account_raw("cit-fb")["points"] == 45
    assert store2.get_report("REP-FB")["status"] == "Verified"

    # Simulate Firestore going offline -> SQLite fallback still persists cleanly without raising
    fs.fail[0] = True
    store2.adjust_account_points("cit-fb", 10)
    assert store2.get_account_raw("cit-fb")["points"] == 55
