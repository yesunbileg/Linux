import QtQuick
import qs.modules.yesko.design

GlassPanel {
    id: root
    depthLevel: 2
    panelRadius: DesignMetrics.radiusHeroStage
    contentPadding: DesignMetrics.space24
    property real heroScale: 1
    property bool paused: !visible
}
