#!/usr/bin/env python3

import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
QML = (
    ROOT
    / "01-YESKO-CORE"
    / "02-GUI-DESIGN"
    / "qml"
    / "yesko"
    / "components"
)


class QmlContractTests(unittest.TestCase):
    def test_timeline_uses_caelestia_player_directly(self):
        text = (QML / "AnimeEnglish.qml").read_text(encoding="utf-8")

        self.assertIn("Players.active", text)
        self.assertIn("player.position", text)
        self.assertIn("positionChanged()", text)

        self.assertNotIn("playerctl", text)
        self.assertNotIn("Process", text)

    def test_two_independent_geometries_exist(self):
        text = (QML / "AnimeEnglish.qml").read_text(encoding="utf-8")

        for token in (
            "translationX",
            "translationY",
            "translationWidth",
            "translationHeight",
            "studyX",
            "studyY",
            "studyWidth",
            "studyHeight",
        ):
            self.assertIn(token, text)

    def test_overlay_is_wayland_overlay_layer(self):
        text = (
            QML / "AnimeEnglishOverlayHost.qml"
        ).read_text(encoding="utf-8")

        self.assertIn("WlrLayer.Overlay", text)
        self.assertIn("AnimeTranslationPanel", text)
        self.assertIn("AnimeStudyPanel", text)

    def test_panels_are_independently_resizable(self):
        translation = (
            QML / "AnimeTranslationPanel.qml"
        ).read_text(encoding="utf-8")

        study = (
            QML / "AnimeStudyPanel.qml"
        ).read_text(encoding="utf-8")

        self.assertIn('beginResize(', translation)
        self.assertIn('"translation"', translation)

        self.assertIn('beginResize(', study)
        self.assertIn('"study"', study)


    def test_ycc_anime_page_is_runtime_reachable(self):
        registry = (
            ROOT
            / "01-YESKO-CORE"
            / "02-GUI-DESIGN"
            / "qml"
            / "yesko"
            / "PageRegistry.qml"
        ).read_text(encoding="utf-8")

        components = (
            ROOT
            / "01-YESKO-CORE"
            / "02-GUI-DESIGN"
            / "qml"
            / "yesko"
            / "PageCompRegistry.qml"
        ).read_text(encoding="utf-8")

        others = (
            ROOT
            / "01-YESKO-CORE"
            / "02-GUI-DESIGN"
            / "qml"
            / "yesko"
            / "pages"
            / "OthersPage.qml"
        ).read_text(encoding="utf-8")

        page = (
            ROOT
            / "01-YESKO-CORE"
            / "02-GUI-DESIGN"
            / "qml"
            / "yesko"
            / "pages"
            / "AnimeEnglishPage.qml"
        ).read_text(encoding="utf-8")

        self.assertIn('id: "anime-english"', registry)
        self.assertIn('label: "Anime English"', registry)

        self.assertLess(
            registry.index('id: "anime-english"'),
            registry.index('id: "others"'),
        )

        self.assertIn("Component { AnimeEnglishPage {} }", components)
        self.assertNotIn("animeEnglishSubPageIndex", others)
        self.assertNotIn(
            'status: "Timeline-synced translation and study overlay"',
            others,
        )
        self.assertIn("isSubPage: false", page)

    def test_study_table_renders_all_learning_items(self):
        study = (QML / "AnimeStudyPanel.qml").read_text(
            encoding="utf-8"
        )

        self.assertIn("root.vocabulary.length", study)
        self.assertIn("+ root.grammar.length", study)
        self.assertIn("root.vocabulary[index]", study)
        self.assertIn("root.grammar[", study)
        self.assertNotIn("vocabulary.slice(0, 3)", study)
        self.assertNotIn("grammar.slice(0, 1)", study)

    def test_star_button_uses_backend_and_persistent_daily_index(self):
        state = (QML / "AnimeEnglish.qml").read_text(
            encoding="utf-8"
        )
        study = (QML / "AnimeStudyPanel.qml").read_text(
            encoding="utf-8"
        )
        host = (QML / "AnimeEnglishOverlayHost.qml").read_text(
            encoding="utf-8"
        )
        integration = (
            ROOT
            / "01-YESKO-CORE"
            / "02-GUI-DESIGN"
            / "qml"
            / "yesko"
            / "YeskoIntegration.qml"
        ).read_text(encoding="utf-8")

        self.assertIn(
            '"/08-ANIME-ENGLISH/data/starred/index.json"',
            state,
        )
        self.assertIn("property var starredIndex", state)
        self.assertIn("function cueStarKey", state)
        self.assertIn("function isCueStarred", state)
        self.assertIn("currentCueStarred", state)
        self.assertIn("function applyStarResult", state)
        self.assertIn("id: starredIndexView", state)
        self.assertIn("watchChanges: true", state)

        self.assertIn("required property var backend", study)
        self.assertIn('icon:', study)
        self.assertIn('"star"', study)
        self.assertIn('"star_outline"', study)
        self.assertIn(
            'root.backend.runAction(',
            study,
        )
        self.assertIn('"anime"', study)
        self.assertIn('"star_set"', study)
        self.assertIn("JSON.stringify(root.cue)", study)
        self.assertIn("AnimeEnglish.applyStarResult(result)", study)

        self.assertIn("required property var backend", host)
        self.assertIn("backend: root.backend", host)
        self.assertIn(
            "backend: WindowFactory.backend",
            integration,
        )

    def test_panels_use_hover_press_and_drag_cursor_contract(self):
        for filename in (
            "AnimeTranslationPanel.qml",
            "AnimeStudyPanel.qml",
        ):
            panel = (QML / filename).read_text(
                encoding="utf-8"
            )

            self.assertIn("HoverHandler {", panel)
            self.assertIn("id: moveHover", panel)
            self.assertIn("PointHandler {", panel)
            self.assertIn("id: movePress", panel)
            self.assertIn("movePress.active", panel)
            self.assertIn(
                "enabled: !resizeHover.hovered",
                panel,
            )
            self.assertIn(
                "cursorShape: Qt.ClosedHandCursor",
                panel,
            )
            self.assertIn("id: resizeHover", panel)
            self.assertRegex(
                panel,
                r"cursorShape: Qt\.Size(?:Ver|Hor)Cursor",
            )

    def test_content_fit_and_single_axis_resize_contract(self):
        translation = (
            QML / "AnimeTranslationPanel.qml"
        ).read_text(encoding="utf-8")
        study = (
            QML / "AnimeStudyPanel.qml"
        ).read_text(encoding="utf-8")
        state = (
            QML / "AnimeEnglish.qml"
        ).read_text(encoding="utf-8")

        self.assertIn(
            "translationText.implicitWidth",
            translation,
        )
        self.assertIn(
            "wrapMode: Text.NoWrap",
            translation,
        )
        self.assertIn(
            "cursorShape: Qt.SizeVerCursor",
            translation,
        )

        self.assertIn(
            "rowsColumn.height",
            study,
        )
        self.assertIn(
            "autoPanelHeight",
            study,
        )
        self.assertIn(
            "cursorShape: Qt.SizeHorCursor",
            study,
        )

        self.assertIn(
            "translationHeight = height;",
            state,
        )
        self.assertIn(
            "studyWidth = width;",
            state,
        )
        self.assertNotIn(
            "translationWidth = width;",
            state,
        )
        self.assertNotIn(
            "studyHeight = height;",
            state,
        )


    def test_plain_srt_uses_single_subtitle_popup_and_shared_controls(self):
        state = (QML / "AnimeEnglish.qml").read_text(encoding="utf-8")
        translation = (QML / "AnimeTranslationPanel.qml").read_text(encoding="utf-8")
        study = (QML / "AnimeStudyPanel.qml").read_text(encoding="utf-8")
        page = (
            ROOT / "01-YESKO-CORE" / "02-GUI-DESIGN" / "qml"
            / "yesko" / "pages" / "AnimeEnglishPage.qml"
        ).read_text(encoding="utf-8")
        picker = (ROOT / "08-ANIME-ENGLISH" / "bin" / "anime-learning-file-picker").read_text(encoding="utf-8")

        self.assertIn("plainSrtMode", state)
        self.assertIn("function parseSrtData", state)
        self.assertIn('endsWith(".srt")', state)
        self.assertIn("!AnimeEnglish.plainSrtMode", study)
        self.assertIn("AnimeEnglish.plainSrtMode", translation)
        self.assertIn("AnimeEnglish.currentCue?.english", translation)
        self.assertIn("AnimeEnglish.show()", page)
        self.assertIn("AnimeEnglish.hotkeyPressed()", (QML.parent / "YeskoIntegration.qml").read_text(encoding="utf-8"))
        self.assertIn("AnimeEnglish.setPauseWithOverlay(value)", page)
        self.assertIn('text: "Anime English"', page)
        self.assertIn('text: "Ctrl + Alt + E"', page)
        self.assertIn('text: "Pause video with overlay"', page)
        self.assertIn('label: "Learning file"', page)
        self.assertIn('label: "Subtitle file (.srt)"', page)
        self.assertIn('AnimeEnglish.setSubtitleFile(selectedPath)', page)
        self.assertIn('"--learning"', page)
        self.assertIn('"--srt"', page)
        self.assertIn('property string subtitleFile', state)
        self.assertIn('property string sourceMode', state)
        self.assertIn('readonly property string activeSourceFile', state)
        self.assertIn('sourceMode = "learning"', state)
        self.assertIn('sourceMode = "srt"', state)
        self.assertIn('source_filter.add_pattern("*.srt")', picker)
        self.assertIn('source_filter.add_pattern("*.learning.json")', picker)



if __name__ == "__main__":
    unittest.main()
