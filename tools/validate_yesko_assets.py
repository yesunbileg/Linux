#!/usr/bin/env python3
"""Validate YESKO production SVG layers and optionally render QA evidence."""
from __future__ import annotations

import argparse
import json
import math
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path
from typing import Iterable

ROOT = Path(__file__).resolve().parents[1]
ASSET_ROOT = ROOT / "qml/yesko/assets"
SVG_ROOT = ASSET_ROOT / "svg"
METADATA = ASSET_ROOT / "asset-metadata.json"
QA_CONFIG = ASSET_ROOT / "asset-qa.json"
PRODUCTION_GROUPS = ("input", "power", "network", "maintenance", "tools")
SVG_NS = "{http://www.w3.org/2000/svg}"


def local_name(tag: str) -> str:
    return tag.rsplit("}", 1)[-1]


def parse_viewbox(raw: str) -> tuple[float, float, float, float]:
    parts = [float(part) for part in re.split(r"[\s,]+", raw.strip()) if part]
    if len(parts) != 4 or parts[2] <= 0 or parts[3] <= 0:
        raise ValueError(f"invalid viewBox: {raw!r}")
    return tuple(parts)  # type: ignore[return-value]


def production_svgs() -> list[Path]:
    return sorted(path for group in PRODUCTION_GROUPS for path in (SVG_ROOT / group).glob("*.svg"))


def metadata_records() -> dict[str, dict]:
    data = json.loads(METADATA.read_text(encoding="utf-8"))
    records: dict[str, dict] = {}
    for record in data.get("assets", []):
        name = record.get("name")
        if not name or name in records:
            raise ValueError(f"duplicate or empty metadata name: {name!r}")
        records[name] = record
    return records


def validate_svg(path: Path, config: dict) -> tuple[float, float, float, float]:
    raw = path.read_text(encoding="utf-8")
    root = ET.fromstring(raw)
    if local_name(root.tag) != "svg":
        raise ValueError(f"{path}: root is not svg")
    if "viewBox" not in root.attrib:
        raise ValueError(f"{path}: missing viewBox")
    viewbox = parse_viewbox(root.attrib["viewBox"])
    forbidden = set(config["renderer_rules"]["forbidden_elements"])
    for element in root.iter():
        name = local_name(element.tag)
        if name in forbidden:
            raise ValueError(f"{path}: forbidden <{name}> element")
        for attribute, value in element.attrib.items():
            attr = local_name(attribute)
            if attr.lower() in config["renderer_rules"]["forbidden_attributes"]:
                raise ValueError(f"{path}: forbidden {attr} attribute")
            if attr in {"href", "xlink:href"} and re.match(r"^(?:https?:|data:|//)", value, re.I):
                raise ValueError(f"{path}: external/embedded reference is forbidden")
            if "url(" in value and not re.fullmatch(r"url\(#[A-Za-z_][\w.-]*\)", value):
                raise ValueError(f"{path}: non-local URL reference")
    return viewbox


def validate_metadata(paths: Iterable[Path], records: dict[str, dict]) -> None:
    production = {path.stem: path for path in paths}
    missing = sorted(set(production) - set(records))
    if missing:
        raise ValueError(f"assets missing metadata: {', '.join(missing)}")
    for name, path in production.items():
        record = records[name]
        for field in ("source", "optimized", "origin", "license", "purpose"):
            if not str(record.get(field, "")).strip():
                raise ValueError(f"{name}: missing metadata field {field}")
        source = ASSET_ROOT / record["source"]
        optimized = ASSET_ROOT / record["optimized"]
        if not source.is_file() or not optimized.is_file():
            raise ValueError(f"{name}: source/optimized path does not exist")
        if source.resolve() != path.resolve() or optimized.resolve() != path.resolve():
            # Canonical small SVGs are deliberately both editable source and optimized output.
            if source.read_bytes() != path.read_bytes() or optimized.read_bytes() != path.read_bytes():
                raise ValueError(f"{name}: metadata copies differ from production asset")


def render_assets(paths: list[Path], viewboxes: dict[Path, tuple[float, float, float, float]], output: Path, scales: list[float]) -> None:
    try:
        import cairosvg
        from PIL import Image, ImageDraw
    except ImportError as error:
        raise RuntimeError("render QA requires cairosvg and Pillow") from error

    output.mkdir(parents=True, exist_ok=True)
    cards: list[Image.Image] = []
    for path in paths:
        _, _, width, height = viewboxes[path]
        longest = max(width, height)
        base = min(180 / longest, 1.0)
        for scale in scales:
            out_w = max(1, round(width * base * scale))
            out_h = max(1, round(height * base * scale))
            png = output / f"{path.stem}@{scale:g}x.png"
            cairosvg.svg2png(bytestring=path.read_bytes(), write_to=str(png), output_width=out_w, output_height=out_h)
            image = Image.open(png).convert("RGBA")
            if image.getbbox() is None:
                raise ValueError(f"{path}: rendered empty at {scale}x")
            card = Image.new("RGBA", (220, 220), (18, 19, 24, 255))
            card.alpha_composite(image, ((220 - image.width) // 2, 18 + (160 - image.height) // 2))
            draw = ImageDraw.Draw(card)
            draw.text((10, 185), f"{path.stem} · {scale:g}x", fill=(245, 246, 250, 255))
            cards.append(card)

    columns = 5
    rows = math.ceil(len(cards) / columns)
    sheet = Image.new("RGBA", (columns * 220, rows * 220), (8, 9, 12, 255))
    for index, card in enumerate(cards):
        sheet.alpha_composite(card, ((index % columns) * 220, (index // columns) * 220))
    sheet.convert("RGB").save(output / "asset-contact-sheet-dark.png", quality=92)

    light_rows = math.ceil(len(paths) / columns)
    light = Image.new("RGBA", (columns * 220, light_rows * 220), (246, 247, 250, 255))
    for index, path in enumerate(paths):
        # One preferred-scale light card per asset for contrast evidence.
        scale = scales[min(1, len(scales) - 1)]
        rendered = Image.open(output / f"{path.stem}@{scale:g}x.png").convert("RGBA")
        card = Image.new("RGBA", (220, 220), (246, 247, 250, 255))
        card.alpha_composite(rendered, ((220-rendered.width)//2, 18+(160-rendered.height)//2))
        ImageDraw.Draw(card).text((10,185), path.stem, fill=(20,22,28,255))
        light.alpha_composite(card, ((index % columns)*220, (index // columns)*220))
    light.convert("RGB").save(output / "asset-contact-sheet-light.png", quality=92)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--render-dir", type=Path)
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()

    config = json.loads(QA_CONFIG.read_text(encoding="utf-8"))
    paths = production_svgs()
    records = metadata_records()
    viewboxes = {path: validate_svg(path, config) for path in paths}
    validate_metadata(paths, records)
    if args.render_dir:
        render_assets(paths, viewboxes, args.render_dir, [float(x) for x in config["scales"]])
    result = {"ok": True, "assets": len(paths), "groups": list(PRODUCTION_GROUPS), "rendered": bool(args.render_dir)}
    print(json.dumps(result) if args.json else f"Validated {len(paths)} production SVG assets across {len(PRODUCTION_GROUPS)} groups.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
