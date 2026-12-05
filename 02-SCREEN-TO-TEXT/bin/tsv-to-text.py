#!/usr/bin/env python3
"""Reconstruct readable text from Tesseract TSV without dropping single words."""

from __future__ import annotations

import argparse
import csv
import math
from dataclasses import dataclass
from pathlib import Path


@dataclass(frozen=True)
class Word:
    page: int
    block: int
    paragraph: int
    line: int
    word: int
    text: str
    confidence: float
    left: int
    top: int
    width: int
    height: int

    @property
    def line_key(self) -> tuple[int, int, int, int]:
        return self.page, self.block, self.paragraph, self.line

    @property
    def paragraph_key(self) -> tuple[int, int, int]:
        return self.page, self.block, self.paragraph


def _integer(value: str | None, default: int = 0) -> int:
    try:
        return int(value or default)
    except (TypeError, ValueError):
        return default


def _median(values: list[float]) -> float:
    ordered = sorted(values)
    middle = len(ordered) // 2
    if len(ordered) % 2:
        return ordered[middle]
    return (ordered[middle - 1] + ordered[middle]) / 2


def _read_words(tsv_path: Path) -> list[Word]:
    words: list[Word] = []
    with tsv_path.open("r", encoding="utf-8", errors="replace", newline="") as stream:
        reader = csv.DictReader(stream, delimiter="\t", quoting=csv.QUOTE_NONE)
        for row in reader:
            if row.get("level") != "5":
                continue
            text = (row.get("text") or "").strip()
            if not text:
                continue
            try:
                confidence = float(row.get("conf") or "-1")
            except ValueError:
                continue
            if not math.isfinite(confidence) or confidence < 0:
                continue
            words.append(
                Word(
                    page=_integer(row.get("page_num")),
                    block=_integer(row.get("block_num")),
                    paragraph=_integer(row.get("par_num")),
                    line=_integer(row.get("line_num")),
                    word=_integer(row.get("word_num")),
                    text=text,
                    confidence=confidence,
                    left=_integer(row.get("left")),
                    top=_integer(row.get("top")),
                    width=_integer(row.get("width")),
                    height=_integer(row.get("height")),
                )
            )
    return sorted(
        words,
        key=lambda item: (
            item.page,
            item.block,
            item.paragraph,
            item.line,
            item.word,
            item.top,
            item.left,
        ),
    )


def extract(tsv_path: Path, min_confidence: float) -> str:
    """Return layout-preserving text or an empty string for unreadable OCR.

    Confidence is an overall usability gate. Once the robust median passes,
    every non-empty word is retained, including an occasional low-confidence
    word in an otherwise valid sentence.
    """

    words = _read_words(tsv_path)
    if not words or _median([word.confidence for word in words]) < min_confidence:
        return ""

    lines: list[str] = []
    current_line: tuple[int, int, int, int] | None = None
    current_paragraph: tuple[int, int, int] | None = None
    current_words: list[str] = []
    for word in words:
        if current_line is None:
            current_line = word.line_key
            current_paragraph = word.paragraph_key
        elif word.line_key != current_line:
            if current_words:
                lines.append(" ".join(current_words))
            if word.paragraph_key != current_paragraph and current_words:
                lines.append("")
            current_words = []
            current_line = word.line_key
            current_paragraph = word.paragraph_key
        current_words.append(word.text)
    if current_words:
        lines.append(" ".join(current_words))
    return "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--min-confidence", type=float, required=True)
    parser.add_argument("tsv", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    if not math.isfinite(args.min_confidence) or not 0 <= args.min_confidence <= 100:
        parser.error("min-confidence must be between 0 and 100")
    args.output.write_text(extract(args.tsv, args.min_confidence), encoding="utf-8")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
