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
                Component { InsomniaPage {} }
            }
        },
        Component {
            SettingsStack {
                Component { BrowserScriptsPage {} }
                Component { BrowserScriptDetailPage { scriptKey: "subtitle-copy" } }
                Component { BrowserScriptDetailPage { scriptKey: "yt-dlp-builder" } }
                Component { BrowserScriptDetailPage { scriptKey: "chatgpt-exporter" } }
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
                Component { OtherFeatureDetailPage { featureKey: "thunar" } }
                Component { OtherFeatureDetailPage { featureKey: "y-editor" } }
                Component { OtherFeatureDetailPage { featureKey: "power" } }
                Component { OtherFeatureDetailPage { featureKey: "nextdns" } }
                Component { OtherFeatureDetailPage { featureKey: "syncthing" } }
                Component { OtherHotkeyDetailPage {} }
            }
        },
    ]
}
