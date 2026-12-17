# AI Road Damage Intelligence & Maintenance Prioritization

Final combined semester project for **Computer Vision (CV)** and **Mobile Application Development (MAD — Flutter + Firebase)** at **COMSATS University Islamabad**.

- **Team:** Hafiz Muhammad Noor & Ahmad (BS(CS))
- **Goal:** Enable citizens to submit geo-tagged road damage reports in under one minute, analyze damage with a multi-stage Computer Vision pipeline (Detection → Box-Prompted Segmentation → Relative Monocular Depth → Rule-Based Severity), prioritize repairs deterministically via a LangGraph agent (Groq free tier + OpenStreetMap Overpass), and deliver ranked work orders and PDF repair reports to municipal engineers.

---

## System Architecture

```text
Flutter App (Camera/Video + GPS + flutter_map/OSM)
   │  upload compressed image
   ▼
Firebase Storage + Cloud Firestore (Spark Free Plan)
   │  POST /analyze & POST /prioritize (Firebase JWT auth)
   ▼
FastAPI Backend (Local RTX 3050 4 GB GPU / Free Host)
   ├── 1. Detection       -> 4-family comparison (SSDLite320, YOLO11s, RT-DETR, Faster R-CNN)
   ├── 2. Segmentation    -> Box-prompted MobileSAM / SAM 2 Tiny -> Affected Area %
   ├── 3. Relative Depth  -> Depth Anything V2 Small (Mask-vs-Ring DepthScore)
   └── 4. Severity Score  -> S = 0.4*Area + 0.3*Depth + 0.3*Class + Confidence (<0.5 review flag)
   │
   ▼
LangGraph Prioritization Agent
   ├── Geohash + Haversine nearby reports (100 m) & duplicate detection
   ├── OpenStreetMap Overpass API nearby school/hospital check (L)
   ├── Deterministic Priority Formula: P = 100 * (0.40S + 0.20R + 0.20N + 0.10A + 0.10L)
   ├── Groq Free Tier LLM narrative drafting + numeric validation guardrail
   └── ReportLab PDF Repair Report -> Firebase Storage + Firestore + FCM Notification
```

---

## Repository Structure

```text
.
├── cv/
│   ├── notebooks/      # Numbered, self-contained CV notebooks (00 through 18)
│   ├── configs/        # Locked dataset YAMLs, split checksums, severity & preprocessing configs
│   └── results/        # Unified measured experiment tables (experiments.csv, ablations, domain gap)
├── backend/
│   ├── app/            # Production CV pipeline (packaged after notebooks), FastAPI, LangGraph agent
│   └── tests/          # Pytest unit & API integration tests
├── app/                # Flutter mobile application (Citizen & Admin roles, Flat + Neumorphism UI)
├── firebase/           # Firestore & Storage security rules and composite indexes
├── .env.example        # Environment variable template (never commit real .env)
└── .gitignore          # Excludes d/, secrets, datasets, model weights, and build artifacts
```

---

## Build Order & Reproducibility

1. **Track 1 — Computer Vision (Notebooks First):** All dataset preparation, EDA, leakage checks, pretrained references, 4-family training (Google Colab Free T4 with Drive checkpoints), ablations, domain-gap evaluation, SAM, Depth Anything V2, severity validation, and error analysis live in self-contained numbered notebooks inside `cv/notebooks/`. Only after all CV experiments are finalized do we package the winning pipeline into `backend/app/cv_pipeline/`.
2. **Track 2 — Firebase, FastAPI & LangGraph Agent:** Spark-plan security rules, FastAPI endpoints, LangGraph deterministic priority + Groq narrative validator, ReportLab PDF, and FCM push notifications.
3. **Track 3 — Flutter Mobile App:** Personas, wireframes, WCAG AA Light/Dark Flat + Neumorphism design tokens, Soft-UI widget library, and all 10 screens (`flutter_map` + OSM).
4. **Track 4 — Integration, Security Audit, Report & Viva.**

---

## Security & Artifact Hygiene

- **No secrets in Git:** Copy `.env.example` to `.env` locally. Never commit `.env`, Firebase service-account JSONs, `google-services.json`, or `firebase_options.dart`.
- **No datasets or model weights in Git:** Raw images (`data/`) and model checkpoints (`*.pt`, `*.pth`, `*.onnx`, `*.safetensors`) are excluded via `.gitignore`; reproduce them using the download notebooks and weight-fetch scripts.
