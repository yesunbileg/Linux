pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.modules.nexus.common
import qs.modules.yesko.components
import qs.modules.yesko.design
import qs.modules.yesko.visuals

PageBase {
    id: root
    required property var backend
    title: "Input"

    property string selectedSnippetId: ""
    property bool editorOpen: false
    property string editorSnippetId: ""
    property string editorKey: ""
    property string editorText: ""
    property bool editorTouched: false
    property string editorError: ""
    property string pendingDeleteId: ""
    property bool advancedExpanded: false

    readonly property var hotkeys: backend.moduleData("hotkeys")
    readonly property var touchpad: backend.moduleData("touchpad")
    readonly property var snippets: hotkeys.snippets ?? []
    readonly property bool hotkeysKnown: backend.statusCache.hotkeys !== undefined || backend.snapshotData.modules?.hotkeys !== undefined
    readonly property bool touchpadKnown: backend.statusCache.touchpad !== undefined || backend.snapshotData.modules?.touchpad !== undefined
    readonly property bool hotkeysFailed: hotkeysKnown && (hotkeys.ok === false || hotkeys.health === "fail")
    readonly property bool touchpadFailed: touchpadKnown && (touchpad.ok === false || touchpad.health === "fail")
    readonly property bool compact: width < DesignMetrics.compactContentWidth
    readonly property var selectedSnippet: snippets.find(snippet => String(snippet.id) === selectedSnippetId) ?? null
    readonly property var recentInputOperation: backend.operationHistory.find(operation => operation.ownerPage === "input") ?? ({})
    readonly property bool inputBusy: backend.busy && backend.operationOwnerPage === "input"
    readonly property bool savingSnippet: inputBusy && backend.operationAction === "snippet_save"
    readonly property bool calibrating: inputBusy && backend.operationModule === "touchpad" && backend.operationAction === "calibrate"
    readonly property string pointerPreset: {
        const sensitivity = Number(touchpad.pointer?.sensitivity ?? 0.3);
        return sensitivity <= 0.1 ? "precise" : sensitivity >= 0.55 ? "fast" : "balanced";
    }
    readonly property string scrollPreset: {
        const factor = Number(touchpad.pointer?.scroll_factor ?? 0.3);
        return factor <= 0.22 ? "precise" : factor >= 0.55 ? "fast" : "balanced";
    }
    readonly property var keyChoices: {
        const values = [];
        for (let code = 65; code <= 90; ++code)
            values.push(String.fromCharCode(code));
        for (let number = 0; number <= 9; ++number)
            values.push(String(number));
        for (let functionKey = 1; functionKey <= 12; ++functionKey)
            values.push("F" + functionKey);
        return values;
    }

    function keyAssigned(key: string): bool {
        return snippets.some(snippet => String(snippet.key).toUpperCase() === key && String(snippet.id) !== editorSnippetId);
    }

    function openNewSnippet(): void {
        editorSnippetId = "";
        editorKey = "";
        editorText = "";
        editorTouched = false;
        editorError = "";
        editorOpen = true;
        Qt.callLater(() => keyPicker.forceActiveFocus());
    }

    function openSnippet(snippet: var): void {
        if (!snippet)
            return;
        selectedSnippetId = String(snippet.id);
        editorSnippetId = String(snippet.id);
        editorKey = String(snippet.key).toUpperCase();
        editorText = String(snippet.text);
        editorTouched = false;
        editorError = "";
        editorOpen = true;
        Qt.callLater(() => snippetArea.forceActiveFocus());
    }

    function requestDelete(snippet: var): void {
        if (!snippet)
            return;
        pendingDeleteId = String(snippet.id);
        backend.requestConfirmation(
            "hotkeys", "snippet_delete", { id: String(snippet.id) }, false,
            "Delete Alt+" + String(snippet.key) + " snippet?",
            "The saved text shortcut will be removed.",
            "Only this snippet is affected.",
            "You can recreate it later, but deletion is not automatically reversible.",
            false, "input"
        );
    }

    function saveSnippet(): void {
        editorTouched = true;
        editorError = "";
        if (!editorKey.length || !editorText.trim().length || keyAssigned(editorKey))
            return;
        backend.runAction("hotkeys", "snippet_save", {
            key: editorKey,
            text: editorText,
            id: editorSnippetId
        }, "input");
    }

    function applyPointerPreset(preset: string): void {
        const settings = {
            precise: { profile: "flat", sensitivity: "0.00" },
            balanced: { profile: "adaptive", sensitivity: "0.30" },
            fast: { profile: "adaptive", sensitivity: "0.75" }
        };
        const value = settings[preset];
        if (!value)
            return;
        backend.setFormValue("pointer", "profile", value.profile);
        backend.setFormValue("pointer", "sensitivity", value.sensitivity);
        backend.runAction("touchpad", "pointer_set", value, "input");
    }

    function applyScrollPreset(preset: string): void {
        const factors = { precise: "0.20", balanced: "0.30", fast: "0.70" };
        const factor = factors[preset];
        if (!factor)
            return;
        backend.setFormValue("pointer", "scroll_factor", factor);
        backend.runAction("touchpad", "scroll_set", { factor: factor }, "input");
    }

    function consumeRequestedFocus(): void {
        if (!visible || backend.requestedFocusPage !== "input")
            return;
        shortcutToggle.forceActiveFocus();
        backend.clearPageFocus("input", backend.requestedFocusControl);
    }

    Item {
        id: contentHost
        implicitWidth: pageScroll.contentWidth
        implicitHeight: pageScroll.contentHeight

    Flickable {
        id: pageScroll
        anchors.fill: parent
        contentWidth: width
        contentHeight: pageGrid.implicitHeight + DesignMetrics.pageBottomPaddingFor(root.width)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: !root.editorOpen
        ScrollBar.vertical: ScrollBar {}

        GridLayout {
            id: pageGrid
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(root.cappedWidth, pageScroll.width)
            columns: root.compact ? 1 : 12
            columnSpacing: DesignMetrics.gridGapFor(root.width)
            rowSpacing: DesignMetrics.gridGapFor(root.width)

            HeroStage {
                Layout.fillWidth: true
                Layout.columnSpan: root.compact ? 1 : 8
                Layout.minimumHeight: 310
                Layout.preferredHeight: DesignMetrics.responsiveValue(310, 330, 350, root.width, root.height)
                active: root.inputBusy && backend.operationModule === "hotkeys"

                LoadingSkeleton { anchors.fill: parent; visible: !root.hotkeysKnown }
                InlineMessage { anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; visible: root.hotkeysFailed; severity: "error"; title: "Text shortcuts are unavailable"; message: root.hotkeys.humanSummary ?? root.hotkeys.error ?? "The hotkey integration could not be read."; actionText: "Try again"; onActionTriggered: root.backend.refreshStatus("hotkeys") }
                KeyboardDeck {
                    anchors.centerIn: parent
                    width: Math.min(parent.width, deckWidth)
                    height: Math.min(parent.height, deckHeight)
                    visible: root.hotkeysKnown && !root.hotkeysFailed
                    snippets: root.snippets
                    shortcutsEnabled: root.hotkeys.enabled === true
                    selectedId: root.selectedSnippetId
                    reducedMotion: MotionTokens.reducedMotion
                    onSnippetSelected: snippet => root.selectedSnippetId = String(snippet.id)
                    onSnippetEditRequested: snippet => root.openSnippet(snippet)
                    onSnippetDeleteRequested: snippet => root.requestDelete(snippet)
                    onAddRequested: root.openNewSnippet()
                }
            }

            GlassPanel {
                Layout.fillWidth: true
                Layout.columnSpan: root.compact ? 1 : 4
                Layout.minimumHeight: 310
                Layout.preferredHeight: DesignMetrics.responsiveValue(310, 330, 350, root.width, root.height)
                active: root.inputBusy && backend.operationModule === "touchpad"
                error: root.touchpadFailed

                ColumnLayout {
                    anchors.fill: parent
                    spacing: DesignMetrics.space12
                    RowLayout {
                        Layout.fillWidth: true
                        Text { Layout.fillWidth: true; text: "Touchpad"; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.cardTitleText; font.weight: Font.DemiBold }
                        VisualActionButton {
                            id: gestureToggle
                            text: root.touchpad.enabled === true ? "Turn off" : "Turn on"
                            icon: root.touchpad.enabled === true ? "toggle_on" : "toggle_off"
                            kind: "text"
                            minimumButtonWidth: 92
                            enabled: root.touchpadKnown && !root.touchpadFailed && !root.backend.busy
                            onClicked: root.backend.runAction("touchpad", root.touchpad.enabled === true ? "disable" : "enable", {}, "input")
                        }
                    }
                    LoadingSkeleton { Layout.fillWidth: true; Layout.fillHeight: true; visible: !root.touchpadKnown }
                    InlineMessage { Layout.fillWidth: true; visible: root.touchpadFailed; severity: "error"; title: "Touchpad settings are unavailable"; message: root.touchpad.humanSummary ?? root.touchpad.error ?? "The touchpad integration could not be read."; actionText: "Try again"; onActionTriggered: root.backend.refreshStatus("touchpad") }
                    TouchpadPreview {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        visible: root.touchpadKnown && !root.touchpadFailed
                        gesturesEnabled: root.touchpad.enabled === true
                        pointerPreset: root.pointerPreset
                        scrollPreset: root.scrollPreset
                        reducedMotion: MotionTokens.reducedMotion
                        pageActive: root.visible
                        onPointerPresetSelected: preset => root.applyPointerPreset(preset)
                        onScrollPresetSelected: preset => root.applyScrollPreset(preset)
                    }
                }
            }

            GlassPanel {
                Layout.fillWidth: true
                Layout.columnSpan: root.compact ? 1 : 8
                implicitHeight: Math.max(250, snippetColumn.implicitHeight + DesignMetrics.space40)

                ColumnLayout {
                    id: snippetColumn
                    anchors.fill: parent
                    spacing: DesignMetrics.space12
                    RowLayout {
                        Layout.fillWidth: true
                        Text { Layout.fillWidth: true; text: "Saved snippets"; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.cardTitleText; font.weight: Font.DemiBold }
                        VisualActionButton { text: "Add snippet"; icon: "add"; kind: "primary"; enabled: !root.backend.busy; onClicked: root.openNewSnippet() }
                    }
                    EmptyState { Layout.fillWidth: true; visible: root.hotkeysKnown && !root.hotkeysFailed && root.snippets.length === 0; icon: "text_fields"; title: "No snippets yet"; message: "Choose Add snippet, then select a key and write the text."; actionText: "Add snippet"; onActionTriggered: root.openNewSnippet() }
                    Repeater {
                        model: root.snippets
                        delegate: Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            implicitHeight: 64
                            radius: DesignMetrics.radiusSmall
                            color: String(modelData.id) === root.selectedSnippetId ? ThemeRoles.accentContainer : ThemeRoles.surface
                            border.width: activeFocus || String(modelData.id) === root.selectedSnippetId ? 2 : 1
                            border.color: String(modelData.id) === root.selectedSnippetId ? ThemeRoles.accent : activeFocus ? ThemeRoles.accent : ThemeRoles.outlineVariant
                            activeFocusOnTab: true
                            Accessible.role: Accessible.ListItem
                            Accessible.name: "Alt plus " + String(modelData.key)
                            Accessible.description: String(modelData.text)
                            RowLayout {
                                anchors.fill: parent
                                anchors.margins: DesignMetrics.space12
                                spacing: DesignMetrics.space12
                                StatusBadge { status: "active"; icon: "keyboard"; text: "Alt+" + String(modelData.key) }
                                Text { Layout.fillWidth: true; text: String(modelData.text); color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.bodyText; elide: Text.ElideRight }
                                VisualIconButton { icon: "edit"; label: "Edit Alt plus " + String(modelData.key); onClicked: root.openSnippet(modelData) }
                                VisualIconButton { icon: "delete"; label: "Delete Alt plus " + String(modelData.key); kind: "danger"; onClicked: root.requestDelete(modelData) }
                            }
                            TapHandler { onTapped: root.selectedSnippetId = String(modelData.id); onDoubleTapped: root.openSnippet(modelData) }
                            Keys.onPressed: event => {
                                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { root.openSnippet(modelData); event.accepted = true; }
                                else if (event.key === Qt.Key_Delete) { root.requestDelete(modelData); event.accepted = true; }
                            }
                        }
                    }
                    InlineMessage {
                        Layout.fillWidth: true
                        visible: root.recentInputOperation.action === "snippet_save" && ["success", "error"].includes(String(root.recentInputOperation.state))
                        severity: root.recentInputOperation.state === "success" ? "success" : "error"
                        title: root.recentInputOperation.state === "success" ? "Snippet saved" : "Snippet was not saved"
                        message: root.recentInputOperation.summary ?? (root.recentInputOperation.state === "success" ? "The shortcut is ready." : "Your text remains in the editor. Try again.")
                    }
                }
            }

            GlassPanel {
                Layout.fillWidth: true
                Layout.columnSpan: root.compact ? 1 : 4
                implicitHeight: Math.max(250, controlColumn.implicitHeight + DesignMetrics.space40)
                active: root.calibrating

                ColumnLayout {
                    id: controlColumn
                    anchors.fill: parent
                    spacing: DesignMetrics.space12
                    Text { Layout.fillWidth: true; text: "Input controls"; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.cardTitleText; font.weight: Font.DemiBold }
                    VisualActionButton {
                        id: shortcutToggle
                        Layout.fillWidth: true
                        text: root.hotkeys.enabled === true ? "Disable shortcuts" : "Enable shortcuts"
                        icon: root.hotkeys.enabled === true ? "toggle_on" : "toggle_off"
                        kind: "tonal"
                        enabled: root.hotkeysKnown && !root.hotkeysFailed && !root.backend.busy
                        onClicked: root.backend.runAction("hotkeys", root.hotkeys.enabled === true ? "disable" : "enable", {}, "input")
                    }
                    VisualActionButton { Layout.fillWidth: true; text: "Test hotkeys safely"; icon: "troubleshoot"; kind: "tonal"; enabled: !root.backend.busy; onClicked: root.backend.runAction("hotkeys", "probe", {}, "input") }
                    VisualActionButton { Layout.fillWidth: true; text: "Rebuild hotkeys"; icon: "refresh"; kind: "tonal"; enabled: !root.backend.busy; onClicked: root.backend.runAction("hotkeys", "regenerate", {}, "input") }
                    VisualActionButton { Layout.fillWidth: true; text: root.calibrating ? "Opening calibration…" : "Calibrate touchpad"; icon: "tune"; loading: root.calibrating; kind: "primary"; enabled: !root.backend.busy || root.calibrating; onClicked: root.backend.runAction("touchpad", "calibrate", {}, "input") }
                    InlineMessage { Layout.fillWidth: true; visible: root.recentInputOperation.action === "calibrate" && root.recentInputOperation.state === "cancelled"; severity: "information"; title: "Calibration cancelled"; message: "No touchpad calibration change was applied." }
                    AdvancedDrawer {
                        Layout.fillWidth: true
                        title: "Advanced pointer settings"
                        expanded: root.advancedExpanded
                        onToggled: expanded => root.advancedExpanded = expanded
                        PointerCurve { width: parent.width; backend: root.backend; enabled: !root.backend.busy }
                        VisualActionButton { width: parent.width; text: "Apply exact pointer setting"; icon: "mouse"; kind: "tonal"; enabled: !root.backend.busy; onClicked: root.backend.runAction("touchpad", "pointer_set", { profile: root.backend.formValue("pointer", "profile", "adaptive"), sensitivity: root.backend.formValue("pointer", "sensitivity", "0.30") }, "input") }
                        ScrollCurve { width: parent.width; backend: root.backend; enabled: !root.backend.busy }
                        VisualActionButton { width: parent.width; text: "Apply exact scroll setting"; icon: "swap_vert"; kind: "tonal"; enabled: !root.backend.busy; onClicked: root.backend.runAction("touchpad", "scroll_set", { factor: root.backend.formValue("pointer", "scroll_factor", "0.30") }, "input") }
                    }
                }
            }
        }
    }

    Item {
        id: editorLayer
        anchors.fill: parent
        z: 200
        visible: root.editorOpen
        focus: visible
        Keys.onEscapePressed: root.editorOpen = false

        Rectangle { anchors.fill: parent; color: ThemeRoles.withAlpha("#000000", 0.42); TapHandler { onTapped: root.editorOpen = false } }

        GlassPanel {
            id: editorDrawer
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.right: parent.right
            width: DesignMetrics.responsiveValue(340, 400, 460, root.width, root.height)
            depthLevel: 3
            panelRadius: DesignMetrics.radiusMainPanel
            contentPadding: DesignMetrics.space24

            ColumnLayout {
                anchors.fill: parent
                spacing: DesignMetrics.space16
                RowLayout {
                    Layout.fillWidth: true
                    Text { Layout.fillWidth: true; text: root.editorSnippetId.length ? "Edit snippet" : "New snippet"; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.pageTitleText; font.weight: Font.DemiBold }
                    VisualIconButton { icon: "close"; label: "Close snippet editor"; onClicked: root.editorOpen = false }
                }
                Text { Layout.fillWidth: true; text: "Choose the Alt key"; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.bodyText }
                Flickable {
                    id: keyPicker
                    Layout.fillWidth: true
                    Layout.preferredHeight: 190
                    contentWidth: width
                    contentHeight: keyFlow.implicitHeight
                    clip: true
                    activeFocusOnTab: true
                    ScrollBar.vertical: ScrollBar {}
                    Flow {
                        id: keyFlow
                        width: parent.width
                        spacing: DesignMetrics.space8
                        Repeater {
                            model: root.keyChoices
                            delegate: VisualActionButton {
                                required property string modelData
                                width: 52
                                height: 44
                                minimumButtonWidth: 52
                                minimumButtonHeight: 44
                                text: modelData
                                kind: root.editorKey === modelData ? "primary" : "text"
                                enabled: !root.keyAssigned(modelData) && !root.savingSnippet
                                accessibleDescription: root.keyAssigned(modelData) ? "Already assigned" : "Use Alt plus " + modelData
                                onClicked: { root.editorKey = modelData; root.editorTouched = true; }
                            }
                        }
                    }
                }
                InlineMessage { Layout.fillWidth: true; visible: root.editorTouched && root.editorKey.length > 0 && root.keyAssigned(root.editorKey); severity: "error"; title: "Key already used"; message: "Choose a different key or edit the existing shortcut." }
                Text { Layout.fillWidth: true; text: "Snippet text"; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.bodyText }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: 150
                    radius: DesignMetrics.radiusControl
                    color: ThemeRoles.surface
                    border.width: snippetArea.activeFocus ? 2 : 1
                    border.color: root.editorTouched && !root.editorText.trim().length ? ThemeRoles.error : snippetArea.activeFocus ? ThemeRoles.accent : ThemeRoles.outlineVariant
                    TextArea {
                        id: snippetArea
                        anchors.fill: parent
                        anchors.margins: DesignMetrics.space12
                        text: root.editorText
                        color: ThemeRoles.textPrimary
                        placeholderText: "Text inserted by Alt+" + (root.editorKey || "key")
                        wrapMode: TextEdit.Wrap
                        background: null
                        enabled: !root.savingSnippet
                        onTextChanged: { if (text !== root.editorText) { root.editorText = text; root.editorTouched = true; } }
                    }
                }
                InlineMessage { Layout.fillWidth: true; visible: root.editorTouched && !root.editorText.trim().length; severity: "error"; title: "Write the snippet text"; message: "The saved text cannot be empty." }
                InlineMessage { Layout.fillWidth: true; visible: root.editorError.length > 0; severity: "error"; title: "Snippet was not saved"; message: root.editorError }
                RowLayout {
                    Layout.alignment: Qt.AlignRight
                    VisualActionButton { text: "Cancel"; kind: "text"; enabled: !root.savingSnippet; onClicked: root.editorOpen = false }
                    VisualActionButton { text: root.savingSnippet ? "Saving…" : "Save snippet"; icon: "save"; kind: "primary"; loading: root.savingSnippet; enabled: !root.backend.busy && root.editorKey.length > 0 && root.editorText.trim().length > 0 && !root.keyAssigned(root.editorKey); onClicked: root.saveSnippet() }
                }
            }
        }
    }

    Connections {
        target: backend
        function onOperationFinished(): void {
            const completed = backend.operationHistory[0] ?? ({});
            if (completed.ownerPage !== "input")
                return;
            if (completed.action === "snippet_save" && completed.state === "success") {
                root.editorError = "";
                const saved = backend.lastResult.detail ?? ({});
                root.selectedSnippetId = String(saved.id ?? root.editorSnippetId);
                root.editorOpen = false;
                root.editorSnippetId = "";
                root.editorTouched = false;
            } else if (completed.action === "snippet_save" && completed.state === "error") {
                root.editorError = completed.summary ?? "Your text is still here. Try again.";
            } else if (completed.action === "snippet_delete" && completed.state === "success") {
                if (root.selectedSnippetId === root.pendingDeleteId)
                    root.selectedSnippetId = "";
                root.pendingDeleteId = "";
            }
        }
        function onRequestedFocusControlChanged(): void { Qt.callLater(root.consumeRequestedFocus); }
    }
    }

    Component.onCompleted: {
        backend.refreshStatus("hotkeys");
        backend.refreshStatus("touchpad");
        Qt.callLater(root.consumeRequestedFocus);
    }
    onVisibleChanged: if (visible) Qt.callLater(root.consumeRequestedFocus)
}
