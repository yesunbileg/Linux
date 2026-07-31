pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io

Item {
    id: root

    readonly property string executable: "/home/home/YESKO-CONTROL-CENTER/bin/yesko-control"
    property var snapshotData: ({})
    property var statusData: ({})
    property string statusModule: ""
    property string output: ""
    property string taskState: "idle"
    property string taskStage: ""
    property bool busy
    property bool authVisible
    property string pendingModule: ""
    property string pendingAction: ""
    property var pendingParams: ({})
    property bool pendingIsUpdate

    signal changed

    function parse(raw: string): var {
        try {
            return JSON.parse(raw);
        } catch (error) {
            return { ok: false, state: "error", error: "Invalid backend response", output: raw };
        }
    }

    function params(command: list<string>, values: var): list<string> {
        const result = command.slice();
        for (const key of Object.keys(values ?? {})) {
            const value = values[key];
            if (value !== undefined && value !== null && String(value).length)
                result.push("--param", key + "=" + String(value));
        }
        return result;
    }

    function moduleData(moduleName: string): var {
        if (statusModule === moduleName && Object.keys(statusData).length)
            return statusData;
        return snapshotData.modules?.[moduleName] ?? {};
    }

    function refreshSnapshot(): void {
        if (snapshotProc.running)
            return;
        busy = true;
        snapshotProc.exec([executable, "snapshot", "--json"]);
    }

    function refreshStatus(moduleName: string): void {
        if (statusProc.running)
            statusProc.signal(15);
        statusModule = moduleName;
        statusProc.exec([executable, "status", moduleName, "--json"]);
    }

    function runAction(moduleName: string, actionName: string, values: var): void {
        if (actionProc.running)
            return;
        busy = true;
        output = "";
        const command = params([executable, "action", moduleName, actionName], values ?? {});
        command.push("--json");
        actionProc.exec(command);
    }

    function requestAuth(moduleName: string, actionName: string, values: var, isUpdate: bool): void {
        pendingModule = moduleName;
        pendingAction = actionName;
        pendingParams = values ?? {};
        pendingIsUpdate = isUpdate ?? false;
        authVisible = true;
    }

    function cancelAuth(): void {
        pendingModule = "";
        pendingAction = "";
        pendingParams = {};
        pendingIsUpdate = false;
        authVisible = false;
    }

    function submitPassword(password: string): void {
        if (!password.length)
            return;
        authVisible = false;
        busy = true;
        output = "";
        if (pendingIsUpdate) {
            taskState = "loading";
            taskStage = "authentication";
            taskProc.exec([executable, "update", "run", "--auth-stdin", "--json-lines"]);
            taskProc.write(password + "\n");
        } else {
            const command = params([executable, "action", pendingModule, pendingAction], pendingParams);
            command.push("--auth-stdin", "--json");
            authProc.exec(command);
            authProc.write(password + "\n");
        }
        password = "";
        pendingModule = "";
        pendingAction = "";
        pendingParams = {};
        pendingIsUpdate = false;
    }

    function runTask(moduleName: string, actionName: string, values: var): void {
        if (taskProc.running)
            return;
        output = "";
        taskState = "loading";
        taskStage = actionName;
        busy = true;
        const command = params([executable, "task", moduleName, actionName], values ?? {});
        command.push("--json-lines");
        taskProc.exec(command);
    }

    function runUpdateOperation(operation: string): void {
        if (actionProc.running)
            return;
        busy = true;
        output = "";
        actionProc.exec([executable, "update", operation, "--json"]);
    }

    function cancelTask(): void {
        if (taskProc.running)
            taskProc.signal(15);
    }

    function consumeEvent(raw: string): void {
        if (!raw.trim())
            return;
        const event = parse(raw);
        taskState = event.state ?? taskState;
        taskStage = event.stage ?? event.action ?? taskStage;
        if (event.message)
            output += (output.length ? "\n" : "") + event.message;
        if (event.error)
            output += (output.length ? "\n" : "") + event.error;
        if (event.event === "finished") {
            busy = false;
            if (statusModule)
                refreshStatus(statusModule);
        }
        changed();
    }

    Process {
        id: snapshotProc
        stdout: StdioCollector { id: snapshotOut }
        onExited: (code, status) => {
            root.snapshotData = root.parse(snapshotOut.text);
            root.busy = false;
            root.changed();
        }
    }

    Process {
        id: statusProc
        stdout: StdioCollector { id: statusOut }
        onExited: (code, status) => {
            root.statusData = root.parse(statusOut.text);
            root.changed();
        }
    }

    Process {
        id: actionProc
        stdout: StdioCollector { id: actionOut }
        stderr: StdioCollector { id: actionErr }
        onExited: (code, status) => {
            const result = root.parse(actionOut.text);
            root.output = result.output ?? result.error ?? actionErr.text;
            root.taskState = result.state ?? (code === 0 ? "success" : "error");
            root.busy = false;
            if (root.statusModule)
                root.refreshStatus(root.statusModule);
            root.changed();
        }
    }

    Process {
        id: authProc
        stdinEnabled: true
        stdout: StdioCollector { id: authOut }
        stderr: StdioCollector { id: authErr }
        onExited: (code, status) => {
            const result = root.parse(authOut.text);
            root.output = result.output ?? result.error ?? authErr.text;
            root.taskState = result.state ?? (code === 0 ? "success" : "error");
            root.busy = false;
            if (root.statusModule)
                root.refreshStatus(root.statusModule);
            root.changed();
        }
    }

    Process {
        id: taskProc
        stdinEnabled: true
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => root.consumeEvent(data)
        }
        stderr: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                if (data.trim())
                    root.output += (root.output.length ? "\n" : "") + data;
            }
        }
        onExited: (code, status) => {
            if (root.taskState === "loading")
                root.taskState = code === 0 ? "success" : (code === 143 ? "cancelled" : "error");
            root.busy = false;
            root.changed();
        }
    }

    Component.onCompleted: refreshSnapshot()
    Component.onDestruction: {
        for (const process of [snapshotProc, statusProc, actionProc, authProc, taskProc]) {
            if (process.running)
                process.signal(15);
        }
    }
}
