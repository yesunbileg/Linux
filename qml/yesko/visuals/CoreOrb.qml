import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.modules.yesko.components
import qs.modules.yesko.design

Item {
    id: root

    property var modules: []
    property string overallState: "loading" // loading, healthy, warning, error
    property int attentionCount: 0
    property bool reducedMotion: MotionTokens.reducedMotion
    property real coreDiameter: DesignMetrics.responsiveValue(176, 220, 260, width, height)
    property real nodeSize: DesignMetrics.responsiveValue(54, 64, 72, width, height)
    property real orbitRadius: DesignMetrics.responsiveValue(168, 205, 238, width, height)
    signal pageSelected(int pageIndex, string pageId)

    readonly property string stateLabel: overallState === "healthy" ? "All good"
                                                 : overallState === "warning" ? attentionCount + " need attention"
                                                 : overallState === "error" ? "Action needed"
                                                 : "Checking"
    readonly property color stateColour: overallState === "error" ? ThemeRoles.error
                                                : overallState === "warning" ? ThemeRoles.warning
                                                : overallState === "healthy" ? ThemeRoles.success
                                                : ThemeRoles.accent

    Canvas {
        id: connectionCanvas
        anchors.fill: parent
        onPaint: {
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            const centerX = width / 2;
            const centerY = height / 2;
            for (let index = 0; index < root.modules.length; ++index) {
                const module = root.modules[index];
                const angle = Number(module.angle) * Math.PI / 180;
                const inner = root.coreDiameter / 2 + 8;
                const outer = root.orbitRadius - root.nodeSize / 2 - 6;
                const x1 = centerX + Math.cos(angle) * inner;
                const y1 = centerY + Math.sin(angle) * inner;
                const x2 = centerX + Math.cos(angle) * outer;
                const y2 = centerY + Math.sin(angle) * outer;
                ctx.beginPath();
                if (module.status === "error")
                    ctx.setLineDash([8, 7]);
                else
                    ctx.setLineDash([]);
                ctx.moveTo(x1, y1);
                ctx.lineTo(x2, y2);
                ctx.lineWidth = 2;
                ctx.strokeStyle = module.status === "error" ? ThemeRoles.error
                                : module.status === "warning" ? ThemeRoles.warning
                                : module.status === "active" ? ThemeRoles.accent
                                : ThemeRoles.outlineVariant;
                ctx.globalAlpha = module.status === "error" || module.status === "warning" ? 0.70
                                : module.status === "active" ? 0.62 : 0.22;
                ctx.stroke();
            }
            ctx.globalAlpha = 1;
            ctx.setLineDash([]);
        }
        Connections {
            target: root
            function onModulesChanged(): void { connectionCanvas.requestPaint(); }
            function onCoreDiameterChanged(): void { connectionCanvas.requestPaint(); }
            function onNodeSizeChanged(): void { connectionCanvas.requestPaint(); }
            function onOrbitRadiusChanged(): void { connectionCanvas.requestPaint(); }
        }
    }

    Rectangle {
        id: orbit
        anchors.centerIn: parent
        width: root.orbitRadius * 2
        height: width
        radius: width / 2
        color: "transparent"
        border.width: 1
        border.color: ThemeRoles.withAlpha(root.stateColour, 0.24)
    }

    Item {
        id: core
        anchors.centerIn: parent
        width: root.coreDiameter
        height: width
        scale: 1

        Rectangle {
            anchors.centerIn: parent
            width: parent.width + DesignMetrics.space24
            height: width
            radius: width / 2
            color: root.overallState === "error" ? ThemeRoles.errorGlow
                 : root.overallState === "warning" ? ThemeRoles.warningGlow
                 : root.overallState === "healthy" ? ThemeRoles.withAlpha(ThemeRoles.success, 0.14)
                 : ThemeRoles.selectedGlow
        }
        Rectangle {
            anchors.fill: parent
            anchors.topMargin: DesignMetrics.depthHeroOffsetY
            radius: width / 2
            color: ThemeRoles.shadowHero
            scale: 0.94
        }
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: ThemeRoles.surfaceHigh
            border.width: root.overallState === "error" ? 3 : 2
            border.color: root.stateColour
        }
        Rectangle {
            anchors.fill: parent
            anchors.margins: DesignMetrics.space16
            radius: width / 2
            color: ThemeRoles.withAlpha(root.stateColour, 0.16)
            border.width: 1
            border.color: ThemeRoles.withAlpha(ThemeRoles.textPrimary, 0.16)
        }
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: DesignMetrics.space16
            height: parent.height * 0.42
            radius: width / 2
            color: ThemeRoles.cardTopHighlight
        }

        GaugeArc {
            anchors.fill: parent
            anchors.margins: -DesignMetrics.space8
            value: root.overallState === "loading" ? 0 : 100
            startAngle: -90
            sweepAngle: 360
            strokeWidth: 3
            trackColor: "transparent"
            progressColor: root.stateColour
            indeterminate: root.overallState === "loading"
            reducedMotion: root.reducedMotion
        }

        ColumnLayout {
            anchors.centerIn: parent
            spacing: DesignMetrics.space6
            MaterialIcon {
                Layout.alignment: Qt.AlignHCenter
                text: root.overallState === "error" ? "error"
                    : root.overallState === "warning" ? "warning"
                    : root.overallState === "healthy" ? "check_circle"
                    : "hub"
                color: root.stateColour
                fontStyle: Tokens.font.icon.extraLarge
                fill: 1
            }
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: root.stateLabel
                color: ThemeRoles.textPrimary
                font.pixelSize: DesignMetrics.bodyText
                font.weight: Font.DemiBold
            }
        }

        SequentialAnimation on scale {
            running: root.visible && root.overallState === "healthy" && !root.reducedMotion
            loops: Animation.Infinite
            NumberAnimation { to: 1.015; duration: 1800; easing.type: MotionTokens.easingStandard }
            NumberAnimation { to: 1.0; duration: 1800; easing.type: MotionTokens.easingStandard }
        }
    }

    Repeater {
        model: root.modules
        delegate: StatusNode {
            required property var modelData
            readonly property real angleRadians: Number(modelData.angle) * Math.PI / 180
            nodeSize: root.nodeSize
            x: root.width / 2 + Math.cos(angleRadians) * root.orbitRadius - width / 2
            y: root.height / 2 + Math.sin(angleRadians) * root.orbitRadius - height / 2
            icon: modelData.icon
            label: modelData.label
            status: modelData.status
            pulsing: modelData.status === "warning" || modelData.status === "error"
            reducedMotion: root.reducedMotion
            onClicked: root.pageSelected(Number(modelData.pageIndex), String(modelData.pageId))
        }
    }
}
