import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.modules.yesko.components
import qs.modules.yesko.design

Item {
    id: root
    property string state: "idle"
    property string mediaType: "video"
    property string url: ""
    property real progress: -1
    property bool progressReliable: false
    property bool reducedMotion: MotionTokens.reducedMotion

    implicitWidth: 260
    implicitHeight: 168

    GaugeArc {
        anchors.centerIn: preview
        width: preview.width + 24
        height: preview.height + 24
        strokeWidth: 13
        startAngle: -90
        sweepAngle: 360
        value: root.state === "success" ? 100 : root.progressReliable ? root.progress : 0
        indeterminate: ["waiting", "running"].includes(root.state) && !root.progressReliable
        reducedMotion: root.reducedMotion
        progressColor: root.state === "error" ? ThemeRoles.error : root.state === "cancelled" ? ThemeRoles.warning : root.state === "success" ? ThemeRoles.success : ThemeRoles.accent
    }

    Rectangle {
        id: preview
        anchors.centerIn: parent
        width: 220
        height: 124
        radius: DesignMetrics.radiusSmallCard
        color: ThemeRoles.surface
        border.width: 1
        border.color: root.state === "error" ? ThemeRoles.error : ThemeRoles.outlineVariant
        ColumnLayout {
            anchors.centerIn: parent
            spacing: DesignMetrics.space8
            MaterialIcon {
                Layout.alignment: Qt.AlignHCenter
                text: root.state === "success" ? "check_circle"
                    : root.state === "error" ? "error"
                    : root.state === "cancelled" ? "cancel"
                    : root.mediaType === "audio" ? "music_note"
                    : root.mediaType === "playlist" ? "playlist_play" : "movie"
                color: root.state === "success" ? ThemeRoles.success : root.state === "error" ? ThemeRoles.error : root.state === "cancelled" ? ThemeRoles.warning : ThemeRoles.accent
                fontStyle: Tokens.font.icon.large
            }
            Text { Layout.fillWidth: true; text: root.progressReliable && ["waiting", "running"].includes(root.state) ? Math.round(root.progress) + "%" : root.state === "running" ? "Downloading" : root.state === "waiting" ? "Waiting" : root.state === "success" ? "Downloaded" : root.state === "error" ? "Download failed" : root.state === "cancelled" ? "Cancelled" : root.url.length ? "Ready" : "Paste a link"; horizontalAlignment: Text.AlignHCenter; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.bodyText; font.weight: Font.DemiBold }
            Text { Layout.fillWidth: true; visible: root.url.length > 0; text: root.url; horizontalAlignment: Text.AlignHCenter; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.labelText; elide: Text.ElideMiddle }
        }
    }
}
