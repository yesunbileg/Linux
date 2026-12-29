// YESKO Control Center window: `qs -c yesko`.
// Presentation only. Every action is one `yesko` argv call (no shell), state
// comes from `yesko status`. No timers, no polling: quit on close.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

ShellRoot {
    id: root

    readonly property string home: Quickshell.env("HOME")
    readonly property string bin: home + "/.local/bin/yesko"
    property var status: ({})
    property var phones: []
    property var doctor: ({})
    property var theme: ({})
    property string message: ""
    property bool failed: false
    property int tab: 0

    function color(name: string, fallback: string): color {
        return theme[name] ?? fallback;
    }

    function act(args: list<string>, input: string): void {
        if (runner.running)
            return;
        runner.pendingInput = input;
        runner.command = [bin].concat(args);
        runner.running = true;
    }

    function parse(text: string, fallback: var): var {
        try {
            return JSON.parse(text);
        } catch (e) {
            return fallback;
        }
    }

    // Rendered by Caelestia from our user template; follows the wallpaper scheme.
    FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || root.home + "/.local/state") + "/caelestia/theme/yesko-theme.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.theme = root.parse(text(), {})
    }

    Process {
        id: statusProc
        command: [root.bin, "status"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: root.status = root.parse(text, root.status)
        }
    }

    Process {
        id: phoneProc
        command: [root.bin, "phone", "list"]
        stdout: StdioCollector {
            onStreamFinished: root.phones = root.parse(text, [])
        }
    }

    Process {
        id: doctorProc
        command: [root.bin, "doctor"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: root.doctor = root.parse(text, {})
        }
    }

    Process {
        id: runner
        property string pendingInput: ""
        stdinEnabled: true
        onStarted: {
            if (pendingInput)
                write(pendingInput + "\n");
            stdinEnabled = false;
        }
        stderr: StdioCollector {
            id: errors
        }
        onExited: code => {
            root.failed = code !== 0;
            root.message = code === 0 ? "Done" : errors.text.trim();
            stdinEnabled = true;
            statusProc.running = true;
        }
    }

    component Label2: Text {
        color: root.color("text", "#e6e1e9")
        font.pixelSize: 14
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }

    component Btn: Button {
        id: btn
        property bool active: false
        enabled: !runner.running
        opacity: enabled ? 1 : 0.5
        padding: 10
        contentItem: Label2 {
            text: btn.text
            horizontalAlignment: Text.AlignHCenter
            color: btn.active ? root.color("onPrimary", "#37265e") : root.color("text", "#e6e1e9")
        }
        background: Rectangle {
            radius: 12
            color: btn.active ? root.color("primary", "#cfbdfe") : root.color("surfaceHigh", "#2b292f")
            border.width: btn.visualFocus || btn.hovered ? 1 : 0
            border.color: root.color("primary", "#cfbdfe")
        }
    }

    component Field: TextField {
        color: root.color("text", "#e6e1e9")
        placeholderTextColor: root.color("subtext", "#cac4cf")
        padding: 10
        background: Rectangle {
            radius: 10
            color: root.color("surfaceHigh", "#2b292f")
        }
    }

    component Card: Rectangle {
        default property alias content: column.data
        property string title
        Layout.fillWidth: true
        implicitHeight: column.implicitHeight + 28
        radius: 18
        color: root.color("surface", "#201f25")

        ColumnLayout {
            id: column
            anchors.fill: parent
            anchors.margins: 14
            spacing: 10

            Label2 {
                text: parent.parent.title
                font.bold: true
                color: root.color("primary", "#cfbdfe")
            }
        }
    }

    FloatingWindow {
        title: "YESKO Control Center"
        implicitWidth: 760
        implicitHeight: 620
        color: root.color("background", "#141318")
        onClosed: Qt.quit()

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 12

            Shortcut {
                sequence: "Escape"
                onActivated: Qt.quit()
            }

            RowLayout {
                Repeater {
                    model: ["System", "Hotkeys", "Macros", "Input", "Phone"]
                    Btn {
                        required property int index
                        required property string modelData
                        Layout.fillWidth: true
                        enabled: true
                        text: modelData
                        active: root.tab === index
                        onClicked: {
                            root.tab = index;
                            if (index === 0)
                                doctorProc.running = true;
                            if (index === 4)
                                phoneProc.running = true;
                        }
                    }
                }
            }

            ScrollView {
                id: scroll
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentWidth: availableWidth

                StackLayout {
                    width: scroll.availableWidth
                    currentIndex: root.tab

                    // System
                    ColumnLayout {
                        Card {
                            title: "Battery"
                            Label2 {
                                readonly property var b: root.status.battery ?? ({})
                                text: b.present ? `${b.capacity}% · ${b.state} · limit ${b.start}-${b.end}% · ${b.mode}` : "No charge-threshold support"
                            }
                            RowLayout {
                                Repeater {
                                    model: [["safe", "Protect 80%"], ["full", "Full 100%"], ["auto", "100% then 80%"]]
                                    Btn {
                                        required property var modelData
                                        text: modelData[1]
                                        active: root.status.battery?.mode === modelData[0]
                                        onClicked: root.act(["battery", modelData[0]], "")
                                    }
                                }
                            }
                        }
                        Card {
                            title: "Private DNS"
                            Btn {
                                readonly property bool on: root.status.dns?.enabled ?? false
                                text: on ? "NextDNS on" : "NextDNS off"
                                active: on
                                onClicked: root.act(["dns", on ? "off" : "on"], "")
                            }
                        }
                        Card {
                            title: "Dependencies"
                            Btn {
                                text: "Check"
                                onClicked: doctorProc.running = true
                            }
                            Repeater {
                                model: root.doctor.dependencies ?? []
                                Label2 {
                                    required property var modelData
                                    text: `${modelData.ok ? "✓" : "✗"}  ${modelData.name} — ${modelData.for}`
                                    color: modelData.ok ? root.color("subtext", "#cac4cf") : root.color("error", "#ffb4ab")
                                }
                            }
                        }
                    }

                    // Hotkeys
                    ColumnLayout {
                        Card {
                            title: "Add or replace"
                            Field {
                                id: keyField
                                Layout.fillWidth: true
                                placeholderText: "alt+a  or  alt+caps+a"
                            }
                            Field {
                                id: textField
                                Layout.fillWidth: true
                                placeholderText: "Text to paste"
                            }
                            Btn {
                                text: "Save"
                                onClicked: root.act(["hotkey", "set", keyField.text, "-"], textField.text)
                            }
                        }
                        Card {
                            title: "Saved"
                            Repeater {
                                model: root.status.hotkeys ?? []
                                RowLayout {
                                    id: snippet
                                    required property var modelData
                                    Label2 {
                                        Layout.preferredWidth: 110
                                        text: snippet.modelData.shortcut
                                    }
                                    Label2 {
                                        Layout.fillWidth: true
                                        maximumLineCount: 1
                                        text: snippet.modelData.text.replace(/\n/g, " ↵ ")
                                    }
                                    Btn {
                                        text: "Edit"
                                        onClicked: {
                                            keyField.text = snippet.modelData.shortcut;
                                            textField.text = snippet.modelData.text;
                                        }
                                    }
                                    Btn {
                                        property bool armed: false
                                        text: armed ? "Confirm" : "Delete"
                                        onClicked: armed ? root.act(["hotkey", "delete", snippet.modelData.id], "") : armed = true
                                    }
                                }
                            }
                        }
                    }

                    // Macros
                    ColumnLayout {
                        Card {
                            title: "Combos (Alt+Caps+number)"
                            Repeater {
                                model: root.status.macros ?? []
                                Btn {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    text: `${modelData.slot} · ${modelData.name}`
                                    onClicked: root.act(["macro", "play", String(modelData.slot)], "")
                                }
                            }
                        }
                    }

                    // Input
                    ColumnLayout {
                        Card {
                            title: "Pointer"
                            RowLayout {
                                Label2 {
                                    text: "Sensitivity " + sensitivity.value.toFixed(2)
                                }
                                Slider {
                                    id: sensitivity
                                    Layout.fillWidth: true
                                    from: -1
                                    to: 1
                                    value: root.status.touchpad?.sensitivity ?? 0.3
                                }
                            }
                            RowLayout {
                                Label2 {
                                    text: "Scroll " + scrollFactor.value.toFixed(2)
                                }
                                Slider {
                                    id: scrollFactor
                                    Layout.fillWidth: true
                                    from: 0.1
                                    to: 2
                                    value: root.status.touchpad?.scroll_factor ?? 0.3
                                }
                            }
                            RowLayout {
                                Repeater {
                                    model: ["adaptive", "flat"]
                                    Btn {
                                        required property string modelData
                                        text: "Apply " + modelData
                                        active: root.status.touchpad?.accel_profile === modelData
                                        onClicked: root.act(["touchpad", "pointer", modelData, sensitivity.value.toFixed(2), scrollFactor.value.toFixed(2)], "")
                                    }
                                }
                            }
                        }
                        Card {
                            title: "Four-finger tap"
                            Field {
                                id: shortcutField
                                Layout.fillWidth: true
                                text: root.status.touchpad?.shortcut ?? ""
                            }
                            Btn {
                                text: "Save shortcut"
                                onClicked: root.act(["touchpad", "shortcut", shortcutField.text], "")
                            }
                        }
                    }

                    // Phone
                    ColumnLayout {
                        Card {
                            title: "Devices"
                            Btn {
                                text: "Refresh"
                                onClicked: phoneProc.running = true
                            }
                            Repeater {
                                model: root.phones
                                RowLayout {
                                    id: phone
                                    required property var modelData
                                    Label2 {
                                        Layout.fillWidth: true
                                        text: `${phone.modelData.model} · ${phone.modelData.connection}`
                                    }
                                    Btn {
                                        text: "Control"
                                        onClicked: root.act(["phone", "mirror", phone.modelData.serial], "")
                                    }
                                    Btn {
                                        text: "View + audio"
                                        onClicked: root.act(["phone", "mirror", phone.modelData.serial, "--view-only", "--audio"], "")
                                    }
                                }
                            }
                        }
                        Card {
                            title: "Wi-Fi"
                            Field {
                                id: address
                                Layout.fillWidth: true
                                placeholderText: "192.168.1.20:5555"
                            }
                            Field {
                                id: code
                                Layout.fillWidth: true
                                placeholderText: "Pairing code (only for Pair)"
                                echoMode: TextInput.Password
                            }
                            RowLayout {
                                Btn {
                                    text: "Connect"
                                    onClicked: root.act(["phone", "connect", address.text], "")
                                }
                                Btn {
                                    text: "Pair"
                                    onClicked: root.act(["phone", "pair", address.text], code.text)
                                }
                            }
                        }
                    }
                }
            }

            Label2 {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: runner.running ? "Working…" : root.message
                color: root.failed ? root.color("error", "#ffb4ab") : root.color("subtext", "#cac4cf")
            }
        }
    }
}
