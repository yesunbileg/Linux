import QtQuick
import QtQuick.Layouts
import qs.components
import qs.modules.yesko.components
import qs.modules.yesko.design

Item {
    id: root

    property var geometry: ({ x: 820, y: 96, width: 420, height: 360 })
    property int screenWidth: 1920
    property int screenHeight: 1080
    property bool lyricsVisible: true
    property bool transparentBackground: true
    property bool editMode: false
    property bool resetGhost: false
    property bool reducedMotion: MotionTokens.reducedMotion
    property int localX: Number(geometry?.x ?? 820)
    property int localY: Number(geometry?.y ?? 96)
    property int localWidth: Number(geometry?.width ?? 420)
    property int localHeight: Number(geometry?.height ?? 360)
    property bool dirty: false
    signal applyRequested(var geometry)
    signal cancelRequested

    readonly property real stageWidth: DesignMetrics.responsiveValue(320, 400, 470, width, height)
    readonly property real stageHeight: DesignMetrics.responsiveValue(250, 300, 340, width, height)
    readonly property real visualCardWidth: Math.max(230, Math.min(330, localWidth * 0.667))
    readonly property real visualCardHeight: Math.max(82, Math.min(110, localHeight * 0.267))
    readonly property real availableX: Math.max(1, screenSurface.width - visualCardWidth - 16)
    readonly property real availableY: Math.max(1, screenSurface.height - visualCardHeight - 16)
    readonly property real mappedX: 8 + Math.max(0, Math.min(1, localX / Math.max(1, screenWidth - localWidth))) * availableX
    readonly property real mappedY: 8 + Math.max(0, Math.min(1, localY / Math.max(1, screenHeight - localHeight))) * availableY

    implicitWidth: stageWidth
    implicitHeight: stageHeight

    function restoreFromGeometry(): void {
        localX = Number(geometry?.x ?? 820);
        localY = Number(geometry?.y ?? 96);
        localWidth = Number(geometry?.width ?? 420);
        localHeight = Number(geometry?.height ?? 360);
        dirty = false;
    }

    function cardXToScreen(cardX: real): int {
        const normalized = Math.max(0, Math.min(1, (cardX - 8) / availableX));
        return Math.round(normalized * Math.max(0, screenWidth - localWidth));
    }

    function cardYToScreen(cardY: real): int {
        const normalized = Math.max(0, Math.min(1, (cardY - 8) / availableY));
        return Math.round(normalized * Math.max(0, screenHeight - localHeight));
    }

    onGeometryChanged: if (!editMode || !dirty) restoreFromGeometry()
    onEditModeChanged: if (editMode) restoreFromGeometry()

    Rectangle {
        id: screenSurface
        anchors.fill: parent
        radius: DesignMetrics.radiusHeroStage
        color: ThemeRoles.surface
        border.width: 1
        border.color: ThemeRoles.outlineVariant
        clip: true

        Rectangle { anchors.fill: parent; anchors.margins: 8; radius: DesignMetrics.radiusMainPanel; color: "transparent"; border.width: root.editMode ? 1 : 0; border.color: ThemeRoles.withAlpha(ThemeRoles.accent, 0.34) }
        Rectangle { visible: root.editMode; x: 8; y: 0; width: 1; height: parent.height; color: ThemeRoles.withAlpha(ThemeRoles.accent, 0.32) }
        Rectangle { visible: root.editMode; x: parent.width - 9; y: 0; width: 1; height: parent.height; color: ThemeRoles.withAlpha(ThemeRoles.accent, 0.32) }
        Rectangle { visible: root.editMode; x: 0; y: 8; width: parent.width; height: 1; color: ThemeRoles.withAlpha(ThemeRoles.accent, 0.32) }
        Rectangle { visible: root.editMode; x: 0; y: parent.height - 9; width: parent.width; height: 1; color: ThemeRoles.withAlpha(ThemeRoles.accent, 0.32) }

        Rectangle {
            visible: root.resetGhost
            x: Math.max(8, parent.width - 8 - width)
            y: 24
            width: Math.max(230, Math.min(330, 420 * 0.667))
            height: Math.max(82, Math.min(110, 360 * 0.267))
            radius: DesignMetrics.radiusSmallCard
            color: "transparent"
            border.width: 2
            border.color: ThemeRoles.withAlpha(ThemeRoles.accent, 0.52)
            opacity: 0.7
            Text { anchors.centerIn: parent; text: "Default"; color: ThemeRoles.accent; font.pixelSize: DesignMetrics.labelText }
        }

        Rectangle {
            id: lyricsCard
            x: root.mappedX
            y: root.mappedY
            width: root.visualCardWidth
            height: root.visualCardHeight
            radius: DesignMetrics.radiusSmallCard
            color: root.transparentBackground ? ThemeRoles.withAlpha(ThemeRoles.surfaceHigh, 0.18) : ThemeRoles.surfaceHigh
            border.width: root.editMode ? 2 : 1
            border.color: root.editMode ? ThemeRoles.accent : ThemeRoles.cardBorder
            opacity: root.lyricsVisible ? 1 : 0.38

            ColumnLayout {
                anchors.centerIn: parent
                width: parent.width - DesignMetrics.space24
                spacing: DesignMetrics.space4
                Text { Layout.fillWidth: true; text: root.lyricsVisible ? "Lyrics appear here" : "Lyrics hidden"; horizontalAlignment: Text.AlignHCenter; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.bodyText; font.weight: Font.DemiBold; elide: Text.ElideRight }
                Text { Layout.fillWidth: true; text: root.transparentBackground ? "Transparent" : "Solid background"; horizontalAlignment: Text.AlignHCenter; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.labelText }
            }

            DragHandler {
                id: moveHandler
                enabled: root.editMode
                target: null
                property real startX: 0
                property real startY: 0
                onActiveChanged: {
                    if (active) { startX = lyricsCard.x; startY = lyricsCard.y; }
                    else if (root.editMode) root.dirty = true;
                }
                onTranslationChanged: {
                    if (!active) return;
                    const nextX = Math.max(8, Math.min(screenSurface.width - lyricsCard.width - 8, startX + translation.x));
                    const nextY = Math.max(8, Math.min(screenSurface.height - lyricsCard.height - 8, startY + translation.y));
                    root.localX = root.cardXToScreen(nextX);
                    root.localY = root.cardYToScreen(nextY);
                }
            }

            Repeater {
                model: root.editMode ? ["tl", "tr", "bl", "br"] : []
                delegate: Rectangle {
                    required property string modelData
                    property int startWidth: 0
                    property int startHeight: 0
                    width: 18; height: 18; radius: 9
                    color: ThemeRoles.accent
                    border.width: 2; border.color: ThemeRoles.onAccent
                    x: modelData.includes("r") ? lyricsCard.width - width / 2 : -width / 2
                    y: modelData.includes("b") ? lyricsCard.height - height / 2 : -height / 2
                    Accessible.role: Accessible.Grip
                    Accessible.name: "Resize lyrics " + modelData
                    DragHandler {
                        target: null
                        onActiveChanged: {
                            if (active) { parent.startWidth = root.localWidth; parent.startHeight = root.localHeight; }
                            else root.dirty = true;
                        }
                        onTranslationChanged: {
                            if (!active) return;
                            const widthDirection = parent.modelData.includes("r") ? 1 : -1;
                            const heightDirection = parent.modelData.includes("b") ? 1 : -1;
                            root.localWidth = Math.max(230, Math.min(1600, parent.startWidth + Math.round(translation.x / 0.667) * widthDirection));
                            root.localHeight = Math.max(82, Math.min(1400, parent.startHeight + Math.round(translation.y / 0.267) * heightDirection));
                        }
                    }
                }
            }
        }

        StatusBadge { anchors.left: parent.left; anchors.bottom: parent.bottom; anchors.margins: DesignMetrics.space12; status: root.lyricsVisible ? "success" : "neutral"; icon: root.lyricsVisible ? "visibility" : "visibility_off"; text: root.localWidth + "×" + root.localHeight + " · " + root.localX + ", " + root.localY }
    }

    RowLayout {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: DesignMetrics.space12
        visible: root.editMode
        VisualActionButton { text: "Cancel"; kind: "text"; onClicked: { root.restoreFromGeometry(); root.cancelRequested(); } }
        VisualActionButton { text: "Apply"; icon: "check"; kind: "primary"; enabled: root.dirty; onClicked: root.applyRequested({ x: root.localX, y: root.localY, width: root.localWidth, height: root.localHeight }) }
    }
}
