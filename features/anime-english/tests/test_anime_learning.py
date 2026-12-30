#!/usr/bin/env python3

import importlib.util
import json
import os
import tempfile
import unittest
from datetime import datetime, timezone
from pathlib import Path
from unittest import mock


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "src/anime_learning.py"

spec = importlib.util.spec_from_file_location("anime_learning", SOURCE)
anime = importlib.util.module_from_spec(spec)
assert spec.loader is not None
spec.loader.exec_module(anime)


class AnimeLearningTests(unittest.TestCase):
    def test_timestamp_to_seconds(self):
        self.assertEqual(
            anime.timestamp_seconds("00:17:20,125"),
            1040.125,
        )

    def test_parse_multiline_srt(self):
        cues = anime.parse_srt(
            "1\n"
            "00:00:01,000 --> 00:00:03,500\n"
            "First line\n"
            "Second line\n"
        )
        self.assertEqual(len(cues), 1)
        self.assertEqual(cues[0]["index"], 1)
        self.assertEqual(cues[0]["start"], 1.0)
        self.assertEqual(cues[0]["end"], 3.5)
        self.assertEqual(
            cues[0]["english"],
            "First line\nSecond line",
        )

    def test_match_inside_timeline(self):
        cues = [
            {"start": 1.0, "end": 2.0},
            {"start": 5.0, "end": 7.0},
            {"start": 10.0, "end": 12.0},
        ]
        self.assertIs(cues[1], anime.cue_at(cues, 6.25))

    def test_match_gap_returns_none(self):
        cues = [
            {"start": 1.0, "end": 2.0},
            {"start": 5.0, "end": 7.0},
        ]
        self.assertIsNone(anime.cue_at(cues, 3.0))

    def test_match_boundaries_are_inclusive(self):
        cues = [{"start": 10.0, "end": 12.0}]
        self.assertIs(cues[0], anime.cue_at(cues, 10.0))
        self.assertIs(cues[0], anime.cue_at(cues, 12.0))

    def test_example_file_validates(self):
        data = json.loads(
            (ROOT / "data/example.learning.json").read_text(
                encoding="utf-8"
            )
        )
        anime.validate_learning_data(data)


    def test_starred_cue_is_grouped_by_date_without_duplicates(self):
        with tempfile.TemporaryDirectory() as raw:
            starred = Path(raw) / "starred"
            cue = {
                "index": 7,
                "start": 12.5,
                "end": 15.0,
                "english": "Then shall we flee together?",
                "mongolian": "Тэгвэл хамт зугтах уу?",
                "vocabulary": [
                    {"term": "flee", "meaning": "зугтах"}
                ],
                "grammar": [
                    {"pattern": "shall we", "explanation": "санал болгох"}
                ],
            }
            fixed = datetime(
                2026, 8, 31, 9, 30,
                tzinfo=timezone.utc,
            )

            with mock.patch.dict(
                os.environ,
                {"YESKO_ANIME_STARRED_DIR": str(starred)},
                clear=False,
            ):
                first = anime.set_starred(
                    "/tmp/episode.learning.json",
                    cue,
                    True,
                    now=fixed,
                )
                second = anime.set_starred(
                    "/tmp/episode.learning.json",
                    cue,
                    True,
                    now=fixed,
                )

            daily = json.loads(
                (starred / "2026-08-31.json").read_text(
                    encoding="utf-8"
                )
            )
            index = json.loads(
                (starred / "index.json").read_text(
                    encoding="utf-8"
                )
            )

            self.assertTrue(first["starred"])
            self.assertTrue(second["starred"])
            self.assertEqual(len(daily["items"]), 1)
            self.assertEqual(daily["items"][0]["english"], cue["english"])
            self.assertEqual(
                daily["items"][0]["mongolian"],
                cue["mongolian"],
            )
            self.assertEqual(
                daily["items"][0]["vocabulary"],
                cue["vocabulary"],
            )
            self.assertEqual(
                daily["items"][0]["grammar"],
                cue["grammar"],
            )
            self.assertEqual(len(index["by_key"]), 1)

    def test_star_atomic_writes_leave_no_temporary_files(self):
        with tempfile.TemporaryDirectory() as raw:
            starred = Path(raw) / "starred"
            cue = {
                "index": 9,
                "start": 30,
                "end": 32,
                "english": "Atomic sentence",
                "mongolian": "Атомик өгүүлбэр",
                "vocabulary": [],
                "grammar": [],
            }

            with mock.patch.dict(
                os.environ,
                {"YESKO_ANIME_STARRED_DIR": str(starred)},
                clear=False,
            ):
                anime.set_starred(
                    "/tmp/atomic.learning.json",
                    cue,
                    True,
                    now=datetime(
                        2026, 8, 31, 10, 0,
                        tzinfo=timezone.utc,
                    ),
                )

            temporary = [
                path.name
                for path in starred.iterdir()
                if path.name.endswith(".tmp")
                or ".tmp." in path.name
            ]

            self.assertEqual(temporary, [])
            self.assertTrue(
                (starred / "2026-08-31.json").is_file()
            )
            self.assertTrue(
                (starred / "index.json").is_file()
            )

    def test_unstar_removes_item_from_original_date(self):
        with tempfile.TemporaryDirectory() as raw:
            starred = Path(raw) / "starred"
            cue = {
                "index": 2,
                "start": 1,
                "end": 3,
                "english": "A sentence",
                "mongolian": "Өгүүлбэр",
                "vocabulary": [],
                "grammar": [],
            }

            with mock.patch.dict(
                os.environ,
                {"YESKO_ANIME_STARRED_DIR": str(starred)},
                clear=False,
            ):
                anime.set_starred(
                    "/tmp/show.learning.json",
                    cue,
                    True,
                    now=datetime(
                        2026, 8, 30, 12, 0,
                        tzinfo=timezone.utc,
                    ),
                )
                result = anime.set_starred(
                    "/tmp/show.learning.json",
                    cue,
                    False,
                )

            daily = json.loads(
                (starred / "2026-08-30.json").read_text(
                    encoding="utf-8"
                )
            )
            index = json.loads(
                (starred / "index.json").read_text(
                    encoding="utf-8"
                )
            )

            self.assertFalse(result["starred"])
            self.assertEqual(daily["items"], [])
            self.assertEqual(index["by_key"], {})

    def test_corrupt_daily_file_recovers_from_live_backup(self):
        with tempfile.TemporaryDirectory() as raw:
            starred = Path(raw) / "starred"
            starred.mkdir()

            good = {
                "schema": 1,
                "date": "2026-08-31",
                "items": [],
            }
            backup = starred / "2026-08-31.backup.json"
            backup.write_text(
                json.dumps(good),
                encoding="utf-8",
            )
            live = starred / "2026-08-31.json"
            live.write_text("{broken", encoding="utf-8")

            recovered = anime._load_daily(
                live,
                "2026-08-31",
            )

            self.assertEqual(recovered, good)
            self.assertEqual(
                json.loads(live.read_text(encoding="utf-8")),
                good,
            )


    def test_rejects_unsorted_cues(self):
        data = {
            "schema": 1,
            "cues": [
                {
                    "index": 1,
                    "start": 5,
                    "end": 6,
                    "english": "A",
                    "mongolian": "A",
                },
                {
                    "index": 2,
                    "start": 2,
                    "end": 3,
                    "english": "B",
                    "mongolian": "B",
                },
            ],
        }
        with self.assertRaises(anime.AnimeLearningError):
            anime.validate_learning_data(data)


if __name__ == "__main__":
    unittest.main()
