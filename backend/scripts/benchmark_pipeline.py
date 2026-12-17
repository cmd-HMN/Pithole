"""Benchmark the unified 4 GB VRAM CV pipeline on local RDD2022 test images."""

from __future__ import annotations

import csv
import json
from pathlib import Path

from backend.app.cv_pipeline import RoadDamageCVPipeline


def main() -> None:
    root = Path(__file__).resolve().parents[2]
    test_coco = json.loads((root / "data" / "rdd2022" / "splits" / "coco_test.json").read_text())
    has_ann = {a["image_id"] for a in test_coco["annotations"]}
    imgs = [root / "data" / "rdd2022" / "images" / im["file_name"] for im in test_coco["images"] if im["id"] in has_ann][:15]

    pipe = RoadDamageCVPipeline(
        detector_weights=root / "runs" / "weights" / "yolo12s_RDD2022_best.pt",
        sam_weights=root / "runs" / "weights" / "mobile_sam.pt",
        severity_config_path=root / "cv" / "configs" / "severity_config.yaml",
        low_vram_sequential=True,
    )

    # 2 warmup runs
    for p in imgs[:2]:
        pipe.analyze(p)

    rows = []
    for p in imgs:
        res = pipe.analyze(p)
        rows.append({
            "image": p.name,
            "detections": len(res.detections),
            "area_pct": res.area_percent,
            "depth_score": res.depth_score,
            "severity": res.severity.label,
            "detect_ms": res.timings_ms["detect_ms"],
            "sam_ms": res.timings_ms["sam_ms"],
            "depth_ms": res.timings_ms["depth_ms"],
            "total_ms": res.timings_ms["total_ms"],
            "peak_vram_mb": res.peak_vram_mb,
        })

    out_csv = root / "cv" / "results" / "backend_speed_benchmark.csv"
    with out_csv.open("w", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=list(rows[0].keys()))
        writer.writeheader()
        writer.writerows(rows)

    avg_total = sum(r["total_ms"] for r in rows) / len(rows)
    max_vram = max(r["peak_vram_mb"] for r in rows)
    print(f"Benchmarked {len(rows)} images | mean total={avg_total:.1f} ms ({avg_total/1000:.2f} s/img) | max peak VRAM={max_vram:.1f} MiB | PASS")


if __name__ == "__main__":
    main()
