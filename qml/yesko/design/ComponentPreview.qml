import QtQuick
import QtQuick.Layouts
import qs.modules.yesko.components

Item {
    id: root
    width: DesignMetrics.baseWidth
    height: DesignMetrics.baseHeight
    property bool reducedMotion: false

    Rectangle { anchors.fill: parent; color: ThemeRoles.background }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: DesignMetrics.space24
        spacing: DesignMetrics.space20

        Text { text: "YESKO Shared Component Preview"; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.pageTitleText }

        RowLayout {
            spacing: DesignMetrics.space12
            VisualActionButton { text: "Primary"; icon: "play_arrow"; kind: "primary" }
            VisualActionButton { text: "Loading"; loading: true; icon: "sync" }
            VisualActionButton { text: "Success"; success: true }
            VisualActionButton { text: "Warning"; warning: true }
            VisualActionButton { text: "Error"; error: true; kind: "danger" }
            VisualActionButton { text: "Disabled"; enabled: false }
        }

        RowLayout {
            spacing: DesignMetrics.space16
            StatusNode { icon: "home"; label: "Healthy"; status: "success" }
            StatusNode { icon: "battery_5_bar"; label: "Warning"; status: "warning"; pulsing: true; reducedMotion: root.reducedMotion }
            StatusNode { icon: "dns"; label: "Error"; status: "error" }
            GaugeArc { width: 132; height: 132; value: 72 }
            GaugeArc { width: 132; height: 132; indeterminate: true; reducedMotion: root.reducedMotion }
        }

        ResponsiveGrid {
            Layout.fillWidth: true
            Layout.fillHeight: true
            minimumColumnWidth: 240
            preferredColumns: 3
            GlassPanel { height: 150; selected: true; Text { anchors.centerIn: parent; text: "Minimum / 1×"; color: ThemeRoles.textPrimary } }
            GlassPanel { height: 180; active: true; Text { anchors.centerIn: parent; text: "Preferred / 1.5×"; color: ThemeRoles.textPrimary } }
            GlassPanel { height: 210; error: true; Text { anchors.centerIn: parent; text: "Maximum / 2×"; color: ThemeRoles.textPrimary } }
        }
    }
}
