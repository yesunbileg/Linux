import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Caelestia.Config
import qs.components
import qs.services

StyledRect {
    id: root
    required property string mode
    signal back
    property var rows: []
    property var expanded: ({})
    readonly property real maxRowAmount: {
        const totals = new Map();
        for (const r of rows) {
            const key = r.groupKey || r.name;
            totals.set(key, (totals.get(key) || 0) + (r.amount || 0));
        }
        return Array.from(totals.values()).reduce((a, b) => Math.max(a, b), mode === "cpu" ? 100 : 1);
    }
    function groupedRows() {
        const filtered = rows.filter(r => (r.name + " " + r.detail).toLowerCase().includes(query));
        if (mode === "storage")
            return filtered;
        const groups = new Map();
        for (const r of filtered) {
            const key = r.groupKey || r.name;
            if (!groups.has(key))
                groups.set(key, { members: [], amount: 0 });
            const group = groups.get(key);
            group.members.push(r);
            group.amount += r.amount || 0;
        }
        const result = [];
        const sorted = Array.from(groups.entries()).sort((a, b) => b[1].amount - a[1].amount);
        for (const [key, group] of sorted) {
            const members = group.members;
            if (members.length === 1) {
                result.push(members[0]);
                continue;
            }
            const amount = group.amount;
            result.push({
                name: members[0].name,
                icon: members[0].icon,
                detail: members.length + " processes · combined sampled usage",
                amount: amount,
                value: mode === "network" ? "↓ " + members.reduce((n, r) => n + (r.down || 0), 0).toFixed(2) + " / ↑ " + members.reduce((n, r) => n + (r.up || 0), 0).toFixed(2) + " kB/s" : amount.toFixed(1) + (mode === "cpu" ? " %" : " MiB"),
                group: key
            });
            if (expanded[key])
                for (const r of members)
                    result.push(Object.assign({}, r, {
                        child: true
                    }));
        }
        return result;
    }
    property var armed: ({})
    property string query: ""
    property bool searchOpen: false
    property string actionStatus: ""
    Process {
        id: stopper
        property string key: ""
        property bool force: false
        onExited: (code, exitStatus) => {
            if (code === 0) {
                if (!force)
                    root.armed = Object.assign({}, root.armed, {
                        [key]: true
                    });
                root.actionStatus = force ? "Force kill sent" : "Terminate sent";
            } else
                root.actionStatus = "Process unavailable or permission denied";
        }
    }
    function stopProcess(r) {
        if (stopper.running || !r.pid || !r.start)
            return;
        stopper.key = r.pid + ":" + r.start;
        stopper.force = !!root.armed[stopper.key];
        stopper.command = ["python", "-B", Qt.resolvedUrl("monitor.py").toString().substring(7), "stop", String(r.pid), r.start, stopper.force ? "force" : "term"];
        stopper.running = true;
    }
    property string status: "Sampling…"
    color: Colours.tPalette.m3surfaceContainer
    radius: Tokens.rounding.extraLarge
    Process {
        id: collector
        command: ["python", "-B", Qt.resolvedUrl("monitor.py").toString().substring(7), root.mode]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.rows = JSON.parse(text);
                    root.status = root.rows[0]?.name === "Unavailable" ? "Sample unavailable" : root.rows.length ? "Live · 4s" : "No active processes";
                } catch (e) {
                    root.status = "Sample unavailable";
                }
            }
        }
    }
    Timer {
        interval: 4000
        repeat: true
        running: root.visible
        onTriggered: if (!collector.running)
            collector.running = true
    }
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        anchors.bottomMargin: Tokens.padding.large + searchDock.height
        RowLayout {
            StyledRect {
                implicitWidth: 44
                implicitHeight: 36
                radius: Tokens.rounding.large
                color: Colours.tPalette.m3surfaceContainerHigh
                MaterialIcon {
                    anchors.centerIn: parent
                    text: "arrow_back"
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.back()
                }
            }
            StyledText {
                text: root.mode.toUpperCase() + " · Details"
                font: Tokens.font.title.large
                Layout.fillWidth: true
            }
            StyledText {
                text: root.status
            }
        }
        StyledText {
            visible: root.actionStatus !== ""
            text: root.actionStatus
        }
        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            reuseItems: true
            spacing: 4
            model: root.groupedRows()
            delegate: StyledRect {
                required property var modelData
                width: list.width
                height: 56
                radius: Tokens.rounding.medium
                color: Colours.tPalette.m3surfaceContainerHigh
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 8
                    MaterialIcon {
                        visible: !!modelData.group
                        text: root.expanded[modelData.group] ? "expand_more" : "chevron_right"
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.expanded = Object.assign({}, root.expanded, {
                                [modelData.group]: !root.expanded[modelData.group]
                            })
                        }
                    }
                    Item {
                        visible: !!modelData.child
                        Layout.preferredWidth: 24
                    }
                    Item {
                        Layout.preferredWidth: 34
                        Layout.preferredHeight: 34
                        MaterialIcon {
                            anchors.centerIn: parent
                            visible: root.mode === "storage" || appIcon.status !== Image.Ready
                            text: root.mode === "storage" ? "hard_drive" : "apps"
                            fontStyle: Tokens.font.icon.large
                            color: Colours.palette.m3onSurfaceVariant
                        }
                        Image {
                            id: appIcon
                            anchors.fill: parent
                            visible: root.mode !== "storage" && status === Image.Ready
                            source: root.mode !== "storage" && (modelData.icon || "").startsWith("/") ? "file://" + modelData.icon : ""
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        StyledText {
                            Layout.fillWidth: true
                            text: modelData.name
                            MouseArea {
                                anchors.fill: parent
                                enabled: !!modelData.group
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.expanded = Object.assign({}, root.expanded, {
                                    [modelData.group]: !root.expanded[modelData.group]
                                })
                            }
                            elide: Text.ElideRight
                        }
                        StyledText {
                            Layout.fillWidth: true
                            text: modelData.detail
                            elide: Text.ElideRight
                            font: Tokens.font.body.small
                            color: Colours.palette.m3onSurfaceVariant
                        }
                    }
                    ColumnLayout {
                        Layout.preferredWidth: root.mode === "network" ? 220 : 110
                        StyledText {
                            Layout.alignment: Qt.AlignRight
                            text: modelData.value
                            color: Colours.palette.m3primary
                        }
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 4
                            visible: modelData.amount !== undefined
                            radius: 2
                            color: Colours.palette.m3surfaceVariant
                            Rectangle {
                                height: parent.height
                                radius: 2
                                width: parent.width * Math.min(1, (modelData.amount || 0) / root.maxRowAmount)
                                color: Colours.palette.m3primary
                            }
                        }
                    }
                    StyledRect {
                        visible: !!modelData.pid
                        implicitWidth: 36
                        implicitHeight: 36
                        radius: Tokens.rounding.medium
                        color: Colours.tPalette.m3surfaceContainer
                        MaterialIcon {
                            anchors.centerIn: parent
                            text: root.armed[modelData.pid + ":" + modelData.start] ? "bolt" : "stop"
                            color: root.armed[modelData.pid + ":" + modelData.start] ? Colours.palette.m3error : Colours.palette.m3onSurfaceVariant
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            enabled: !stopper.running
                            onClicked: root.stopProcess(modelData)
                        }
                    }
                }
            }
        }
    }
    Item {
        id: searchDock
        z: 20
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(root.width - 24, root.searchOpen ? root.width * 0.78 : 150)
        height: 48
        Behavior on width {
            NumberAnimation {
                duration: 220
                easing.type: Easing.OutCubic
            }
        }
        Shape {
            anchors.fill: parent
            ShapePath {
                strokeWidth: 1.5
                strokeColor: Colours.palette.m3outline
                fillColor: Colours.palette.m3surfaceContainerHigh
                startX: 0
                startY: searchDock.height
                PathCubic {
                    control1X: 28
                    control1Y: searchDock.height
                    control2X: 30
                    control2Y: 2
                    x: 62
                    y: 2
                }
                PathLine {
                    x: searchDock.width - 62
                    y: 2
                }
                PathCubic {
                    control1X: searchDock.width - 30
                    control1Y: 2
                    control2X: searchDock.width - 28
                    control2Y: searchDock.height
                    x: searchDock.width
                    y: searchDock.height
                }
                PathLine {
                    x: 0
                    y: searchDock.height
                }
            }
        }
        MaterialIcon {
            anchors.centerIn: parent
            visible: !root.searchOpen
            text: "search"
            MouseArea {
                anchors.fill: parent
                anchors.margins: -10
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.searchOpen = true;
                }
            }
        }
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 65
            anchors.rightMargin: 65
            visible: root.searchOpen && searchDock.width > 180
            onVisibleChanged: if (visible)
                searchInput.forceActiveFocus()
            MaterialIcon {
                text: "search"
            }
            TextInput {
                id: searchInput
                Layout.fillWidth: true
                color: Colours.palette.m3onSurface
                clip: true
                onTextChanged: root.query = text.toLowerCase()
                Keys.onEscapePressed: {
                    clear();
                    root.searchOpen = false;
                }
                StyledText {
                    visible: !searchInput.text
                    text: root.mode === "storage" ? "Search disk or partition…" : "Search process or PID…"
                    color: Colours.palette.m3onSurfaceVariant
                }
            }
            MaterialIcon {
                text: "close"
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -5
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        searchInput.clear();
                        root.searchOpen = false;
                    }
                }
            }
        }
    }
}
