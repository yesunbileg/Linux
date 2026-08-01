pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.yesko.pages

QtObject {
    readonly property list<Component> pages: [
        Component { OverviewPage {} },
        Component { InputPage {} },
        Component { MediaPage {} },
        Component { PowerPage {} },
        Component { NetworkSecurityPage {} },
        Component { UpdatesPage {} },
        Component { ToolsPage {} },
    ]
}
