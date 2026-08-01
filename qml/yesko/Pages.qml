import QtQuick
import Caelestia.Config
import qs.components
import qs.modules.nexus as NexusModule

Item {
    id: root
    required property NexusModule.NexusState nState
    required property var backend
    property int lastPage
    property int offset
    property bool reducedMotion: false
    property Item currentItem
    property int loadGeneration: 0
    property var pageCache: ({})

    function loadPage(index: int): void {
        const generation = ++root.loadGeneration;
        if (pageCache[index]) {
            if (currentItem)
                currentItem.visible = false;
            currentItem = pageCache[index];
            currentItem.visible = true;
            return;
        }
        const component = PageCompRegistry.pages[index];
        const incubator = component.incubateObject(container, {
            nState: root.nState,
            backend: root.backend
        });
        const attach = () => {
            if (generation !== root.loadGeneration) {
                if (incubator.object)
                    incubator.object.destroy();
                return;
            }
            incubator.object.anchors.fill = container;
            if (currentItem)
                currentItem.visible = false;
            pageCache[index] = incubator.object;
            incubator.object.visible = true;
            root.currentItem = incubator.object;
        };
        if (incubator.status === Component.Ready)
            attach();
        else
            incubator.onStatusChanged = status => {
                if (status === Component.Ready)
                    attach();
            };
    }

    Item {
        id: container
        anchors.fill: parent
        layer.enabled: opacity < 1
        Component.onCompleted: root.loadPage(root.nState.currentPageIdx)
    }

    Connections {
        target: root.nState
        function onCurrentPageIdxChanged(): void {
            transition.complete();
            root.offset = root.Tokens.padding.extraLarge * (root.nState.currentPageIdx > root.lastPage ? 1 : -1);
            root.lastPage = root.nState.currentPageIdx;
            if (root.reducedMotion)
                root.loadPage(root.nState.currentPageIdx);
            else
                transition.start();
        }
    }

    SequentialAnimation {
        id: transition
        Anim { target: container; property: "opacity"; to: 0; type: Anim.DefaultEffects }
        ScriptAction { script: root.loadPage(root.nState.currentPageIdx) }
        PropertyAction { target: container.anchors; property: "topMargin"; value: root.offset }
        PropertyAction { target: container.anchors; property: "bottomMargin"; value: -root.offset }
        ParallelAnimation {
            Anim { target: container; property: "opacity"; from: 0; to: 1; type: Anim.SlowEffects }
            Anim { target: container.anchors; properties: "topMargin,bottomMargin"; to: 0; type: Anim.SlowEffects }
        }
    }
}
