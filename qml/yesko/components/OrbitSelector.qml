import QtQuick
import qs.modules.yesko.design

Item {
    id: root
    property var options: []
    property string selectedId: ""
    property real orbitRadius: Math.min(width, height) * 0.38
    property real startAngle: 180
    property real sweepAngle: 180
    property int targetSize: 52
    property bool loading: false
    signal selected(string modeId)

    Repeater {
        model: root.options
        delegate: ModeTile {
            required property var modelData
            readonly property real angle: (root.startAngle + (root.options.length <= 1 ? 0 : index * root.sweepAngle / (root.options.length - 1))) * Math.PI / 180
            modeId: modelData.id
            label: modelData.label
            icon: modelData.icon ?? "circle"
            selected: root.selectedId === modelData.id
            loading: root.loading && selected
            tileWidth: root.targetSize
            tileHeight: root.targetSize
            x: root.width / 2 + Math.cos(angle) * root.orbitRadius - width / 2
            y: root.height / 2 + Math.sin(angle) * root.orbitRadius - height / 2
            onSelectedByUser: modeId => root.selected(modeId)
        }
    }
}
