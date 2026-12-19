"""ReportLab PDF repair report generator with XML escaping and AI disclaimer."""

from __future__ import annotations

import io
from datetime import datetime, timezone
from typing import Any
from xml.sax.saxutils import escape

from reportlab.lib import colors
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle, getSampleStyleSheet
from reportlab.lib.units import cm
from reportlab.platypus import Image as RLImage
from reportlab.platypus import Paragraph, SimpleDocTemplate, Spacer, Table, TableStyle

from .agent.tools import extract_lat_lon


def _esc(val: Any) -> str:
    return escape(str(val if val is not None else ""))


def generate_repair_report_pdf(
    report: dict[str, Any],
    original_img_bytes: bytes | None = None,
    annotated_img_bytes: bytes | None = None,
    depth_img_bytes: bytes | None = None,
) -> bytes:
    """Build a printable municipal repair work-order PDF and return raw bytes."""
    buf = io.BytesIO()
    doc = SimpleDocTemplate(buf, pagesize=A4, leftMargin=1.6 * cm, rightMargin=1.6 * cm, topMargin=1.5 * cm, bottomMargin=1.5 * cm)
    styles = getSampleStyleSheet()
    title_style = ParagraphStyle("TitleCustom", parent=styles["Heading1"], fontSize=16, textColor=colors.HexColor("#141923"))
    h2 = ParagraphStyle("H2Custom", parent=styles["Heading2"], fontSize=11, spaceBefore=10, spaceAfter=4, textColor=colors.HexColor("#1D4ED8"))
    body = ParagraphStyle("BodyCustom", parent=styles["BodyText"], fontSize=9.5, leading=13)
    disclaimer_style = ParagraphStyle("Disclaimer", parent=styles["BodyText"], fontSize=8.5, textColor=colors.HexColor("#B91C1C"))

    report_id = _esc(report.get("id", "unknown"))
    status_txt = _esc(report.get("status", "Analyzed"))
    road_type = _esc(report.get("roadType", "street"))
    lat, lon = extract_lat_lon(report)
    osm_link = f"https://www.openstreetmap.org/?mlat={lat:.6f}&mlon={lon:.6f}#map=18/{lat:.6f}/{lon:.6f}"
    sev = report.get("severity") or {}
    pri = report.get("priority") or {}
    dets = report.get("detections") or []

    story: list[Any] = [
        Paragraph("Road Damage Repair Report", title_style),
        Paragraph(
            f"<b>Report ID:</b> {report_id} &nbsp;|&nbsp; <b>Generated:</b> {datetime.now(timezone.utc).strftime('%Y-%m-%d %H:%M UTC')} "
            f"&nbsp;|&nbsp; <b>Status:</b> {status_txt}",
            body,
        ),
        Paragraph(
            f"<b>Location:</b> {lat:.6f}, {lon:.6f} (<link href='{escape(osm_link)}' color='blue'>Open in OpenStreetMap</link>) "
            f"&nbsp;|&nbsp; <b>Road Type:</b> {road_type}",
            body,
        ),
        Spacer(1, 8),
    ]

    # Visual evidence row
    img_cells = []
    for label, raw in [("Original", original_img_bytes), ("Detections + SAM Mask", annotated_img_bytes), ("Relative Depth Map", depth_img_bytes)]:
        if raw:
            img_cells.append([RLImage(io.BytesIO(raw), width=5.4 * cm, height=4.0 * cm), Paragraph(f"<i>{_esc(label)}</i>", body)])
    if img_cells:
        story.append(Paragraph("Visual Evidence", h2))
        img_tbl = Table([[c[0] for c in img_cells], [c[1] for c in img_cells]])
        img_tbl.setStyle(TableStyle([("ALIGN", (0, 0), (-1, -1), "CENTER"), ("VALIGN", (0, 0), (-1, -1), "MIDDLE")]))
        story.append(img_tbl)
        story.append(Spacer(1, 8))

    # Metrics summary table
    story.append(Paragraph("CV Analysis &amp; Priority Breakdown", h2))
    det_summary = ", ".join(f"{_esc(d.get('class'))} ({float(d.get('confidence', 0)):.2f})" for d in dets) or "None"
    metrics_data = [
        ["Metric", "Measured Value"],
        ["Detected Damage Classes", det_summary],
        ["Affected Area (relative %)", f"{float(report.get('areaPercent', 0.0)):.2f}%"],
        ["Relative Depth Score (0–1)", f"{float(report.get('depthScore', 0.0)):.3f}"],
        ["Severity", f"{_esc(sev.get('label', 'Low'))} (S={float(sev.get('score', 0.0)):.3f}, conf={float(sev.get('confidence', 0.0)):.2f})"],
        ["Priority Score (P)", f"{float(pri.get('score', 0.0)):.2f} / 100"],
        ["Nearby Related Reports (100 m)", str(pri.get("nearbyCount", 0))],
    ]
    tbl = Table(metrics_data, colWidths=[6.2 * cm, 11.4 * cm])
    tbl.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, 0), colors.HexColor("#1D4ED8")),
                ("TEXTCOLOR", (0, 0), (-1, 0), colors.white),
                ("FONTNAME", (0, 0), (-1, 0), "Helvetica-Bold"),
                ("FONTSIZE", (0, 0), (-1, -1), 9),
                ("GRID", (0, 0), (-1, -1), 0.5, colors.HexColor("#CBD5E1")),
                ("ROWBACKGROUNDS", (0, 1), (-1, -1), [colors.white, colors.HexColor("#F8FAFC")]),
                ("PADDING", (0, 0), (-1, -1), 5),
            ]
        )
    )
    story.append(tbl)
    story.append(Spacer(1, 8))

    story.append(Paragraph("Priority Reasoning", h2))
    story.append(Paragraph(_esc(pri.get("reasoning", "Deterministic priority calculation completed.")), body))
    story.append(Paragraph("Suggested Maintenance Action", h2))
    story.append(Paragraph(_esc(pri.get("suggestedAction", "Schedule municipal field inspection.")), body))
    story.append(Spacer(1, 12))
    story.append(
        Paragraph(
            "<b>Disclaimer:</b> Area percentage and depth score are relative monocular AI estimates. "
            "This report supports municipal decision-making and requires human engineering verification before dispatch.",
            disclaimer_style,
        )
    )

    doc.build(story)
    return buf.getvalue()
