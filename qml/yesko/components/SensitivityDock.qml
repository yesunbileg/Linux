pragma ComponentBehavior: Bound

import QtQuick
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
    property var pendingGesture: null
    readonly property bool gesturesEnabled: gesturesOverrideValid ? gesturesOverride : backend.moduleData("touchpad").enabled === true

    implicitWidth: Tokens.sizes.osd.sliderWidth
    implicitHeight: sliders.implicitHeight

    function clamp(value: real): real {
        return Math.max(0, Math.min(1, value));
    }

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
        enqueue("pointer", {
            profile: profile,
            sensitivity: backend.formValue("pointer", "sensitivity", "0.30")
        });
    }

    function enqueue(kind: string, values: var): void {
        if (kind === "pointer")
            pendingPointer = values;
        else if (kind === "scroll")
            pendingScroll = values;
        else
            pendingGesture = values;
        dispatchNext();
    }

    function dispatchNext(): void {
        if (backend.busy)
            return;
        if (pendingPointer !== null) {
            const pointer = pendingPointer;
            pendingPointer = null;
            backend.runAction("touchpad", "pointer_set", pointer);
            return;
        }
        if (pendingScroll !== null) {
            const scroll = pendingScroll;
            pendingScroll = null;
            backend.runAction("touchpad", "scroll_set", scroll);
            return;
        }
        if (pendingGesture !== null) {
            const gesture = pendingGesture;
            pendingGesture = null;
            backend.runAction("touchpad", gesture.enabled ? "enable" : "disable", {});
        }
    }

    function toggleGestures(): void {
        gesturesOverride = !gesturesEnabled;
        gesturesOverrideValid = true;
        enqueue("gesture", { enabled: gesturesOverride });
    }

    Connections {
        target: root.backend

        function onStatusDataChanged(): void {
            if (root.backend.statusModule === "touchpad")
                root.gesturesOverrideValid = false;
        }
        function onOperationFinished(): void { root.dispatchNext(); }
    }

    property Timer pointerCommit: Timer {
        interval: 320
        onTriggered: root.enqueue("pointer", {
            profile: root.backend.formValue("pointer", "profile", "adaptive"),
            sensitivity: root.backend.formValue("pointer", "sensitivity", "0.30")
        })
    }

    property Timer scrollCommit: Timer {
        interval: 320
        onTriggered: root.enqueue("scroll", {
            factor: root.backend.formValue("pointer", "scroll_factor", "0.30")
        })
    }

    ColumnLayout {
        id: sliders
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: Tokens.spacing.medium

        CustomMouseArea {
            function onWheel(event: WheelEvent): void {
                root.setPointer(root.pointerValue + (event.angleDelta.y > 0 ? 0.025 : -0.025));
                event.accepted = true;
            }

            implicitWidth: Tokens.sizes.osd.sliderWidth
            implicitHeight: labelRow.implicitHeight + Tokens.spacing.extraSmall + pointerSlider.implicitHeight

            RowLayout {
                id: labelRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                spacing: Tokens.spacing.small
                StyledText { Layout.fillWidth: true; text: "Pointer acceleration"; color: Colours.palette.m3onSurfaceVariant }
                TextButton {
                    text: root.adaptivePointer ? "Adaptive" : "Precise"
                    type: TextButton.Tonal
                    Accessible.name: "Pointer acceleration mode"
                    onClicked: root.toggleAdaptivePointer()
                }
            }

            FilledSlider {
                id: pointerSlider
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: labelRow.bottom
                anchors.topMargin: Tokens.spacing.extraSmall
                icon: root.adaptivePointer ? "touch_app" : "do_not_touch"
                value: root.pointerValue
                enabled: !root.backend.busy
                onMoved: root.setPointer(value)

            }
        }

        CustomMouseArea {
            function onWheel(event: WheelEvent): void {
                root.setScroll(root.scrollValue + (event.angleDelta.y > 0 ? 0.026315 : -0.026315));
                event.accepted = true;
            }

            implicitWidth: Tokens.sizes.osd.sliderWidth
            implicitHeight: gestureLabelRow.implicitHeight + Tokens.spacing.extraSmall + scrollSlider.implicitHeight

            RowLayout {
                id: gestureLabelRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                spacing: Tokens.spacing.small
                StyledText { Layout.fillWidth: true; text: "Touchpad gestures"; color: Colours.palette.m3onSurfaceVariant }
                TextButton {
                    text: root.gesturesEnabled ? "Enabled" : "Disabled"
                    type: TextButton.Tonal
                    Accessible.name: "Touchpad gestures"
                    onClicked: root.toggleGestures()
                }
            }

            FilledSlider {
                id: scrollSlider
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: gestureLabelRow.bottom
                anchors.topMargin: Tokens.spacing.extraSmall
                icon: root.gesturesEnabled ? "swipe" : "block"
                value: root.scrollValue
                enabled: !root.backend.busy
                onMoved: root.setScroll(value)

            }
        }
    }
}
