import QtQuick
import qs.modules.yesko.design

Item {
    id: root
    default property alias content: flow.data
    property int minimumColumnWidth: 220
    property int preferredColumns: 2
    property int maximumColumns: 4
    property int gap: DesignMetrics.gridGapFor(width)
    readonly property int columns: Math.max(1, Math.min(maximumColumns, preferredColumns, Math.floor((width + gap) / (minimumColumnWidth + gap))))
    readonly property real columnWidth: columns <= 0 ? width : (width - gap * (columns - 1)) / columns

    implicitHeight: flow.implicitHeight

    Flow {
        id: flow
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: root.gap
        flow: Flow.LeftToRight
    }

    function resizeChildren(): void {
        for (const child of flow.children) {
            if (child && child.width !== undefined)
                child.width = columnWidth;
        }
    }
    onColumnWidthChanged: resizeChildren()
    Component.onCompleted: resizeChildren()
}
