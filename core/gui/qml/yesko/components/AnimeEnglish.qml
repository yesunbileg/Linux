pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

Singleton {
    id: root

    readonly property string projectRoot:
        Quickshell.env("YESKO_PROJECT_ROOT")
        || (Quickshell.env("HOME") + "/YESKO-CONTROL-CENTER")

    property string learningFile:
        projectRoot + "/08-ANIME-ENGLISH/data/example.learning.json"
    property string subtitleFile: ""
    property string sourceMode: "learning"

    readonly property string activeSourceFile:
        sourceMode === "srt" && subtitleFile.length
            ? subtitleFile
            : learningFile

    readonly property string stateFilePath:
        (Quickshell.env("HOME") || "")
        + "/.local/state/quickshell/caelestia/yesko-anime-english.json"

    readonly property string starredIndexFile:
        projectRoot + "/08-ANIME-ENGLISH/data/starred/index.json"

    property var starredIndex: ({ schema: 1, by_key: ({}) })

    property bool enabled: false
    property bool overlayVisible: true
    property bool translationVisible: true
    property bool studyVisible: true
    property string format: "format1"

    // Ctrl+Alt+E behaviour.
    property bool pauseWithOverlay: false

    // Playback ownership is transient and never persisted.
    property bool overlayPausedPlayback: false
    property var overlayPausedPlayer: null

    property string screenName: ""

    // Translation panel — completely independent geometry.
    property real translationX: 60
    property real translationY: 500
    property real translationWidth: 480
    property real translationHeight: 72

    // Stable centre anchor for the translation popup.
    // -1 means: initialise from the currently visible legacy geometry.
    property real translationCenterX: -1
    property real translationCenterY: -1

    readonly property bool translationCenterReady:
        translationCenterX >= 0
        && translationCenterY >= 0

    // Vocabulary + grammar panel — completely independent geometry.
    property real studyX: 850
    property real studyY: 430
    property real studyWidth: 620
    property real studyHeight: 320

    // Stable centre anchor for the study/table popup.
    property real studyCenterX: -1
    property real studyCenterY: -1

    readonly property bool studyCenterReady:
        studyCenterX >= 0
        && studyCenterY >= 0

    property real translationFontScale: 1.0
    property real studyFontScale: 1.0

    property var learningData: ({ schema: 1, cues: [] })
    readonly property bool plainSrtMode:
        sourceMode === "srt"
    property var currentCue: null
    property int currentCueIndex: -1
    property real currentPosition: -1

    property string activeDragPanel: ""
    property string activeResizePanel: ""
    property real pressX: 0
    property real pressY: 0
    property real startX: 0
    property real startY: 0
    property real startWidth: 0
    property real startHeight: 0

    readonly property var activePlayer: Players.active

    function clamp(value: real, minimum: real, maximum: real): real {
        return Math.max(minimum, Math.min(value, maximum));
    }

    function finite(value: var, fallback: real, minimum: real, maximum: real): real {
        const number = Number(value);
        return Number.isFinite(number)
            ? clamp(number, minimum, maximum)
            : fallback;
    }

    function cueForPosition(position: real): var {
        const cues = learningData?.cues ?? [];
        let low = 0;
        let high = cues.length - 1;

        while (low <= high) {
            const middle = Math.floor((low + high) / 2);
            const cue = cues[middle];
            const start = Number(cue.start);
            const end = Number(cue.end);

            if (position < start)
                high = middle - 1;
            else if (position > end)
                low = middle + 1;
            else
                return { cue: cue, index: middle };
        }

        return null;
    }

    function syncCurrentCue(): void {
        const player = activePlayer;
        if (!player) {
            currentPosition = -1;
            currentCue = null;
            currentCueIndex = -1;
            return;
        }

        currentPosition = Number(player.position ?? -1);

        if (currentPosition < 0) {
            currentCue = null;
            currentCueIndex = -1;
            return;
        }

        const match = cueForPosition(currentPosition);
        currentCue = match?.cue ?? null;
        currentCueIndex = match?.index ?? -1;
    }

    function srtTimestampSeconds(value: string): real {
        const match = String(value ?? "").trim().match(
            /^(\d{2}):(\d{2}):(\d{2})[,.](\d{3})$/
        );
        if (!match)
            return -1;

        const hours = Number(match[1]);
        const minutes = Number(match[2]);
        const seconds = Number(match[3]);
        const millis = Number(match[4]);
        if (minutes > 59 || seconds > 59)
            return -1;

        return hours * 3600 + minutes * 60 + seconds + millis / 1000;
    }

    function parseSrtData(raw: string): var {
        const normalized = String(raw ?? "")
            .replace(/^\uFEFF/, "")
            .replace(/\r\n/g, "\n")
            .replace(/\r/g, "\n")
            .trim();
        if (!normalized.length)
            return { schema: 1, sourceFormat: "srt", cues: [] };

        const blocks = normalized.split(/\n{2,}/);
        const cues = [];
        for (let blockIndex = 0; blockIndex < blocks.length; ++blockIndex) {
            const lines = blocks[blockIndex].split("\n");
            if (lines.length < 3)
                throw new Error("Invalid SRT block " + (blockIndex + 1));

            const index = Number(lines[0].trim());
            const timeline = lines[1].split("-->");
            if (!Number.isInteger(index) || timeline.length !== 2)
                throw new Error("Invalid SRT cue " + (blockIndex + 1));

            const start = srtTimestampSeconds(timeline[0]);
            const end = srtTimestampSeconds(timeline[1]);
            if (start < 0 || end < start)
                throw new Error("Invalid SRT timeline " + index);

            cues.push({
                index: index,
                start: start,
                end: end,
                english: lines.slice(2).join("\n").trim(),
                mongolian: "",
                vocabulary: [],
                grammar: []
            });
        }

        return { schema: 1, sourceFormat: "srt", cues: cues };
    }

    function loadLearningData(): void {
        const raw = learningView.text();
        if (!raw) {
            learningData = { schema: 1, cues: [] };
            currentCue = null;
            currentCueIndex = -1;
            return;
        }

        try {
            const isSrt = activeSourceFile.toLowerCase().endsWith(".srt");
            const parsed = isSrt ? parseSrtData(raw) : JSON.parse(raw);
            learningData =
                parsed?.schema === 1 && Array.isArray(parsed?.cues)
                    ? parsed
                    : { schema: 1, cues: [] };
            syncCurrentCue();
        } catch (error) {
            console.warn("AnimeEnglish: invalid learning/subtitle file:", error);
            learningData = { schema: 1, cues: [] };
            currentCue = null;
            currentCueIndex = -1;
        }
    }

    function setLearningFile(path: string): void {
        const value = String(path ?? "").trim();
        if (!value.length)
            return;

        const home = Quickshell.env("HOME") || "";
        learningFile = value.startsWith("~/")
            ? home + value.slice(1)
            : value;
        sourceMode = "learning";

        saveState();
        Qt.callLater(loadLearningData);
    }

    function setSubtitleFile(path: string): void {
        const value = String(path ?? "").trim();
        if (!value.length)
            return;

        const home = Quickshell.env("HOME") || "";
        subtitleFile = value.startsWith("~/")
            ? home + value.slice(1)
            : value;
        sourceMode = "srt";

        saveState();
        Qt.callLater(loadLearningData);
    }

    function cueStarKey(cue: var): string {
        if (!cue)
            return "";

        const index = Number(cue.index);
        const start = Number(cue.start);
        const end = Number(cue.end);

        if (!Number.isFinite(index)
                || !Number.isFinite(start)
                || !Number.isFinite(end))
            return "";

        return [
            learningFile,
            String(Math.trunc(index)),
            start.toFixed(6),
            end.toFixed(6),
            String(cue.english ?? "")
        ].join("\u001f");
    }

    function isCueStarred(cue: var): bool {
        const key = cueStarKey(cue);
        if (!key.length)
            return false;

        const byKey = starredIndex?.by_key ?? ({});
        return byKey[key] !== undefined;
    }

    readonly property bool currentCueStarred:
        isCueStarred(currentCue)

    function loadStarredIndex(): void {
        const raw = starredIndexView.text();

        if (!raw) {
            starredIndex = { schema: 1, by_key: ({}) };
            return;
        }

        try {
            const parsed = JSON.parse(raw);
            starredIndex =
                parsed?.schema === 1
                && parsed?.by_key !== null
                && typeof parsed?.by_key === "object"
                    ? parsed
                    : { schema: 1, by_key: ({}) };
        } catch (error) {
            console.warn("AnimeEnglish: invalid starred index:", error);
            starredIndex = { schema: 1, by_key: ({}) };
        }
    }

    function applyStarResult(result: var): void {
        if (!result || typeof result.cue_key !== "string")
            return;

        const next = Object.assign(
            {},
            starredIndex?.by_key ?? ({})
        );

        if (result.starred === true) {
            next[result.cue_key] = {
                id: String(result.item_id ?? ""),
                date: String(result.date ?? "")
            };
        } else {
            delete next[result.cue_key];
        }

        starredIndex = {
            schema: 1,
            by_key: next
        };

        Qt.callLater(loadStarredIndex);
    }

    function setFormat(value: string): void {
        format = value === "format12" ? "format12" : "format1";
        saveState();
    }

    function releaseOverlayPause(): void {
        const player = overlayPausedPlayer;
        const shouldResume = overlayPausedPlayback;

        overlayPausedPlayback = false;
        overlayPausedPlayer = null;

        if (shouldResume
                && player
                && (player.canPlay ?? false))
            player.play();
    }

    function setPauseWithOverlay(value: bool): void {
        const next = value === true;

        if (pauseWithOverlay === next)
            return;

        pauseWithOverlay = next;

        // Turning the setting off must never leave a video paused
        // by Anime English.
        if (!pauseWithOverlay)
            releaseOverlayPause();

        saveState();
    }


    function show(): void {
        enabled = true;
        overlayVisible = true;
        translationVisible = true;
        studyVisible = true;
        syncCurrentCue();
        saveState();
    }

    function hide(): void {
        releaseOverlayPause();

        enabled = false;
        overlayVisible = false;
        activeDragPanel = "";
        activeResizePanel = "";
        saveState();
    }

    function toggle(): void {
        if (enabled)
            hide();
        else
            show();
    }

    function showOverlay(): void {
        if (!enabled)
            return;

        overlayVisible = true;
        syncCurrentCue();

        overlayPausedPlayback = false;
        overlayPausedPlayer = null;

        if (pauseWithOverlay) {
            const player = activePlayer;

            // Remember ownership only if Anime English actually
            // paused something that was playing.
            if (player
                    && (player.isPlaying ?? false)
                    && (player.canPause ?? false)) {
                overlayPausedPlayer = player;
                overlayPausedPlayback = true;
                player.pause();
            }
        }

        saveState();
    }

    function hideOverlay(): void {
        if (!enabled)
            return;

        overlayVisible = false;
        activeDragPanel = "";
        activeResizePanel = "";

        releaseOverlayPause();
        saveState();
    }

    function toggleOverlay(): void {
        if (!enabled)
            return;

        if (overlayVisible)
            hideOverlay();
        else
            showOverlay();
    }



    function hotkeyPressed(): void {
        toggleOverlay();
    }


    function panelX(panel: string): real {
        return panel === "translation" ? translationX : studyX;
    }

    function panelY(panel: string): real {
        return panel === "translation" ? translationY : studyY;
    }

    function panelWidth(panel: string): real {
        return panel === "translation"
            ? translationWidth
            : studyWidth;
    }

    function panelHeight(panel: string): real {
        return panel === "translation"
            ? translationHeight
            : studyHeight;
    }

    function initializeTranslationCenter(
        centerX: real,
        centerY: real
    ): void {
        if (translationCenterReady)
            return;

        const x = Number(centerX);
        const y = Number(centerY);

        if (!Number.isFinite(x) || !Number.isFinite(y))
            return;

        translationCenterX = x;
        translationCenterY = y;
        saveState();
    }

    function initializeStudyCenter(
        centerX: real,
        centerY: real
    ): void {
        if (studyCenterReady)
            return;

        const x = Number(centerX);
        const y = Number(centerY);

        if (!Number.isFinite(x) || !Number.isFinite(y))
            return;

        studyCenterX = x;
        studyCenterY = y;
        saveState();
    }

    function beginStudyDrag(
        sceneX: real,
        sceneY: real,
        centerX: real,
        centerY: real
    ): void {
        if (activeResizePanel.length)
            return;

        initializeStudyCenter(centerX, centerY);

        if (!studyCenterReady)
            return;

        activeDragPanel = "study";
        pressX = sceneX;
        pressY = sceneY;
        startX = studyCenterX;
        startY = studyCenterY;
    }

    function dragStudyTo(
        sceneX: real,
        sceneY: real,
        screenWidth: real,
        screenHeight: real,
        expandedWidth: real,
        expandedHeight: real
    ): void {
        if (activeDragPanel !== "study")
            return;

        const halfWidth = Math.min(
            Math.max(0, expandedWidth / 2),
            screenWidth / 2
        );

        const halfHeight = Math.min(
            Math.max(0, expandedHeight / 2),
            screenHeight / 2
        );

        studyCenterX = clamp(
            startX + sceneX - pressX,
            halfWidth,
            Math.max(
                halfWidth,
                screenWidth - halfWidth
            )
        );

        studyCenterY = clamp(
            startY + sceneY - pressY,
            halfHeight,
            Math.max(
                halfHeight,
                screenHeight - halfHeight
            )
        );
    }

    function resizeStudyTo(
        sceneX: real,
        sceneY: real,
        screenWidth: real,
        screenHeight: real
    ): void {
        if (activeResizePanel !== "study")
            return;

        const centerX =
            studyCenterReady
                ? studyCenterX
                : studyX + studyWidth / 2;

        const availableHalfWidth = Math.max(
            0,
            Math.min(
                centerX,
                screenWidth - centerX
            )
        );

        const maximumWidth = Math.max(
            420,
            availableHalfWidth * 2
        );

        // Right edge follows the pointer while width expands
        // equally left + right around the stable centre.
        studyWidth = clamp(
            startWidth + (sceneX - pressX) * 2,
            420,
            maximumWidth
        );
    }

    function beginTranslationDrag(
        sceneX: real,
        sceneY: real,
        centerX: real,
        centerY: real
    ): void {
        if (activeResizePanel.length)
            return;

        initializeTranslationCenter(centerX, centerY);

        if (!translationCenterReady)
            return;

        activeDragPanel = "translation";
        pressX = sceneX;
        pressY = sceneY;
        startX = translationCenterX;
        startY = translationCenterY;
    }

    function dragTranslationTo(
        sceneX: real,
        sceneY: real,
        screenWidth: real,
        screenHeight: real,
        expandedWidth: real,
        expandedHeight: real
    ): void {
        if (activeDragPanel !== "translation")
            return;

        const halfWidth = Math.min(
            Math.max(0, expandedWidth / 2),
            screenWidth / 2
        );

        const halfHeight = Math.min(
            Math.max(0, expandedHeight / 2),
            screenHeight / 2
        );

        translationCenterX = clamp(
            startX + sceneX - pressX,
            halfWidth,
            Math.max(halfWidth, screenWidth - halfWidth)
        );

        translationCenterY = clamp(
            startY + sceneY - pressY,
            halfHeight,
            Math.max(halfHeight, screenHeight - halfHeight)
        );
    }

    function resizeTranslationTo(
        sceneX: real,
        sceneY: real,
        screenWidth: real,
        screenHeight: real
    ): void {
        if (activeResizePanel !== "translation")
            return;

        const centerY =
            translationCenterReady
                ? translationCenterY
                : translationY + translationHeight / 2;

        const availableHalfHeight = Math.max(
            0,
            Math.min(
                centerY,
                screenHeight - centerY
            )
        );

        const maximumHeight = Math.max(
            72,
            availableHalfHeight * 2
        );

        // Bottom edge follows the pointer while the popup
        // grows equally upward and downward from its centre.
        translationHeight = clamp(
            startHeight + (sceneY - pressY) * 2,
            72,
            maximumHeight
        );
    }

    function beginDrag(panel: string, sceneX: real, sceneY: real): void {
        if (activeResizePanel.length)
            return;

        activeDragPanel = panel;
        pressX = sceneX;
        pressY = sceneY;
        startX = panelX(panel);
        startY = panelY(panel);
    }

    function dragTo(
        panel: string,
        sceneX: real,
        sceneY: real,
        screenWidth: real,
        screenHeight: real
    ): void {
        if (activeDragPanel !== panel)
            return;

        const width = panelWidth(panel);
        const height = panelHeight(panel);

        const nextX = clamp(
            startX + sceneX - pressX,
            0,
            Math.max(0, screenWidth - width)
        );

        const nextY = clamp(
            startY + sceneY - pressY,
            0,
            Math.max(0, screenHeight - height)
        );

        if (panel === "translation") {
            translationX = nextX;
            translationY = nextY;
        } else {
            studyX = nextX;
            studyY = nextY;
        }
    }

    function endDrag(panel: string): void {
        if (activeDragPanel !== panel)
            return;

        activeDragPanel = "";
        saveState();
    }

    function beginResize(panel: string, sceneX: real, sceneY: real): void {
        if (activeDragPanel.length)
            return;

        activeResizePanel = panel;
        pressX = sceneX;
        pressY = sceneY;
        startWidth = panelWidth(panel);
        startHeight = panelHeight(panel);
    }

    function resizeTo(
        panel: string,
        sceneX: real,
        sceneY: real,
        screenWidth: real,
        screenHeight: real
    ): void {
        if (activeResizePanel !== panel)
            return;

        if (panel === "translation") {
            resizeTranslationTo(
                sceneX,
                sceneY,
                screenWidth,
                screenHeight
            );
            return;
        }


        const x = panelX(panel);
        const y = panelY(panel);

        const minWidth = panel === "translation" ? 280 : 420;
        const minHeight = panel === "translation" ? 72 : 180;

        const width = clamp(
            startWidth + sceneX - pressX,
            minWidth,
            Math.max(minWidth, screenWidth - x)
        );

        const height = clamp(
            startHeight + sceneY - pressY,
            minHeight,
            Math.max(minHeight, screenHeight - y)
        );

        if (panel === "translation") {
            // Translation width is content-driven.
            translationHeight = height;
        } else {
            // Study height is content-driven.
            studyWidth = width;
        }
    }

    function endResize(panel: string): void {
        if (activeResizePanel !== panel)
            return;

        activeResizePanel = "";
        saveState();
    }

    function resetGeometry(): void {
        translationX = 60;
        translationY = 500;
        translationWidth = 480;
        translationHeight = 72;

        translationCenterX = 300;
        translationCenterY = 536;

        studyX = 850;
        studyY = 430;
        studyWidth = 620;
        studyHeight = 320;

        studyCenterX = -1;
        studyCenterY = -1;

        translationFontScale = 1.0;
        studyFontScale = 1.0;

        saveState();
    }

    function loadState(): void {
        const raw = stateView.text();
        if (!raw)
            return;

        try {
            const state = JSON.parse(raw);

            enabled = state.enabled === true;
            overlayVisible = state.overlayVisible !== false;

            if (typeof state.learningFile === "string"
                    && state.learningFile.length)
                learningFile = state.learningFile;

            if (typeof state.subtitleFile === "string")
                subtitleFile = state.subtitleFile;

            if (state.sourceMode === "srt" && subtitleFile.length)
                sourceMode = "srt";
            else if (state.sourceMode === "learning")
                sourceMode = "learning";
            else if (learningFile.toLowerCase().endsWith(".srt")) {
                // Migrate the first SRT implementation, which reused learningFile.
                subtitleFile = learningFile;
                learningFile = projectRoot
                    + "/08-ANIME-ENGLISH/data/example.learning.json";
                sourceMode = "srt";
            }

            translationVisible =
                state.translationVisible !== false;
            studyVisible =
                state.studyVisible !== false;

            pauseWithOverlay =
                typeof state.pauseWithOverlay === "boolean"
                    ? state.pauseWithOverlay
                    : state.pauseOnHold === true;

            format =
                state.format === "format12"
                    ? "format12"
                    : "format1";

            screenName =
                typeof state.screenName === "string"
                    ? state.screenName
                    : "";

            translationX =
                finite(state.translationX, translationX, 0, 32768);
            translationY =
                finite(state.translationY, translationY, 0, 32768);
            translationWidth =
                finite(state.translationWidth, translationWidth, 280, 32768);
            translationHeight =
                finite(state.translationHeight, translationHeight, 72, 32768);

            translationCenterX =
                finite(
                    state.translationCenterX,
                    translationCenterX,
                    -1,
                    32768
                );

            translationCenterY =
                finite(
                    state.translationCenterY,
                    translationCenterY,
                    -1,
                    32768
                );

            studyX =
                finite(state.studyX, studyX, 0, 32768);
            studyY =
                finite(state.studyY, studyY, 0, 32768);
            studyWidth =
                finite(state.studyWidth, studyWidth, 420, 32768);
            studyHeight =
                finite(state.studyHeight, studyHeight, 180, 32768);

            studyCenterX =
                finite(
                    state.studyCenterX,
                    studyCenterX,
                    -1,
                    32768
                );

            studyCenterY =
                finite(
                    state.studyCenterY,
                    studyCenterY,
                    -1,
                    32768
                );

            translationFontScale =
                finite(
                    state.translationFontScale,
                    translationFontScale,
                    0.5,
                    3.0
                );

            studyFontScale =
                finite(
                    state.studyFontScale,
                    studyFontScale,
                    0.5,
                    3.0
                );
        } catch (error) {
            console.warn("AnimeEnglish: invalid state:", error);
        }
    }

    function saveState(): void {
        stateView.setText(JSON.stringify({
            schema: 1,
            enabled: enabled,
            overlayVisible: overlayVisible,
            learningFile: learningFile,
            subtitleFile: subtitleFile,
            sourceMode: sourceMode,
            translationVisible: translationVisible,
            studyVisible: studyVisible,
            pauseWithOverlay: pauseWithOverlay,
            format: format,
            screenName: screenName,

            translationX: Math.round(translationX),
            translationY: Math.round(translationY),
            translationWidth: Math.round(translationWidth),
            translationHeight: Math.round(translationHeight),
            translationCenterX:
                Math.round(translationCenterX),
            translationCenterY:
                Math.round(translationCenterY),

            studyX: Math.round(studyX),
            studyY: Math.round(studyY),
            studyWidth: Math.round(studyWidth),
            studyHeight: Math.round(studyHeight),
            studyCenterX:
                Math.round(studyCenterX),
            studyCenterY:
                Math.round(studyCenterY),

            translationFontScale: translationFontScale,
            studyFontScale: studyFontScale
        }, null, 2) + "\n");
    }

    Component.onCompleted: {
        loadState();
        Qt.callLater(loadLearningData);
        Qt.callLater(loadStarredIndex);
    }

    Connections {
        target: root.activePlayer

        function onPostTrackChanged(): void {
            root.syncCurrentCue();
        }
    }

    Timer {
        interval: 200
        repeat: true
        running:
            root.enabled
            && root.overlayVisible
            && root.activePlayer !== null
            && (root.activePlayer?.isPlaying ?? false)

        triggeredOnStart: true

        onTriggered: {
            // Caelestia itself uses this pattern because MPRIS position
            // is not continuously emitted while media is playing.
            root.activePlayer?.positionChanged();
            root.syncCurrentCue();
        }
    }

    FileView {
        id: learningView
        path: root.activeSourceFile
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: root.loadLearningData()
    }

    FileView {
        id: stateView
        path: root.stateFilePath
        blockLoading: true
        atomicWrites: true
        watchChanges: true
        printErrors: false
    }

    FileView {
        id: starredIndexView
        path: root.starredIndexFile
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: root.loadStarredIndex()
    }
}
