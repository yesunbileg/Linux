pragma Singleton

import QtQuick
import Quickshell

QtObject {
    readonly property string projectRoot: Quickshell.env("YESKO_PROJECT_ROOT")
        || (Quickshell.env("HOME") + "/YESKO-CONTROL-CENTER/01-YESKO-CORE/03-CONTROL-BACKEND")
    readonly property string dataPath: projectRoot + "/data/hotkey-notes.json"
    property int selectedIndex: -1
}
