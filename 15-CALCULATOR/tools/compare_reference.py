#!/usr/bin/env python3
"""Create an overlay and numeric diff for two same-target screenshots."""

from __future__ import annotations

import argparse
from pathlib import Path

from PIL import Image, ImageChops, ImageEnhance


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("reference", type=Path)
    parser.add_argument("candidate", type=Path)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()

    reference = Image.open(args.reference).convert("RGBA")
    candidate = Image.open(args.candidate).convert("RGBA")
    if reference.size != candidate.size:
        raise SystemExit(f"size mismatch: reference={reference.size}, candidate={candidate.size}")

    args.out.mkdir(parents=True, exist_ok=True)
    Image.blend(reference, candidate, 0.5).save(args.out / "overlay.png")
    diff = ImageChops.difference(reference, candidate)
    diff.save(args.out / "diff.png")
    ImageEnhance.Contrast(diff).enhance(4.0).save(args.out / "diff-enhanced.png")

    pixels = list(diff.get_flattened_data())
    rgb = [sum(pixel[:3]) / 3.0 for pixel in pixels]
    nonzero = sum(value > 0 for value in rgb)
    mean = sum(rgb) / len(rgb) if rgb else 0.0
    print(f"size={reference.size[0]}x{reference.size[1]}")
    print(f"changed_pixels={nonzero}/{len(rgb)} ({nonzero / len(rgb) * 100:.3f}%)")
    print(f"mean_absolute_rgb_difference={mean:.3f}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
