# Equipment Detector Pipeline (`ML/equipment-detector`)

This directory contains the offline Python training, evaluation, and CoreML export pipeline for detecting gym equipment on-device in `VBTCamera`:

- `0`: `barbell_plate` — end-on side profile of barbell weight plates (for barbell squats, bench, deadlifts, hang power cleans)
- `1`: `dumbbell` — dumbbell head/handle (for goblet squats, DB rows, 2-DB RDL/box jumps)
- `2`: `loose_plate` — standalone weight plates (used both for tracking and as a 450 mm scale-calibration target)

The resulting `EquipmentDetector.mlpackage` is exported with **FP16 quantisation** and **built-in NMS** (`nms=True`, `imgsz=640`) into `Packages/VBTCamera/Sources/VBTCamera/Resources/`.

---

## 1. Environment Setup (MacBook Pro M1)

Use Python 3.12 (recommended for PyTorch MPS + `coremltools` compatibility):

```bash
cd ML/equipment-detector
python3.12 -m venv .venv
source .venv/bin/activate
pip install --upgrade pip
pip install -r requirements.txt
```

Run the pipeline unit tests:

```bash
pytest tests/test_pipeline.py -v
```

---

## 2. Dataset Preparation

Download public barbell/dumbbell/weight-plate datasets in YOLO format from **Roboflow Universe** or **Kaggle** into `ML/equipment-detector/datasets/raw/` (gitignored).

Because public datasets use differing class indices (and often include extra classes such as `person` or `squat_rack`), normalise the annotations into our 3 canonical classes with `dataset_config.py`:

```bash
python scripts/dataset_config.py \
  --dataset-root datasets/equipment_v1 \
  --output-yaml datasets/equipment_v1/data.yaml \
  --remap-labels-from datasets/raw/labels/train \
  --remap-labels-to datasets/equipment_v1/labels/train \
  --source-map '{"3": 0, "1": 1, "9": 2}'
```

Repeat `--remap-labels-from` / `--remap-labels-to` for `val` and `test` splits. Any class ID not present in `--source-map` is dropped automatically.

---

## 3. Training on Apple Silicon GPU (`mps`)

Train `yolo11n.pt` (or `yolov8n.pt`) using Apple's Metal Performance Shaders (`mps`) backend:

```bash
python scripts/train.py \
  --weights yolo11n.pt \
  --data datasets/equipment_v1/data.yaml \
  --epochs 80 \
  --imgsz 640 \
  --batch 16 \
  --device mps
```

Checkpoints are saved under `runs/detect/equipment_detector/weights/best.pt` (gitignored).

---

## 4. Evaluation

Check `mAP50`, `mAP50-95`, precision, recall, and per-class AP50:

```bash
python scripts/evaluate.py \
  --weights runs/detect/equipment_detector/weights/best.pt \
  --data datasets/equipment_v1/data.yaml \
  --split val \
  --device mps
```

---

## 5. Export to CoreML (`EquipmentDetector.mlpackage`)

Export the trained weights directly into the Swift package resource bundle with built-in NMS and FP16 precision:

```bash
python scripts/export_coreml.py \
  --weights runs/detect/equipment_detector/weights/best.pt
```

By default, this writes `Packages/VBTCamera/Sources/VBTCamera/Resources/EquipmentDetector.mlpackage`, ready for `VNCoreMLModel` in `VBTCamera`.
