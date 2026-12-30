pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.components.containers
import qs.services

Scope {
    id: root

    required property var backend

    Variants {
        model: Screens.screens

        StyledWindow {
            id: win

            required property ShellScreen modelData

            screen: modelData
            name: "yesko-anime-english"

            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            anchors.top: true
            anchors.bottom: true
            anchors.left: true
            anchors.right: true

            mask:
                translation.visible && study.visible
                    ? combinedRegion
                    : translation.visible
                        ? translationRegion
                        : study.visible
                            ? studyRegion
                            : emptyRegion

            Region {
                id: emptyRegion
            }

            Region {
                id: translationRegion
                x: translation.x
                y: translation.y
                width: translation.width
                height: translation.height
            }

            Region {
                id: studyRegion
                x: study.x
                y: study.y
                width: study.width
                height: study.height
            }

            Region {
                id: combinedRegion

                regions: [
                    translationRegion,
                    studyRegion
                ]
            }

            AnimeTranslationPanel {
                id: translation
                screen: win.modelData
                z: 100
            }

            AnimeStudyPanel {
                id: study
                screen: win.modelData
                backend: root.backend
                z: 101
            }
        }
    }
}
