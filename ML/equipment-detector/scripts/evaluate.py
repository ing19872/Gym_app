"""Evaluate a trained YOLO gym equipment detector on validation or test splits."""

from __future__ import annotations

import argparse
from pathlib import Path
from typing import Any


def evaluate_model(
    weights: Path,
    data_yaml: Path,
    split: str = "val",
    imgsz: int = 640,
    device: str = "mps",
) -> dict[str, Any]:
    """Run Ultralytics validation and return summary mAP, precision, and recall metrics."""
    from ultralytics import YOLO

    model = YOLO(str(weights))
    metrics = model.val(data=str(data_yaml), split=split, imgsz=imgsz, device=device)

    summary = {
        "map50": float(metrics.box.map50),
        "map50_95": float(metrics.box.map),
        "precision": float(metrics.box.mp),
        "recall": float(metrics.box.mr),
        "per_class_ap50": [float(v) for v in metrics.box.ap50],
    }
    return summary


def _parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Evaluate trained YOLO gym equipment weights.")
    parser.add_argument("--weights", type=Path, required=True, help="Path to trained best.pt weights.")
    parser.add_argument("--data", type=Path, required=True, help="Path to Ultralytics data.yaml.")
    parser.add_argument("--split", type=str, default="val", choices=["val", "test"], help="Dataset split to evaluate.")
    parser.add_argument("--imgsz", type=int, default=640, help="Evaluation image size.")
    parser.add_argument("--device", type=str, default="mps", help="Compute device ('mps' or 'cpu').")
    return parser.parse_args()


def main() -> None:
    args = _parse_args()
    summary = evaluate_model(
        weights=args.weights,
        data_yaml=args.data,
        split=args.split,
        imgsz=args.imgsz,
        device=args.device,
    )
    print(f"Split: {args.split}")
    print(f"  mAP50:     {summary['map50']:.4f}")
    print(f"  mAP50-95:  {summary['map50_95']:.4f}")
    print(f"  Precision: {summary['precision']:.4f}")
    print(f"  Recall:    {summary['recall']:.4f}")
    for idx, ap in enumerate(summary["per_class_ap50"]):
        print(f"  Class {idx} AP50: {ap:.4f}")


if __name__ == "__main__":
    main()
