pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

Item {
    id: root

    enum State { Loading, Empty, Error, Unavailable, Ready }

    property int state: CollectionStateContainer.Loading
    property string emptyTitle: "Nothing here yet"
    property string emptyText: ""
    property string errorTitle: "Could not load this list"
    property string errorText: "Try again."
    property string unavailableTitle: "Unavailable"
    property string unavailableText: "This feature is not available on this system."
    property string retryText: "Retry"
    default property alias content: readyHost.data
    signal retry

    implicitHeight: state === CollectionStateContainer.Ready ? readyHost.childrenRect.height : stateView.implicitHeight

    Item {
        id: readyHost
        anchors.fill: parent
        visible: root.state === CollectionStateContainer.Ready
        implicitHeight: childrenRect.height
    }

    ColumnLayout {
        id: stateView
        anchors.left: parent.left
        anchors.right: parent.right
        visible: root.state !== CollectionStateContainer.Ready
        spacing: Tokens.spacing.small

        LoadingIndicator {
            visible: root.state === CollectionStateContainer.Loading
            animated: visible
            Layout.alignment: Qt.AlignHCenter
            implicitSize: 24
        }
        MaterialIcon {
            visible: root.state !== CollectionStateContainer.Loading
            Layout.alignment: Qt.AlignHCenter
            text: root.state === CollectionStateContainer.Error ? "error" : root.state === CollectionStateContainer.Unavailable ? "block" : "inbox"
            color: root.state === CollectionStateContainer.Error ? Colours.palette.m3error : Colours.palette.m3onSurfaceVariant
        }
        StyledText {
            Layout.fillWidth: true
            text: root.state === CollectionStateContainer.Loading ? "Loading…" : root.state === CollectionStateContainer.Error ? root.errorTitle : root.state === CollectionStateContainer.Unavailable ? root.unavailableTitle : root.emptyTitle
            horizontalAlignment: Text.AlignHCenter
            font: Tokens.font.body.medium
        }
        StyledText {
            Layout.fillWidth: true
            visible: text.length > 0
            text: root.state === CollectionStateContainer.Error ? root.errorText : root.state === CollectionStateContainer.Unavailable ? root.unavailableText : root.emptyText
            horizontalAlignment: Text.AlignHCenter
            color: Colours.palette.m3onSurfaceVariant
            wrapMode: Text.WordWrap
            font: Tokens.font.body.small
        }
        TextButton {
            visible: root.state === CollectionStateContainer.Error
            Layout.alignment: Qt.AlignHCenter
            text: root.retryText
            type: TextButton.Tonal
            onClicked: root.retry()
        }
    }
}
