#!/usr/bin/env python3
"""Noninteractive contract test for the local lyrics helper."""

from __future__ import annotations

import os
import subprocess
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
HELPER = ROOT / "bin" / "lyrics-library"


with tempfile.TemporaryDirectory() as temporary_name:
    temporary = Path(temporary_name)
    library = temporary / "library"
    cache = temporary / "cache"
    environment = {
        **os.environ,
        "YESKO_LYRICS_DIR": str(library),
        "YESKO_LYRICS_CACHE": str(cache),
    }

    subprocess.run([HELPER, "init"], env=environment, check=True, capture_output=True, text=True)
    assert library.is_dir()

    source = temporary / "source.lrc"
    source.write_text("[00:00.00]First\n[00:04.20]Second\n", encoding="utf-8")
    result = subprocess.run(
        [HELPER, "import-file", source, "Artist/Name", "Song\\Name"],
        env=environment,
        check=True,
        capture_output=True,
        text=True,
    )
    imported = Path(result.stdout.strip())
    assert imported == library / "Artist_Name - Song_Name.lrc"
    assert imported.read_bytes() == source.read_bytes()
    assert not list(library.glob(".*.tmp"))

    cached = cache / "LRCLIB" / "123.lrc"
    cached.parent.mkdir(parents=True)
    cached.write_text("[00:01.00]Cached\n", encoding="utf-8")
    subprocess.run(
        [HELPER, "save-cache", "LRCLIB", "123", "Artist", "Cached Song"],
        env=environment,
        check=True,
        capture_output=True,
        text=True,
    )
    assert (library / "Artist - Cached Song.lrc").is_file()

    invalid = temporary / "plain.txt"
    invalid.write_text("no timestamps\n", encoding="utf-8")
    rejected = subprocess.run(
        [HELPER, "import-file", invalid, "Artist", "Invalid"],
        env=environment,
        check=False,
        capture_output=True,
        text=True,
    )
    assert rejected.returncode == 3
    assert not (library / "Artist - Invalid.lrc").exists()

    traversal = subprocess.run(
        [HELPER, "save-cache", "LRCLIB", "../123", "Artist", "Unsafe"],
        env=environment,
        check=False,
        capture_output=True,
        text=True,
    )
    assert traversal.returncode == 3

print("PASS: local lyrics import, cache save, validation, and atomic writes")
