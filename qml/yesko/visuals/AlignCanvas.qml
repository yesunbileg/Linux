pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.modules.yesko.components
import qs.modules.yesko.design

Item {
    id: root

    property var frames: []
    property int currentIndex: 0
    property int anchorX: -1
    property int footLine: -1
    property int rangeStart: 1
    property int rangeEnd: Math.max(1, frames.length)
    property int fps: 24
    property bool busy: false
    property bool pageActive: visible
    property bool reducedMotion: MotionTokens.reducedMotion

    signal chooseFolderRequested
    signal currentIndexRequested(int index)
    signal anchorXRequested(int value)
    signal footLineRequested(int value)
    signal rangeRequested(int start, int end)
    signal fpsRequested(int value)

    readonly property int frameCount: frames.length
    readonly property var currentFrame: frameCount > 0 ? frames[Math.max(0, Math.min(frameCount - 1, currentIndex))] : ({})
    readonly property int frameWidth: Number(currentFrame?.width ?? 0) > 0 ? Number(currentFrame.width) : 1
    readonly property int frameHeight: Number(currentFrame?.height ?? 0) > 0 ? Number(currentFrame.height) : 1
    readonly property string currentSource: currentFrame?.path ? encodeURI("file://" + String(currentFrame.path)) : ""
    readonly property real geometryScale: DesignMetrics.clamp(Math.min(width / 650, height / 440), 0.82, 1.17)
    readonly property real previewMaximumWidth: DesignMetrics.clamp(480 * geometryScale, 400, 560)
    readonly property real previewMaximumHeight: DesignMetrics.clamp(320 * geometryScale, 270, 374)
    readonly property int normalizedRangeStart: Math.max(1, Math.min(Math.max(1, frameCount), rangeStart))
    readonly property int normalizedRangeEnd: Math.max(normalizedRangeStart, Math.min(Math.max(1, frameCount), rangeEnd))
    readonly property var fpsOptions: [8, 12, 24, 30, 60]

    function frameAt(index: int): var {
        return index >= 0 && index < frameCount ? frames[index] : ({});
    }

    function clamp(value: real, minimum: real, maximum: real): real {
        return Math.max(minimum, Math.min(maximum, value));
    }

    function imagePixelX(canvasX: real): int {
        if (previewImage.paintedWidth <= 0)
            return 0;
        return Math.round(clamp((canvasX - previewArea.imageLeft) / previewImage.paintedWidth, 0, 1) * frameWidth);
    }

    function imagePixelY(canvasY: real): int {
        if (previewImage.paintedHeight <= 0)
            return 0;
        return Math.round(clamp((canvasY - previewArea.imageTop) / previewImage.paintedHeight, 0, 1) * frameHeight);
    }

    function frameFromTimelineX(canvasX: real): int {
        if (frameCount <= 1)
            return 1;
        const normalized = clamp((canvasX - timelineTrack.x) / timelineTrack.width, 0, 1);
        return Math.round(normalized * (frameCount - 1)) + 1;
    }

    function requestRangeStart(value: int): void {
        const next = Math.max(1, Math.min(normalizedRangeEnd, value));
        rangeRequested(next, normalizedRangeEnd);
        if (currentIndex + 1 < next)
            currentIndexRequested(next - 1);
    }

    function requestRangeEnd(value: int): void {
        const next = Math.min(Math.max(1, frameCount), Math.max(normalizedRangeStart, value));
        rangeRequested(normalizedRangeStart, next);
        if (currentIndex + 1 > next)
            currentIndexRequested(next - 1);
    }

    EmptyState {
        anchors.centerIn: parent
        width: Math.min(parent.width, 420)
        visible: root.frameCount === 0
        icon: "folder_open"
        title: "Choose a frame folder"
        message: "Select a PNG sequence to preview anchor, foot line, range, and playback speed."
        actionText: "Choose folder"
        onActionTriggered: root.chooseFolderRequested()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: DesignMetrics.space12
        visible: root.frameCount > 0

        Item {
            id: previewArea
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 270
            Layout.maximumHeight: root.previewMaximumHeight + DesignMetrics.space16
            clip: true

            readonly property real imageLeft: (width - previewImage.paintedWidth) / 2
            readonly property real imageTop: (height - previewImage.paintedHeight) / 2

            Rectangle {
                anchors.centerIn: parent
                width: Math.min(parent.width, root.previewMaximumWidth)
                height: Math.min(parent.height, root.previewMaximumHeight)
                radius: DesignMetrics.radiusSmallCard
                color: ThemeRoles.withAlpha(ThemeRoles.surfaceLow, 0.72)
                border.width: 1
                border.color: ThemeRoles.cardBorder
            }

            Repeater {
                model: [-2, -1, 1]
                delegate: Image {
                    required property int index
                    required property int modelData
                    readonly property var frame: root.frameAt(root.currentIndex + modelData)
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.horizontalCenterOffset: modelData * 4
                    anchors.verticalCenterOffset: Math.abs(modelData) * 2
                    width: Math.min(parent.width, root.previewMaximumWidth)
                    height: Math.min(parent.height, root.previewMaximumHeight)
                    source: frame?.path ? encodeURI("file://" + String(frame.path)) : ""
                    visible: root.pageActive && !root.reducedMotion && source.toString().length > 0
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    opacity: modelData === -1 ? 0.16 : 0.09
                }
            }

            Image {
                id: previewImage
                anchors.centerIn: parent
                width: Math.min(parent.width, root.previewMaximumWidth)
                height: Math.min(parent.height, root.previewMaximumHeight)
                source: root.currentSource
                fillMode: Image.PreserveAspectFit
                smooth: true
                asynchronous: true
                cache: false
            }
            Rectangle {
                id: centerVertical
                x: previewArea.imageLeft + previewImage.paintedWidth / 2 - 0.5
                y: previewArea.imageTop
                width: 1
                height: previewImage.paintedHeight
                color: ThemeRoles.withAlpha(ThemeRoles.textPrimary, 0.20)
            }
            Rectangle {
                x: previewArea.imageLeft
                y: previewArea.imageTop + previewImage.paintedHeight / 2 - 0.5
                width: previewImage.paintedWidth
                height: 1
                color: ThemeRoles.withAlpha(ThemeRoles.textPrimary, 0.20)
            }
            Rectangle {
                width: 8
                height: 8
                radius: 4
                x: previewArea.imageLeft + previewImage.paintedWidth / 2 - 4
                y: previewArea.imageTop + previewImage.paintedHeight / 2 - 4
                color: ThemeRoles.accent
            }

            Rectangle {
                id: anchorLine
                x: previewArea.imageLeft + root.clamp((root.anchorX < 0 ? root.frameWidth / 2 : root.anchorX) / root.frameWidth, 0, 1) * previewImage.paintedWidth - 1
                y: previewArea.imageTop
                width: 2
                height: previewImage.paintedHeight
                color: ThemeRoles.accent
                visible: previewImage.status === Image.Ready
            }

            Item {
                id: anchorHandle
                width: DesignMetrics.targetPreferred
                height: DesignMetrics.targetPreferred
                x: anchorLine.x - width / 2 + 1
                y: Math.max(0, previewArea.imageTop - 2)
                activeFocusOnTab: true
                Accessible.role: Accessible.Slider
                Accessible.name: "Vertical anchor"
                Accessible.description: "Anchor X " + (root.anchorX < 0 ? Math.round(root.frameWidth / 2) : root.anchorX) + " pixels"
                Accessible.focusable: true

                Rectangle {
                    width: 24
                    height: 32
                    anchors.centerIn: parent
                    radius: DesignMetrics.radiusSmall
                    color: anchorHandle.activeFocus || anchorDrag.active ? ThemeRoles.accent : ThemeRoles.accentContainer
                    border.width: anchorHandle.activeFocus ? 2 : 1
                    border.color: ThemeRoles.accent
                    MaterialIcon { anchors.centerIn: parent; text: "drag_indicator"; color: anchorHandle.activeFocus || anchorDrag.active ? ThemeRoles.onAccent : ThemeRoles.onAccentContainer; fontStyle: Tokens.font.icon.medium }
                }
                Text {
                    anchors.bottom: parent.top
                    anchors.bottomMargin: DesignMetrics.space4
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: anchorHandle.activeFocus || anchorDrag.active
                    text: (root.anchorX < 0 ? Math.round(root.frameWidth / 2) : root.anchorX) + " px"
                    color: ThemeRoles.textPrimary
                    font.pixelSize: DesignMetrics.labelText
                }
                DragHandler {
                    id: anchorDrag
                    target: null
                    property int startValue: 0
                    onActiveChanged: if (active) startValue = root.anchorX < 0 ? Math.round(root.frameWidth / 2) : root.anchorX
                    onTranslationChanged: if (active) root.anchorXRequested(root.clamp(startValue + translation.x / Math.max(1, previewImage.paintedWidth) * root.frameWidth, 0, root.frameWidth))
                }
                Keys.onPressed: event => {
                    const step = event.modifiers & Qt.ShiftModifier ? 10 : 1;
                    if (event.key === Qt.Key_Left || event.key === Qt.Key_Right) {
                        const current = root.anchorX < 0 ? Math.round(root.frameWidth / 2) : root.anchorX;
                        root.anchorXRequested(root.clamp(current + (event.key === Qt.Key_Left ? -step : step), 0, root.frameWidth));
                        event.accepted = true;
                    }
                }
            }

            Rectangle {
                id: footLineVisual
                x: previewArea.imageLeft
                y: previewArea.imageTop + root.clamp((root.footLine < 0 ? root.frameHeight - 1 : root.footLine) / root.frameHeight, 0, 1) * previewImage.paintedHeight - 1
                width: previewImage.paintedWidth
                height: 2
                color: ThemeRoles.warning
                visible: previewImage.status === Image.Ready
            }

            Item {
                id: footHandle
                width: DesignMetrics.targetPreferred
                height: DesignMetrics.targetPreferred
                x: Math.max(0, previewArea.imageLeft + previewImage.paintedWidth - width + 2)
                y: footLineVisual.y - height / 2 + 1
                activeFocusOnTab: true
                Accessible.role: Accessible.Slider
                Accessible.name: "Foot line"
                Accessible.description: "Foot line " + (root.footLine < 0 ? root.frameHeight - 1 : root.footLine) + " pixels"
                Accessible.focusable: true

                Rectangle {
                    width: 32
                    height: 24
                    anchors.centerIn: parent
                    radius: DesignMetrics.radiusSmall
                    color: footHandle.activeFocus || footDrag.active ? ThemeRoles.warning : ThemeRoles.warningContainer
                    border.width: footHandle.activeFocus ? 2 : 1
                    border.color: ThemeRoles.warning
                    MaterialIcon { anchors.centerIn: parent; text: "height"; color: footHandle.activeFocus || footDrag.active ? ThemeRoles.onWarningContainer : ThemeRoles.onWarningContainer; fontStyle: Tokens.font.icon.medium }
                }
                Text {
                    anchors.left: parent.right
                    anchors.leftMargin: DesignMetrics.space4
                    anchors.verticalCenter: parent.verticalCenter
                    visible: footHandle.activeFocus || footDrag.active
                    text: (root.footLine < 0 ? root.frameHeight - 1 : root.footLine) + " px"
                    color: ThemeRoles.textPrimary
                    font.pixelSize: DesignMetrics.labelText
                }
                DragHandler {
                    id: footDrag
                    target: null
                    property int startValue: 0
                    onActiveChanged: if (active) startValue = root.footLine < 0 ? root.frameHeight - 1 : root.footLine
                    onTranslationChanged: if (active) root.footLineRequested(root.clamp(startValue + translation.y / Math.max(1, previewImage.paintedHeight) * root.frameHeight, 0, root.frameHeight))
                }
                Keys.onPressed: event => {
                    const step = event.modifiers & Qt.ShiftModifier ? 10 : 1;
                    if (event.key === Qt.Key_Up || event.key === Qt.Key_Down) {
                        const current = root.footLine < 0 ? root.frameHeight - 1 : root.footLine;
                        root.footLineRequested(root.clamp(current + (event.key === Qt.Key_Up ? -step : step), 0, root.frameHeight));
                        event.accepted = true;
                    }
                }
            }

            StatusBadge {
                anchors.left: parent.left
                anchors.top: parent.top
                status: "neutral"
                icon: "image"
                text: (root.currentIndex + 1) + " / " + root.frameCount
            }
        }

        Item {
            id: timeline
            Layout.fillWidth: true
            Layout.preferredHeight: 76
            Layout.minimumHeight: 72

            Rectangle {
                id: timelineTrack
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: DesignMetrics.space20
                anchors.rightMargin: DesignMetrics.space20
                height: 12
                radius: 6
                color: ThemeRoles.surfaceContainer
                border.width: 1
                border.color: ThemeRoles.cardBorder
            }

            Rectangle {
                x: timelineTrack.x + (root.normalizedRangeStart - 1) / Math.max(1, root.frameCount - 1) * timelineTrack.width
                y: timelineTrack.y
                width: Math.max(4, (root.normalizedRangeEnd - root.normalizedRangeStart) / Math.max(1, root.frameCount - 1) * timelineTrack.width)
                height: timelineTrack.height
                radius: timelineTrack.radius
                color: ThemeRoles.withAlpha(ThemeRoles.accent, 0.62)
            }

            Repeater {
                model: root.frameCount
                delegate: Rectangle {
                    required property int index
                    width: 2
                    height: index % 5 === 0 ? 14 : 8
                    radius: 1
                    x: timelineTrack.x + index / Math.max(1, root.frameCount - 1) * timelineTrack.width - 1
                    y: timelineTrack.y + timelineTrack.height / 2 - height / 2
                    color: index === root.currentIndex ? ThemeRoles.warning : ThemeRoles.withAlpha(ThemeRoles.textSecondary, 0.55)
                }
            }

            Rectangle {
                width: 3
                height: 28
                radius: 2
                x: timelineTrack.x + root.currentIndex / Math.max(1, root.frameCount - 1) * timelineTrack.width - width / 2
                y: timelineTrack.y + timelineTrack.height / 2 - height / 2
                color: ThemeRoles.warning
            }

            Item {
                id: startHandle
                width: DesignMetrics.targetPreferred
                height: DesignMetrics.targetPreferred
                x: timelineTrack.x + (root.normalizedRangeStart - 1) / Math.max(1, root.frameCount - 1) * timelineTrack.width - width / 2
                y: timelineTrack.y + timelineTrack.height / 2 - height / 2
                activeFocusOnTab: true
                Accessible.role: Accessible.Slider
                Accessible.name: "Range start"
                Accessible.description: "Frame " + root.normalizedRangeStart
                Rectangle { width: 24; height: 34; anchors.centerIn: parent; radius: DesignMetrics.radiusSmall; color: startHandle.activeFocus || startDrag.active ? ThemeRoles.accent : ThemeRoles.accentContainer; border.width: startHandle.activeFocus ? 2 : 1; border.color: ThemeRoles.accent }
                Text { anchors.bottom: parent.top; anchors.horizontalCenter: parent.horizontalCenter; visible: startHandle.activeFocus || startDrag.active; text: root.normalizedRangeStart; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.labelText }
                DragHandler {
                    id: startDrag
                    target: null
                    property int startValue: 1
                    onActiveChanged: if (active) startValue = root.normalizedRangeStart
                    onTranslationChanged: if (active) root.requestRangeStart(Math.round(startValue + translation.x / Math.max(1, timelineTrack.width) * Math.max(1, root.frameCount - 1)))
                }
                Keys.onPressed: event => {
                    const step = event.modifiers & Qt.ShiftModifier ? 10 : 1;
                    if (event.key === Qt.Key_Left || event.key === Qt.Key_Right) {
                        root.requestRangeStart(root.normalizedRangeStart + (event.key === Qt.Key_Left ? -step : step));
                        event.accepted = true;
                    }
                }
            }

            Item {
                id: endHandle
                width: DesignMetrics.targetPreferred
                height: DesignMetrics.targetPreferred
                x: timelineTrack.x + (root.normalizedRangeEnd - 1) / Math.max(1, root.frameCount - 1) * timelineTrack.width - width / 2
                y: timelineTrack.y + timelineTrack.height / 2 - height / 2
                activeFocusOnTab: true
                Accessible.role: Accessible.Slider
                Accessible.name: "Range end"
                Accessible.description: "Frame " + root.normalizedRangeEnd
                Rectangle { width: 24; height: 34; anchors.centerIn: parent; radius: DesignMetrics.radiusSmall; color: endHandle.activeFocus || endDrag.active ? ThemeRoles.accent : ThemeRoles.accentContainer; border.width: endHandle.activeFocus ? 2 : 1; border.color: ThemeRoles.accent }
                Text { anchors.bottom: parent.top; anchors.horizontalCenter: parent.horizontalCenter; visible: endHandle.activeFocus || endDrag.active; text: root.normalizedRangeEnd; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.labelText }
                DragHandler {
                    id: endDrag
                    target: null
                    property int startValue: 1
                    onActiveChanged: if (active) startValue = root.normalizedRangeEnd
                    onTranslationChanged: if (active) root.requestRangeEnd(Math.round(startValue + translation.x / Math.max(1, timelineTrack.width) * Math.max(1, root.frameCount - 1)))
                }
                Keys.onPressed: event => {
                    const step = event.modifiers & Qt.ShiftModifier ? 10 : 1;
                    if (event.key === Qt.Key_Left || event.key === Qt.Key_Right) {
                        root.requestRangeEnd(root.normalizedRangeEnd + (event.key === Qt.Key_Left ? -step : step));
                        event.accepted = true;
                    }
                }
            }

            TapHandler {
                acceptedButtons: Qt.LeftButton
                onTapped: eventPoint => root.currentIndexRequested(root.frameFromTimelineX(eventPoint.position.x) - 1)
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: DesignMetrics.space8
            Text { text: "Preview FPS"; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.labelText }
            Repeater {
                model: root.fpsOptions
                delegate: VisualActionButton {
                    required property var modelData
                    text: String(modelData)
                    kind: root.fps === modelData ? "primary" : "tonal"
                    minimumButtonWidth: 52
                    minimumButtonHeight: 40
                    enabled: !root.busy
                    onClicked: root.fpsRequested(modelData)
                }
            }
            Item { Layout.fillWidth: true }
            Text { text: root.currentFrame?.name ?? ""; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.labelText; elide: Text.ElideMiddle; Layout.maximumWidth: 220 }
        }
    }
}
