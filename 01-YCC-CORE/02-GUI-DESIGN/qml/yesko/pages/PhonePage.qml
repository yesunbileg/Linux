pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.services
import qs.components.controls
import qs.modules.nexus.common
import qs.modules.yesko.components

PageBase {
    id: root

    required property var backend
    title: "Phone"
    isSubPage: false

    readonly property var phoneData: backend.moduleData("phone")
    readonly property var tools: phoneData.tools ?? phoneData.data?.tools ?? ({})
    property bool phone5Expanded: false
    readonly property bool phone5CodeValid: /^[0-9]{6}$/.test(pairingCode.text)
    readonly property bool phone5EndpointsReady: pairingEndpoint.text.trim().length > 0
        && connectEndpoint.text.trim().length > 0

    function openPhone(mode: string): void {
        backend.runAction("phone", "open", { mode: mode });
    }

    function pairPhone5(): void {
        if (!phone5CodeValid || !phone5EndpointsReady || backend.busy)
            return;
        const secret = pairingCode.text;
        const values = {
            pair_endpoint: pairingEndpoint.text.trim(),
            connect_endpoint: connectEndpoint.text.trim()
        };
        pairingCode.text = "";
        backend.runActionWithInput("phone", "pair", values, secret);
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        SectionHeader { first: true; text: "Phone control" }

        ActionRow {
            first: true
            label: "Phone 1"
            description: "USB OTG mouse + keyboard · no ADB, no screen mirror"
            icon: "usb"
            buttonText: "Open"
            actionEnabled: !root.backend.busy && root.tools.scrcpy !== false
            onTriggered: root.openPhone("1")
        }

        ActionRow {
            label: "Phone 2"
            description: "Prepare Wi-Fi ADB only · no screen mirror"
            icon: "wifi_tethering"
            buttonText: "Connect"
            actionEnabled: !root.backend.busy && root.tools.adb !== false
            onTriggered: root.openPhone("2")
        }

        ActionRow {
            label: "Phone 3"
            description: "Wi-Fi screen mirror + control · reconnect after a live session"
            icon: "screen_share"
            buttonText: "Open"
            actionEnabled: !root.backend.busy && root.tools.adb !== false && root.tools.scrcpy !== false
            onTriggered: root.openPhone("3")
        }

        ActionRow {
            label: "Phone 4"
            description: "Fixed Wi-Fi endpoint · phone audio stays on phone"
            icon: "phonelink"
            buttonText: "Open"
            actionEnabled: !root.backend.busy && root.tools.adb !== false && root.tools.scrcpy !== false && root.tools.wpctl !== false
            onTriggered: root.openPhone("4")
        }

        ConnectedRect {
            last: true
            Layout.fillWidth: true
            implicitHeight: phone5Layout.implicitHeight + Tokens.padding.medium * 2

            ColumnLayout {
                id: phone5Layout
                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                anchors.leftMargin: Tokens.padding.largeIncreased
                anchors.rightMargin: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.small

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.medium
                    MaterialIcon {
                        text: "phonelink_setup"
                        color: Colours.palette.m3onSurfaceVariant
                        fontStyle: Tokens.font.icon.medium
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        StyledText { text: "Phone 5"; font: Tokens.font.body.small }
                        StyledText {
                            Layout.fillWidth: true
                            text: "Android Wireless debugging · pairing code"
                            color: Colours.palette.m3outline
                            font: Tokens.font.label.small
                            elide: Text.ElideRight
                        }
                    }
                    TextButton {
                        text: root.phone5Expanded ? "Close" : "Setup ▾"
                        type: TextButton.Tonal
                        enabled: !root.backend.busy && root.tools.adb !== false
                        onClicked: root.phone5Expanded = !root.phone5Expanded
                    }
                }

                StyledText {
                    Layout.fillWidth: true
                    visible: root.phone5Expanded
                    text: "S10 дээр Developer options → Wireless debugging → Pair device with pairing code гэж орно. Тэнд харагдах эхний хоёр утгыг оруулаад, буцаж үндсэн Wireless debugging дэлгэцийн хаягийг гурав дахь талбарт оруулна."
                    color: Colours.palette.m3outline
                    font: Tokens.font.label.small
                    wrapMode: Text.WordWrap
                }

                StyledTextField {
                    id: pairingCode
                    Layout.fillWidth: true
                    visible: root.phone5Expanded
                    placeholderText: "1. Утасны 6 оронтой код · жишээ: 391982"
                    leadingIcon: "password"
                    inputMethodHints: Qt.ImhDigitsOnly | Qt.ImhNoPredictiveText
                    maximumLength: 6
                    enabled: !root.backend.busy
                    Accessible.name: "Утасны зургаан оронтой pairing code"
                    onAccepted: root.pairPhone5()
                }

                StyledTextField {
                    id: pairingEndpoint
                    Layout.fillWidth: true
                    visible: root.phone5Expanded
                    placeholderText: "2. Кодны доорх Pairing IP:port · жишээ: 192.168.43.203:35609"
                    leadingIcon: "wifi"
                    enabled: !root.backend.busy
                    Accessible.name: "Pairing дэлгэц дээрх IP хаяг болон порт"
                }

                StyledTextField {
                    id: connectEndpoint
                    Layout.fillWidth: true
                    visible: root.phone5Expanded
                    placeholderText: "3. Үндсэн дэлгэцийн IP address & Port · жишээ: 192.168.43.203:35421"
                    leadingIcon: "link"
                    enabled: !root.backend.busy
                    Accessible.name: "Wireless debugging үндсэн дэлгэцийн IP хаяг болон порт"
                    onAccepted: root.pairPhone5()
                }

                TextButton {
                    Layout.alignment: Qt.AlignRight
                    visible: root.phone5Expanded
                    text: "Холбох"
                    type: TextButton.Filled
                    enabled: root.phone5CodeValid && root.phone5EndpointsReady && !root.backend.busy
                    onClicked: root.pairPhone5()
                }
            }
        }

        OutputCard {
            backend: root.backend
            moduleName: "phone"
            pendingText: "Working on phone connection"
            successText: "Phone action completed"
            failureText: "Phone action could not complete"
        }

        Connections {
            target: root.backend
            function onOperationFinished(): void {
                const result = root.backend.lastResult ?? {};
                if (result.module !== "phone")
                    return;
                if (result.action !== "pair")
                    return;
                pairingCode.text = "";
                if (result.ok === true && result.state === "success")
                    root.phone5Expanded = false;
            }
        }
    }

    Component.onCompleted: root.backend.refreshStatus("phone")
}
