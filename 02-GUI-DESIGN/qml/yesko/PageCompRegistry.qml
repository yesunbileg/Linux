pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.yesko.pages
import qs.modules.yesko.components

QtObject {
    readonly property list<Component> pages: [
        Component { MediaPage {} },
        Component {
            SettingsStack {
                Component { InputPage {} }
                Component { HotkeyDetailPage {} }
            }
        },
        Component {
            SettingsStack {
                Component { MacroPage {} }
                Component { MacroDetailPage {} }
            }
        },
        Component { PowerPage {} },
        Component { DnsPage {} },
        Component { SyncthingPage {} },
        Component { RepositoryPage {} },
        Component { OthersPage {} },
    ]
}
