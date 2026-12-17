"""Train YOLOv8n / YOLO11n on Apple Silicon (MPS) for gym equipment detection."""

from __future__ import annotations

import argparse
from pathlib import Path
from typing import Any


def build_train_kwargs(
    data_yaml: Path,
    epochs: int = 80,
    imgsz: int = 640,
    batch: int = 16,
    device: str = "mps",
    project: Path = Path("runs/detect"),
    name: str = "equipment_detector",
) -> dict[str, Any]:
    """Build keyword arguments for `YOLO.train(...)` with Apple Silicon MPS defaults."""
    return {
        "data": str(data_yaml),
        "epochs": epochs,
        "imgsz": imgsz,
        "batch": batch,
        "device": device,
        "project": str(project),
        "name": name,
    }


def train_model(
    weights: str = "yolo11n.pt",
    data_yaml: Path = Path("data.yaml"),
    epochs: int = 80,
    imgsz: int = 640,
    batch: int = 16,
    device: str = "mps",
    project: Path = Path("runs/detect"),
    name: str = "equipment_detector",
) -> Any:
    """Train a YOLO detector and return the Ultralytics training results object."""
    from ultralytics import YOLO

    model = YOLO(weights)
    kwargs = build_train_kwargs(
        data_yaml=data_yaml,
        epochs=epochs,
        imgsz=imgsz,
        batch=batch,
        device=device,
        project=project,
        name=name,
    )
    return model.train(**kwargs)


def _parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Train YOLO gym equipment detector on Apple Silicon MPS.")
    parser.add_argument("--weights", type=str, default="yolo11n.pt", help="Base weights (e.g. yolo11n.pt or yolov8n.pt).")
    parser.add_argument("--data", type=Path, required=True, help="Path to Ultralytics data.yaml.")
    parser.add_argument("--epochs", type=int, default=80, help="Number of training epochs.")
    parser.add_argument("--imgsz", type=int, default=640, help="Input image resolution.")
    parser.add_argument("--batch", type=int, default=16, help="Batch size.")
    parser.add_argument("--device", type=str, default="mps", help="Compute device ('mps', 'cpu', or CUDA index).")
    parser.add_argument("--project", type=Path, default=Path("runs/detect"), help="Output project directory.")
    parser.add_argument("--name", type=str, default="equipment_detector", help="Run name.")
    return parser.parse_args()


def main() -> None:
    args = _parse_args()
    train_model(
        weights=args.weights,
        data_yaml=args.data,
        epochs=args.epochs,
        imgsz=args.imgsz,
        batch=args.batch,
        device=args.device,
        project=args.project,
        name=args.name,
    )


if __name__ == "__main__":
    main()
