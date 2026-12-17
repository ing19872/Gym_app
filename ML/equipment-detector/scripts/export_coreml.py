"""Export trained YOLO weights to an FP16 CoreML `.mlpackage` with built-in NMS."""

from __future__ import annotations

import argparse
import shutil
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[3]
DEFAULT_OUTPUT_PACKAGE = (
    REPO_ROOT
    / "Packages"
    / "VBTCamera"
    / "Sources"
    / "VBTCamera"
    / "Resources"
    / "EquipmentDetector.mlpackage"
)


def build_export_kwargs(
    imgsz: int = 640,
    half: bool = True,
    nms: bool = True,
) -> dict[str, Any]:
    """Return Ultralytics `model.export(...)` arguments for on-device iOS/iPadOS CoreML inference."""
    return {
        "format": "coreml",
        "nms": nms,
        "imgsz": imgsz,
        "half": half,
    }


def export_to_coreml(
    weights: Path,
    output_package: Path = DEFAULT_OUTPUT_PACKAGE,
    imgsz: int = 640,
    half: bool = True,
    nms: bool = True,
) -> Path:
    """Export `weights` to CoreML and copy the resulting `.mlpackage` to `output_package`."""
    from ultralytics import YOLO

    model = YOLO(str(weights))
    exported_path = Path(model.export(**build_export_kwargs(imgsz=imgsz, half=half, nms=nms)))

    output_package.parent.mkdir(parents=True, exist_ok=True)
    if output_package.exists():
        shutil.rmtree(output_package)
    shutil.copytree(exported_path, output_package)
    return output_package


def _parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Export trained YOLO weights to CoreML .mlpackage.")
    parser.add_argument("--weights", type=Path, required=True, help="Path to trained best.pt weights.")
    parser.add_argument(
        "--output",
        type=Path,
        default=DEFAULT_OUTPUT_PACKAGE,
        help="Destination path for EquipmentDetector.mlpackage.",
    )
    parser.add_argument("--imgsz", type=int, default=640, help="Model input resolution.")
    parser.add_argument("--no-half", action="store_true", help="Disable FP16 quantisation.")
    parser.add_argument("--no-nms", action="store_true", help="Disable built-in CoreML NMS.")
    return parser.parse_args()


def main() -> None:
    args = _parse_args()
    destination = export_to_coreml(
        weights=args.weights,
        output_package=args.output,
        imgsz=args.imgsz,
        half=not args.no_half,
        nms=not args.no_nms,
    )
    print(f"Exported CoreML package to {destination}")


if __name__ == "__main__":
    main()
