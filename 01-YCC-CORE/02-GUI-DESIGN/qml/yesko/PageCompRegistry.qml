pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.yesko.pages
import qs.modules.yesko.components

QtObject {
    readonly property list<Component> pages: [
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
        Component {
            SettingsStack {
                Component { PhonePage {} }
            }
        },
        Component {
            SettingsStack {
                Component { AnimeEnglishPage {} }
            }
        },
        Component {
            SettingsStack {
                Component { OthersPage {} }
                Component { OtherFeatureDetailPage { featureKey: "calculator" } }
                Component { OtherFeatureDetailPage { featureKey: "screen-to-text" } }
                Component { OtherFeatureDetailPage { featureKey: "touchpad-gestures" } }
                Component { OtherFeatureDetailPage { featureKey: "y-editor" } }
                Component { OtherFeatureDetailPage { featureKey: "power" } }
                Component { OtherFeatureDetailPage { featureKey: "nextdns" } }
                Component { OtherHotkeyDetailPage {} }
            }
        },
    ]
}
