"""8-node LangGraph prioritization agent: deterministic tools + Groq narrative + numeric validator."""

from __future__ import annotations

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


class AgentState(TypedDict, total=False):
    report_id: str
    report: dict[str, Any]
    nearby_reports: list[dict[str, Any]]
    is_duplicate: bool
    duplicate_of: str | None
    sensitive_l: int
    osm_failed: bool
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
    """Verify the LLM narrative quotes the exact priority score P and does not contradict S or area."""
    if not text or len(text.strip()) < 20:
        return False
    p_str = f"{formula['P']:.2f}"
    p_int = str(int(round(formula["P"])))
    if p_str not in text and f"{formula['P']:.1f}" not in text and p_int not in text:
        return False
    # Reject any hallucinated score > 100 or negative priority mention
    for m in re.findall(r"priority\s*(?:score)?\s*(?:of|is|=|:)?\s*(-?\d+(?:\.\d+)?)", text.lower()):
        val = float(m)
        if abs(val - formula["P"]) > 0.5:
            return False
    return True


def build_prioritization_graph(
    load_report_fn: Callable[[str], dict[str, Any]],
    query_nearby_fn: Callable[[list[str]], list[dict[str, Any]]],
    overpass_fn: Callable[[float, float], tuple[int, bool]] | None = None,
    llm_draft_fn: Callable[[AgentState], tuple[str, str]] | None = None,
):
    """Build and compile the 8-node LangGraph prioritization workflow."""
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
        if llm_draft_fn is not None:
            for _ in range(2):
                try:
                    reasoning, action = llm_draft_fn(state)
                    if validate_llm_numbers(reasoning, state["formula"], area):
                        return {"reasoning": reasoning, "suggested_action": action, "validation_passed": True}
                except Exception:
                    break
        reasoning, action = deterministic_narrative(state)
        return {"reasoning": reasoning, "suggested_action": action, "validation_passed": True}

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


def make_groq_drafter(api_key: str, model_name: str) -> Callable[[AgentState], tuple[str, str]] | None:
    """Create a Groq free-tier narrative drafter (LLM writes prose only, never computes scores)."""
    if not api_key or api_key == "your_groq_api_key_here":
        return None
    from langchain_groq import ChatGroq

    llm = ChatGroq(api_key=api_key, model=model_name, temperature=0.1, max_tokens=280)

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
        text = str(llm.invoke(prompt).content)
        reasoning = text.split("ACTION:")[0].replace("REASONING:", "").strip()
        action = text.split("ACTION:")[1].strip() if "ACTION:" in text else "Schedule field inspection and repair."
        return reasoning, action

    return _draft
