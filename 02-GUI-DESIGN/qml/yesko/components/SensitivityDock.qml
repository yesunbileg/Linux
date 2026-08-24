pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

Item {
    id: root
    required property var backend

    property real pointerValue: Math.max(0, Math.min(1, (Number(backend.moduleData("touchpad").pointer?.sensitivity ?? backend.formValue("pointer", "sensitivity", "0.30")) + 1) / 2))
    property real scrollValue: Math.max(0, Math.min(1, (Number(backend.moduleData("touchpad").pointer?.scroll_factor ?? backend.formValue("pointer", "scroll_factor", "0.30")) - 0.1) / 1.9))
    readonly property bool adaptivePointer: backend.formValue("pointer", "profile", backend.moduleData("touchpad").pointer?.accel_profile ?? "adaptive") === "adaptive"
    property bool gesturesOverrideValid
    property bool gesturesOverride
    property var pendingPointer: null
    property var pendingScroll: null
    property var pendingProfile: null
    property var pendingGesture: null
    property string activeKind
    readonly property bool pointerPending: activeKind === "pointer" || pendingPointer !== null
    readonly property bool scrollPending: activeKind === "scroll" || pendingScroll !== null
    readonly property bool profilePending: activeKind === "profile" || pendingProfile !== null
    readonly property bool gesturePending: activeKind === "gesture" || pendingGesture !== null
    readonly property bool gesturesEnabled: gesturesOverrideValid ? gesturesOverride : backend.moduleData("touchpad").enabled === true

    implicitWidth: 620
    implicitHeight: dockLayout.implicitHeight

    function clamp(value: real): real { return Math.max(0, Math.min(1, value)); }
    function setPointer(value: real): void {
        pointerValue = clamp(value);
        backend.setFormValue("pointer", "sensitivity", (pointerValue * 2 - 1).toFixed(2));
        pointerCommit.restart();
    }
    function setScroll(value: real): void {
        scrollValue = clamp(value);
        backend.setFormValue("pointer", "scroll_factor", (0.1 + scrollValue * 1.9).toFixed(2));
        scrollCommit.restart();
    }
    function toggleAdaptivePointer(): void {
        const profile = adaptivePointer ? "flat" : "adaptive";
        backend.setFormValue("pointer", "profile", profile);
        enqueue("profile", { profile, sensitivity: backend.formValue("pointer", "sensitivity", "0.30") });
    }
    function toggleGestures(): void {
        gesturesOverride = !gesturesEnabled;
        gesturesOverrideValid = true;
        enqueue("gesture", { enabled: gesturesOverride });
    }
    function enqueue(kind: string, values: var): void {
        if (kind === "pointer") pendingPointer = values;
        else if (kind === "scroll") pendingScroll = values;
        else if (kind === "profile") pendingProfile = values;
        else pendingGesture = values;
        dispatchNext();
    }
    function dispatchNext(): void {
        if (backend.busy) return;
        if (pendingPointer !== null) {
            const values = pendingPointer; pendingPointer = null;
            activeKind = "pointer";
            backend.runAction("touchpad", "pointer_set", values); return;
        }
        if (pendingScroll !== null) {
            const values = pendingScroll; pendingScroll = null;
            activeKind = "scroll";
            backend.runAction("touchpad", "scroll_set", values); return;
        }
        if (pendingProfile !== null) {
            const values = pendingProfile; pendingProfile = null;
            activeKind = "profile";
            backend.runAction("touchpad", "pointer_set", values); return;
        }
        if (pendingGesture !== null) {
            const values = pendingGesture; pendingGesture = null;
            activeKind = "gesture";
            backend.runAction("touchpad", values.enabled ? "enable" : "disable", {});
        }
    }

    Connections {
        target: root.backend
        function onStatusDataChanged(): void {
            if (root.backend.statusModule === "touchpad") root.gesturesOverrideValid = false;
        }
        function onOperationFinished(): void {
            root.activeKind = "";
            root.dispatchNext();
        }
    }
    property Timer pointerCommit: Timer {
        interval: 320
        onTriggered: root.enqueue("pointer", { profile: root.backend.formValue("pointer", "profile", "adaptive"), sensitivity: root.backend.formValue("pointer", "sensitivity", "0.30") })
    }
    property Timer scrollCommit: Timer {
        interval: 320
        onTriggered: root.enqueue("scroll", { factor: root.backend.formValue("pointer", "scroll_factor", "0.30") })
    }

    RowLayout {
        id: dockLayout
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: Tokens.spacing.large

        RowLayout {
            Layout.preferredWidth: (root.width - dockLayout.spacing) / 2
            spacing: Tokens.spacing.medium
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall
                RowLayout {
                    Layout.fillWidth: true
                    MaterialIcon { text: "scrollable_header"; color: Colours.palette.m3onSurfaceVariant; fontStyle: Tokens.font.icon.small }
                    StyledText { Layout.fillWidth: true; text: "Scroll speed"; font: Tokens.font.label.medium; elide: Text.ElideRight }
                    StyledText { text: (0.1 + root.scrollValue * 1.9).toFixed(2); color: Colours.palette.m3onSurfaceVariant; font: Tokens.font.label.small }
                }
                StyledSlider {
                    id: scrollSlider
                    Layout.fillWidth: true
                    implicitHeight: Tokens.padding.medium * 2
                    value: root.scrollValue
                    enabled: !root.scrollPending && root.gesturesEnabled
                    interactionOnMove: false
                    activeFocusOnTab: true
                    Accessible.name: "Scroll speed"
                    Accessible.description: "Adjust touchpad scroll speed"
                    onInteraction: value => root.setScroll(value)
                    Keys.onLeftPressed: event => { root.setScroll(root.scrollValue - 0.026315); event.accepted = true; }
                    Keys.onRightPressed: event => { root.setScroll(root.scrollValue + 0.026315); event.accepted = true; }
                }
            }
            IconButton {
                id: gesturesButton
                icon: root.gesturesEnabled ? "swipe" : "touch_app"
                type: IconButton.Tonal
                isToggle: true
                checked: root.gesturesEnabled
                disabled: root.gesturePending
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: root.gesturesEnabled ? "Touchpad gestures enabled" : "Touchpad gestures disabled"
                Accessible.description: "Toggle touchpad gestures"
                ToolTip.visible: hovered
                ToolTip.text: root.gesturesEnabled ? "Disable touchpad gestures" : "Enable touchpad gestures"
                onClicked: root.toggleGestures()
                Keys.onSpacePressed: event => { root.toggleGestures(); event.accepted = true; }
                Keys.onReturnPressed: event => { root.toggleGestures(); event.accepted = true; }
            }
        }

        RowLayout {
            Layout.preferredWidth: (root.width - dockLayout.spacing) / 2
            spacing: Tokens.spacing.medium
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall
                RowLayout {
                    Layout.fillWidth: true
                    MaterialIcon { text: "mouse"; color: Colours.palette.m3onSurfaceVariant; fontStyle: Tokens.font.icon.small }
                    StyledText { Layout.fillWidth: true; text: "Pointer sensitivity"; font: Tokens.font.label.medium; elide: Text.ElideRight }
                    StyledText { text: (root.pointerValue * 2 - 1).toFixed(2); color: Colours.palette.m3onSurfaceVariant; font: Tokens.font.label.small }
                }
                StyledSlider {
                    id: pointerSlider
                    Layout.fillWidth: true
                    implicitHeight: Tokens.padding.medium * 2
                    value: root.pointerValue
                    enabled: !root.pointerPending
                    interactionOnMove: false
                    activeFocusOnTab: true
                    Accessible.name: "Pointer sensitivity"
                    Accessible.description: "Adjust pointer acceleration sensitivity"
                    onInteraction: value => root.setPointer(value)
                    Keys.onLeftPressed: event => { root.setPointer(root.pointerValue - 0.025); event.accepted = true; }
                    Keys.onRightPressed: event => { root.setPointer(root.pointerValue + 0.025); event.accepted = true; }
                }
            }
            IconButton {
                id: profileButton
                icon: root.adaptivePointer ? "auto_awesome" : "straighten"
                type: IconButton.Tonal
                isToggle: true
                checked: root.adaptivePointer
                disabled: root.profilePending
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: root.adaptivePointer ? "Adaptive pointer acceleration" : "Precise pointer acceleration"
                Accessible.description: "Switch pointer acceleration profile"
                ToolTip.visible: hovered
                ToolTip.text: root.adaptivePointer ? "Adaptive acceleration" : "Precise 1:1 movement"
                onClicked: root.toggleAdaptivePointer()
                Keys.onSpacePressed: event => { root.toggleAdaptivePointer(); event.accepted = true; }
                Keys.onReturnPressed: event => { root.toggleAdaptivePointer(); event.accepted = true; }
            }
        }
    }
}
