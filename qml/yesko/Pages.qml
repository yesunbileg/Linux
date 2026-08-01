import QtQuick
import Caelestia.Config
import qs.components
import qs.modules.nexus as NexusModule
import qs.modules.yesko.design

Item {
    id: root
    required property NexusModule.NexusState nState
    required property var backend
    property int lastPage: nState.currentPageIdx
    property int offset: MotionTokens.pageOffset
    property bool reducedMotion: MotionTokens.reducedMotion
    property Item currentItem
    property Item outgoingItem
    property Item incomingItem
    property int loadGeneration: 0
    property var pageCache: ({})
    property var loadingIndexes: ({})

    function cachedPage(index: int): var {
        return pageCache[String(index)] ?? null;
    }

    function ensurePage(index: int, ready: var): void {
        const cached = cachedPage(index);
        if (cached) {
            ready(cached);
            return;
        }
        if (loadingIndexes[String(index)])
            return;
        const loading = Object.assign({}, loadingIndexes);
        loading[String(index)] = true;
        loadingIndexes = loading;
        const component = PageCompRegistry.pages[index];
        const incubator = component.incubateObject(container, {
            nState: root.nState,
            backend: root.backend
        });
        const attach = () => {
            const loaded = Object.assign({}, root.loadingIndexes);
            delete loaded[String(index)];
            root.loadingIndexes = loaded;
            if (!incubator.object)
                return;
            incubator.object.anchors.fill = container;
            incubator.object.visible = false;
            incubator.object.opacity = 1;
            incubator.object.x = 0;
            const cache = Object.assign({}, root.pageCache);
            cache[String(index)] = incubator.object;
            root.pageCache = cache;
            ready(incubator.object);
        };
        if (incubator.status === Component.Ready)
            attach();
        else
            incubator.onStatusChanged = status => {
                if (status === Component.Ready)
                    attach();
            };
    }

    function showPage(index: int): void {
        const direction = index > lastPage ? 1 : -1;
        lastPage = index;
        const generation = ++loadGeneration;
        ensurePage(index, item => {
            if (generation !== root.loadGeneration)
                return;
            transition.stop();
            if (root.currentItem === item) {
                item.visible = true;
                item.opacity = 1;
                item.x = 0;
                return;
            }
            root.outgoingItem = root.currentItem;
            root.incomingItem = item;
            root.currentItem = item;
            item.visible = true;
            if (root.reducedMotion) {
                if (root.outgoingItem)
                    root.outgoingItem.visible = false;
                item.opacity = 1;
                item.x = 0;
                root.outgoingItem = null;
                root.incomingItem = null;
                return;
            }
            root.offset = MotionTokens.translation(MotionTokens.pageOffset * direction);
            item.opacity = 0;
            item.x = root.offset;
            if (root.outgoingItem) {
                root.outgoingItem.visible = true;
                root.outgoingItem.opacity = 1;
                root.outgoingItem.x = 0;
            }
            transition.start();
        });
    }

    Item {
        id: container
        anchors.fill: parent
        clip: true
        Component.onCompleted: root.showPage(root.nState.currentPageIdx)
    }

    Connections {
        target: root.nState
        function onCurrentPageIdxChanged(): void {
            root.showPage(root.nState.currentPageIdx);
        }
    }

    ParallelAnimation {
        id: transition
        NumberAnimation {
            target: root.incomingItem
            property: "opacity"
            from: 0
            to: 1
            duration: MotionTokens.duration(MotionTokens.pagePreferred)
            easing.type: MotionTokens.easingStandard
        }
        NumberAnimation {
            target: root.incomingItem
            property: "x"
            to: 0
            duration: MotionTokens.duration(MotionTokens.pagePreferred)
            easing.type: MotionTokens.easingStandard
        }
        NumberAnimation {
            target: root.outgoingItem
            property: "opacity"
            to: 0
            duration: MotionTokens.duration(MotionTokens.releaseMinimum)
            easing.type: MotionTokens.easingStandard
        }
        onStopped: {
            if (root.outgoingItem && root.outgoingItem !== root.incomingItem) {
                root.outgoingItem.visible = false;
                root.outgoingItem.opacity = 1;
                root.outgoingItem.x = 0;
            }
            if (root.incomingItem) {
                root.incomingItem.visible = true;
                root.incomingItem.opacity = 1;
                root.incomingItem.x = 0;
            }
            root.outgoingItem = null;
            root.incomingItem = null;
        }
    }

    Component.onDestruction: {
        for (const key of Object.keys(pageCache)) {
            const item = pageCache[key];
            if (item)
                item.destroy();
        }
    }
}
