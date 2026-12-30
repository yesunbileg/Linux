pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.modules.nexus.common
import qs.services

PageBase {
    id: root

    required property var backend
    title: "Phone"
    isSubPage: false
    spacing: Tokens.spacing.large

    property bool pageActive: false
    property bool entryRefreshPending: false
    property bool hasDiscovered: false
    property string pendingAction: ""
    property string feedbackAction: ""
    property string feedback: ""
    property bool feedbackError: false
    property string savedAttempt: ""
    property int forgetRequestId: 0
    property var devices: []
    property var latestSavedWifi
    property var latestSavedDevices
    property var discoveredTools

    property string connection: "USB"
    property string usbSelection: ""
    property string wifiSelection: ""
    property string manualEndpoint: ""
    property string displayMode: "mirror"
    property string controlMode: "control"
    property string audio: "0"
    property string quality: "0"
    property string setupMethod: ""

    readonly property var phoneData: backend.moduleData("phone")
    readonly property var tools: discoveredTools ?? phoneData.tools ?? phoneData.data?.tools ?? ({})
    readonly property var savedWifi: latestSavedWifi !== undefined
        ? latestSavedWifi : (phoneData.saved_wifi ?? phoneData.data?.saved_wifi ?? null)
    readonly property var savedDevices: {
        const history = latestSavedDevices ?? phoneData.saved_devices ?? phoneData.data?.saved_devices;
        return Array.isArray(history) ? history : (savedWifi?.endpoint ? [savedWifi] : []);
    }
    readonly property var usbChoices: devices.filter(device => device.connection === "USB")
        .map(device => ({ value: "device:" + device.serial, label: device.model + " · " + device.serial }))
    readonly property var wifiChoices: {
        const choices = [];
        if (savedWifi?.endpoint) {
            const label = savedWifi.model ? savedWifi.model + " · " + savedWifi.endpoint : savedWifi.endpoint;
            choices.push({ value: "saved", label: "Saved · " + label });
        }
        for (const device of devices) {
            if (device.connection === "Wi-Fi" && device.serial !== savedWifi?.endpoint)
                choices.push({ value: "device:" + device.serial, label: device.model + " · " + device.serial });
        }
        choices.push({ value: "manual", label: "Enter an IP address" });
        return choices;
    }
    readonly property bool wireless: connection === "Wi-Fi"
    readonly property bool mirror: displayMode === "mirror"
    readonly property string selectedDevice: wireless ? wifiSelection : usbSelection
    readonly property string endpoint: wifiSelection === "saved" ? (savedWifi?.endpoint ?? "") : manualEndpoint.trim()
    readonly property bool targetReady: selectedDevice.startsWith("device:")
        || (wireless && (wifiSelection === "saved" || wifiSelection === "manual") && validEndpoint(endpoint, false))
    readonly property bool canConnect: tools.adb !== false && (!mirror || tools.scrcpy !== false)
    readonly property bool launchReady: targetReady && canConnect
    readonly property string setupAction: setupMethod === "usb" ? "setup-wifi" : setupMethod
    readonly property bool pairReady: /^[0-9]{6}$/.test(pairCode.text)
        && validEndpoint(pairEndpoint.text, true) && validEndpoint(connectEndpoint.text, true)

    function validEndpoint(input: string, requirePort: bool): bool {
        const parts = /^([A-Za-z0-9][A-Za-z0-9._-]*|\[[0-9A-Fa-f:]+\])(?::([0-9]{1,5}))?$/.exec(input.trim());
        return parts !== null && (parts[2] ? Number(parts[2]) > 0 && Number(parts[2]) <= 65535 : !requirePort);
    }

    function stableSelection(choices: var, previous: string): string {
        return choices.some(choice => choice.value === previous) ? previous : (choices[0]?.value ?? "");
    }

    function syncSelections(): void {
        usbSelection = stableSelection(usbChoices, usbSelection);
        wifiSelection = stableSelection(wifiChoices, wifiSelection);
    }

    function endpointReady(address: string): bool {
        return devices.some(device => device.connection === "Wi-Fi" && device.serial === address);
    }

    function pageActivated(): void {
        pageActive = true;
        entryRefreshPending = true;
        discoverPhones();
    }

    function pageDeactivated(): void {
        pageActive = false;
        entryRefreshPending = false;
        pairCode.text = "";
    }

    function startAction(action: string, savedAddress = ""): void {
        pendingAction = action;
        savedAttempt = savedAddress;
        feedback = "";
        feedbackError = false;
    }

    function discoverPhones(): void {
        if (!pageActive || backend.busy)
            return;
        entryRefreshPending = false;
        startAction("discover");
        backend.runAction("phone", "discover", {});
    }

    function changeTransport(next: string): void {
        if (connection === next)
            return;
        connection = next;
        syncSelections();
        setupMethod = "";
        pairCode.text = "";
        feedback = "";
        feedbackError = false;
    }

    function toggleSetup(next: string): void {
        setupMethod = setupMethod === next ? "" : next;
        pairCode.text = "";
        feedback = "";
        feedbackError = false;
    }

    function submitConnection(): void {
        if (!launchReady || backend.busy)
            return;
        if (wireless && wifiSelection === "saved") {
            connectSaved(endpoint);
            return;
        }
        const serial = selectedDevice.startsWith("device:") ? selectedDevice.slice(7) : "";
        submitPhone(connection, serial, serial ? "" : endpoint);
    }

    function connectSaved(address: string): void {
        if (canConnect && !backend.busy && validEndpoint(address, true))
            submitPhone("Wi-Fi", "", address, true);
    }

    function confirmForget(device: var): void {
        if (backend.busy)
            return;
        const name = device.model || "Android phone";
        backend.requestConfirmation("phone", "forget", { endpoint: device.endpoint, identity: device.identity ?? "" },
            false, "Forget saved device?", name + " · " + device.endpoint,
            "Removes this address from Saved devices.", "Connect again to save this phone.");
        forgetRequestId = backend.operationRequestId;
    }

    function submitPhone(transport: string, serial: string, address: string, fromSaved = false): void {
        const values = {
            connection: transport,
            display: String(mirror),
            control: String(controlMode === "control"),
            audio: audio,
            quality: quality
        };
        if (serial)
            values.serial = serial;
        else
            values.endpoint = address;
        const saved = fromSaved ? savedDevices.find(device => device.endpoint === address) : null;
        if (saved?.identity)
            values.identity = saved.identity;
        startAction("run", saved?.endpoint ?? "");
        backend.runAction("phone", "run", values);
    }

    function setUpWithUsb(): void {
        if (!usbSelection.startsWith("device:") || backend.busy || tools.adb === false)
            return;
        startAction("setup-wifi");
        backend.runAction("phone", "setup-wifi", { serial: usbSelection.slice(7) });
    }

    function pairWirelessly(): void {
        if (!pairReady || backend.busy || tools.adb === false)
            return;
        const code = pairCode.text;
        const values = { pair_endpoint: pairEndpoint.text.trim(), connect_endpoint: connectEndpoint.text.trim() };
        pairCode.text = "";
        startAction("pair");
        backend.runActionWithInput("phone", "pair", values, code);
    }

    function completeAction(result: var): void {
        const action = pendingAction;
        pendingAction = "";
        feedbackAction = action;
        const data = result.data ?? {};
        if (data.tools)
            discoveredTools = data.tools;
        if (data.saved_wifi !== undefined)
            latestSavedWifi = data.saved_wifi;
        if (Array.isArray(data.saved_devices))
            latestSavedDevices = data.saved_devices;
        if (action === "forget")
            syncSelections();
        if (action === "discover" && Array.isArray(data.devices)) {
            devices = data.devices;
            syncSelections();
            if (!hasDiscovered && (savedWifi?.endpoint || (!usbSelection && wifiSelection !== "manual")))
                connection = "Wi-Fi";
            hasDiscovered = true;
        }
        if (result.ok !== true || data.error) {
            feedbackError = true;
            feedback = data.error || result.error || result.technicalDetails || result.humanSummary
                || "Phone action could not complete.";
            return;
        }
        if (action === "discover")
            return;
        if (action === "run" && savedAttempt && data.target === savedAttempt && !endpointReady(savedAttempt))
            devices = devices.concat([{ serial: savedAttempt, connection: "Wi-Fi", model: savedWifi?.model || "Android phone" }]);
        if (data.device) {
            const device = data.device;
            devices = devices.filter(entry => entry.serial !== device.serial).concat([device]);
            syncSelections();
            connection = "Wi-Fi";
            wifiSelection = savedWifi?.endpoint ? "saved" : "device:" + device.serial;
            setupMethod = "";
            pairEndpoint.text = "";
            connectEndpoint.text = "";
        }
        feedback = result.message || result.humanSummary || (action === "run"
            ? "Connected to " + (data.target || "phone")
            : "Wi-Fi connection is ready");
    }

    readonly property string statusTitle: {
        switch (pendingAction) {
        case "discover": return "Looking for phones…";
        case "run": return mirror ? "Opening phone screen…" : "Connecting to phone…";
        case "setup-wifi": return "Preparing Wi-Fi over USB…";
        case "pair": return "Pairing over Wi-Fi…";
        }
        if (feedback.length)
            return feedbackError ? "Connection needs attention" : "Phone action complete";
        if (tools.adb === false)
            return "ADB is unavailable";
        if (mirror && tools.scrcpy === false)
            return "Screen mirroring is unavailable";
        if (launchReady)
            return "Ready to connect";
        return wireless ? "Choose a Wi-Fi device or enter its address" : "Connect a USB phone";
    }

    readonly property string statusDetail: {
        if (pendingAction.length)
            return "";
        if (feedback.length)
            return feedback;
        if (tools.adb === false)
            return "Install adb to find and connect a phone.";
        if (mirror && tools.scrcpy === false)
            return "Install scrcpy or select Connect only.";
        if (!wireless && !usbSelection)
            return "Use a data cable, enable USB debugging, and allow access on the phone.";
        if (wireless && wifiSelection === "saved")
            return "Saved ADB address · " + endpoint;
        if (wireless && !launchReady)
            return "Use the IP address shown in Wireless debugging.";
        return "";
    }

    component PhoneButton: TextButton {
        Layout.minimumHeight: 42
        activeFocusOnTab: true
        isRound: true
        disabled: !enabled
        Accessible.role: Accessible.Button
        Accessible.name: text
        Accessible.checkable: isToggle
        Accessible.checked: checked
        Accessible.onPressAction: if (enabled) clicked()
        Keys.onSpacePressed: if (enabled) clicked()
        Keys.onReturnPressed: if (enabled) clicked()
        border.width: activeFocus ? 2 : 0
        border.color: Colours.palette.m3primary
    }

    component PhoneChoice: GridLayout {
        id: field

        required property string label
        required property var choices
        required property string value
        property string placeholder: "Choose a device"
        property bool inlineLabel: false

        signal selected(string selection)

        Layout.fillWidth: true
        Layout.minimumWidth: 0
        columns: inlineLabel ? 2 : 1
        rowSpacing: Tokens.spacing.extraSmall
        columnSpacing: Tokens.spacing.small

        StyledText {
            Layout.fillWidth: !field.inlineLabel
            Layout.preferredWidth: field.inlineLabel ? Math.max(64, implicitWidth) : implicitWidth
            text: field.label
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.label.medium
            elide: Text.ElideRight
        }

        Controls.ComboBox {
            id: choice

            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.minimumHeight: 42
            model: field.choices
            currentValue: field.value
            textRole: "label"
            valueRole: "value"
            Accessible.name: field.label
            onActivated: index => field.selected(String(valueAt(index)))

            background: StyledRect {
                radius: Tokens.rounding.medium
                color: choice.down ? Colours.palette.m3secondaryContainer : Colours.tPalette.m3surfaceContainerHigh
                border.width: choice.activeFocus ? 2 : 1
                border.color: choice.activeFocus ? Colours.palette.m3primary : Colours.palette.m3outlineVariant
                opacity: choice.enabled ? 1 : 0.65
            }

            contentItem: StyledText {
                leftPadding: Tokens.padding.medium
                rightPadding: Tokens.padding.large + Tokens.padding.small
                text: choice.currentIndex >= 0 ? choice.displayText : field.placeholder
                color: choice.enabled ? Colours.palette.m3onSurface : Colours.palette.m3onSurfaceVariant
                font: Tokens.font.body.small
                elide: Text.ElideRight
                verticalAlignment: Text.AlignVCenter
            }

            indicator: MaterialIcon {
                anchors.right: parent.right
                anchors.rightMargin: Tokens.padding.small
                anchors.verticalCenter: parent.verticalCenter
                text: "expand_more"
                color: Colours.palette.m3onSurfaceVariant
                fontStyle: Tokens.font.icon.medium
            }

            delegate: Controls.ItemDelegate {
                id: item

                required property int index
                required property var modelData

                width: choice.width - Tokens.padding.extraSmall * 2
                implicitHeight: 42
                highlighted: choice.highlightedIndex === index
                Accessible.name: modelData.label

                background: StyledRect {
                    radius: Tokens.rounding.small
                    color: item.highlighted || item.hovered ? Colours.palette.m3secondaryContainer : "transparent"
                }
                contentItem: StyledText {
                    text: item.modelData.label
                    color: item.highlighted || item.hovered
                        ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                    font: Tokens.font.body.small
                    elide: Text.ElideRight
                    verticalAlignment: Text.AlignVCenter
                }
            }

            popup: Controls.Popup {
                y: choice.height
                width: choice.width
                padding: choice.Tokens.padding.extraSmall
                margins: choice.Tokens.padding.small

                background: StyledRect {
                    radius: Tokens.rounding.medium
                    color: Colours.palette.m3surfaceContainerHigh
                    border.width: 1
                    border.color: Colours.palette.m3outlineVariant
                }
                contentItem: ListView {
                    implicitHeight: Math.min(contentHeight, 210)
                    clip: true
                    model: choice.popup.visible ? choice.delegateModel : null
                    currentIndex: choice.highlightedIndex
                    Controls.ScrollBar.vertical: Controls.ScrollBar {}
                }
            }
        }
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.medium

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.extraSmall / 2

            ConnectedRect {
                Layout.fillWidth: true
                first: true
                implicitHeight: savedHeader.implicitHeight + Tokens.padding.small * 2

                RowLayout {
                    id: savedHeader

                    anchors.fill: parent
                    anchors.leftMargin: Tokens.padding.medium
                    anchors.rightMargin: Tokens.padding.medium
                    spacing: Tokens.spacing.small

                    StyledText {
                        Layout.fillWidth: true
                        text: "Saved devices"
                        font: Tokens.font.title.small
                        elide: Text.ElideRight
                    }
                    PhoneButton {
                        text: "Refresh"
                        type: TextButton.Text
                        enabled: !root.backend.busy
                        onClicked: root.discoverPhones()
                    }
                }
            }

            ConnectedRect {
                Layout.fillWidth: true
                last: true
                visible: root.savedDevices.length === 0
                implicitHeight: noDevices.implicitHeight + Tokens.padding.medium * 2

                StyledText {
                    id: noDevices

                    anchors.fill: parent
                    anchors.margins: Tokens.padding.medium
                    text: root.pendingAction === "discover" && !root.hasDiscovered
                        ? "Looking for saved devices…" : "Wi-Fi devices appear here after a successful connection."
                    font: Tokens.font.body.small
                    color: Colours.palette.m3onSurfaceVariant
                    wrapMode: Text.Wrap
                    verticalAlignment: Text.AlignVCenter
                }
            }

            Repeater {
                model: root.savedDevices

                ConnectedRect {
                    id: savedRow

                    required property int index
                    required property var modelData

                    readonly property string deviceName: modelData.model || "Android phone"
                    readonly property bool ready: root.endpointReady(modelData.endpoint)
                    readonly property bool running: root.pendingAction === "run" && root.savedAttempt === modelData.endpoint
                    readonly property bool failed: root.feedbackError && root.savedAttempt === modelData.endpoint
                    readonly property string deviceStatus: running ? "Connecting…" : ready ? "ADB ready" : "Saved"

                    Layout.fillWidth: true
                    last: index === root.savedDevices.length - 1
                    implicitHeight: Math.max(62, savedAction.implicitHeight, forgetButton.implicitHeight)
                    color: savedAction.pressed ? Colours.tPalette.m3surfaceContainerHighest
                        : savedAction.hovered || running ? Colours.tPalette.m3surfaceContainerHigh : Colours.tPalette.m3surfaceContainer
                    border.width: savedAction.activeFocus ? 2 : 0
                    border.color: Colours.palette.m3primary

                    Controls.AbstractButton {
                        id: savedAction

                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        anchors.right: forgetButton.left
                        padding: Tokens.padding.medium
                        topPadding: Tokens.padding.small
                        bottomPadding: Tokens.padding.small
                        enabled: root.canConnect && !root.backend.busy
                        activeFocusOnTab: true
                        hoverEnabled: true
                        Accessible.role: Accessible.Button
                        Accessible.name: (root.mirror ? "Open screen on " : "Connect to ") + savedRow.deviceName
                        Accessible.description: savedRow.deviceStatus + " · " + savedRow.modelData.endpoint
                            + (savedRow.failed ? " · " + root.feedback : "")
                        onClicked: root.connectSaved(savedRow.modelData.endpoint)
                        Keys.onReturnPressed: root.connectSaved(savedRow.modelData.endpoint)
                        Keys.onEnterPressed: root.connectSaved(savedRow.modelData.endpoint)

                        HoverHandler {
                            enabled: savedAction.enabled
                            cursorShape: Qt.PointingHandCursor
                        }

                        contentItem: RowLayout {
                            spacing: Tokens.spacing.medium

                            StyledRect {
                                implicitWidth: 38
                                implicitHeight: implicitWidth
                                radius: Tokens.rounding.full
                                color: savedRow.ready ? Colours.palette.m3primaryContainer : Colours.palette.m3secondaryContainer

                                MaterialIcon {
                                    anchors.centerIn: parent
                                    text: "smartphone"
                                    color: savedRow.ready ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSecondaryContainer
                                    fontStyle: Tokens.font.icon.medium
                                    Accessible.ignored: true
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                spacing: 0

                                StyledText {
                                    Layout.fillWidth: true
                                    text: savedRow.deviceName
                                    font: Tokens.font.body.medium
                                    elide: Text.ElideRight
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    text: savedRow.deviceStatus + " · " + savedRow.modelData.endpoint
                                    color: Colours.palette.m3onSurfaceVariant
                                    font: Tokens.font.body.small
                                    elide: Text.ElideMiddle
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    visible: savedRow.failed
                                    text: root.feedback
                                    color: Colours.palette.m3error
                                    font: Tokens.font.body.small
                                    wrapMode: Text.WrapAnywhere
                                }
                            }

                            LoadingIndicator {
                                visible: savedRow.running
                                animated: visible && !root.backend.reducedMotion
                                implicitSize: 20
                            }

                            StyledRect {
                                visible: !savedRow.running
                                implicitWidth: savedLabel.implicitWidth + Tokens.padding.medium * 2
                                implicitHeight: 34
                                radius: Tokens.rounding.full
                                color: Colours.palette.m3secondaryContainer
                                opacity: savedAction.enabled ? 1 : 0.6

                                RowLayout {
                                    id: savedLabel

                                    anchors.centerIn: parent
                                    spacing: Tokens.spacing.extraSmall

                                    StyledText {
                                        visible: savedRow.width >= 420
                                        text: root.mirror ? "Open screen" : "Connect"
                                        color: Colours.palette.m3onSecondaryContainer
                                        font: Tokens.font.label.medium
                                    }
                                    MaterialIcon {
                                        text: root.mirror ? "open_in_new" : "arrow_forward"
                                        color: Colours.palette.m3onSecondaryContainer
                                        fontStyle: Tokens.font.icon.small
                                        Accessible.ignored: true
                                    }
                                }
                            }
                        }
                    }

                    PhoneButton {
                        id: forgetButton

                        anchors.right: parent.right
                        anchors.rightMargin: Tokens.padding.small
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Forget"
                        type: TextButton.Text
                        enabled: !root.backend.busy
                        Accessible.name: "Forget " + savedRow.deviceName + " at " + savedRow.modelData.endpoint
                        onClicked: root.confirmForget(savedRow.modelData)
                    }
                }
            }
        }

        ConnectedRect {
            Layout.fillWidth: true
            first: true
            last: true
            implicitHeight: connectionContent.implicitHeight + Tokens.padding.medium * 2

            ColumnLayout {
                id: connectionContent

                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                spacing: Tokens.spacing.medium

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.small

                    MaterialIcon {
                        text: root.wireless ? "wifi" : "usb"
                        color: Colours.palette.m3primary
                        fontStyle: Tokens.font.icon.medium
                    }
                    StyledText {
                        Layout.fillWidth: true
                        text: "Connection"
                        font: Tokens.font.title.small
                        elide: Text.ElideRight
                    }
                }

                GridLayout {
                    Layout.fillWidth: true
                    columns: width >= 460 ? 2 : 1
                    columnSpacing: Tokens.spacing.medium
                    rowSpacing: Tokens.spacing.small

                    ColumnLayout {
                        spacing: Tokens.spacing.extraSmall

                        StyledText {
                            text: "Transport"
                            color: Colours.palette.m3onSurfaceVariant
                            font: Tokens.font.label.medium
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Tokens.spacing.small

                            PhoneButton {
                                Layout.fillWidth: true
                                text: "USB"
                                type: root.wireless ? TextButton.Tonal : TextButton.Filled
                                isToggle: true
                                checked: !root.wireless
                                enabled: !root.backend.busy
                                onClicked: {
                                    internalChecked = !root.wireless;
                                    root.changeTransport("USB");
                                }
                            }
                            PhoneButton {
                                Layout.fillWidth: true
                                text: "Wi-Fi"
                                type: root.wireless ? TextButton.Filled : TextButton.Tonal
                                isToggle: true
                                checked: root.wireless
                                enabled: !root.backend.busy
                                onClicked: {
                                    internalChecked = root.wireless;
                                    root.changeTransport("Wi-Fi");
                                }
                            }
                        }
                    }

                    PhoneChoice {
                        label: "Device"
                        choices: root.wireless ? root.wifiChoices : root.usbChoices
                        value: root.selectedDevice
                        placeholder: root.pendingAction === "discover" ? "Looking for devices…" : "No USB phone detected"
                        enabled: !root.backend.busy && choices.length > 0
                        onSelected: selection => {
                            if (root.wireless)
                                root.wifiSelection = selection;
                            else
                                root.usbSelection = selection;
                            root.feedback = "";
                            root.feedbackError = false;
                        }
                    }
                }

                StyledTextField {
                    Layout.fillWidth: true
                    visible: root.wireless && root.wifiSelection === "manual"
                    enabled: !root.backend.busy
                    placeholderText: "IP address and port"
                    leadingIcon: "link"
                    text: root.manualEndpoint
                    Accessible.name: "Wi-Fi ADB IP address and port"
                    maximumLength: 253
                    onTextEdited: {
                        root.manualEndpoint = text;
                        root.feedback = "";
                        root.feedbackError = false;
                    }
                    onAccepted: root.submitConnection()
                }

                RowLayout {
                    Layout.fillWidth: true
                    visible: root.wireless
                    spacing: Tokens.spacing.small

                    PhoneButton {
                        Layout.minimumHeight: 32
                        text: "Set up via USB"
                        type: root.setupMethod === "usb" ? TextButton.Tonal : TextButton.Text
                        enabled: !root.backend.busy
                        onClicked: root.toggleSetup("usb")
                    }
                    PhoneButton {
                        Layout.minimumHeight: 32
                        text: "Pair with code"
                        type: root.setupMethod === "pair" ? TextButton.Tonal : TextButton.Text
                        enabled: !root.backend.busy
                        onClicked: root.toggleSetup("pair")
                    }
                    Item { Layout.fillWidth: true }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    visible: root.wireless && root.setupMethod === "usb"
                    spacing: Tokens.spacing.small

                    StyledText {
                        Layout.fillWidth: true
                        text: "Connect the phone by USB. Keep both devices on the same Wi-Fi network."
                        font: Tokens.font.body.small
                        color: Colours.palette.m3onSurfaceVariant
                        wrapMode: Text.Wrap
                    }
                    PhoneChoice {
                        label: "USB device"
                        choices: root.usbChoices
                        value: root.usbSelection
                        placeholder: "No USB phone detected"
                        enabled: !root.backend.busy && choices.length > 0
                        onSelected: selection => root.usbSelection = selection
                    }
                    PhoneButton {
                        Layout.alignment: Qt.AlignRight
                        text: "Prepare Wi-Fi"
                        type: TextButton.Tonal
                        enabled: root.usbSelection.length > 0 && root.tools.adb !== false && !root.backend.busy
                        onClicked: root.setUpWithUsb()
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    visible: root.wireless && root.setupMethod === "pair"
                    spacing: Tokens.spacing.medium

                    StyledText {
                        Layout.fillWidth: true
                        text: "Open Android’s Wireless debugging settings and choose “Pair device with pairing code”. Use the address from each of the two screens."
                        font: Tokens.font.body.small
                        color: Colours.palette.m3onSurfaceVariant
                        wrapMode: Text.Wrap
                    }
                    StyledTextField {
                        id: pairEndpoint

                        Layout.fillWidth: true
                        enabled: !root.backend.busy
                        placeholderText: "Pairing window IP address and port"
                        Accessible.name: placeholderText
                        maximumLength: 253
                    }
                    StyledTextField {
                        id: pairCode

                        Layout.fillWidth: true
                        enabled: !root.backend.busy
                        placeholderText: "Six-digit pairing code"
                        Accessible.name: placeholderText
                        echoMode: TextInput.Password
                        inputMethodHints: Qt.ImhDigitsOnly | Qt.ImhNoPredictiveText | Qt.ImhSensitiveData
                        maximumLength: 6
                        onAccepted: root.pairWirelessly()
                    }
                    StyledTextField {
                        id: connectEndpoint

                        Layout.fillWidth: true
                        enabled: !root.backend.busy
                        placeholderText: "Wireless debugging IP address and port"
                        Accessible.name: placeholderText
                        maximumLength: 253
                        onAccepted: root.pairWirelessly()
                    }
                    PhoneButton {
                        Layout.alignment: Qt.AlignRight
                        text: "Pair phone"
                        type: TextButton.Tonal
                        enabled: root.pairReady && root.tools.adb !== false && !root.backend.busy
                        onClicked: root.pairWirelessly()
                    }
                }

                StyledText {
                    Layout.fillWidth: true
                    visible: root.setupAction.length > 0 && (root.pendingAction === root.setupAction
                        || (root.feedbackError && root.feedbackAction === root.setupAction))
                    text: root.pendingAction.length > 0 ? root.statusTitle : root.feedback
                    color: root.feedbackError ? Colours.palette.m3error : Colours.palette.m3onSurfaceVariant
                    font: Tokens.font.body.small
                    wrapMode: Text.Wrap
                }
            }
        }

        ConnectedRect {
            Layout.fillWidth: true
            first: true
            last: true
            implicitHeight: sessionContent.implicitHeight + Tokens.padding.medium * 2

            ColumnLayout {
                id: sessionContent

                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                spacing: Tokens.spacing.medium

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.small

                    MaterialIcon {
                        text: "screen_share"
                        color: Colours.palette.m3primary
                        fontStyle: Tokens.font.icon.medium
                    }
                    StyledText {
                        Layout.fillWidth: true
                        text: "Screen & audio"
                        font: Tokens.font.title.small
                        elide: Text.ElideRight
                    }
                }

                GridLayout {
                    id: screenSettings

                    Layout.fillWidth: true
                    columns: width >= 335 ? 2 : 1
                    uniformCellWidths: true
                    columnSpacing: Tokens.spacing.medium
                    rowSpacing: Tokens.spacing.medium

                    PhoneChoice {
                        label: "Display"
                        inlineLabel: screenSettings.width >= 490
                        choices: [
                            { value: "mirror", label: "Mirror screen" },
                            { value: "connect", label: "Connect only" }
                        ]
                        value: root.displayMode
                        enabled: !root.backend.busy
                        onSelected: selection => root.displayMode = selection
                    }
                    PhoneChoice {
                        label: "Control"
                        inlineLabel: screenSettings.width >= 490
                        choices: [
                            { value: "control", label: "Keyboard & mouse" },
                            { value: "view", label: "View only" }
                        ]
                        value: root.controlMode
                        enabled: root.mirror && !root.backend.busy
                        onSelected: selection => root.controlMode = selection
                    }
                    PhoneChoice {
                        label: "Audio"
                        inlineLabel: screenSettings.width >= 490
                        choices: [
                            { value: "0", label: "On the phone" },
                            { value: "1", label: "On this computer" }
                        ]
                        value: root.audio
                        enabled: root.mirror && !root.backend.busy
                        onSelected: selection => root.audio = selection
                    }
                    PhoneChoice {
                        label: "Quality"
                        inlineLabel: screenSettings.width >= 490
                        choices: [
                            { value: "0", label: "High · 1920 / 60 fps" },
                            { value: "1", label: "Balanced · 1280 / 30 fps" },
                            { value: "2", label: "Light · 800 / 30 fps" }
                        ]
                        value: root.quality
                        enabled: root.mirror && !root.backend.busy
                        onSelected: selection => root.quality = selection
                    }
                }
            }
        }

        ConnectedRect {
            Layout.fillWidth: true
            first: true
            last: true
            color: Colours.tPalette.m3surfaceContainerHigh
            implicitHeight: footer.implicitHeight + Tokens.padding.medium * 2

            GridLayout {
                id: footer

                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                columns: width >= 360 ? 2 : 1
                rowSpacing: Tokens.spacing.small
                columnSpacing: Tokens.spacing.medium

                RowLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: Tokens.spacing.small

                    LoadingIndicator {
                        visible: root.pendingAction.length > 0
                        animated: visible && !root.backend.reducedMotion
                        implicitSize: 18
                    }
                    MaterialIcon {
                        visible: !root.pendingAction.length
                        text: root.feedbackError ? "error" : root.launchReady ? "check_circle" : "info"
                        fontStyle: Tokens.font.icon.small
                        color: root.feedbackError ? Colours.palette.m3error : Colours.palette.m3primary
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: Tokens.spacing.extraSmall

                        StyledText {
                            Layout.fillWidth: true
                            text: root.statusTitle
                            font: Tokens.font.label.medium
                            wrapMode: Text.Wrap
                        }
                        StyledText {
                            Layout.fillWidth: true
                            visible: text.length > 0
                            text: root.statusDetail
                            font: Tokens.font.body.small
                            color: root.feedbackError ? Colours.palette.m3error : Colours.palette.m3onSurfaceVariant
                            wrapMode: Text.Wrap
                        }
                    }
                }
                PhoneButton {
                    Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                    text: root.mirror ? "Open phone screen" : "Connect phone"
                    type: TextButton.Filled
                    enabled: root.launchReady && !root.backend.busy
                    onClicked: root.submitConnection()
                }
            }
        }
        Connections {
            target: root.backend

            function onOperationFinished(): void {
                const result = root.backend.lastResult ?? {};
                if (root.forgetRequestId) {
                    const requestId = root.forgetRequestId;
                    root.forgetRequestId = 0;
                    if (result.requestId === requestId) {
                        root.startAction("forget");
                        root.completeAction(result);
                    }
                } else if (root.pendingAction.length) {
                    root.completeAction(result);
                }
                if (root.entryRefreshPending)
                    Qt.callLater(root.discoverPhones);
            }
        }
    }
}
