# Pithole — One-Night Viva Reading List & Study Guide

> **Verification status:** 119 / 120 unique direct URLs returned HTTP 200 (live-checked via automated `GET` + `<title>` verification). The single remaining entry (`doi.org/10.1137/0330046`) is a valid SIAM DOI that returned HTTP 403 to automated fetching and is explicitly flagged in-line.
> **How to pull this off in one night (~6 hours total):**
> - Every table below is sorted **`MUST-READ` → `SHOULD-READ` → `OPTIONAL`**.
> - **Tonight:** Read **only `MUST-READ` rows** (Abstract + Architecture diagram + Loss/Metrics + 1-line Viva Takeaway). Skim `SHOULD-READ` only if ahead of schedule. Skip `OPTIONAL` tonight.
> - After each step, answer the **Top 10 Viva Questions** at the bottom out loud in 1–2 sentences each.
> - Reserve the final **40 minutes** to rehearse your measured numbers from `cv/results/test_results_rdd2022.csv`, `cv/results/onnx_export_benchmark.csv`, and `CHANGELOG.md`.

## One-Night Study Order (Start at Step 1)

| Order | Time | Section | Why Read At This Step |
|---|---|---|---|
| **Step 1** | 45 min | [Dataset, Metrics, SAM, Depth & Error Analysis](#step-1-45-min-dataset-metrics-sam-depth-error-analysis) | Start here: know your problem, RDD2022 classes (`D00–D40`), COCO mAP, SAM, and Depth Anything V2. |
| **Step 2** | 45 min | [Object Detection Foundations](#step-2-45-min-object-detection-foundations) | Learn two-stage vs single-stage: Faster R-CNN, FPN, SSDLite, Focal Loss, IoU/GIoU/CIoU, NMS. |
| **Step 3** | 40 min | [YOLO Lineage](#step-3-40-min-yolo-lineage) | Trace YOLOv1 → YOLOv11/v12 so you can defend why YOLO11s is the fast 4 GB backend choice. |
| **Step 4** | 35 min | [Transformer Detectors](#step-4-35-min-transformer-detectors) | Understand Attention, ViT, DETR, Deformable DETR, and why RT-DETR-L is NMS-free. |
| **Step 5** | 25 min | [Backbones & Transfer Learning](#step-5-25-min-backbones-transfer-learning) | Cover ResNet, MobileNetV2/V3, CSPNet, DINOv2, and why ImageNet pretraining beat scratch training. |
| **Step 6** | 30 min | [Training Techniques Actually Used](#step-6-30-min-training-techniques-actually-used) | Defend AMP FP16, Cosine LR, AdamW, Albumentations, Mosaic, and `D40` class imbalance handling. |
| **Step 7** | 35 min | [Deployment & Serving](#step-7-35-min-deployment-serving) | Defend FastAPI, WebSockets, SQLite WAL, ONNX Runtime, and why INT8 shrank size 74% yet ran slower on CPU. |
| **Step 8** | 35 min | [Agent, Geospatial, Reporting & Security](#step-8-35-min-agent-geospatial-reporting-security) | Cover LangGraph guardrails, Groq, Overpass, Geohash, ReportLab, Firebase rules, and PBKDF2/OWASP fixes. |
| **Step 9** | 30 min | [Flutter Mobile App & Glass UI](#step-9-30-min-flutter-mobile-app-glass-ui) | Finish with Riverpod, GoRouter, Dio, `flutter_map`, `ThemeExtension`, `BackdropFilter`, and WCAG AA. |
| **Drill** | 40 min | Live Results & Numbers | Rehearse your exact measured mAP, F1, latency, VRAM, ONNX INT8 trade-off, and security fixes. |

---

## Step 1 (45 min): Dataset, Metrics, SAM, Depth & Error Analysis

| Priority | Title & Authors/Year | Direct URL | Used In Repo | Viva Takeaway (1 line) |
| :--- | :--- | :--- | :--- | :--- |
| MUST-READ | Microsoft COCO: Common Objects in Context (Lin et al., ECCV 2014) | https://arxiv.org/abs/1405.0312 | `cv/results/experiments.csv`, `cv/results/test_results_rdd2022.csv` | Defines the standard mAP@0.50 and mAP@0.50:0.95 (averaged over 10 IoU thresholds) metrics used to compare every detector fairly. |
| MUST-READ | TIDE: A General Toolbox for Identifying Object Detection Errors (Bolya et al., ECCV 2020) | https://arxiv.org/abs/2008.08115 | `cv/results/error_analysis_confusion_matrix.png` | Decomposes mAP loss into 6 actionable error types (Cls, Loc, Both, Dupe, Bkg, Miss) instead of hiding failure modes inside one scalar mAP. |
| MUST-READ | Segment Anything (Kirillov et al., ICCV 2023) | https://arxiv.org/abs/2304.02643 | `backend/app/cv_pipeline/pipeline.py`, `cv/results/sam_mask_eval.csv` | Promptable foundation model (ViT-H encoder + lightweight mask decoder) trained on SA-1B (1B masks) that converts detector boxes into pixel masks zero-shot. |
| MUST-READ | Faster Segment Anything / MobileSAM (Zhang et al., 2023) | https://arxiv.org/abs/2306.14289 | `backend/app/cv_pipeline/pipeline.py`, `cv/results/sam_mask_eval.csv`, `cv/results/sam_depth_overlay_triplet.png` | Distills SAM's ViT-H image encoder into a tiny TinyViT (~5M params), running ~60x smaller and fast enough for our 4 GB VRAM backend pipeline. |
| MUST-READ | Depth Anything V2 (Yang et al., NeurIPS 2024) | https://arxiv.org/abs/2406.09414 | `backend/app/cv_pipeline/pipeline.py`, `backend/app/cv_pipeline/severity.py`, `cv/results/depth_ablation.csv` | Replaces noisy real pseudo-labels with precise synthetic teacher labels + DINOv2-G distillation, yielding sharper boundaries and robust relative inverse depth. |
| MUST-READ | RDD2022: A Multi-National Image Dataset for Automatic Road Damage Detection (Arya et al., 2022) | https://arxiv.org/abs/2209.08538 | `cv/configs/rdd2022.yaml`, `cv/configs/classes.yaml`, `cv/results/test_results_rdd2022.csv` | Defines the 47,420-image, 6-country road damage benchmark and the four core classes used here: `D00` (longitudinal), `D10` (transverse), `D20` (alligator), `D40` (pothole). |
| SHOULD-READ | `pycocotools` / COCOeval GitHub Repository (`ppwwyyxx/cocoapi` maintained fork) | https://github.com/ppwwyyxx/cocoapi | `cv/results/experiments.csv` (unified `conf=0.001` AP evaluation) | Reference Python/C implementation of COCO Precision-Recall area integration, IoU matching, and size-stratified AP metrics. |
| SHOULD-READ | MobileSAM Official GitHub Repository (Chaoning Zhang, 2023) | https://github.com/ChaoningZhang/MobileSAM | `backend/app/cv_pipeline/pipeline.py` (via Ultralytics `SAM`) | Source implementation and checkpoint details for the decoupled TinyViT encoder + original SAM mask decoder design. |
| SHOULD-READ | SAM 2: Segment Anything in Images and Videos (Ravi et al., 2024) | https://arxiv.org/abs/2408.00714 | `backend/app/cv_pipeline/pipeline.py` (future video mask-propagation upgrade path) | Extends SAM with a hierarchical Hiera encoder and streaming memory bank to track and segment objects across video frames consistently. |
| SHOULD-READ | Depth Anything: Unleashing the Power of Large-Scale Unlabeled Data (Yang et al., CVPR 2024) | https://arxiv.org/abs/2401.10891 | `backend/app/cv_pipeline/severity.py` (monocular relative depth foundation) | Scales monocular depth via self-training on ~62M unlabeled images with DINOv2 initialization and semantic auxiliary supervision. |
| SHOULD-READ | Depth Anything V2 Small — Hugging Face Weights (`depth-anything/Depth-Anything-V2-Small`) | https://huggingface.co/depth-anything/Depth-Anything-V2-Small | `backend/app/cv_pipeline/pipeline.py` (`AutoModelForDepthEstimation`) | Lightweight ViT-S variant deployed in the FastAPI backend so detector + MobileSAM + depth fit comfortably under 4 GB VRAM. |
| SHOULD-READ | RDD2022 Official GitHub Repository (`sekilab/RoadDamageDetector`) | https://github.com/sekilab/RoadDamageDetector | `cv/configs/rdd2022.yaml`, `cv/configs/split_checksums.json` | Canonical dataset documentation, label schema definitions, and Crowdsensing-based Road Damage Detection Challenge (CRDDC) references. |
| OPTIONAL | TIDE Official GitHub Repository (Daniel Bolya, 2020) | https://github.com/dbolya/tide | `cv/results/error_analysis_confusion_matrix.png` | Drop-in toolbox for computing $\Delta\text{AP}$ per error type directly from COCO-format prediction JSONs. |
| OPTIONAL | SAM 2 Official GitHub Repository (Meta AI Research, 2024) | https://github.com/facebookresearch/sam2 | `cv/results/video_analysis_storyboard.png` (contrast against per-frame video analysis) | Reference codebase for memory-conditioned video segmentation when scaling beyond per-frame dashcam analysis. |
| OPTIONAL | RDD2022 Hugging Face Dataset Mirror (`dronefreak/RDD2022`) | https://huggingface.co/datasets/dronefreak/RDD2022 | `cv/configs/rdd2022.yaml` (dataset acquisition reference) | Convenient Hugging Face distribution mirror for inspecting/fetching RDD2022 splits alongside local checksum verification. |

### Top 10 Viva Questions

1. **Why must evaluation use a very low confidence threshold (`conf=0.001`) when computing mAP with `pycocotools`?**
   mAP is the area under the Precision–Recall curve swept across *all* confidence thresholds. Setting a high threshold (e.g., 0.25 or 0.5) truncates the low-confidence tail of the curve, artificially suppressing recall and unfairly distorting comparisons between models with different calibration.
2. **What is the difference between mAP@0.50 and mAP@0.50:0.95?**
   mAP@0.50 counts a box as a true positive whenever $\text{IoU} \ge 0.50$ (forgiving rough localization). mAP@0.50:0.95 averages AP over 10 IoU thresholds from 0.50 to 0.95 in steps of 0.05, strongly rewarding tight, accurate bounding boxes.
3. **Why did we flag `pretrained_ref_yolo12s_rdd2022` (0.9809 mAP@50) as "reference only" in `experiments.csv`?**
   External Hugging Face weights trained on RDD2022 likely have train/val split overlap with our local evaluation split (data leakage). Reporting it as a sanity-check reference keeps our local controlled 5-epoch comparisons scientifically honest.
4. **How does TIDE complement a confusion matrix?**
   A confusion matrix shows *which* classes get swapped or missed at a fixed confidence threshold. TIDE quantifies *how much mAP* you would gain by fixing each of 6 specific error types (classification, localization, both, duplicate, background false positive, and missed ground truth).
5. **Why did we choose MobileSAM over full SAM in `backend/app/cv_pipeline/pipeline.py`?**
   Original SAM's ViT-H image encoder has ~632M parameters and is too heavy for real-time 4 GB VRAM inference alongside a detector and depth model. MobileSAM keeps SAM's lightweight mask decoder and distills the encoder into a ~5M-parameter TinyViT, cutting memory and latency dramatically while staying box-promptable.
6. **How would SAM 2 improve our video analysis pipeline (`video_analysis_storyboard.png`)?**
   Our current pipeline detects and segments frames independently. SAM 2 adds a streaming memory bank over past frames, enabling temporally consistent masks across consecutive dashcam frames and reducing per-frame flickering or double-counting.
7. **Why does `severity.py` compute `d_ring - d_mask` instead of raw depth values?**
   Depth Anything V2 outputs *relative inverse depth* (closer/higher surfaces = larger value; deeper depression = smaller value), not metric centimeters. Comparing the median inside the damage mask against a dilated surrounding road ring cancels camera tilt and scene scale, isolating actual depressions (`d_ring > d_mask`) while rejecting raised bumps or curbs.
8. **What happens in `compute_mask_ring_depth_score` if a damage mask covers the whole frame?**
   If the dilated external road ring has zero pixels (`ring.sum() == 0`), there is no reference road plane around the defect. The function safely falls back to normalized intra-mask depth spread (`std(depth[mask]) / spread * 2.0`), clipped to `[0, 1]`.
9. **What major change made Depth Anything V2 sharper and more reliable than V1?**
   V1 mixed real labeled data with noisy pseudo-labels from real unlabeled images. V2 trains a powerful DINOv2-G teacher *exclusively on high-precision synthetic data* and distills it onto 62M unlabeled real images, eliminating boundary blur and depth hallucinations on reflective/textured surfaces.
10. **How does the rule-based severity score work, and why include a `needs_manual_review` flag?**
    `severity.py` computes $S = 0.4 \cdot \text{AreaScore} + 0.3 \cdot \text{DepthScore} + 0.3 \cdot \text{ClassScore}$ with thresholds at `0.33` (Low/Medium) and `0.66` (Medium/High), and class priors (`D40=1.0`, `D20=0.8`, `D10=0.5`, `D00=0.4`). When mean detector confidence falls below `0.50`, `needs_manual_review=True` routes uncertain cases to human inspection rather than issuing false high-priority alerts.

---

## Step 2 (45 min): Object Detection Foundations

| Priority | Title & Authors/Year | Direct URL | Used In Repo | Viva Takeaway (1 line) |
| :--- | :--- | :--- | :--- | :--- |
| `MUST-READ` | Faster R-CNN: Towards Real-Time Object Detection with Region Proposal Networks — Ren et al., 2015 | https://arxiv.org/abs/1506.01497 | `runs/checkpoints/fasterrcnn_best.pt`, `cv/configs/best_detector_config.yaml` | Replaces Selective Search with an end-to-end Region Proposal Network (RPN) using anchor boxes over shared conv features. |
| `MUST-READ` | Feature Pyramid Networks for Object Detection (FPN) — Lin et al., 2016 | https://arxiv.org/abs/1612.03144 | `runs/checkpoints/fasterrcnn_best.pt`, `cv/results/test_results_rdd2022.csv` | Adds a top-down pathway with lateral connections so every pyramid level carries both high-level semantics and fine spatial detail for small cracks. |
| `MUST-READ` | Torchvision `fasterrcnn_resnet50_fpn_v2` — PyTorch Official Docs | https://pytorch.org/vision/stable/models/generated/torchvision.models.detection.fasterrcnn_resnet50_fpn_v2.html | `cv/configs/best_detector_config.yaml`, `cv/results/test_results_rdd2022.csv` | Exact API and COCO-pretrained weights used for our two-stage CNN baseline (43.27M params, 211.3 ms latency, 473.8 MB peak VRAM). |
| `MUST-READ` | MobileNetV2: Inverted Residuals and Linear Bottlenecks (introduces SSDLite) — Sandler et al., 2018 | https://arxiv.org/abs/1801.04381 | `runs/checkpoints/ssdlite320_best.pt`, `cv/results/test_results_rdd2022.csv` | Replaces standard SSD head convolutions with depthwise separable convolutions to slash parameters and compute for mobile/edge detection. |
| `MUST-READ` | Torchvision `ssdlite320_mobilenet_v3_large` — PyTorch Official Docs | https://pytorch.org/vision/stable/models/generated/torchvision.models.detection.ssdlite320_mobilenet_v3_large.html | `cv/configs/best_detector_config.yaml`, `cv/results/test_results_rdd2022.csv` | Exact API for our ultra-lightweight baseline (2.25M params, 30.4 MB VRAM, 49.7 ms latency, 0.0764 mAP@50 on 5-ep RDD2022). |
| `MUST-READ` | Focal Loss for Dense Object Detection (RetinaNet) — Lin et al., 2017 | https://arxiv.org/abs/1708.02002 | Explains imbalance handling in `cv/results/test_results_rdd2022.csv` | Down-weights easy background negatives via $(1-p_t)^\gamma$ so one-stage dense detectors are not overwhelmed by road-background anchors. |
| `MUST-READ` | Generalized Intersection over Union: A Metric and A Loss for Bounding Box Regression (GIoU) — Rezatofighi et al., 2019 | https://arxiv.org/abs/1902.09630 | Box-regression loss background for `cv/notebooks/setup.ipynb` | Fixes IoU's zero-gradient problem for non-overlapping boxes by penalizing empty area inside the smallest enclosing box. |
| `MUST-READ` | Distance-IoU Loss: Faster and Better Learning for Bounding Box Regression (DIoU & CIoU) — Zheng et al., 2019 | https://arxiv.org/abs/1911.08287 | Box-regression loss in `runs/checkpoints/yolo11s_ep5` | Adds normalized center-point distance (DIoU) and aspect-ratio consistency (CIoU) to IoU loss for faster convergence and tighter crack boxes. |
| `MUST-READ` | Microsoft COCO: Common Objects in Context — Lin et al., 2014 | https://arxiv.org/abs/1405.0312 | Pretraining & mAP metric standard in `cv/results/test_results_rdd2022.csv` | Defines the standard multi-threshold mAP@0.50:0.95 metric and provides the pretrained weights that all four Pithole detectors fine-tune from. |
| `SHOULD-READ` | Fast R-CNN — Girshick, 2015 | https://arxiv.org/abs/1504.08083 | Conceptual baseline for `runs/checkpoints/fasterrcnn_best.pt` | Shares one CNN feature map across proposals via RoI Pooling and replaces multi-stage SVMs with unified Softmax + box-regression loss. |
| `SHOULD-READ` | Benchmarking Detection Transfer Learning with Vision Transformers (source of FPNv2 recipe) — Li et al., 2021 | https://arxiv.org/abs/2111.11429 | `runs/checkpoints/fasterrcnn_best.pt`, `cv/configs/best_detector_config.yaml` | Modernized Faster R-CNN ResNet-50 FPN training/architecture recipe (FPNv2) adopted by Torchvision; explains our strongest 5-epoch local detector (0.3504 mAP@50). |
| `SHOULD-READ` | SSD: Single Shot MultiBox Detector — Liu et al., 2015 | https://arxiv.org/abs/1512.02325 | Conceptual ancestor of `runs/checkpoints/ssdlite320_best.pt` | Eliminates the proposal stage by predicting class scores and default-box offsets directly from multi-scale feature maps in a single pass. |
| `SHOULD-READ` | Soft-NMS — Improving Object Detection With One Line of Code — Bodla et al., 2017 | https://arxiv.org/abs/1704.04503 | Post-processing theory for `backend/app/cv_pipeline/pipeline.py` | Decays overlapping box scores smoothly by IoU instead of hard-deleting them, preventing missed adjacent potholes/cracks in dense damage clusters. |
| `OPTIONAL` | Rich Feature Hierarchies for Accurate Object Detection and Semantic Segmentation (R-CNN) — Girshick et al., 2013 | https://arxiv.org/abs/1311.2524 | Conceptual baseline for `runs/checkpoints/fasterrcnn_best.pt` | First CNN-based region detector (~2,000 Selective Search warps per image); proved deep features beat HOG/SIFT but took ~47 s/img. |

### Top 10 Viva Questions

1. **What is the core architectural difference between one-stage and two-stage detectors?**
   Two-stage detectors (Faster R-CNN) first generate sparse candidate regions via an RPN, then pool features and classify/refine each region in a second head—higher accuracy on hard small objects but slower. One-stage detectors (SSD, SSDLite, YOLO) predict classes and boxes densely in a single forward pass—faster and lower VRAM.
2. **Why did Faster R-CNN ResNet-50 FPNv2 beat YOLO11s and RT-DETR-L after only 5 local epochs on RDD2022?**
   In `cv/results/test_results_rdd2022.csv`, FPNv2 reached `0.3504` mAP@50 vs `0.1153` (YOLO11s) and `0.1351` (RT-DETR-L). Its RPN filters out most road background before classification, giving strong foreground recall and sample efficiency under short training schedules, at the cost of `211.3 ms` latency and `473.8 MB` peak VRAM.
3. **What problem does Feature Pyramid Network (FPN) solve for road-damage detection?**
   Shallow CNN layers preserve high spatial resolution (needed for thin D00/D10 cracks) but weak semantics, while deep layers carry strong semantics but coarse resolution. FPN fuses them via top-down upsampling and lateral connections so every pyramid level detects cracks across scales.
4. **How do anchor boxes work, and why are modern detectors moving away from them?**
   Anchors are predefined reference boxes at multiple scales and aspect ratios tiled over feature maps; the network predicts offsets relative to them. Anchor-free detectors avoid tuning dataset-specific anchor priors and reduce hyperparameter sensitivity—critical for elongated cracks (D00/D10) vs square potholes (D40).
5. **Explain NMS vs Soft-NMS and when hard NMS fails on road imagery.**
   Standard NMS keeps the highest-scoring box and discards any overlapping box whose IoU exceeds a threshold (e.g., 0.5–0.7). When two cracks or adjacent potholes overlap closely, hard NMS suppresses the valid neighbor; Soft-NMS decays the neighbor's confidence smoothly as a function of IoU instead.
6. **Why is IoU loss insufficient for bounding-box regression, and how do GIoU, DIoU, and CIoU improve it?**
   When predicted and ground-truth boxes do not overlap, $\text{IoU}=0$ and its gradient vanishes. GIoU adds a smallest-enclosing-box penalty for non-zero gradients; DIoU adds normalized center-point distance for faster convergence; CIoU further adds an aspect-ratio consistency term.
7. **Why does Focal Loss matter for dense single-stage detectors?**
   Dense detectors evaluate thousands of background locations per image for only a few damage boxes. Focal Loss multiplies cross-entropy by $(1 - p_t)^\gamma$, down-weighting easy background negatives so gradients focus on hard, ambiguous cracks and potholes.
8. **How is COCO mAP@50:95 different from mAP@50?**
   mAP@50 counts a prediction as correct if $\text{IoU} \ge 0.50$. COCO mAP@50:95 averages AP across 10 IoU thresholds from `0.50` to `0.95` in steps of `0.05`, heavily rewarding tight localization—which explains why every detector's mAP@50:95 is much lower than its mAP@50 in `cv/results/test_results_rdd2022.csv`.
9. **What makes SSDLite320 MobileNetV3-Large much smaller and lower-VRAM than standard SSD?**
   SSDLite replaces standard dense convolutions in the prediction head with depthwise separable convolutions, and pairs with an inverted-residual MobileNetV3 backbone. On RDD2022 it uses just `2.25M` parameters and `30.4 MB` peak VRAM—ideal as a lightweight baseline, though weak on small D40 potholes (`0.0006` AP).
10. **Why does `best_detector_config.yaml` use different optimal confidence thresholds per model (e.g., 0.05 for YOLO11s vs 0.80 for Faster R-CNN FPNv2)?**
    Different loss functions and training maturity produce very different score calibrations. After 5 epochs, YOLO11s outputs lower-confidence probabilities (best F1 at `0.05`), while Faster R-CNN's RPN+Softmax pipeline produces sharper high-confidence scores (best F1 at `0.80`).

---

## Step 3 (40 min): YOLO Lineage

| Priority | Title & Authors/Year | Direct URL | Used In Repo | Viva Takeaway (1 line) |
| :--- | :--- | :--- | :--- | :--- |
| `MUST-READ` | You Only Look Once: Unified, Real-Time Object Detection (YOLOv1) — Redmon et al., 2015 | https://arxiv.org/abs/1506.02640 | Foundational paradigm for `backend/app/cv_pipeline/pipeline.py` | Reframed object detection as a single $S \times S$ grid regression problem predicting boxes and class probabilities end-to-end in real time. |
| `MUST-READ` | YOLOv3: An Incremental Improvement — Redmon & Farhadi, 2018 | https://arxiv.org/abs/1804.02767 | Historical lineage of `runs/weights/yolo11s.pt` | Introduced Darknet-53, FPN-style predictions at 3 spatial scales (better small objects), and independent logistic classifiers per class. |
| `MUST-READ` | YOLOv11: An Overview of the Key Architectural Enhancements — Khanam & Hussain, 2024 | https://arxiv.org/abs/2410.17725 | `runs/weights/yolo11s.pt`, `cv/configs/best_detector_config.yaml` | Details YOLO11's C3k2 blocks, SPPF, and C2PSA (parallel spatial attention) that deliver stronger feature extraction with fewer parameters than YOLOv8. |
| `MUST-READ` | YOLOv12: Attention-Centric Real-Time Object Detectors — Tian et al., 2025 | https://arxiv.org/abs/2502.12524 | `runs/weights/yolo12s_RDD2022_best.pt`, `cv/configs/best_detector_config.yaml` | Shifts YOLO toward an attention-centric design (Area Attention + R-ELAN) while maintaining real-time CNN-like latency; powers our pretrained RDD2022 HF checkpoint. |
| `MUST-READ` | Ultralytics YOLO11 Official Documentation | https://docs.ultralytics.com/models/yolo11 | `backend/app/cv_pipeline/pipeline.py`, `runs/exports/yolo11s_ep5_fp32.onnx` | Official spec and CLI/Python API for our recommended 4 GB VRAM backend detector (`9.43M` params, `34.2 ms` latency, `87.2 MB` peak VRAM). |
| `MUST-READ` | Ultralytics Main GitHub Repository | https://github.com/ultralytics/ultralytics | `backend/app/cv_pipeline/pipeline.py`, `cv/notebooks/setup.ipynb` | Unified Python codebase powering YOLO11, YOLO12, RT-DETR, MobileSAM, and ONNX export inside Pithole. |
| `SHOULD-READ` | YOLO9000: Better, Faster, Stronger (YOLOv2) — Redmon & Farhadi, 2016 | https://arxiv.org/abs/1612.08242 | Historical lineage of `runs/weights/yolo11s.pt` | Added batch normalization, k-means anchor boxes, dimension clusters, and multi-scale training for major accuracy and speed gains. |
| `SHOULD-READ` | YOLOv4: Optimal Speed and Accuracy of Object Detection — Bochkovskiy et al., 2020 | https://arxiv.org/abs/2004.10934 | Training recipe lineage (Mosaic, CIoU) for `runs/checkpoints/yolo11s_ep5` | Systematized "bag-of-freebies" (Mosaic augmentation, CIoU loss) and "bag-of-specials" (CSPDarknet53, PANet neck, Mish) for single-GPU training. |
| `SHOULD-READ` | YOLOv10: Real-Time End-to-End Object Detection — Wang et al., 2024 | https://arxiv.org/abs/2405.14458 | NMS-free contrast with YOLO11s & RT-DETR-L | Introduced consistent dual label assignments (one-to-many + one-to-one) to eliminate NMS post-processing latency at inference. |
| `SHOULD-READ` | Ultralytics YOLOv8 Official Documentation | https://docs.ultralytics.com/models/yolov8 | Ecosystem baseline superseded by YOLO11s | Anchor-free decoupled-head CNN baseline in the unified `ultralytics` package (no standalone peer-reviewed paper; docs serve as primary spec). |
| `SHOULD-READ` | Ultralytics YOLO12 Official Documentation | https://docs.ultralytics.com/models/yolo12 | `runs/weights/yolo12s_RDD2022_best.pt` | Official integration guide, FlashAttention notes, and deployment details for YOLO12 variants under the `ultralytics` API. |
| `OPTIONAL` | YOLOv7: Trainable bag-of-freebies sets new state-of-the-art for real-time object detectors — Wang et al., 2022 | https://arxiv.org/abs/2207.02696 | Comparative YOLO lineage for literature review | Introduced E-ELAN layer aggregation and planned re-parameterized convolutions, pushing accuracy without extra inference cost. |
| `OPTIONAL` | YOLOv9: Learning What You Want to Learn Using Programmable Gradient Information — Wang et al., 2024 | https://arxiv.org/abs/2402.13616 | Comparative YOLO lineage for literature review | Proposed Programmable Gradient Information (PGI) and GELAN to preserve information through deep layers during backpropagation. |
| `OPTIONAL` | Ultralytics YOLOv5 Official Repository | https://github.com/ultralytics/yolov5 | Historical baseline & PyTorch ecosystem | Popularized PyTorch-native YAML model scaling, auto-anchor, Mosaic dataloaders, and streamlined export pipelines across industry. |

### Top 10 Viva Questions

1. **Why do YOLOv5, YOLOv8, and YOLO11 have no standalone conference paper like YOLOv1–v4 or YOLOv12?**
   They were released directly as open-source engineering frameworks by Ultralytics with GitHub repositories and official documentation as their primary specifications (though community overview papers such as `arXiv:2410.17725` summarize YOLO11's architectural changes).
2. **What are the key architectural upgrades in YOLO11s compared to YOLOv8s?**
   YOLO11 replaces `C2f` with `C3k2` (smaller-kernel cross-stage partial blocks for better efficiency) and adds `C2PSA` (Cross-Stage Partial with Parallel Spatial Attention) after `SPPF` to emphasize spatially important regions like thin road cracks while using fewer parameters (`9.43M` for `yolo11s`).
3. **Why did we recommend YOLO11s for the 4 GB VRAM FastAPI backend instead of Faster R-CNN FPNv2?**
   In `cv/results/test_results_rdd2022.csv`, YOLO11s achieves the lowest latency (`34.2 ms`) and only `87.2 MB` peak VRAM (vs `211.3 ms` and `473.8 MB` for FPNv2), leaving plenty of headroom inside 4 GB VRAM to co-host MobileSAM and Depth Anything V2 in `backend/app/cv_pipeline/pipeline.py`.
4. **What does "Bag of Freebies" vs "Bag of Specials" mean (introduced in YOLOv4)?**
   Bag of Freebies improves accuracy by changing only the training strategy (Mosaic, label smoothing, CIoU loss) with zero extra inference cost. Bag of Specials adds lightweight architectural modules (PANet, SPP/SPPF, attention) that modestly increase inference cost for disproportionate accuracy gains.
5. **How did YOLOv10 remove NMS during inference?**
   It uses consistent dual label assignments during training: a one-to-many head provides rich supervisory signals like classic YOLO, while a one-to-one head learns to emit a single box per object. At inference time only the one-to-one head runs, eliminating NMS latency.
6. **What makes YOLOv12 different from previous pure-CNN YOLO models?**
   YOLOv12 is attention-centric: it introduces Area Attention (partitioning feature maps into horizontal/vertical segments to cut self-attention complexity) and R-ELAN (Residual ELAN) to keep real-time speed while modeling longer-range context—useful for spanning road cracks.
7. **Why do YOLO models perform multi-scale prediction (e.g., P3, P4, P5 strides 8, 16, 32)?**
   Stride-8 feature maps (`80x80` for a `640` input) retain fine detail for small potholes (D40) and narrow cracks, while stride-16 and stride-32 capture medium and large alligator-crack regions (D20) with wider receptive fields.
8. **What is the role of Mosaic data augmentation in YOLO training on RDD2022?**
   Mosaic stitches four random training images into one canvas, increasing object scale variation, exposing the model to diverse road textures/lighting in a single batch, and improving detection of smaller, partially visible road defects.
9. **How does the unified `ultralytics` pipeline benefit Pithole's engineering and ONNX deployment?**
   Both `YOLO` and `RTDETR` (plus `SAM`) share consistent `.train()`, `.val()`, `.predict()`, and `.export(format="onnx")` interfaces, allowing reproducible benchmarking across `yolo11s_ep5_fp32.onnx` / `yolo11s_ep5_int8.onnx` and seamless backend swaps.
10. **What is a key limitation of YOLOv1's original $S \times S$ grid design that later versions solved?**
    Each grid cell in YOLOv1 could only predict a fixed number of boxes and one class label, causing severe localization errors and missed detections for small or tightly clustered objects. Multi-scale heads, anchor/anchor-free assignment, and decoupled heads resolved this.

---

## Step 4 (35 min): Transformer Detectors

| Priority | Title & Authors/Year | Direct URL | Used In Repo | Viva Takeaway (1 line) |
| :--- | :--- | :--- | :--- | :--- |
| `MUST-READ` | Attention Is All You Need — Vaswani et al., 2017 | https://arxiv.org/abs/1706.03762 | Foundation for `rtdetr-l`, MobileSAM, and Depth Anything V2 | Introduced scaled dot-product multi-head self-attention without recurrence or convolutions, enabling global context modeling across tokens. |
| `MUST-READ` | An Image is Worth 16x16 Words: Transformers for Image Recognition at Scale (ViT) — Dosovitskiy et al., 2020 | https://arxiv.org/abs/2010.11929 | Theoretical basis for `cv/results/cnn_vs_vit_comparison.png` | Splits images into $16 \times 16$ patches treated as sequence tokens; proves global attention rivals CNNs when given sufficient data/pretraining. |
| `MUST-READ` | End-to-End Object Detection with Transformers (DETR) — Carion et al., 2020 | https://arxiv.org/abs/2005.12872 | Direct ancestor of `runs/weights/rtdetr-l.pt` | Reformulates detection as direct set prediction with learned object queries and Hungarian bipartite matching—removing anchors and NMS. |
| `MUST-READ` | Deformable DETR: Deformable Transformers for End-to-End Object Detection — Zhu et al., 2020 | https://arxiv.org/abs/2010.04159 | Deformable attention used inside `runs/weights/rtdetr-l.pt` | Attends only to a small set of learned sampling points around reference boxes across multi-scale maps, yielding ~10× faster convergence and better small-object AP. |
| `MUST-READ` | DETRs Beat YOLOs on Real-time Object Detection (RT-DETR) — Lv et al., 2023 | https://arxiv.org/abs/2304.08069 | `runs/weights/rtdetr-l.pt`, `cv/results/test_results_rdd2022.csv` | Introduces an efficient hybrid encoder (intra-scale AIFI + cross-scale CCFM) and IoU-aware query selection for real-time, NMS-free detection. |
| `MUST-READ` | Ultralytics RT-DETR Official Documentation | https://docs.ultralytics.com/models/rtdetr | `cv/configs/best_detector_config.yaml`, `cv/results/test_results_rdd2022.csv` | Exact API used to train and evaluate Pithole's Transformer detector (`32.81M` params, `82.0 ms` latency, `212.1 MB` VRAM, `0.1351` mAP@50, `0.0637` mAP@50:95). |
| `SHOULD-READ` | Swin Transformer: Hierarchical Vision Transformer using Shifted Windows — Liu et al., 2021 | https://arxiv.org/abs/2103.14030 | Context for hierarchical vision backbones | Restricts self-attention to shifted local windows for linear complexity in image size, making Transformer backbones practical for dense detection. |
| `SHOULD-READ` | DN-DETR: Accelerate DETR Training by Introducing Query DeNoising — Li et al., 2022 | https://arxiv.org/abs/2203.01305 | Denoising training lineage used in RT-DETR | Feeds noised ground-truth boxes to the decoder to bypass early Hungarian matching instability and dramatically speed up training. |
| `SHOULD-READ` | DINO: DETR with Improved DeNoising Anchor Boxes for End-to-End Object Detection — Zhang et al., 2022 | https://arxiv.org/abs/2203.03605 | High-accuracy DETR benchmark lineage | Adds contrastive denoising (positive + negative samples), mixed query selection, and look-forward-twice box refinement. |
| `SHOULD-READ` | RT-DETRv2: Improved Baseline with Bag-of-Freebies for Real-Time Detection Transformer — Lv et al., 2024 | https://arxiv.org/abs/2407.17140 | Future-work upgrade path beyond `rtdetr-l` | Adds selective multi-scale sampling, optional discrete sampling (for easier deployment without `grid_sample`), and dynamic augmentation without extra latency. |
| `SHOULD-READ` | RT-DETR Official GitHub Repository | https://github.com/lyuwenyu/RT-DETR | Upstream reference for `runs/weights/rtdetr-l.pt` | Official PyTorch and PaddlePaddle implementation containing model configs, pretraining recipes, and TensorRT/ONNX export tools. |
| `OPTIONAL` | Conditional DETR for Fast Training Convergence — Meng et al., 2021 | https://arxiv.org/abs/2108.06152 | DETR convergence lineage | Conditions decoder cross-attention on explicit 2D reference coordinates to narrow spatial search and speed up convergence. |
| `OPTIONAL` | DAB-DETR: Dynamic Anchor Boxes are Better Queries for DETR — Liu et al., 2022 | https://arxiv.org/abs/2201.12329 | Query-formulation lineage for DINO / RT-DETR | Formulates decoder queries directly as 4D dynamic anchor boxes $(x, y, w, h)$ updated layer-by-layer for explicit width/height priors. |

### Top 10 Viva Questions

1. **How does DETR eliminate both anchor boxes and Non-Maximum Suppression (NMS)?**
   DETR treats detection as a direct set-prediction problem using a fixed set of learned object queries (e.g., 300). During training, Hungarian bipartite matching assigns each ground-truth object to at most one unique query, teaching the model not to emit duplicate boxes for the same damage instance.
2. **Why does original DETR converge so slowly compared to CNN detectors?**
   Two reasons: dense global cross-attention over high-resolution feature maps has quadratic complexity and starts unfocused, and discrete Hungarian matching assignments fluctuate early in training. Deformable attention and query denoising (DN-DETR / DINO / RT-DETR) solve both.
3. **What is the core innovation of Deformable DETR?**
   Instead of attending to every pixel in a feature map, each query predicts a small, fixed number of 2D sampling offsets and attention weights around a reference point across multiple pyramid scales—reducing compute drastically and enabling multi-scale features for small defects.
4. **Explain the two main components of RT-DETR's Efficient Hybrid Encoder.**
   First, **AIFI** (Attention-based Intra-scale Feature Interaction) applies self-attention only to the deepest, highest-semantic feature map (`S5`) where token count is small. Second, **CCFM** (CNN-based Cross-scale Feature Fusion) uses lightweight convolutions to fuse `S3`, `S4`, and `S5`, avoiding expensive multi-scale encoder self-attention.
5. **What is IoU-aware (uncertainty-minimal) query selection in RT-DETR?**
   Instead of selecting initial decoder queries purely by classification score (which can pick poorly localized features), RT-DETR trains the encoder to minimize the discrepancy between classification confidence and predicted box IoU, initializing queries with higher localization quality.
6. **Compare RT-DETR-L vs YOLO11s in Pithole's 5-epoch RDD2022 results.**
   In `cv/results/test_results_rdd2022.csv`, RT-DETR-L beat YOLO11s in accuracy (`0.1351` vs `0.1153` mAP@50; `0.0637` vs `0.032` mAP@50:95; `0.2249` vs `0.1692` F1) thanks to stronger global context—especially on D00 cracks (`0.2736` vs `0.0807` AP). However, RT-DETR-L is larger (`32.81M` vs `9.43M` params), slower (`82.0 ms` vs `34.2 ms`), and uses more VRAM (`212.1 MB` vs `87.2 MB`).
7. **Why do Transformers lack the spatial inductive bias of CNNs, and how does that affect training on RDD2022?**
   CNNs hardcode locality and translation equivariance via sliding kernels, so they learn effectively from small/short datasets. Transformers must learn spatial relationships from scratch via attention and positional encodings, making them more data-hungry and reliant on strong COCO pretraining when fine-tuned for only 5 epochs.
8. **How does DN-DETR / DINO's query denoising stabilize training?**
   During training, ground-truth boxes with controlled coordinate/label noise are fed directly into the decoder alongside normal matching queries, with an auxiliary loss asking the decoder to reconstruct the clean box. Attention masking prevents leakage to matching queries, removing early matching chaos.
9. **What deployment bottleneck does RT-DETRv2 address with its optional discrete sampling operator?**
   Deformable attention traditionally relies on bilinear `grid_sample`, which has poor optimization or operator support on some edge accelerators and inference runtimes. RT-DETRv2 replaces it with a hardware-friendly discrete sampling option while keeping accuracy competitive.
10. **When would you choose RT-DETR-L over YOLO11s in a real-world road-inspection deployment?**
    Choose RT-DETR-L when running on a stronger server GPU with higher latency budgets where NMS-free outputs and global context improve precision on long, continuous longitudinal cracks (D00). Choose YOLO11s when targeting a tight 4 GB VRAM budget shared with segmentation (MobileSAM) and depth estimation (Depth Anything V2).

---

## Step 5 (25 min): Backbones & Transfer Learning

| Priority | Title & Authors/Year | Direct URL | Used In Repo | Viva Takeaway (1 line) |
| :--- | :--- | :--- | :--- | :--- |
| MUST-READ | Deep Residual Learning for Image Recognition (He et al., CVPR 2016) | https://arxiv.org/abs/1512.03385 | `cv/results/experiments.csv` (`fasterrcnn_resnet50_fpn_v2`), `cv/configs/best_detector_config.yaml` | Skip connections solve the degradation problem by letting layers learn residuals $F(x) = H(x) - x$, enabling stable deep feature extractors like ResNet-50. |
| MUST-READ | MobileNetV2: Inverted Residuals and Linear Bottlenecks (Sandler et al., CVPR 2018) | https://arxiv.org/abs/1801.04381 | `cv/results/experiments.csv` (mobile backbone lineage for `ssdlite320_mobilenet_v3_large`) | Inverted residuals expand channels before depthwise convolution and project back to a linear bottleneck to preserve low-dimensional manifolds cheaply. |
| MUST-READ | Searching for MobileNetV3 (Howard et al., ICCV 2019) | https://arxiv.org/abs/1905.02244 | `cv/results/experiments.csv` (`ssdlite320_mobilenet_v3_large`), `cv/configs/best_detector_config.yaml` | Hardware-aware NAS plus squeeze-and-excitation and h-swish cut mobile latency and parameters down to 2.25M in our SSDLite320 baseline. |
| MUST-READ | CSPNet: A New Backbone that can Enhance Learning Capability of CNN (Wang et al., CVPRW 2020) | https://arxiv.org/abs/1911.11929 | `cv/results/experiments.csv` (`yolo11s`, `yolo12s_rdd2022_hf`), `backend/app/cv_pipeline/pipeline.py` | Splitting feature maps across a cross-stage partial path removes duplicate gradient information, boosting accuracy per FLOP inside modern YOLO backbones. |
| MUST-READ | DINOv2: Learning Robust Visual Features without Supervision (Oquab et al., 2023) | https://arxiv.org/abs/2304.07193 | `backend/app/cv_pipeline/pipeline.py` (DINOv2 ViT encoder inside Depth Anything V2) | Self-supervised ViT pretraining on 142M curated images produces dense geometric features that transfer zero-shot to monocular depth estimation. |
| MUST-READ | ImageNet: A Large-Scale Hierarchical Image Database (Deng et al., CVPR 2009) | https://ieeexplore.ieee.org/abstract/document/5206848/ | `cv/results/experiments.csv` (backbone pretraining prior to COCO detection pretraining) | Standard hierarchical visual benchmark whose 1,000-class pretraining initializes general edge, texture, and shape filters across vision backbones. |
| MUST-READ | How Transferable Are Features in Deep Neural Networks? (Yosinski et al., NeurIPS 2014) | https://arxiv.org/abs/1411.1792 | `cv/results/experiments.csv` (`abl_yolo11s_scratch` vs `yolo11s_ep5`) | Early CNN layers learn universal Gabor-like features while deeper layers specialize, explaining why `pretrained=False` collapsed to 0.0037 mAP@50 in 5 epochs. |
| SHOULD-READ | DINOv2 Official GitHub Repository (Meta AI Research, 2023) | https://github.com/facebookresearch/dinov2 | `backend/app/cv_pipeline/pipeline.py` (Depth Anything V2 backbone reference) | Official PyTorch implementation and model cards for DINOv2 ViT-S/B/L/G encoders reused by Depth Anything V2. |
| SHOULD-READ | MobileNets: Efficient Convolutional Neural Networks for Mobile Vision Applications (Howard et al., 2017) | https://arxiv.org/abs/1704.04861 | `cv/results/experiments.csv` (foundational depthwise separable conv used in `ssdlite320_mobilenet_v3_large`) | Factorizing standard convolution into depthwise + pointwise layers cuts compute roughly 8–9x, making on-device and 4 GB GPU detection viable. |
| SHOULD-READ | A Survey on Transfer Learning (Pan & Yang, IEEE TKDE 2010) | https://ieeexplore.ieee.org/document/5288526/ | `cv/results/experiments.csv` (COCO → RDD2022 fine-tuning methodology) | Formal taxonomy separating inductive, transductive, and unsupervised transfer learning, defining the domain/task shift from COCO objects to road damage. |
| SHOULD-READ | Rethinking ImageNet Pre-training (He, Girshick & Dollár, ICCV 2019) | https://arxiv.org/abs/1811.08883 | `cv/results/experiments.csv` (`abl_yolo11s_scratch` ablation discussion) | Training from scratch can match ImageNet pretraining on large datasets with long schedules, but pretraining gives a massive speed boost under short 5-epoch budgets. |
| SHOULD-READ | TorchVision `models` Official Documentation (PyTorch) | https://pytorch.org/vision/stable/models.html | `cv/results/experiments.csv` (`fasterrcnn_resnet50_fpn_v2`, `ssdlite320_mobilenet_v3_large`) | Documents pretrained weight enums, native input transforms, and default anchor/resize pipelines used by our torchvision detector baselines. |
| OPTIONAL | Do Better ImageNet Models Transfer Better? (Kornblith, Shlens & Le, CVPR 2019) | https://arxiv.org/abs/1805.08974 | `cv/results/experiments.csv` (comparing backbone families across detectors) | Higher ImageNet accuracy strongly correlates with transfer performance across fine-grained targets, though regularization choices matter when fine-tuning. |

### Top 10 Viva Questions

1. **Why did `yolo11s` trained from scratch (`abl_yolo11s_scratch`) get 0.0037 mAP@50 while COCO-pretrained `yolo11s_ep5` got 0.0848?**
   With only 5 epochs on RDD2022, random weights cannot learn low-level edge, crack-texture, and multi-scale localization filters from scratch. Transfer learning reuses pre-learned generic visual features (Yosinski et al., 2014) so early epochs immediately adapt to `D00`/`D10`/`D20`/`D40`.
2. **Doesn't He et al. (2019) say ImageNet pretraining isn't always necessary?**
   Yes, *Rethinking ImageNet Pre-training* showed scratch models can catch up given large datasets and very long schedules (2–3x more iterations) with proper normalization. Under our compute-constrained 5-epoch local RTX 3050 benchmark, pretraining dominates both convergence speed and final mAP.
3. **What problem did ResNet solve, and why is it still used in `fasterrcnn_resnet50_fpn_v2`?**
   ResNet solved the optimization degradation problem—where deeper plain networks have *higher training error*—using identity skip connections $y = F(x) + x$ that let gradients flow unimpeded. Combined with FPNv2, ResNet-50 provides rich, high-resolution multi-scale pyramids (0.3013 mAP@50 at 5 epochs, our strongest local model).
4. **How do depthwise separable convolutions make MobileNetV3/SSDLite320 so small?**
   Instead of one dense $K \times K \times C_{in} \times C_{out}$ conv, depthwise separable conv splits filtering into a per-channel $K \times K$ spatial conv plus a $1 \times 1$ pointwise channel mixer, reducing FLOPs by roughly $1/C_{out} + 1/K^2$ ($\approx 8\text{–}9\times$ for $3 \times 3$).
5. **What changed between MobileNetV2 and MobileNetV3?**
   MobileNetV2 introduced inverted residuals (expand → depthwise → linear project) with ReLU6. MobileNetV3 added hardware-aware Neural Architecture Search (NAS), Squeeze-and-Excitation channel attention, and the `h-swish` activation to trim redundant early/late layers.
6. **Why does CSPNet help YOLO backbones achieve a better speed–accuracy tradeoff?**
   CSPNet splits the input feature map of each stage into two branches: one passes through dense/residual bottleneck layers while the other bypasses them directly to concatenation. This reduces repeated gradient computation across layers, lowering memory/FLOPs while preserving gradient diversity.
7. **Why is DINOv2 important in this project if our detector is YOLO11s?**
   Depth Anything V2 uses a DINOv2 ViT encoder as its backbone. Because DINOv2 is pretrained with self-supervised learning on 142M curated images, its patch tokens encode strong geometric and surface cues that generalize zero-shot to road scenes without retraining.
8. **Why does `fasterrcnn_resnet50_fpn_v2` beat `yolo11s` at 5 epochs on `experiments.csv`, yet we deploy `yolo11s` on the 4 GB backend?**
   Two-stage Faster R-CNN with ResNet-50-FPNv2 converges faster in short budgets (0.3013 vs 0.0848 mAP@50), but weighs 494 MB, consumes 477.7 MB VRAM, and takes 209.7 ms per image. `yolo11s` is 18.3 MB, uses 87.2 MB VRAM, and runs in 34.6 ms (~6x faster), fitting comfortably alongside MobileSAM and Depth Anything V2 on 4 GB VRAM.
9. **What is the difference between freezing the backbone and full fine-tuning?**
   Freezing locks early backbone weights so only the neck/head adapt (fast, low risk of catastrophic forgetting on tiny datasets). Full fine-tuning updates all weights with a smaller learning rate so the backbone adapts to road-surface textures and low-contrast asphalt cracks.
10. **What domain gap exists between ImageNet/COCO pretraining and RDD2022?**
    ImageNet/COCO focus on centered, discrete everyday objects (cars, dogs, chairs) with distinct boundaries. RDD2022 features thin, elongated, low-contrast surface defects (`D00`/`D10` cracks) on textured asphalt under harsh shadows, glare, and dashcam perspective distortion.

---

## Step 6 (30 min): Training Techniques Actually Used

| Priority | Title & Authors/Year | Direct URL | Used In Repo | Viva Takeaway (1 line) |
| :--- | :--- | :--- | :--- | :--- |
| MUST-READ | YOLOv4: Optimal Speed and Accuracy of Object Detection (Bochkovskiy, Wang & Liao, 2020) | https://arxiv.org/abs/2004.10934 | `cv/results/experiments.csv` (`yolo11s_ep5` vs `abl_yolo11s_no_aug`) | Introduced Mosaic augmentation (stitching 4 images), forcing smaller-scale context learning and reducing the need for large mini-batches. |
| MUST-READ | Mixed Precision Training (Micikevicius et al., ICLR 2018) | https://arxiv.org/abs/1710.03740 | `cv/results/experiments.csv` (4 GB RTX 3050 training runs) | Combines FP16 compute with FP32 master weights and dynamic loss scaling to cut VRAM nearly in half and speed up Tensor Core throughput without hurting convergence. |
| MUST-READ | PyTorch Automatic Mixed Precision (`torch.amp`) Official Docs | https://pytorch.org/docs/stable/amp.html | `cv/notebooks/setup.ipynb`, `backend/app/cv_pipeline/pipeline.py` (VRAM-safe inference/training) | Documents `torch.amp.autocast` and `GradScaler`, which keep numerically sensitive ops (softmax, reductions) in FP32 automatically. |
| MUST-READ | SGDR: Stochastic Gradient Descent with Warm Restarts (Loshchilov & Hutter, ICLR 2017) | https://arxiv.org/abs/1608.03983 | `cv/results/experiments.csv` (`abl_yolo11s_res512` with `cos_lr=True`) | Decays the learning rate along a cosine curve so updates explore broadly early and settle smoothly into flatter minima near the end of training. |
| MUST-READ | Decoupled Weight Decay Regularization / AdamW (Loshchilov & Hutter, ICLR 2019) | https://arxiv.org/abs/1711.05101 | `cv/results/experiments.csv` (Ultralytics / transformer detector optimization) | Decouples weight decay from the adaptive gradient moment update, improving generalization over standard L2 regularization in Adam. |
| MUST-READ | Focal Loss for Dense Object Detection (Lin et al., ICCV 2017) | https://arxiv.org/abs/1708.02002 | `cv/configs/rdd2022.yaml` (severe foreground–background and `D40` class imbalance) | Down-weights easy background examples by $(1 - p_t)^\gamma$ so gradients concentrate on hard, rare damage instances like small potholes (`D40`). |
| MUST-READ | Ultralytics Train Mode Documentation | https://docs.ultralytics.com/modes/train/ | `cv/results/experiments.csv` (`yolo11s_ep5`, `abl_yolo11s_*`, `rtdetr_l_ep5`) | Exact definitions of defaults used in our runs: `amp`, `mosaic`, `close_mosaic`, `cos_lr`, `optimizer`, `patience`, and Model EMA. |
| SHOULD-READ | CutMix: Regularization Strategy to Train Strong Classifiers with Localizable Features (Yun et al., ICCV 2019) | https://arxiv.org/abs/1905.04899 | `cv/results/experiments.csv` (Ultralytics default augmentation pipeline) | Pastes rectangular patches from one training image onto another and mixes labels proportionally, discouraging over-reliance on single local cues. |
| SHOULD-READ | Albumentations: Fast and Flexible Image Augmentations (Buslaev et al., Information 2020) | https://arxiv.org/abs/1809.06839 | `cv/configs/preprocessing.yaml`, `cv/notebooks/setup.ipynb` | High-throughput augmentation library that applies synchronized geometric and photometric transforms consistently to images and bounding boxes. |
| SHOULD-READ | Acceleration of Stochastic Approximation by Averaging (Polyak & Juditsky, SIAM J. Control Optim. 1992) | https://doi.org/10.1137/0330046 *(paywalled/HTTP 403 bot check — Polyak & Juditsky, SIAM J. Control Optim. 1992)* | `cv/results/experiments.csv` (Model EMA in Ultralytics YOLO runs) | Theoretical basis for Model EMA: averaging iterate weights smooths SGD noise and finds wider, better-generalizing minima at zero inference cost. |
| SHOULD-READ | PyTorch `WeightedRandomSampler` Official Docs | https://pytorch.org/docs/stable/data.html#torch.utils.data.WeightedRandomSampler | `cv/notebooks/setup.ipynb` (class-imbalance mitigation strategy) | Samples minority-class images more frequently per epoch via inverse-frequency weights without duplicating files on disk. |
| OPTIONAL | Albumentations Official Documentation | https://albumentations.ai/docs/ | `cv/notebooks/setup.ipynb` | API reference for bounding-box-safe transforms (`BboxParams` in YOLO/COCO format) and pipeline composition. |
| OPTIONAL | PyTorch `CosineAnnealingLR` Official Docs | https://pytorch.org/docs/stable/generated/torch.optim.lr_scheduler.CosineAnnealingLR.html | `cv/results/experiments.csv` (`abl_yolo11s_res512`) | Exact PyTorch scheduler API implementing $\eta_t = \eta_{\min} + \frac{1}{2}(\eta_{\max}-\eta_{\min})(1 + \cos(\pi t/T_{\max}))$. |
| OPTIONAL | PyTorch `AdamW` Official Docs | https://pytorch.org/docs/stable/generated/torch.optim.AdamW.html | `cv/notebooks/setup.ipynb` | Reference implementation for AdamW hyperparameters (`lr`, `betas`, `eps`, `weight_decay`). |

### Top 10 Viva Questions

1. **Why did `abl_yolo11s_no_aug` (0.0992 mAP@50) slightly beat `yolo11s_ep5` (0.0848 mAP@50) in our 5-epoch ablation?**
   Heavy online augmentations like Mosaic and random affine/color shifts create a harder training distribution that improves *long-run* generalization (100+ epochs) but slows early convergence. In just 5 epochs, disabling augmentation lets the detector fit clean canonical road views faster.
2. **What is Mosaic augmentation, and why do YOLO trainers disable it in the final epochs (`close_mosaic`)?**
   Mosaic stitches 4 resized images into one grid, simulating varied scales and crowded contexts. Disabling it in the last ~10 epochs lets the detector fine-tune its box regression and score calibration on natural, un-stitched aspect ratios matching test time.
3. **Why does Albumentations require bounding-box format parameters (`BboxParams`)?**
   Geometric transforms (flip, crop, rotate, resize) move pixels. Without `BboxParams`, bounding boxes go out of sync with the image, silently corrupting ground-truth labels; Albumentations also clips or drops boxes that fall below `min_visibility`.
4. **How does PyTorch AMP save VRAM without causing gradient underflow?**
   `autocast` runs matrix multiplies and convolutions in FP16 (half the activation memory) while keeping numerically sensitive ops (losses, reductions) in FP32. `GradScaler` multiplies the loss by a large dynamic scale factor before `.backward()` so tiny FP16 gradients don't underflow to zero, then unscales before `optimizer.step()`.
5. **Why is `cos_lr=True` (Cosine Annealing) preferred over a fixed learning rate or coarse step decay?**
   Cosine decay smoothly lowers the learning rate without sudden gradient-distribution shocks, keeping early updates large enough to escape sharp minima and shrinking late updates so weights settle cleanly into flatter optima.
6. **What bug in standard Adam+L2 does AdamW fix?**
   In standard Adam, L2 penalty is added to the loss and then divided by the adaptive second-moment denominator $\sqrt{\hat{v}_t}$, meaning weights with large historical gradients get *less* regularization. AdamW applies weight decay directly to the weights outside the adaptive step.
7. **What is Model EMA (Exponential Moving Average) and does it slow down inference?**
   EMA maintains a shadow copy of weights $\theta_{\text{EMA}} \leftarrow d\,\theta_{\text{EMA}} + (1 - d)\,\theta$ (with decay $d \approx 0.9999$). Only the smoothed shadow weights are exported at inference time, so latency and VRAM overhead are zero.
8. **How does Focal Loss handle RDD2022 imbalance better than vanilla Cross-Entropy?**
   Dense detectors evaluate tens of thousands of background anchors/queries per image. Focal Loss multiplies BCE by $(1 - p_t)^\gamma$: well-classified background cells ($p_t \approx 0.99$) get near-zero gradient, freeing capacity for rare or hard `D40` potholes and faint `D10` transverse cracks.
9. **Compare `WeightedRandomSampler` vs loss reweighting for handling rare classes like `D40`.**
   `WeightedRandomSampler` changes *how often* minority images enter mini-batches (reducing gradient variance for rare classes, though over-sampling can overfit repeated images). Loss reweighting keeps the natural image distribution intact and scales gradient magnitudes per class instead.
10. **Why is batch size constrained on our 4 GB RTX 3050, and how does AMP interact with batch normalization?**
    High-resolution detection maps (640px or 800–1333px for Faster R-CNN) dominate activation VRAM. AMP halves activation footprints to fit larger batches and avoid OOM, while PyTorch keeps BatchNorm statistics in FP32 for numerical stability.

---

## Step 7 (35 min): Deployment & Serving

| Priority | Title & Authors/Year | Direct URL | Used In Repo | Viva Takeaway (1 line) |
|---|---|---|---|---|
| MUST-READ | **ONNX Specification & Core Repository** — LF AI & Data (2017–present) | https://github.com/onnx/onnx | `cv/results/onnx_export_benchmark.csv`, `backend/app/cv_pipeline/pipeline.py` | Vendor-neutral graph IR that decouples PyTorch training from cross-platform production inference. |
| MUST-READ | **ONNX Runtime Repository** — Microsoft (2018–present) | https://github.com/microsoft/onnxruntime | `cv/results/onnx_export_benchmark.csv`, `backend/scripts/benchmark_pipeline.py` | Executes ONNX graphs with graph optimizations and pluggable CPU/GPU execution providers for lower latency than eager PyTorch. |
| MUST-READ | **Quantize ONNX Models Guide** — Microsoft ONNX Runtime Docs | https://onnxruntime.ai/docs/performance/model-optimizations/quantization.html | `cv/results/onnx_export_benchmark.csv` | Documents dynamic, static PTQ, and QAT INT8 quantization to shrink model size and accelerate CPU inference with bounded mAP loss. |
| MUST-READ | **FastAPI Official Documentation** — Sebastián Ramírez (2018–present) | https://fastapi.tiangolo.com/ | `backend/app/main.py`, `backend/app/schemas.py`, `backend/app/auth.py` | Async ASGI framework providing Pydantic validation, OpenAPI schemas, and dependency injection for REST + CV endpoints. |
| MUST-READ | **FastAPI WebSockets Tutorial** — Sebastián Ramírez (2024) | https://fastapi.tiangolo.com/advanced/websockets/ | `backend/app/main.py`, `app/lib/core/network/live_socket.dart` | Defines `@app.websocket` endpoints and async broadcast patterns used for real-time citizen/admin report sync. |
| MUST-READ | **SQLite Write-Ahead Logging (WAL)** — D. Richard Hipp / SQLite Docs | https://www.sqlite.org/wal.html | `backend/app/live_store.py` (`PRAGMA journal_mode=WAL;`) | Appends writes to a `-wal` file with a `-shm` index so concurrent readers never block writers during live report bursts. |
| MUST-READ | **FFmpeg H.264 Encoding Guide** — FFmpeg Wiki | https://trac.ffmpeg.org/wiki/Encode/H.264 | `backend/app/cv_pipeline/pipeline.py` (`transcode_to_h264_bytes`) | Explains `libx264`, `-crf`, `-preset`, and `-movflags +faststart` so annotated videos stream reliably on Android/web players. |
| SHOULD-READ | **ONNX Operators Specification** — LF AI & Data (2024) | https://onnx.ai/onnx/operators/ | `cv/results/onnx_export_benchmark.csv` | Defines versioned opsets (including `QuantizeLinear`/`QLinearConv`) so exported detectors stay reproducible across runtimes. |
| SHOULD-READ | **Introduction to TorchScript** — PyTorch Team (2024) | https://pytorch.org/tutorials/beginner/Intro_to_TorchScript_tutorial.html | `cv/results/onnx_export_benchmark.csv` (export alternative) | Compiles PyTorch modules via `trace` or `script` into `.pt` archives runnable in C++ (`LibTorch`) without Python. |
| SHOULD-READ | **Uvicorn Official Documentation** — Encode / Kludex (2024) | https://www.uvicorn.dev/ | `backend/app/main.py` (ASGI server runtime) | Event-loop ASGI server supporting HTTP/1.1 and WebSockets for FastAPI concurrency without WSGI thread-per-request overhead. |
| SHOULD-READ | **Starlette Official Documentation** — Encode / Kludex (2024) | https://starlette.dev/ | `backend/app/main.py` (`WebSocket`, `WebSocketDisconnect`) | Underlying ASGI toolkit providing FastAPI's routing, middleware, and `WebSocket` lifecycle/disconnect primitives. |
| SHOULD-READ | **OpenCV `cv::VideoWriter` Class Reference** — OpenCV Team | https://github.com/opencv/opencv | `backend/app/cv_pipeline/pipeline.py` | Writes annotated frames into an MP4 container via FourCC codec before browser/mobile-safe transcoding. |
| OPTIONAL | **Google AI Edge LiteRT (formerly TFLite)** — Google (2024–present) | https://ai.google.dev/edge/litert | Future on-device mobile inference target (`app/`) | Successor to TFLite targeting mobile CPU/GPU/NPU delegates for offline edge inference directly inside Flutter. |
| OPTIONAL | **FFmpeg Codecs Reference (`libx264`)** — FFmpeg Team | https://ffmpeg.org/ffmpeg-codecs.html#libx264 | `backend/app/cv_pipeline/pipeline.py` | Low-level parameter reference for H.264/AVC encoder tuning when balancing transcode latency against file size. |

### Top 10 Viva Questions

1. **Why export detectors to ONNX / ONNX Runtime instead of shipping raw PyTorch weights?**
   ONNX decouples the trained graph from PyTorch's Python runtime and enables graph optimizations plus quantization in ONNX Runtime, reducing deployment footprint and CPU inference latency while preserving portability across servers.
2. **What is the difference between dynamic and static INT8 quantization in ONNX Runtime?**
   Dynamic quantization quantizes weights ahead of time and computes activation scales on the fly (best for linear/transformer layers), whereas static post-training quantization calibrates activation ranges using a representative dataset so `QLinearConv` kernels run fully in INT8.
3. **When would you choose TorchScript over ONNX?**
   TorchScript (`torch.jit.trace` / `torch.jit.script`) is preferable when staying inside the PyTorch/LibTorch ecosystem with complex dynamic control flow that resists clean ONNX operator mapping.
4. **Why is LiteRT (formerly TFLite) relevant if Pithole runs CV on the backend today?**
   LiteRT is the documented future path for on-device mobile inference (CPU/GPU/NPU delegates) so basic pothole detection could run offline on citizen phones without uploading video frames.
5. **Why does FastAPI offload CV and `ffmpeg` work with `asyncio.to_thread(...)` in `backend/app/main.py`?**
   FastAPI runs on Uvicorn's single-threaded async event loop; CPU-bound inference and subprocess transcoding would block HTTP/WebSocket handling unless executed in a worker thread pool.
6. **How do FastAPI and Starlette cooperate on WebSockets?**
   FastAPI inherits Starlette's `WebSocket` and `WebSocketDisconnect` primitives to accept upgrades, broadcast JSON events to connected clients in `_ws_clients`, and clean up dropped sockets without crashing the loop.
7. **What problem does `PRAGMA journal_mode=WAL;` solve in `backend/app/live_store.py`?**
   In rollback-journal mode writers block readers. WAL appends mutations to a `-wal` log indexed by `-shm`, allowing simultaneous API reads while new reports, notifications, or sessions are committed.
8. **Why does Pithole keep a fallback timeout when calling `ffmpeg` inside `transcode_to_h264_bytes`?**
   Transcoding is bounded with `timeout_sec=60.0` so a slow or missing `ffmpeg` binary cannot stall `/analyze-video` requests indefinitely; on failure or timeout the backend logs a warning and returns the raw OpenCV MP4 bytes.
9. **Why is `-movflags +faststart` important when serving H.264 MP4 files?**
   It relocates the MP4 `moov` metadata atom to the beginning of the file so web and mobile clients can start playback immediately via progressive download instead of fetching the entire video first.
10. **How would you scale this SQLite + in-memory `_ws_clients` backend beyond one process?**
    Replace SQLite with PostgreSQL (+ PostGIS for geospatial queries) and move WebSocket fan-out to a Redis pub/sub broker so multiple Uvicorn workers share state and live notifications consistently.

---

## Step 8 (35 min): Agent, Geospatial, Reporting & Security

| Priority | Title & Authors/Year | Direct URL | Used In Repo | Viva Takeaway (1 line) |
|---|---|---|---|---|
| MUST-READ | **LangGraph Official Documentation** — LangChain AI | https://langchain-ai.github.io/langgraph/ | `backend/app/agent/graph.py` (5-node `StateGraph`) | Models multi-step agent pipelines as typed stateful graphs separating deterministic tool nodes from LLM synthesis nodes. |
| MUST-READ | **Groq API Official Documentation** — Groq | https://console.groq.com/docs/overview | `backend/app/agent/graph.py` (narrative generation) | OpenAI-compatible ultra-low-latency LPU inference API powering the human-readable repair summary node. |
| MUST-READ | **OpenStreetMap Wiki: Overpass API** — OSM Community | https://wiki.openstreetmap.org/wiki/Overpass_API | `backend/app/agent/tools.py` (`query_overpass_sensitive_poi`) | Read-only OSM query API used to detect nearby schools, hospitals, and sensitive POIs for the priority formula's `L` weight. |
| MUST-READ | **Geohash Specification Overview** — Gustavo Niemeyer (2008), Wikipedia | https://en.wikipedia.org/wiki/Geohash | `backend/app/agent/tools.py` (`geohash_neighbors`), `app/lib/core/utils/geohash.dart` | Base32 Z-order space-filling encoding that collapses 2D lat/lon into prefix-searchable 1D grid keys for fast deduplication. |
| MUST-READ | **ReportLab Documentation Portal** — ReportLab | https://docs.reportlab.com/ | `backend/app/pdf_generator.py` | Programmatic PDF engine (`SimpleDocTemplate`, `Table`, `Paragraph`, `Image`) generating printable municipal repair work orders. |
| MUST-READ | **Firebase Authentication Documentation** — Google | https://firebase.google.com/docs/auth | `backend/app/auth.py`, `app/pubspec.yaml` | Managed identity issuing signed JWT ID tokens verified server-side alongside role claims (`citizen`/`admin`). |
| MUST-READ | **Cloud Firestore Security Rules Get Started** — Google | https://firebase.google.com/docs/firestore/security/get-started | `firebase/firestore.rules`, `firebase/firestore.indexes.json` | Declarative server-enforced rules gating reads/writes by `request.auth.uid` and document ownership (remember: Admin SDK bypasses rules). |
| MUST-READ | **Cloud Storage Security Rules Overview** — Google | https://firebase.google.com/docs/storage/security | `firebase/storage.rules`, `backend/app/firebase_client.py` | Restricts uploaded road damage images/videos by authenticated path, MIME type, and file size. |
| MUST-READ | **OWASP API Security Top 10 (2023)** — OWASP | https://owasp.org/API-Security/ | `backend/app/auth.py`, `backend/app/main.py`, `firebase/firestore.rules` | Checklist highlighting BOLA (API1), broken auth (API2), and unrestricted resource consumption (API4) across REST and rules. |
| MUST-READ | **OWASP Password Storage Cheat Sheet** — OWASP | https://cheatsheetseries.owasp.org/cheatsheets/Password_Storage_Cheat_Sheet.html | `backend/app/live_store.py` (`hash_password`, `verify_password`) | Recommends salted Argon2id/scrypt/bcrypt or PBKDF2-HMAC-SHA256 (>=600,000 iterations for FIPS-140); note Pithole uses 120,000. |
| SHOULD-READ | **LangGraph GitHub Repository** — LangChain AI | https://github.com/langchain-ai/langgraph | `backend/app/agent/graph.py` | Source and examples for `StateGraph`, conditional edges, state schemas (`TypedDict`), and `END` termination. |
| SHOULD-READ | **Groq API Reference** — Groq | https://console.groq.com/docs/api-reference | `backend/app/agent/graph.py` | Endpoint schemas, rate limits, and model parameters used when generating structured maintenance narratives with fallback. |
| SHOULD-READ | **Overpass QL Language Reference** — OSM Community | https://wiki.openstreetmap.org/wiki/Overpass_API/Overpass_QL | `backend/app/agent/tools.py` | Query syntax (`around`, tag filters, timeouts) defining bounded spatial lookups around a pothole's coordinates. |

### Top 10 Viva Questions

1. **Why use LangGraph with deterministic tools plus a numeric validator instead of letting an LLM score priority directly?**
   Priority scores must be reproducible, auditable, and hallucination-free. `graph.py` computes duplicates, sensitive POIs, and the priority formula deterministically, uses Groq only for narrative phrasing, and runs a validator node to catch numeric drift.
2. **Why does `tools.py` cache Overpass API responses with a TTL (`_OVERPASS_TTL_SECONDS = 3600`) and max size?**
   Public Overpass instances enforce rate limits and can be slow. A bounded 1-hour cache (`_OVERPASS_CACHE`, max 500 entries, thread-locked) avoids redundant queries for nearby reports and keeps latency predictable.
3. **Why check `geohash_neighbors` instead of only matching the exact geohash string during duplicate detection?**
   Two reports only meters apart can fall on opposite sides of a geohash grid boundary. Querying the target cell plus its 8 neighboring cells prevents false negatives at cell edges before exact distance filtering.
4. **How does the base32 Geohash encoding in `tools.py` and `geohash.dart` keep client and backend consistent?**
   Both implement the same Gustavo Niemeyer base32 alphabet (`0123456789bcdefghjkmnpqrstuvwxyz`) and interleaved lat/lon bit subdivision, ensuring identical cell IDs on Flutter maps and FastAPI queries.
5. **Why does `backend/app/pdf_generator.py` wrap every interpolated field with `xml.sax.saxutils.escape`?**
   ReportLab `Paragraph` parses an XML-like mini-markup; unescaped `<`, `>`, or `&` characters in citizen descriptions or addresses would break PDF generation or allow markup injection.
6. **How does `backend/app/auth.py` handle authentication when Firebase Admin is configured vs. local LiveStore mode?**
   It verifies Firebase Bearer JWT ID tokens in production and supports LiveStore session tokens for local/demo mode, mapping the caller to a frozen `AuthUser(uid, email, role)` dataclass for RBAC checks.
7. **Does `firebase/firestore.rules` protect reads/writes made by `firebase_client.py` (Firebase Admin SDK)?**
   No. The Firebase Admin SDK runs with privileged IAM credentials and bypasses Firestore and Storage security rules completely, so server-side authorization checks in FastAPI remain mandatory.
8. **Which OWASP API Security Top 10 (2023) risks are most relevant to Pithole?**
   API1 (Broken Object Level Authorization — citizens must only edit/delete their own reports), API2 (Broken Authentication — JWT/session validation), and API4 (Unrestricted Resource Consumption — upload limits, video frame caps, and `ffmpeg` timeouts).
9. **How does `live_store.py` protect passwords, and what would you upgrade for strict OWASP compliance?**
   It uses per-user random 16-byte salts, `PBKDF2-HMAC-SHA256`, and constant-time comparison via `hmac.compare_digest` (`120_000` iterations). For strict OWASP alignment, raise PBKDF2 to `>= 600_000` iterations (or migrate to Argon2id).
10. **What happens in the LangGraph pipeline if Groq's API is unreachable or rate-limited?**
    Because Groq only generates the narrative explanation after deterministic scoring finishes, the backend still returns accurate severity, duplicate status, sensitive POI flags, and numeric priority using a deterministic template fallback.

---

## Step 9 (30 min): Flutter Mobile App & Glass UI

| Priority | Title & Authors/Year | Direct URL | Used In Repo | Viva Takeaway (1 line) |
|---|---|---|---|---|
| MUST-READ | **`dio` Package Documentation** — Flutter Community (pub.dev) | https://pub.dev/packages/dio | `app/lib/core/network/api_client.dart`, `app/pubspec.yaml` | HTTP client handling multipart image/video uploads, timeouts, headers, and interceptor-friendly error handling. |
| MUST-READ | **`flutter_map` Package Documentation** — fleaflet / flutter_map (pub.dev) | https://pub.dev/packages/flutter_map | `app/lib/features/map/presentation/home_map_screen.dart`, `app/pubspec.yaml` | Pure-Dart Leaflet-style interactive map rendering OpenStreetMap tiles and severity-colored report markers without vendor lock-in. |
| MUST-READ | **OpenStreetMap Tile Usage Policy** — OSM Foundation Operations | https://operations.osmfoundation.org/policies/tiles/ | `app/lib/features/map/presentation/home_map_screen.dart` | Requires a descriptive `User-Agent`, attribution, caching (>=7 days), and forbids bulk scraping of donated OSM tile servers. |
| MUST-READ | **Riverpod Official Documentation** — Rémi Rousselet | https://riverpod.dev | `app/lib/core/state/app_providers.dart`, `app/lib/main.dart` | Compile-safe reactive state management wrapping async API/WebSocket data cleanly with `AsyncValue` and `ProviderScope`. |
| MUST-READ | **`go_router` Package Documentation** — Flutter Team (pub.dev) | https://pub.dev/packages/go_router | `app/lib/core/router/app_router.dart`, `app/pubspec.yaml` | Declarative routing supporting path parameters, auth/role redirects, and nested navigation shells for citizen vs. admin views. |
| MUST-READ | **Flutter `ThemeExtension` Class API** — Flutter API Docs | https://api.flutter.dev/flutter/material/ThemeExtension-class.html | `app/lib/core/theme/app_theme.dart` (`SoftUiTokens`) | Adds typed custom design tokens (shadows, surfaces, borders) to `ThemeData` with `copyWith` and `lerp` for theme animations. |
| MUST-READ | **Flutter Accessibility Guide** — Flutter Docs | https://docs.flutter.dev/ui/accessibility-and-internationalization/accessibility | `app/lib/core/theme/app_theme.dart`, `app/lib/core/widgets/soft_widgets.dart` | Documents semantic labels, 48x48 dp tap targets, screen readers, and automated contrast audits via `flutter_test`. |
| MUST-READ | **W3C WCAG 2.2 Recommendation** — W3C (2023) | https://www.w3.org/WAI/standards-guidelines/wcag/ | `app/lib/core/theme/app_theme.dart` (contrast validation) | Sets Level AA contrast floors: 4.5:1 for normal text, 3:1 for large text and non-text UI components. |
| SHOULD-READ | **`image_picker` Plugin Documentation** — Flutter Team (pub.dev) | https://pub.dev/packages/image_picker | `app/lib/features/report/presentation/new_report_screen.dart`, `app/pubspec.yaml` | Cross-platform camera and gallery capture plugin feeding raw road damage media into the analysis pipeline. |
| SHOULD-READ | **`geolocator` Plugin Documentation** — Baseflow (pub.dev) | https://pub.dev/packages/geolocator | `app/lib/features/report/presentation/new_report_screen.dart`, `app/pubspec.yaml` | Provides GPS coordinates and runtime permission checks needed for geohashing, clustering, and Overpass lookup. |
| SHOULD-READ | **`flutter_riverpod` Package** — Rémi Rousselet (pub.dev) | https://pub.dev/packages/flutter_riverpod | `app/pubspec.yaml`, `app/lib/core/state/app_providers.dart` | Flutter bindings (`ConsumerWidget`, `ref.watch`, `ref.read`) connecting app screens to reactive providers. |
| SHOULD-READ | **Flutter `BackdropFilter` Class API** — Flutter API Docs | https://api.flutter.dev/flutter/widgets/BackdropFilter-class.html | Glass UI reference (`app/lib/core/widgets/soft_widgets.dart`) | Applies a Gaussian blur to content painted behind a widget; must be clipped (`ClipRect`/`ClipRRect`) to avoid full-screen blur. |
| SHOULD-READ | **Apple HIG: Materials (incl. Liquid Glass)** — Apple Developer | https://developer.apple.com/design/human-interface-guidelines/materials | UI design reference (`app/lib/core/theme/app_theme.dart`) | Advises keeping translucent glass strictly on top-level controls, never stacking glass, and honoring Reduce Transparency/Increase Contrast. |
| OPTIONAL | **Flutter `ImageFilter.blur` API** — Dart UI / Flutter API Docs | https://api.flutter.dev/flutter/dart-ui/ImageFilter/ImageFilter.blur.html | Glass UI reference (`app/lib/core/widgets/soft_widgets.dart`) | Configures `sigmaX`/`sigmaY` blur kernels and optional `bounds` to prevent translucent edge color-bleeding. |

### Top 10 Viva Questions

1. **Why did Pithole choose `flutter_map` + OpenStreetMap over Google Maps SDK?**
   `flutter_map` is pure Dart, avoids proprietary API billing/key management, and displays OSM tiles cleanly across Android, desktop, and web while still supporting custom severity markers and clustering.
2. **What obligations apply when using `tile.openstreetmap.org` in a Flutter app?**
   The app must send a unique identifying `User-Agent`, display visible OSM attribution, respect HTTP caching headers (at least 7 days), and never bulk-download or bypass caches.
3. **Why use `dio` instead of Dart's `http` package in `api_client.dart`?**
   `dio` simplifies multipart `FormData` uploads for images/videos, per-request timeouts, base URL config, and structured error/interceptor handling for bearer tokens.
4. **How does Riverpod (`app_providers.dart`) avoid common `Provider`/`InheritedWidget` pitfalls?**
   Providers are declared globally and resolved safely at compile time without depending on `BuildContext` hierarchy placement, and `AsyncValue` enforces explicit loading/error/data handling.
5. **What role does `go_router` play in separating citizen and admin screens?**
   Declarative route definitions and redirect guards inspect authentication and role state so unauthenticated users land on login/onboarding and citizen accounts cannot navigate into admin-only routes.
6. **Why implement `SoftUiTokens` as a `ThemeExtension` in `app_theme.dart` instead of static constants?**
   `ThemeExtension` integrates custom design tokens directly into `ThemeData` and implements `copyWith` + `lerp`, allowing type-safe lookup (`Theme.of(context).extension<SoftUiTokens>()`) and smooth transitions across light/dark or accessible themes.
7. **What performance bug happens if `BackdropFilter` is used without clipping?**
   Without a wrapping `ClipRect` or `ClipRRect`, the backdrop blur samples and filters the entire viewport behind the widget rather than just its container, causing severe GPU overdraw and frame drops.
8. **How does Apple's HIG guidance on Materials / Liquid Glass prevent cluttered UI?**
   It reserves translucent materials for floating navigation/control layers above content, explicitly warns against stacking glass on glass, and requires falling back to more opaque tinted surfaces when users enable Reduce Transparency or Increase Contrast.
9. **What are the minimum WCAG 2.2 Level AA contrast ratios a road-reporting app must meet?**
   Normal body text requires at least `4.5:1` contrast against its background; large text (18pt+ regular / 14pt+ bold) and interactive UI boundaries/icons require at least `3:1`.
10. **Why is `soft_widgets.dart` paired with `geolocator` permission checks in the capture flow?**
    Consistent reusable widgets surface clear denied/disabled GPS states and retry actions (meeting 48×48 dp touch-target ergonomics) so field users understand why a report needs coordinates before submission.
