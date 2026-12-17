"""Dataset normalisation and Ultralytics configuration for gym equipment detection."""

from __future__ import annotations

import argparse
import json
from pathlib import Path

import yaml

CLASSES: dict[int, str] = {
    0: "barbell_plate",
    1: "dumbbell",
    2: "loose_plate",
}


def remap_labels(raw_lines: list[str], source_map: dict[int, int]) -> list[str]:
    """Remap YOLO label lines from heterogeneous dataset class IDs into `CLASSES`.

    Args:
        raw_lines: Lines from a YOLO `.txt` annotation file (`<class_id> <cx> <cy> <w> <h>`).
        source_map: Mapping from source class IDs to canonical class IDs in `CLASSES`.
            Any source class ID absent from `source_map` is dropped.

    Returns:
        Normalised YOLO annotation lines with canonical class IDs and preserved coordinates.

    Raises:
        ValueError: If `source_map` targets an unknown canonical class ID, a line does not
            have exactly 5 tokens, or any normalised coordinate is outside `[0.0, 1.0]`.
    """
    for target_id in source_map.values():
        if target_id not in CLASSES:
            raise ValueError(
                f"Target class ID {target_id} is not a valid canonical class {sorted(CLASSES)}"
            )

    remapped: list[str] = []
    for line_num, raw_line in enumerate(raw_lines, start=1):
        stripped = raw_line.strip()
        if not stripped:
            continue

        tokens = stripped.split()
        if len(tokens) != 5:
            raise ValueError(
                f"Malformed YOLO label on line {line_num}: expected 5 tokens, got {len(tokens)}"
            )

        try:
            source_id = int(tokens[0])
            coords = [float(tok) for tok in tokens[1:]]
        except ValueError as exc:
            raise ValueError(
                f"Non-numeric token in YOLO label on line {line_num}: {stripped!r}"
            ) from exc

        for coord in coords:
            if not (0.0 <= coord <= 1.0):
                raise ValueError(
                    f"Coordinate {coord} on line {line_num} is outside normalised [0.0, 1.0] range"
                )

        if source_id not in source_map:
            continue

        canonical_id = source_map[source_id]
        remapped.append(f"{canonical_id} {' '.join(tokens[1:])}")

    return remapped


def remap_label_directory(
    source_dir: Path,
    dest_dir: Path,
    source_map: dict[int, int],
) -> int:
    """Remap every `.txt` annotation file in `source_dir` into `dest_dir`.

    Returns:
        Number of `.txt` label files processed.
    """
    dest_dir.mkdir(parents=True, exist_ok=True)
    processed = 0
    for txt_path in sorted(source_dir.glob("*.txt")):
        raw_lines = txt_path.read_text(encoding="utf-8").splitlines()
        remapped = remap_labels(raw_lines, source_map)
        out_text = "\n".join(remapped) + ("\n" if remapped else "")
        (dest_dir / txt_path.name).write_text(out_text, encoding="utf-8")
        processed += 1
    return processed


def write_data_yaml(
    dataset_root: Path,
    output_path: Path,
    train_rel: str = "images/train",
    val_rel: str = "images/val",
    test_rel: str = "images/test",
) -> Path:
    """Write an Ultralytics-compatible `data.yaml` using the canonical `CLASSES` schema."""
    output_path.parent.mkdir(parents=True, exist_ok=True)
    payload = {
        "path": str(dataset_root.resolve()),
        "train": train_rel,
        "val": val_rel,
        "test": test_rel,
        "names": dict(CLASSES),
    }
    output_path.write_text(yaml.safe_dump(payload, sort_keys=False), encoding="utf-8")
    return output_path


def _parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Remap YOLO dataset labels to canonical gym equipment classes and write data.yaml."
    )
    parser.add_argument("--dataset-root", type=Path, required=True, help="Root directory of the dataset.")
    parser.add_argument("--output-yaml", type=Path, required=True, help="Destination path for data.yaml.")
    parser.add_argument(
        "--remap-labels-from",
        type=Path,
        default=None,
        help="Optional directory of raw .txt labels to remap.",
    )
    parser.add_argument(
        "--remap-labels-to",
        type=Path,
        default=None,
        help="Destination directory for remapped .txt labels.",
    )
    parser.add_argument(
        "--source-map",
        type=str,
        default="{}",
        help="JSON mapping of source class IDs to canonical IDs, e.g. '{\"3\": 0, \"1\": 1}'.",
    )
    return parser.parse_args()


def main() -> None:
    args = _parse_args()
    if args.remap_labels_from is not None and args.remap_labels_to is not None:
        raw_map = json.loads(args.source_map)
        source_map = {int(k): int(v) for k, v in raw_map.items()}
        count = remap_label_directory(args.remap_labels_from, args.remap_labels_to, source_map)
        print(f"Remapped {count} label files into {args.remap_labels_to}")

    written = write_data_yaml(dataset_root=args.dataset_root, output_path=args.output_yaml)
    print(f"Wrote Ultralytics dataset config to {written}")


if __name__ == "__main__":
    main()
