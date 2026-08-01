import QtQuick
import QtQuick.Layouts

Item {
    id: root
    width: DesignMetrics.baseWidth
    height: DesignMetrics.baseHeight

    property int previewWindowWidth: DesignMetrics.baseWidth
    property int previewWindowHeight: DesignMetrics.baseHeight
    readonly property real designScale: DesignMetrics.scaleFor(previewWindowWidth, previewWindowHeight)
    readonly property string breakpoint: DesignMetrics.breakpointFor(previewWindowWidth, previewWindowWidth - DesignMetrics.sidebarWidthFor(previewWindowWidth, previewWindowWidth))

    Rectangle {
        anchors.fill: parent
        color: ThemeRoles.background
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: DesignMetrics.space24
        spacing: DesignMetrics.space20

        Text {
            text: "YESKO Design Foundation · " + root.breakpoint + " · " + root.designScale.toFixed(2) + "×"
            color: ThemeRoles.textPrimary
            font.pixelSize: DesignMetrics.pageTitleText
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: DesignMetrics.space16

            Repeater {
                model: [
                    { label: "Compact", width: 1024, height: 680 },
                    { label: "Preferred", width: 1360, height: 840 },
                    { label: "Wide", width: 1680, height: 980 }
                ]

                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: 132
                    radius: DesignMetrics.radiusSmallCard
                    color: ThemeRoles.surfaceHigh
                    border.width: 1
                    border.color: ThemeRoles.cardBorder

                    Column {
                        anchors.centerIn: parent
                        spacing: DesignMetrics.space8
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.label; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.cardTitleText }
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.width + "×" + modelData.height; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.bodyText }
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: DesignMetrics.scaleFor(modelData.width, modelData.height).toFixed(2) + "×"; color: ThemeRoles.accent; font.pixelSize: DesignMetrics.labelText }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: DesignMetrics.space16

            Repeater {
                model: [
                    { label: "Dark semantic fallback", surface: "#121318", success: "#5FD39A", warning: "#FFC857" },
                    { label: "Light semantic fallback", surface: "#FFFFFF", success: "#167A4B", warning: "#8A5A00" }
                ]

                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: 154
                    radius: DesignMetrics.radiusMainPanel
                    color: modelData.surface
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, modelData.surface === "#121318" ? 0.12 : 0)

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: DesignMetrics.space20
                        spacing: DesignMetrics.space12
                        Text { text: modelData.label; color: modelData.surface === "#121318" ? "#FFFFFF" : "#111111"; font.pixelSize: DesignMetrics.sectionTitleText }
                        RowLayout {
                            spacing: DesignMetrics.space12
                            Rectangle { Layout.preferredWidth: 120; Layout.preferredHeight: 44; radius: DesignMetrics.radiusControl; color: modelData.success; Text { anchors.centerIn: parent; text: "Success"; color: modelData.surface; font.pixelSize: DesignMetrics.labelText } }
                            Rectangle { Layout.preferredWidth: 120; Layout.preferredHeight: 44; radius: DesignMetrics.radiusControl; color: modelData.warning; Text { anchors.centerIn: parent; text: "Warning"; color: modelData.surface; font.pixelSize: DesignMetrics.labelText } }
                        }
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: DesignMetrics.radiusHeroStage
            color: ThemeRoles.surfaceLow
            border.width: 1
            border.color: ThemeRoles.cardBorder

            RowLayout {
                anchors.centerIn: parent
                spacing: DesignMetrics.space24

                Repeater {
                    model: [
                        { label: "Level 1", yOffset: DesignMetrics.depthCardOffsetY, blur: DesignMetrics.depthCardBlur },
                        { label: "Level 2", yOffset: DesignMetrics.depthHeroOffsetY, blur: DesignMetrics.depthHeroBlur },
                        { label: "Level 3", yOffset: DesignMetrics.depthFloatingOffsetY, blur: DesignMetrics.depthFloatingBlur }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        Layout.preferredWidth: 180
                        Layout.preferredHeight: 112
                        radius: DesignMetrics.radiusSmallCard
                        color: ThemeRoles.surfaceHigh
                        border.width: 1
                        border.color: ThemeRoles.cardBorder
                        Text { anchors.centerIn: parent; text: modelData.label + "\nY " + modelData.yOffset + " · blur " + modelData.blur; horizontalAlignment: Text.AlignHCenter; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.bodyText }
                    }
                }
            }
        }
    }
}
