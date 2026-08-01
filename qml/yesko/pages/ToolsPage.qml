pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import qs.components
import qs.components.controls
import qs.modules.nexus.common
import qs.modules.yesko.components
import qs.modules.yesko.design
import qs.modules.yesko.visuals

PageBase {
    id: root
    required property var backend
    title: "Tools"

    property var frames: []
    property bool frameFolderLoaded: false
    property bool frameListTruncated: false
    property int discoveredFrameCount: 0
    property string frameLoadError: ""
    property int currentFrameIndex: 0
    property int anchorXValue: parsePositiveInt(backend.formValue("align", "anchor_x"), -1)
    property int footLineValue: parsePositiveInt(backend.formValue("align", "foot_line"), -1)
    property int rangeStartValue: parseRangePart(backend.formValue("align", "range"), 0, 1)
    property int rangeEndValue: parseRangePart(backend.formValue("align", "range"), 1, 1)
    property int fpsValue: parsePositiveInt(backend.formValue("align", "fps"), 24)
    property bool advancedExpanded: false

    readonly property var data: backend.moduleData("tools")
    readonly property var installed: data.tools ?? ({})
    readonly property bool compact: width < DesignMetrics.compactContentWidth
    readonly property bool toolsBusy: backend.busy && backend.operationOwnerPage === "tools"
    readonly property bool loadingFrames: toolsBusy && backend.operationAction === "frame_list"
    readonly property var latestToolsOperation: backend.operationHistory.find(operation => operation.ownerPage === "tools") ?? ({})
    readonly property var launcherAvailability: ({
        syncthing: installed.syncthing === true,
        codex: installed.codex === true && installed.terminal === true,
        claude: installed.claude === true && installed.terminal === true,
        gemini: installed.gemini === true && installed.terminal === true
    })
    readonly property string sourcePath: backend.formValue("align", "source")
    readonly property string anchorMode: backend.formValue("align", "anchor", "center")
    readonly property string presetValue: backend.formValue("align", "preset")

    function parsePositiveInt(raw: var, fallback: int): int {
        const value = Number.parseInt(String(raw ?? ""));
        return Number.isFinite(value) && value >= 0 ? value : fallback;
    }

    function parseRangePart(raw: var, index: int, fallback: int): int {
        const parts = String(raw ?? "").split(":");
        if (parts.length !== 2)
            return fallback;
        return parsePositiveInt(parts[index], fallback);
    }

    function setAnchorX(value: int): void {
        anchorXValue = Math.max(0, Math.round(value));
        backend.setFormValue("align", "anchor_x", String(anchorXValue));
    }

    function setFootLine(value: int): void {
        footLineValue = Math.max(0, Math.round(value));
        backend.setFormValue("align", "foot_line", String(footLineValue));
    }

    function setRange(start: int, end: int): void {
        const maximum = Math.max(1, frames.length);
        rangeStartValue = Math.max(1, Math.min(maximum, Math.round(start)));
        rangeEndValue = Math.max(rangeStartValue, Math.min(maximum, Math.round(end)));
        backend.setFormValue("align", "range", rangeStartValue + ":" + rangeEndValue);
        currentFrameIndex = Math.max(rangeStartValue - 1, Math.min(rangeEndValue - 1, currentFrameIndex));
    }

    function setFps(value: int): void {
        fpsValue = Math.max(1, Math.round(value));
        backend.setFormValue("align", "fps", String(fpsValue));
    }

    function loadFrames(path: string): void {
        const cleaned = String(path ?? "").trim();
        if (!cleaned.length || backend.busy)
            return;
        backend.setFormValue("align", "source", cleaned);
        frameLoadError = "";
        frameFolderLoaded = false;
        backend.runAction("tools", "frame_list", { source: cleaned }, "tools");
    }

    function applyFrameResult(result: var): void {
        if (result?.action !== "frame_list")
            return;
        frameFolderLoaded = result.ok !== false;
        frameListTruncated = result.truncated === true;
        discoveredFrameCount = Number(result.count ?? 0);
        frameLoadError = result.ok === false ? String(result.error ?? "The PNG folder could not be read.") : "";
        frames = result.frames ?? [];
        if (result.ok !== false && !frames.length)
            frameLoadError = "No readable PNG frames were found in this folder.";
        currentFrameIndex = Math.max(0, Math.min(frames.length - 1, currentFrameIndex));
        if (!frames.length)
            return;
        const first = frames[currentFrameIndex];
        if (anchorXValue < 0)
            setAnchorX(Math.round(Number(first.width ?? 0) / 2));
        if (footLineValue < 0)
            setFootLine(Math.max(0, Number(first.height ?? 1) - 1));
        if (rangeEndValue <= 1 || rangeEndValue > frames.length)
            setRange(1, frames.length);
    }

    function runAlignment(): void {
        if (!sourcePath.length || !frames.length || backend.busy)
            return;
        backend.runTask("tools", "align", {
            source: sourcePath,
            anchor: anchorMode === "left" ? "left" : "center",
            anchor_x: String(anchorXValue),
            foot_line: String(footLineValue),
            preset: presetValue,
            range: rangeStartValue + ":" + rangeEndValue,
            fps: String(fpsValue)
        }, "tools");
    }

    function launch(action: string): void {
        if (!backend.busy)
            backend.runAction("tools", action, {}, "tools");
    }

    Flickable {
        id: pageScroll
        anchors.fill: parent
        contentWidth: width
        contentHeight: pageGrid.implicitHeight + DesignMetrics.pageBottomPaddingFor(root.width)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}

        GridLayout {
            id: pageGrid
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(root.cappedWidth, pageScroll.width)
            columns: root.compact ? 1 : 12
            columnSpacing: DesignMetrics.gridGapFor(root.width)
            rowSpacing: DesignMetrics.gridGapFor(root.width)

            GlassPanel {
                Layout.fillWidth: true
                Layout.columnSpan: root.compact ? 1 : 12
                Layout.minimumHeight: 150
                Layout.preferredHeight: launcherDock.implicitHeight + DesignMetrics.space32

                LauncherDock {
                    id: launcherDock
                    anchors.fill: parent
                    availability: root.launcherAvailability
                    activeAction: root.backend.operationAction
                    busy: root.toolsBusy
                    reducedMotion: MotionTokens.reducedMotion
                    onLaunchRequested: action => root.launch(action)
                }
            }

            HeroStage {
                Layout.fillWidth: true
                Layout.columnSpan: root.compact ? 1 : 8
                Layout.minimumHeight: 360
                Layout.preferredHeight: DesignMetrics.responsiveValue(360, 440, 520, root.width, root.height)
                active: root.toolsBusy && root.backend.operationAction === "align"
                error: root.frameLoadError.length > 0

                LoadingSkeleton { anchors.fill: parent; visible: root.loadingFrames }
                AlignCanvas {
                    id: alignCanvas
                    anchors.centerIn: parent
                    width: Math.min(parent.width, DesignMetrics.responsiveValue(520, 650, 760, root.width, root.height))
                    height: Math.min(parent.height, DesignMetrics.responsiveValue(360, 440, 520, root.width, root.height))
                    visible: !root.loadingFrames
                    frames: root.frames
                    currentIndex: root.currentFrameIndex
                    anchorX: root.anchorXValue
                    footLine: root.footLineValue
                    rangeStart: root.rangeStartValue
                    rangeEnd: root.rangeEndValue
                    fps: root.fpsValue
                    busy: root.toolsBusy
                    pageActive: root.visible
                    reducedMotion: MotionTokens.reducedMotion
                    onChooseFolderRequested: sourcePicker.open()
                    onCurrentIndexRequested: index => root.currentFrameIndex = Math.max(0, Math.min(root.frames.length - 1, index))
                    onAnchorXRequested: value => root.setAnchorX(value)
                    onFootLineRequested: value => root.setFootLine(value)
                    onRangeRequested: (start, end) => root.setRange(start, end)
                    onFpsRequested: value => root.setFps(value)
                }
                InlineMessage {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    visible: root.frameLoadError.length > 0
                    severity: "error"
                    title: "Frame folder could not be loaded"
                    message: root.frameLoadError
                    actionText: "Choose another"
                    onActionTriggered: sourcePicker.open()
                }
            }

            GlassPanel {
                Layout.fillWidth: true
                Layout.columnSpan: root.compact ? 1 : 4
                Layout.minimumHeight: 360
                Layout.preferredHeight: DesignMetrics.responsiveValue(360, 440, 520, root.width, root.height)
                active: root.toolsBusy
                error: root.latestToolsOperation.state === "error" && !root.toolsBusy

                ColumnLayout {
                    anchors.fill: parent
                    spacing: DesignMetrics.space12

                    Text { text: "Zugeer Align"; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.cardTitleText; font.weight: Font.DemiBold }
                    Text { Layout.fillWidth: true; text: "Drag the anchor, foot line, and range directly on the frame sequence."; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.bodyText; wrapMode: Text.Wrap }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: DesignMetrics.space8
                        Text {
                            Layout.fillWidth: true
                            text: root.sourcePath.length ? root.sourcePath : "No frame folder selected"
                            color: root.sourcePath.length ? ThemeRoles.textPrimary : ThemeRoles.textSecondary
                            font.pixelSize: DesignMetrics.secondaryText
                            elide: Text.ElideMiddle
                            ToolTip.visible: sourceHover.hovered && root.sourcePath.length
                            ToolTip.text: root.sourcePath
                            HoverHandler { id: sourceHover }
                        }
                        VisualIconButton { icon: "folder_open"; label: "Choose PNG frame folder"; enabled: !root.backend.busy; onClicked: sourcePicker.open() }
                        VisualIconButton { icon: "refresh"; label: "Reload frame folder"; enabled: root.sourcePath.length > 0 && !root.backend.busy; loading: root.loadingFrames; onClicked: root.loadFrames(root.sourcePath) }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: DesignMetrics.space8
                        Text { text: "Anchor"; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.labelText }
                        VisualActionButton { text: "Left"; kind: root.anchorMode === "left" ? "primary" : "tonal"; minimumButtonWidth: 72; enabled: !root.backend.busy; onClicked: root.backend.setFormValue("align", "anchor", "left") }
                        VisualActionButton { text: "Center"; kind: root.anchorMode === "center" ? "primary" : "tonal"; minimumButtonWidth: 82; enabled: !root.backend.busy; onClicked: root.backend.setFormValue("align", "anchor", "center") }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: DesignMetrics.space12
                        StatusBadge { status: root.frames.length ? "success" : "neutral"; icon: "image"; text: root.frames.length + " frames" }
                        StatusBadge { status: "neutral"; icon: "speed"; text: root.fpsValue + " FPS" }
                        StatusBadge { visible: root.frameListTruncated; status: "warning"; icon: "more_horiz"; text: "First " + root.frames.length + " of " + root.discoveredFrameCount }
                    }

                    VisualActionButton {
                        Layout.preferredWidth: 160
                        Layout.preferredHeight: 48
                        text: root.toolsBusy && root.backend.operationAction === "align" ? "Aligning…" : "Align frames"
                        icon: "animation"
                        kind: "primary"
                        loading: root.toolsBusy && root.backend.operationAction === "align"
                        enabled: root.sourcePath.length > 0 && root.frames.length > 0 && !root.backend.busy
                        onClicked: root.runAlignment()
                    }

                    InlineMessage {
                        Layout.fillWidth: true
                        visible: !root.toolsBusy && root.latestToolsOperation.ownerPage === "tools" && root.latestToolsOperation.state === "error"
                        severity: "error"
                        title: "Tool action failed"
                        message: root.latestToolsOperation.summary ?? "The requested tool could not be opened or completed."
                    }

                    AdvancedDrawer {
                        Layout.fillWidth: true
                        title: "Exact alignment values"
                        expanded: root.advancedExpanded
                        onToggled: expanded => root.advancedExpanded = expanded

                        RowLayout {
                            width: parent.width
                            spacing: DesignMetrics.space8
                            ColumnLayout {
                                Layout.fillWidth: true
                                Text { text: "Anchor X"; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.labelText }
                                StyledTextField { Layout.fillWidth: true; text: String(root.anchorXValue); enabled: !root.backend.busy; onTextEdited: { const value = Number.parseInt(text); if (Number.isFinite(value) && value >= 0) root.setAnchorX(value); } }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                Text { text: "Foot line"; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.labelText }
                                StyledTextField { Layout.fillWidth: true; text: String(root.footLineValue); enabled: !root.backend.busy; onTextEdited: { const value = Number.parseInt(text); if (Number.isFinite(value) && value >= 0) root.setFootLine(value); } }
                            }
                        }
                        RowLayout {
                            width: parent.width
                            spacing: DesignMetrics.space8
                            ColumnLayout {
                                Layout.fillWidth: true
                                Text { text: "Raw range"; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.labelText }
                                StyledTextField { Layout.fillWidth: true; text: root.rangeStartValue + ":" + root.rangeEndValue; enabled: !root.backend.busy; onEditingFinished: { const parts = text.split(":"); if (parts.length === 2) root.setRange(Number.parseInt(parts[0]), Number.parseInt(parts[1])); } }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                Text { text: "Custom FPS"; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.labelText }
                                StyledTextField { Layout.fillWidth: true; text: String(root.fpsValue); enabled: !root.backend.busy; onEditingFinished: { const value = Number.parseInt(text); if (Number.isFinite(value) && value > 0) root.setFps(value); } }
                            }
                        }
                        RowLayout {
                            width: parent.width
                            spacing: DesignMetrics.space8
                            Text { Layout.fillWidth: true; text: "Jump preset"; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.bodyText }
                            VisualActionButton { text: root.presetValue === "jump" ? "Enabled" : "Disabled"; kind: root.presetValue === "jump" ? "primary" : "tonal"; minimumButtonWidth: 92; enabled: !root.backend.busy; onClicked: root.backend.setFormValue("align", "preset", root.presetValue === "jump" ? "" : "jump") }
                        }
                        InlineMessage { width: parent.width; severity: "information"; title: "Output path"; message: "The installed Zugeer Align CLI controls its output location. The current backend does not expose a safe --output option, so YESKO does not invent one." }
                    }

                    Item { Layout.fillHeight: true }
                    OutputCard { Layout.fillWidth: true; backend: root.backend; moduleName: "tools"; ownerPage: "tools" }
                }
            }
        }

        FolderDialog {
            id: sourcePicker
            title: "Select PNG frame folder"
            onAccepted: {
                const path = decodeURIComponent(selectedFolder.toString().replace("file://", ""));
                root.loadFrames(path);
            }
        }

        Connections {
            target: backend
            function onOperationFinished(): void {
                const completed = backend.operationHistory[0] ?? ({});
                if (completed.ownerPage !== "tools")
                    return;
                if (completed.action === "frame_list")
                    root.applyFrameResult(backend.lastResult);
            }
        }
    }

    Component.onCompleted: backend.refreshStatus("tools")
}
