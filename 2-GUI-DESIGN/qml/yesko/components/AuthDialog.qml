import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

Item {
    id: root

    required property var backend
    anchors.fill: parent
    z: 100
    visible: backend.authVisible
    focus: visible
    Keys.onEscapePressed: root.close()

    function close(): void {
        password.text = "";
        backend.cancelAuth();
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.48)

        // Modal authentication must not close when the backdrop is clicked.
    }

    StyledRect {
        anchors.centerIn: parent
        width: Math.min(parent.width - Tokens.padding.extraLarge * 2, 440)
        implicitHeight: content.implicitHeight + Tokens.padding.extraLarge * 2
        radius: Tokens.rounding.extraLarge
        color: Colours.tPalette.m3surfaceContainerHigh
        border.width: 1
        border.color: Colours.palette.m3outlineVariant

        TapHandler { onTapped: eventPoint => eventPoint.accepted = true }

        ColumnLayout {
            id: content
            anchors.fill: parent
            anchors.margins: Tokens.padding.extraLarge
            spacing: Tokens.spacing.large

            MaterialIcon {
                Layout.alignment: Qt.AlignHCenter
                text: "shield_lock"
                color: Colours.palette.m3primary
                fontStyle: Tokens.font.icon.extraLarge
            }

            StyledText {
                Layout.fillWidth: true
                text: "Authorization required"
                horizontalAlignment: Text.AlignHCenter
                font: Tokens.font.title.large
            }

            StyledText {
                Layout.fillWidth: true
                text: root.backend.authPurpose + "\n\nYour password is sent only to the protected privileged command over stdin and is never saved."
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.body.small
            }

            StyledTextField {
                id: password
                Layout.fillWidth: true
                placeholderText: "Password"
                leadingIcon: "password"
                echoMode: TextInput.Password
                inputMethodHints: Qt.ImhHiddenText | Qt.ImhNoPredictiveText
                onAccepted: submit.clicked()
            }

            RowLayout {
                Layout.alignment: Qt.AlignRight
                spacing: Tokens.spacing.medium

                TextButton {
                    text: "Cancel"
                    type: TextButton.Text
                    onClicked: root.close()
                }

                TextButton {
                    id: submit
                    text: "Authorize"
                    enabled: password.text.length > 0
                    type: TextButton.Filled
                    onClicked: {
                        const secret = password.text;
                        password.text = "";
                        root.backend.submitPassword(secret);
                    }
                }
            }
        }
    }

    onVisibleChanged: {
        if (visible) {
            password.text = "";
            password.forceActiveFocus();
        } else {
            password.text = "";
        }
    }
}
