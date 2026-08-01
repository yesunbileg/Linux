pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.yesko.pages

QtObject {
    readonly property list<Component> pages: [
        Component { HomePage {} },
        Component { InputPage {} },
        Component { MediaPage {} },
        Component { PowerPage {} },
        Component { NetworkPage {} },
        Component { MaintenancePage {} },
        Component { ToolsPage {} },
        Component { BackupPage {} }
    ]
}
