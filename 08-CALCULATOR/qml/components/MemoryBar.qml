import QtQuick
import Yesko.WinCalc 1.0

pragma ComponentBehavior: Bound

Item {
    id: root
    property var engine
    property var theme
    property var metrics
    signal converterRequested()

    Row {
        anchors.fill: parent
        spacing: 1
        ListModel {
            id: memoryButtonModel
            ListElement { memoryLabel: "MC"; memoryAction: "mc" }
            ListElement { memoryLabel: "MR"; memoryAction: "mr" }
            ListElement { memoryLabel: "M+"; memoryAction: "mplus" }
            ListElement { memoryLabel: "M−"; memoryAction: "mminus" }
            ListElement { memoryLabel: "MS"; memoryAction: "ms" }
        }
        Repeater {
            model: memoryButtonModel
            delegate: Item {
                id: memoryDelegate
                required property string memoryLabel
                required property string memoryAction
                width: (root.width - 5) / 6
                height: root.height
                Text {
                    anchors.centerIn: parent
                    text: memoryDelegate.memoryLabel
                    color: memoryDelegate.enabledState ? root.theme.primaryText : root.theme.disabledText
                    font.family: "Segoe UI, Segoe UI Variable, sans-serif"
                    font.pixelSize: root.metrics.memoryFontSize
                }
                property bool enabledState: memoryAction === "mc" || memoryAction === "mr" ? root.engine.memoryAvailable : true
                MouseArea {
                    anchors.fill: parent
                    enabled: parent.enabledState
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (memoryDelegate.memoryAction === "mc") root.engine.pressMemoryClear()
                        else if (memoryDelegate.memoryAction === "mr") root.engine.pressMemoryRecall()
                        else if (memoryDelegate.memoryAction === "mplus") root.engine.pressMemoryAdd()
                        else if (memoryDelegate.memoryAction === "mminus") root.engine.pressMemorySubtract()
                        else root.engine.pressMemoryStore()
                    }
                }
            }
        }
        Item {
            width: (root.width - 5) / 6
            height: root.height
            IconButton {
                anchors.fill: parent
                iconName: "chevron"
                iconColor: root.theme.secondaryText
                hoverColor: root.theme.functionHover
                pressedColor: root.theme.functionPressed
                onClicked: root.converterRequested()
            }
        }
    }
}
