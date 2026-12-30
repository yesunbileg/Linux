pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.modules.nexus.common
import qs.modules.yesko.pages
import qs.modules.yesko.components
import qs.services

PageBase {
    id: root

    required property var backend
    title: "Others"
    property int sectionIndex: 0
    property string featuresError: ""
    property var featureCards: OtherFeatureCatalog.defaults.slice()

    function loadFeatures(raw: string): void {
        try {
            root.featureCards = OtherFeatureCatalog.normalized(JSON.parse(raw || "[]"));
            root.featuresError = "";
        } catch (error) {
            root.featureCards = OtherFeatureCatalog.defaults.slice();
            root.featuresError = "Saved feature cards could not be read; defaults are shown.";
        }
    }

    function openFeature(index: int): void {
        if (index >= 0 && index < root.featureCards.length)
            root.nState.openSubPage(index + 1);
    }

    function pageActivated(): void {
        if (featureFile.loaded && featureFile.text().length)
            root.loadFeatures(featureFile.text());
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Item {
            visible: false
            Layout.preferredWidth: 0
            Layout.minimumWidth: 0
            Layout.preferredHeight: 0
            Layout.minimumHeight: 0

            FileView {
                id: featureFile
                path: OtherFeatureCatalog.dataPath
                preload: true
                atomicWrites: true
                blockWrites: true
                watchChanges: true
                printErrors: false
                onLoaded: root.loadFeatures(text())
                onLoadFailed: root.loadFeatures("[]")
                onFileChanged: root.loadFeatures(text())
                onSaveFailed: root.featuresError = "Feature card changes could not be saved."
            }
        }

        SectionHeader { first: true; text: "Others" }

        ConnectedRect {
            first: true
            last: true
            Layout.fillWidth: true
            implicitHeight: sectionSelector.implicitHeight + Tokens.padding.medium * 2

            RowLayout {
                id: sectionSelector
                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                spacing: Tokens.spacing.small

                TextButton {
                    Layout.fillWidth: true
                    text: "Features"
                    type: root.sectionIndex === 0 ? TextButton.Filled : TextButton.Tonal
                    Accessible.role: Accessible.PageTab
                    Accessible.name: "Others feature information"
                    onClicked: root.sectionIndex = 0
                }

                TextButton {
                    Layout.fillWidth: true
                    text: "Hotkeys"
                    type: root.sectionIndex === 1 ? TextButton.Filled : TextButton.Tonal
                    Accessible.role: Accessible.PageTab
                    Accessible.name: "Saved personal hotkeys"
                    onClicked: root.sectionIndex = 1
                }
            }
        }

        Loader {
            id: sectionLoader
            Layout.fillWidth: true
            Layout.preferredHeight: item ? item.implicitHeight : 0
            sourceComponent: root.sectionIndex === 0 ? root.featureSection : root.hotkeysSection
        }
    }

    property Component featureSection: Component {
        ColumnLayout {
            width: sectionLoader.width
            spacing: Tokens.spacing.extraSmall / 2

            SectionHeader {
                first: true
                text: "Features"
            }

            StyledText {
                visible: root.featuresError.length > 0
                Layout.fillWidth: true
                text: root.featuresError
                color: Colours.palette.m3error
                font: Tokens.font.label.small
                wrapMode: Text.Wrap
            }

            Repeater {
                model: root.featureCards
                delegate: NavRow {
                    required property var modelData
                    required property int index
                    first: index === 0
                    last: index === root.featureCards.length - 1
                    icon: modelData.icon
                    text: modelData.title
                    subtext: modelData.summary
                    onClicked: root.openFeature(index)
                }
            }
        }
    }

    property Component hotkeysSection: Component {
        HotkeysSection {
            width: sectionLoader.width
            backend: root.backend
            nState: root.nState
        }
    }

    Component.onCompleted: {
        if (featureFile.loaded && featureFile.text().length)
            root.loadFeatures(featureFile.text());
    }
}
