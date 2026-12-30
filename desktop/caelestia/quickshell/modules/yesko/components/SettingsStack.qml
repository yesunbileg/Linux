import QtQuick
import QtQuick.Controls
import Caelestia.Config
import qs.components
import qs.modules.nexus as NexusModule

StackView {
    id: root

    required property NexusModule.NexusState nState
    required property var backend
    readonly property bool reducedMotion: backend.reducedMotion === true
    default property list<Component> pages
    readonly property int animMovement: Tokens.padding.extraExtraLarge * 2

    function pageActivated(): void {
        if (root.currentItem && root.currentItem.pageActivated)
            root.currentItem.pageActivated();
    }

    function pageDeactivated(): void {
        root.resetToRoot();
        if (root.currentItem && root.currentItem.pageDeactivated)
            root.currentItem.pageDeactivated();
    }

    function resetToRoot(): void {
        while (root.depth > 1)
            root.pop(StackView.Immediate);
    }

    function openSubPage(index: int, immediate: bool): void {
        const page = pages[index];
        if (!page) {
            nState.closeSubPage();
            return;
        }
        push(page, { nState, backend }, immediate || root.reducedMotion ? StackView.Immediate : StackView.PushTransition);
    }

    clip: busy

    Component.onCompleted: {
        openSubPage(0, true);
        for (const page of nState.subPageIdxStack)
            openSubPage(page, true);
    }

    pushEnter: Transition {
        SequentialAnimation {
            PropertyAction { property: "opacity"; value: 0 }
            PauseAnimation { duration: Tokens.anim.durations.expressiveDefaultEffects }
            ParallelAnimation {
                Anim { property: "opacity"; to: 1; type: Anim.SlowEffects }
                Anim { property: "x"; from: root.animMovement; to: 0; type: Anim.SlowEffects }
            }
        }
    }
    pushExit: Transition { Anim { property: "opacity"; to: 0; type: Anim.DefaultEffects } }
    popEnter: Transition {
        SequentialAnimation {
            PropertyAction { property: "opacity"; value: 0 }
            PauseAnimation { duration: Tokens.anim.durations.expressiveDefaultEffects }
            ParallelAnimation {
                Anim { property: "opacity"; to: 1; type: Anim.SlowEffects }
                Anim { property: "x"; from: -root.animMovement; to: 0; type: Anim.SlowEffects }
            }
        }
    }
    popExit: Transition { Anim { property: "opacity"; to: 0; type: Anim.DefaultEffects } }

    Connections {
        target: root.nState
        // Pages.qml keeps visited root pages cached. Hidden stacks share the
        // same NexusState signals, but must not reject or consume a subpage
        // opened by the currently visible stack.
        function onSubPageOpened(index: int): void {
            if (root.visible)
                root.openSubPage(index, false);
        }
        function onSubPageClosed(): void {
            if (root.visible && root.depth >= root.nState.subPageIdxStack.length)
                root.pop(root.reducedMotion ? StackView.Immediate : StackView.PopTransition);
        }
    }
}
