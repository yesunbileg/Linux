pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.modules.nexus.common
import qs.modules.yesko.pages
import qs.modules.yesko.components

PageBase {
    id: root

    required property var backend
    title: "Others"
    property int sectionIndex: 0

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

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

            SectionHeader { first: true; text: "Feature information" }

            ConnectedRect {
                first: true
                last: false
                Layout.fillWidth: true
                implicitHeight: cardContent.implicitHeight + Tokens.padding.largeIncreased * 2

                ColumnLayout {
                    id: cardContent
                    anchors.fill: parent
                    anchors.margins: Tokens.padding.largeIncreased
                    spacing: Tokens.spacing.small

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.medium

                        MaterialIcon {
                            text: "calculate"
                            color: Colours.palette.m3primary
                            fontStyle: Tokens.font.icon.large
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            StyledText {
                                Layout.fillWidth: true
                                text: "Calculator"
                                font: Tokens.font.body.large
                            }

                            StyledText {
                                Layout.fillWidth: true
                                text: "Keyboard Calculator key opens the native Standard Calculator"
                                color: Colours.palette.m3onSurfaceVariant
                                font: Tokens.font.label.medium
                                wrapMode: Text.Wrap
                            }
                        }

                        StyledText {
                            text: "15-CALCULATOR"
                            color: Colours.palette.m3primary
                            font: Tokens.font.label.small
                        }
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: "This feature is documented here for visibility. Press the dedicated keyboard Calculator key to open it; this card has no GUI launch button or execution control."
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.body.small
                        wrapMode: Text.Wrap
                    }
                }
            }

            ConnectedRect {
                first: false
                last: false
                Layout.fillWidth: true
                implicitHeight: screenTextCardContent.implicitHeight + Tokens.padding.largeIncreased * 2

                ColumnLayout {
                    id: screenTextCardContent
                    anchors.fill: parent
                    anchors.margins: Tokens.padding.largeIncreased
                    spacing: Tokens.spacing.small

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.medium

                        MaterialIcon {
                            text: "text_snippet"
                            color: Colours.palette.m3primary
                            fontStyle: Tokens.font.icon.large
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            StyledText {
                                Layout.fillWidth: true
                                text: "Screen to Text"
                                font: Tokens.font.body.large
                            }

                            StyledText {
                                Layout.fillWidth: true
                                text: "Copy recognized text from a selected screen region"
                                color: Colours.palette.m3onSurfaceVariant
                                font: Tokens.font.label.medium
                                wrapMode: Text.Wrap
                            }
                        }

                        StyledText {
                            text: "03-SCREEN-TO-TEXT"
                            color: Colours.palette.m3primary
                            font: Tokens.font.label.small
                        }
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: "This feature is documented here for visibility. OCR capture remains available from Input and the dedicated keyboard shortcut."
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.body.small
                        wrapMode: Text.Wrap
                    }
                }
            }

            ConnectedRect {
                first: false
                last: false
                Layout.fillWidth: true
                implicitHeight: touchpadCardContent.implicitHeight + Tokens.padding.largeIncreased * 2

                ColumnLayout {
                    id: touchpadCardContent
                    anchors.fill: parent
                    anchors.margins: Tokens.padding.largeIncreased
                    spacing: Tokens.spacing.small

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.medium

                        MaterialIcon {
                            text: "gesture"
                            color: Colours.palette.m3primary
                            fontStyle: Tokens.font.icon.large
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            StyledText {
                                Layout.fillWidth: true
                                text: "Touchpad Gestures"
                                font: Tokens.font.body.large
                            }

                            StyledText {
                                Layout.fillWidth: true
                                text: "Native Caelestia/Hyprland workspace gestures"
                                color: Colours.palette.m3onSurfaceVariant
                                font: Tokens.font.label.medium
                                wrapMode: Text.Wrap
                            }
                        }

                        StyledText {
                            text: "CAELESTIA / HYPRLAND"
                            color: Colours.palette.m3primary
                            font: Tokens.font.label.small
                        }
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: "3-finger up reopens the last closed special workspace when it still has windows; 3-finger down toggles special workspace. 4-finger horizontal swipes switch workspaces, and 4-finger down locks the session."
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.body.small
                        wrapMode: Text.Wrap
                    }
                }
            }

            ConnectedRect {
                first: false
                last: false
                Layout.fillWidth: true
                implicitHeight: systemDoctorCardContent.implicitHeight + Tokens.padding.largeIncreased * 2

                ColumnLayout {
                    id: systemDoctorCardContent
                    anchors.fill: parent
                    anchors.margins: Tokens.padding.largeIncreased
                    spacing: Tokens.spacing.small

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.medium

                        MaterialIcon {
                            text: "health_and_safety"
                            color: Colours.palette.m3primary
                            fontStyle: Tokens.font.icon.large
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            StyledText {
                                Layout.fillWidth: true
                                text: "System Doctor"
                                font: Tokens.font.body.large
                            }

                            StyledText {
                                Layout.fillWidth: true
                                text: "Audit YESKO and host integration health"
                                color: Colours.palette.m3onSurfaceVariant
                                font: Tokens.font.label.medium
                                wrapMode: Text.Wrap
                            }
                        }

                        StyledText {
                            text: "11-SYSTEM-DOCTOR"
                            color: Colours.palette.m3primary
                            font: Tokens.font.label.small
                        }
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: "This feature provides read-only diagnostics for the system, YESKO integrations, and runtime dependencies."
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.body.small
                        wrapMode: Text.Wrap
                    }
                }
            }

            ConnectedRect {
                first: false
                last: true
                Layout.fillWidth: true
                implicitHeight: wallpaperCardContent.implicitHeight + Tokens.padding.largeIncreased * 2

                ColumnLayout {
                    id: wallpaperCardContent
                    anchors.fill: parent
                    anchors.margins: Tokens.padding.largeIncreased
                    spacing: Tokens.spacing.small

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.medium

                        MaterialIcon {
                            text: "wallpaper"
                            color: Colours.palette.m3primary
                            fontStyle: Tokens.font.icon.large
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            StyledText {
                                Layout.fillWidth: true
                                text: "Wallpaper Control"
                                font: Tokens.font.body.large
                            }

                            StyledText {
                                Layout.fillWidth: true
                                text: "Update-safe wallpaper navigation and local override"
                                color: Colours.palette.m3onSurfaceVariant
                                font: Tokens.font.label.medium
                                wrapMode: Text.Wrap
                            }
                        }

                        StyledText {
                            text: "14-WALLPAPER-CONTROL"
                            color: Colours.palette.m3primary
                            font: Tokens.font.label.small
                        }
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: "This feature documents the local wallpaper scroll and update-safe patch behavior; it has no launch button here."
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.body.small
                        wrapMode: Text.Wrap
                    }
                }
            }
        }
    }

    property Component hotkeysSection: Component {

        HotkeysSection {
            width: sectionLoader.width
            backend: root.backend
        }
    }
}
