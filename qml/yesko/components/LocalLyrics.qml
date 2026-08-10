pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Services

Singleton {
    id: root

    readonly property string libraryPath: "/mnt/work/media/lyrics"
    readonly property string helperPath: "/mnt/work/PROJECTS/TERMINAL-DASHBOARD/CAELESTIA-CONTROL/bin/lyrics-library"
    readonly property bool busy: actionProcess.running
    property string actionSource: ""
    property string actionState: "idle"
    property string actionMessage: ""
    property bool refreshAfterExit

    function trackArgs(): list<string> {
        return [Lyrics.trackArtist || "Unknown Artist", Lyrics.trackTitle || "Unknown Title"];
    }

    function run(source: string, action: string, args: list<string>, refresh: bool): void {
        if (busy)
            return;
        actionSource = source;
        actionState = "loading";
        actionMessage = `${source}: Working…`;
        refreshAfterExit = refresh;
        actionProcess.exec([helperPath, action, ...args]);
    }

    function importFile(): void {
        run("Local", "import-dialog", trackArgs(), true);
    }

    function pasteLyrics(): void {
        run("Local", "paste-dialog", trackArgs(), true);
    }

    function youtubeCaptions(): void {
        run("YouTube", "youtube-captions", trackArgs(), true);
    }

    function saveCurrent(): void {
        const candidate = Lyrics.selectedCandidate;
        run("Original", "save-cache", [
            LyricsBackend.toString(candidate.backend),
            candidate.id || "",
            ...trackArgs()
        ], true);
    }

    function openLibrary(): void {
        Quickshell.execDetached([helperPath, "open"]);
    }

    function refresh(): void {
        Lyrics.refresh();
    }

    Process {
        id: actionProcess

        stdout: StdioCollector {}
        stderr: StdioCollector {
            id: errorOutput
        }

        onExited: exitCode => { // qmllint disable signal-handler-parameters
            if (exitCode === 0) {
                root.actionState = "success";
                root.actionMessage = `${root.actionSource}: Done`;
            } else if (exitCode === 2) {
                root.actionState = "idle";
                root.actionMessage = "";
            } else {
                root.actionState = "error";
                const detail = (errorOutput.text || "").trim().replace(/^ERROR:\s*/, "");
                root.actionMessage = `${root.actionSource}: ${detail || "Failed"}`;
            }
            if (exitCode === 0 && root.refreshAfterExit)
                Qt.callLater(() => Lyrics.refresh());
            root.refreshAfterExit = false;
        }
    }
}
