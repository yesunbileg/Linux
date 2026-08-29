#!/usr/bin/env python3
"""Apply the deterministic image preparation used by Screen to Text."""

from __future__ import annotations

import argparse
import math
import os
import tempfile
from pathlib import Path

from PIL import Image, ImageOps


def _padding_fill(image: Image.Image) -> int | tuple[int, ...]:
    """Return one fixed black border value compatible with the image mode."""

    if image.mode == "L":
        return 0
    if image.mode == "LA":
        return (0, 255)
    if image.mode == "RGB":
        return (0, 0, 0)
    if image.mode == "RGBA":
        return (0, 0, 0, 255)
    return (0, 0, 0)


def prepare(input_path: Path, output_path: Path, padding: int, scale: float) -> None:
    """Pad every capture by a constant border, then upscale with LANCZOS."""

    image = Image.open(input_path)
    image.load()
    if image.mode not in {"L", "LA", "RGB", "RGBA"}:
        image = image.convert("RGBA" if "transparency" in image.info else "RGB")
    if padding:
        image = ImageOps.expand(image, border=padding, fill=_padding_fill(image))

    width, height = image.size
    resized = image.resize(
        (max(1, round(width * scale)), max(1, round(height * scale))),
        Image.Resampling.LANCZOS,
    )
    output_path.parent.mkdir(parents=True, exist_ok=True)
    resized.save(output_path, format="PNG")


def _self_test() -> None:
    with tempfile.TemporaryDirectory(prefix="screen-to-text-preprocess-") as directory:
        root = Path(directory)
        source = root / "source.png"
        output = root / "output.png"
        Image.new("RGB", (2, 3), "white").save(source, format="PNG")
        prepare(source, output, padding=20, scale=1.5)
        assert Image.open(output).size == (63, 64)

        rgba_source = root / "rgba.png"
        rgba_output = root / "rgba-output.png"
        Image.new("RGBA", (3, 2), (255, 255, 255, 128)).save(rgba_source, format="PNG")
        prepare(rgba_source, rgba_output, padding=0, scale=1.5)
        assert Image.open(rgba_output).mode == "RGBA"


def main() -> int:
    parser = argparse.ArgumentParser(description="Pad captures and upscale them for OCR.")
    parser.add_argument("input", type=Path, nargs="?")
    parser.add_argument("output", type=Path, nargs="?")
    parser.add_argument("--padding", type=int, default=int(os.environ.get("SCREEN_TO_TEXT_PADDING", "20")))
    parser.add_argument("--scale", type=float, default=float(os.environ.get("SCREEN_TO_TEXT_SCALE", "1.5")))
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()

    if args.padding < 0 or not math.isfinite(args.scale) or args.scale <= 0:
        parser.error("padding must be non-negative and scale must be positive")
    if args.self_test:
        _self_test()
        print("PASS: OCR image preprocessing available (constant padding + 1.5x upscale)")
        return 0
    if args.input is None or args.output is None:
        parser.error("input and output are required")
    prepare(args.input, args.output, args.padding, args.scale)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
