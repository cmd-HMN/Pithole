"""5-node LangGraph prioritization agent: deterministic tools + Groq narrative + numeric validator."""

from __future__ import annotations

import logging
import re
from datetime import datetime, timezone
from typing import Any, Callable, TypedDict

from langgraph.graph import END, StateGraph

from .tools import (
    _parse_ts,
    compute_priority_formula,
    extract_lat_lon,
    filter_nearby_and_duplicates,
    geohash_neighbors,
    query_overpass_sensitive_poi,
)

logger = logging.getLogger(__name__)


class AgentState(TypedDict, total=False):
    report_id: str
    report: dict[str, Any]
    nearby_reports: list[dict[str, Any]]
    is_duplicate: bool
    duplicate_of: str | None
    sensitive_l: int
    osm_failed: bool
    llm_failed: bool
    formula: dict[str, float]
    reasoning: str
    suggested_action: str
    validation_passed: bool


def deterministic_narrative(state: AgentState) -> tuple[str, str]:
    """Verified fallback template guaranteed to match exact computed tool outputs."""
    f = state["formula"]
    rep = state["report"]
    sev = rep.get("severity") or {}
    sev_lbl = sev.get("label", "Low")
    conf = float(sev.get("confidence", 0.0))
    area = float(rep.get("areaPercent", 0.0))
    depth = float(rep.get("depthScore", 0.0))
    nearby_n = len(state.get("nearby_reports", []))
    dup_note = f" Potential duplicate of report {state['duplicate_of']}." if state.get("is_duplicate") else ""
    poi_note = " Located near a school or hospital (L=1)." if f["L"] >= 1.0 else ""
    review_note = " Flagged for manual engineering review due to confidence < 0.50." if conf < 0.5 else ""

    reasoning = (
        f"Priority score is {f['P']:.2f}/100 based on {sev_lbl} severity (S={f['S']:.2f}, "
        f"affected area {area:.2f}%, relative depth {depth:.2f}, confidence {conf:.2f}), "
        f"road importance R={f['R']:.2f}, {nearby_n} nearby report(s) within 100 m (N={f['N']:.2f}), "
        f"and age factor A={f['A']:.2f}.{poi_note}{dup_note}{review_note}"
    )
    if f["P"] >= 70:
        action = "Dispatch emergency patching crew within 24–48 hours and place temporary hazard signage."
    elif f["P"] >= 45:
        action = "Schedule routine municipal asphalt repair in the next weekly maintenance cycle."
    else:
        action = "Log for periodic inspection and bundle with nearby preventive road sealing."
    return reasoning, action


def validate_llm_numbers(text: str, formula: dict[str, float], area_pct: float) -> bool:
    """Verify the LLM narrative quotes the exact priority score P (no 'D40' false match) and valid area."""
    if not text or len(text.strip()) < 20:
        return False
    p = float(formula["P"])
    p_patterns = [
        rf"(?<![A-Za-z0-9.]){re.escape(f'{p:.2f}')}(?![0-9])",
        rf"(?<![A-Za-z0-9.]){re.escape(f'{p:.1f}')}(?![0-9])",
        rf"(?<![A-Za-z0-9.]){re.escape(str(int(round(p))))}(?![0-9.])\s*(?:/\s*100|out of 100)",
    ]
    if not any(re.search(pat, text, re.IGNORECASE) for pat in p_patterns):
        return False
    # Reject hallucinated priority scores (supports "P = 99", "priority score is 99/100", etc.)
    for m in re.findall(r"(?:priority\s*(?:score)?|\bp)\s*(?:of|is|=|:)?\s*(-?\d+(?:\.\d+)?)", text.lower()):
        if abs(float(m) - p) > 0.5:
            return False
    # Reject contradicted area percentage if explicitly quoted
    for m in re.findall(r"area[^.\n]{0,20}?(-?\d+(?:\.\d+)?)\s*%", text.lower()):
        if abs(float(m) - float(area_pct)) > 1.0:
            return False
    return True


def build_prioritization_graph(
    load_report_fn: Callable[[str], dict[str, Any]],
    query_nearby_fn: Callable[[list[str]], list[dict[str, Any]]],
    overpass_fn: Callable[[float, float], tuple[int, bool]] | None = None,
    llm_draft_fn: Callable[[AgentState], tuple[str, str]] | None = None,
):
    """Build and compile the 5-node LangGraph prioritization workflow."""
    poi_lookup = overpass_fn or query_overpass_sensitive_poi

    def n_load_report(state: AgentState) -> AgentState:
        return {"report": load_report_fn(state["report_id"])}

    def n_fetch_nearby(state: AgentState) -> AgentState:
        lat, lon = extract_lat_lon(state["report"])
        prefixes = geohash_neighbors(lat, lon, precision=7)
        candidates = query_nearby_fn(prefixes)
        nearby, is_dup, dup_of = filter_nearby_and_duplicates(state["report"], candidates)
        return {"nearby_reports": nearby, "is_duplicate": is_dup, "duplicate_of": dup_of}

    def n_overpass_poi(state: AgentState) -> AgentState:
        lat, lon = extract_lat_lon(state["report"])
        l_val, failed = poi_lookup(lat, lon)
        return {"sensitive_l": l_val, "osm_failed": failed}

    def n_compute_priority(state: AgentState) -> AgentState:
        rep = state["report"]
        sev_score = float((rep.get("severity") or {}).get("score", 0.0))
        road_type = str(rep.get("roadType", "street"))
        created = _parse_ts(rep.get("createdAt"))
        days_open = max(0.0, (datetime.now(timezone.utc) - created).total_seconds() / 86400.0)
        formula = compute_priority_formula(
            severity_score=sev_score,
            road_type=road_type,
            nearby_count=len(state.get("nearby_reports", [])),
            days_unresolved=days_open,
            sensitive_poi_l=state.get("sensitive_l", 0),
        )
        return {"formula": formula}

    def n_draft_and_validate(state: AgentState) -> AgentState:
        area = float(state["report"].get("areaPercent", 0.0))
        llm_failed = False
        if llm_draft_fn is not None:
            for attempt in range(2):
                try:
                    reasoning, action = llm_draft_fn(state)
                    if action and action.strip() and validate_llm_numbers(reasoning, state["formula"], area):
                        return {
                            "reasoning": reasoning.strip(),
                            "suggested_action": action.strip(),
                            "validation_passed": True,
                            "llm_failed": False,
                        }
                    logger.info("LLM narrative validation rejected on attempt %d for %s", attempt + 1, state.get("report_id"))
                except Exception as exc:
                    llm_failed = True
                    logger.warning("Groq LLM call failed for %s: %s", state.get("report_id"), exc)
                    break
        reasoning, action = deterministic_narrative(state)
        return {"reasoning": reasoning, "suggested_action": action, "validation_passed": True, "llm_failed": llm_failed}

    graph = StateGraph(AgentState)
    graph.add_node("load_report", n_load_report)
    graph.add_node("fetch_nearby", n_fetch_nearby)
    graph.add_node("overpass_poi", n_overpass_poi)
    graph.add_node("compute_priority", n_compute_priority)
    graph.add_node("draft_and_validate", n_draft_and_validate)

    graph.set_entry_point("load_report")
    graph.add_edge("load_report", "fetch_nearby")
    graph.add_edge("fetch_nearby", "overpass_poi")
    graph.add_edge("overpass_poi", "compute_priority")
    graph.add_edge("compute_priority", "draft_and_validate")
    graph.add_edge("draft_and_validate", END)
    return graph.compile()


def parse_llm_response(text: str) -> tuple[str, str]:
    """Case-insensitive parser tolerating markdown bold **REASONING:** / **ACTION:** markers."""
    cleaned = re.sub(r"\*\*", "", text).strip()
    m = re.search(r"action\s*:\s*", cleaned, re.IGNORECASE)
    if m:
        reasoning_part = cleaned[: m.start()]
        action_part = cleaned[m.end() :].strip()
    else:
        reasoning_part = cleaned
        action_part = "Schedule field inspection and repair."
    reasoning = re.sub(r"^\s*reasoning\s*:\s*", "", reasoning_part, flags=re.IGNORECASE).strip()
    return reasoning, action_part or "Schedule field inspection and repair."


def make_groq_drafter(api_key: str, model_name: str) -> Callable[[AgentState], tuple[str, str]] | None:
    """Create a Groq free-tier narrative drafter (LLM writes prose only, never computes scores)."""
    if not api_key or api_key == "your_groq_api_key_here":
        return None
    from langchain_groq import ChatGroq

    llm = ChatGroq(api_key=api_key, model=model_name, temperature=0.1, max_tokens=280, timeout=15.0, max_retries=1)

    def _draft(state: AgentState) -> tuple[str, str]:
        f = state["formula"]
        rep = state["report"]
        sev = rep.get("severity") or {}
        prompt = (
            "Write a concise 2-sentence municipal road repair justification and a 1-sentence suggested action. "
            "Use ONLY these exact verified numbers without changing any digit:\n"
            f"- Priority Score P: {f['P']:.2f}/100\n"
            f"- Severity: {sev.get('label', 'Low')} (S={f['S']:.2f}, confidence={sev.get('confidence', 0):.2f})\n"
            f"- Affected Area: {rep.get('areaPercent', 0):.2f}%, DepthScore: {rep.get('depthScore', 0):.2f}\n"
            f"- Road Type: {rep.get('roadType', 'street')} (R={f['R']:.2f}), Nearby reports (100m): {len(state.get('nearby_reports', []))}\n"
            f"- Sensitive facility nearby (school/hospital): {'Yes (L=1)' if f['L'] >= 1 else 'No (L=0)'}\n"
            "Format strictly as:\nREASONING: <2 sentences>\nACTION: <1 sentence>"
        )
        return parse_llm_response(str(llm.invoke(prompt).content))

    return _draft
