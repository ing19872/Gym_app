from __future__ import annotations

import sys
from pathlib import Path

import pytest
import yaml

SCRIPTS_DIR = Path(__file__).resolve().parents[1] / "scripts"
if str(SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPTS_DIR))


def test_canonical_classes_schema() -> None:
    import dataset_config

    assert dataset_config.CLASSES == {
        0: "barbell_plate",
        1: "dumbbell",
        2: "loose_plate",
    }


def test_remap_labels_maps_mixed_ids_drops_unrelated_and_preserves_coords() -> None:
    import dataset_config

    raw_lines = [
        "3 0.512345 0.623456 0.120000 0.240000",  # e.g. Roboflow 'barbell_plate' -> 0
        "7 0.250000 0.400000 0.080000 0.110000",  # e.g. 'person' -> unmapped, drop
        "",                                        # blank line -> drop
        "1 0.800000 0.300000 0.095000 0.135000",  # e.g. 'dumbbell' -> 1
        "9 0.410000 0.720000 0.060000 0.090000",  # e.g. 'weight_plate' -> 2
        "4 0.100000 0.100000 0.500000 0.500000",  # e.g. 'squat_rack' -> unmapped, drop
    ]
    source_map = {3: 0, 1: 1, 9: 2}

    remapped = dataset_config.remap_labels(raw_lines, source_map)

    assert remapped == [
        "0 0.512345 0.623456 0.120000 0.240000",
        "1 0.800000 0.300000 0.095000 0.135000",
        "2 0.410000 0.720000 0.060000 0.090000",
    ]


def test_remap_labels_rejects_invalid_target_class_malformed_or_out_of_range() -> None:
    import dataset_config

    with pytest.raises(ValueError, match="canonical class"):
        dataset_config.remap_labels(["0 0.5 0.5 0.1 0.1"], {0: 99})

    with pytest.raises(ValueError, match="expected 5 tokens"):
        dataset_config.remap_labels(["0 0.5 0.5 0.1"], {0: 0})

    with pytest.raises(ValueError, match="normalised"):
        dataset_config.remap_labels(["0 1.25 0.5 0.1 0.1"], {0: 0})

    with pytest.raises(ValueError, match="normalised"):
        dataset_config.remap_labels(["0 0.5 -0.1 0.1 0.1"], {0: 0})


def test_remap_label_directory_processes_all_txt_files(tmp_path: Path) -> None:
    import dataset_config

    source_dir = tmp_path / "raw_labels"
    dest_dir = tmp_path / "remapped_labels"
    source_dir.mkdir()

    (source_dir / "img_001.txt").write_text(
        "5 0.500000 0.500000 0.200000 0.200000\n2 0.100000 0.200000 0.300000 0.400000\n",
        encoding="utf-8",
    )
    (source_dir / "img_002.txt").write_text(
        "2 0.300000 0.400000 0.100000 0.150000\n",
        encoding="utf-8",
    )
    (source_dir / "notes.md").write_text("ignore me", encoding="utf-8")

    processed = dataset_config.remap_label_directory(
        source_dir=source_dir,
        dest_dir=dest_dir,
        source_map={5: 0},
    )

    assert processed == 2
    assert (dest_dir / "img_001.txt").read_text(encoding="utf-8").splitlines() == [
        "0 0.500000 0.500000 0.200000 0.200000"
    ]
    assert (dest_dir / "img_002.txt").read_text(encoding="utf-8") == ""
    assert not (dest_dir / "notes.md").exists()


def test_write_data_yaml_produces_valid_ultralytics_config(tmp_path: Path) -> None:
    import dataset_config

    dataset_root = tmp_path / "gym_equipment_dataset"
    output_yaml = tmp_path / "data.yaml"

    written = dataset_config.write_data_yaml(
        dataset_root=dataset_root,
        output_path=output_yaml,
    )

    assert written == output_yaml
    parsed = yaml.safe_load(output_yaml.read_text(encoding="utf-8"))
    assert parsed == {
        "path": str(dataset_root.resolve()),
        "train": "images/train",
        "val": "images/val",
        "test": "images/test",
        "names": {
            0: "barbell_plate",
            1: "dumbbell",
            2: "loose_plate",
        },
    }


def test_export_coreml_defaults_and_output_package_path() -> None:
    import export_coreml

    assert export_coreml.build_export_kwargs() == {
        "format": "coreml",
        "nms": True,
        "imgsz": 640,
        "half": True,
    }
    expected_suffix = Path("Packages/VBTCamera/Sources/VBTCamera/Resources/EquipmentDetector.mlpackage")
    assert export_coreml.DEFAULT_OUTPUT_PACKAGE.as_posix().endswith(expected_suffix.as_posix())
