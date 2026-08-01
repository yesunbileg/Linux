pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import qs.services

Item {
    id: root

    readonly property string executable: "/mnt/work/PROJECTS/YESKO-CONTROL-CENTER/bin/yesko-control"
    property var snapshotData: ({})
    property var statusData: ({})
    property string statusModule: ""
    property string output: ""
    property string taskState: "idle"
    property string taskId: ""
    property string taskOwner: ""
    property string taskStage: ""
    property int taskStep: 0
    property int taskStepTotal: 0
    property bool progressReliable: false
    property bool taskCancellable: true
    property string taskSummary: ""
    property string technicalDetails: ""
    property string toastMessage: ""
    property bool busy
    property string operationKind: ""
    property string operationLabel: ""
    property string operationModule: ""
    property string lastOperationModule: ""
    property string operationStartedAt: ""
    property real operationProgress: -1
    property var lastResult: ({})
    property var formState: ({
        downloads: { url: "", output: "", mode: "video-1080", extras: "none", type: "video", quality: "Best", subs: "false", thumbnail: "false", cover: "false" },
        align: { source: "", anchor: "center", anchor_x: "", foot_line: "", preset: "", range: "", fps: "" },
        hotkeys: { key: "", text: "", id: "" },
        pointer: { profile: "adaptive", sensitivity: "0.30", scroll_factor: "0.30" }
    })
    property bool authVisible
    property bool confirmationVisible
    property string confirmationTitle: "Confirm action"
    property string confirmationText: ""
    property string confirmationImpact: ""
    property string confirmationRollback: ""
    property bool confirmationPrivileged
    property string pendingModule: ""
    property string pendingAction: ""
    property var pendingParams: ({})
    property bool pendingIsUpdate
    property string authPurpose: ""
    property int statusRequestId: 0
    property int snapshotRequestId: 0

    signal changed
    signal operationFinished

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

    function canStart(): bool { return !busy; }

    function begin(kind: string, label: string, moduleName = ""): bool {
        if (!canStart())
            return false;
        operationKind = kind;
        operationLabel = label;
        operationModule = moduleName;
        operationStartedAt = new Date().toLocaleTimeString();
        operationProgress = -1;
        progressReliable = false;
        taskStep = 0;
        taskStepTotal = 0;
        taskSummary = label;
        technicalDetails = "";
        taskState = "loading";
        taskId = kind + "-" + Date.now().toString(36) + "-" + Math.random().toString(36).slice(2, 8);
        taskOwner = moduleName;
        taskCancellable = kind === "task" || kind === "update";
        busy = true;
        return true;
    }

    function finish(): void {
        if (!busy)
            return;
        lastOperationModule = operationModule;
        busy = false;
        operationKind = "";
        operationLabel = "";
        operationModule = "";
        taskId = "";
        taskOwner = "";
        taskSummary = "";
        technicalDetails = "";
        progressReliable = false;
        toastMessage = taskState === "success" ? "Completed" : taskState === "error" ? "Action failed" : taskState === "cancelled" ? "Task cancelled" : "";
        toastTimer.restart();
        operationFinished();
        changed();
    }

    function formValue(form: string, key: string, fallback = ""): string {
        return formState[form]?.[key] ?? fallback;
    }

    function setFormValue(form: string, key: string, value: string): void {
        const next = JSON.parse(JSON.stringify(formState));
        if (!next[form])
            next[form] = {};
        next[form][key] = value;
        formState = next;
    }

    function refreshSnapshot(): void {
        if (snapshotProc.running || !begin("snapshot", "Refreshing status", "overview"))
            return;
        const request = ++root.snapshotRequestId;
        snapshotProc.exec([executable, "snapshot", "--json", "--request-id", String(request)]);
    }

    function refreshStatus(moduleName: string): void {
        if (statusProc.running)
            statusProc.signal(15);
        statusModule = moduleName;
        const request = ++root.statusRequestId;
        statusProc.requestId = request;
        statusProc.exec([executable, "status", moduleName, "--json", "--request-id", String(request)]);
    }

    function runAction(moduleName: string, actionName: string, values: var): void {
        if (!begin("action", moduleName + " · " + actionName, moduleName))
            return;
        runActionConfirmed(moduleName, actionName, values);
    }

    function runActionConfirmed(moduleName: string, actionName: string, values: var): void {
        output = "";
        let command;
        if (moduleName === "updates" && ["backup", "rollback", "reapply", "check"].includes(actionName)) {
            command = [executable, "update", actionName];
            if (actionName === "rollback" && values?.snapshot)
                command.push("--snapshot", String(values.snapshot));
            command.push("--json");
        } else {
            command = params([executable, "action", moduleName, actionName], values ?? {});
            command.push("--json");
        }
        actionProc.exec(command);
    }

    function purposeFor(moduleName: string, actionName: string): string {
        const purposes = {
            "battery/full": "Change the battery charge limit to 100%.",
            "battery/safe": "Restore the battery's 80% protection limit.",
            "battery/auto": "Enable automatic 100% to 80% battery protection.",
            "battery/install_timer": "Install the battery auto-switch system timer.",
            "network/dns_on": "Enable the managed NextDNS and Quad9 DNS policy.",
            "network/dns_off": "Disable the managed DNS policy.",
            "network/dns_rollback": "Restore the previous managed DNS configuration.",
            "updates/run": "Run the Caelestia package update and reapply the YESKO layer."
        };
        return purposes[moduleName + "/" + actionName] ?? "Authorize this system action.";
    }

    function requestAuth(moduleName: string, actionName: string, values: var, isUpdate: bool): void {
        if (!canStart() && operationKind !== "confirmation")
            return;
        pendingModule = moduleName;
        pendingAction = actionName;
        pendingParams = values ?? {};
        pendingIsUpdate = isUpdate ?? false;
        authPurpose = purposeFor(moduleName, actionName);
        operationKind = "auth";
        operationLabel = authPurpose;
        operationModule = moduleName;
        operationStartedAt = new Date().toLocaleTimeString();
        operationProgress = -1;
        busy = true;
        authVisible = true;
    }

    function requestConfirmation(moduleName: string, actionName: string, values: var, privileged: bool,
                                 title: string, detail: string, impact: string, rollbackText: string, isUpdate = false): void {
        if (!canStart())
            return;
        pendingModule = moduleName;
        pendingAction = actionName;
        pendingParams = values ?? {};
        pendingIsUpdate = isUpdate;
        confirmationPrivileged = privileged;
        confirmationTitle = title;
        confirmationText = detail;
        confirmationImpact = impact;
        confirmationRollback = rollbackText;
        confirmationVisible = true;
        operationKind = "confirmation";
        operationLabel = title;
        operationModule = moduleName;
        operationStartedAt = new Date().toLocaleTimeString();
        operationProgress = -1;
        busy = true;
    }

    function confirmAction(): void {
        if (!confirmationVisible)
            return;
        confirmationVisible = false;
        if (confirmationPrivileged) {
            requestAuth(pendingModule, pendingAction, pendingParams, pendingIsUpdate);
            return;
        }
        const moduleName = pendingModule;
        const actionName = pendingAction;
        const values = pendingParams;
        pendingModule = "";
        pendingAction = "";
        pendingParams = {};
        runActionConfirmed(moduleName, actionName, values);
    }

    function cancelConfirmation(): void {
        confirmationVisible = false;
        pendingModule = "";
        pendingAction = "";
        pendingParams = {};
        pendingIsUpdate = false;
        finish();
    }

    function cancelAuth(): void {
        pendingModule = "";
        pendingAction = "";
        pendingParams = {};
        pendingIsUpdate = false;
        authPurpose = "";
        authVisible = false;
        finish();
    }

    function submitPassword(password: string): void {
        if (!password.length)
            return;
        authVisible = false;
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
        if (!begin("task", moduleName + " · " + actionName, moduleName))
            return;
        output = "";
        taskState = "loading";
        taskStage = actionName;
        const command = params([executable, "task", moduleName, actionName], values ?? {});
        command.push("--json-lines");
        taskProc.exec(command);
    }

    function runUpdateOperation(operation: string): void {
        if (!begin("update", "Update · " + operation, "updates"))
            return;
        output = "";
        actionProc.exec([executable, "update", operation, "--json"]);
    }

    function cancelTask(): void { cancelCurrent(); }

    function cancelCurrent(): void {
        if (busy && !taskCancellable)
            return;
        for (const process of [snapshotProc, actionProc, authProc, taskProc]) {
            if (process.running)
                process.signal(15);
        }
        if (authVisible)
            cancelAuth();
        if (confirmationVisible)
            cancelConfirmation();
    }

    function consumeEvent(raw: string): void {
        if (!raw.trim())
            return;
        const event = parse(raw);
        if (event.task_id)
            taskId = event.task_id;
        if (event.owner)
            taskOwner = event.owner;
        taskState = event.state ?? taskState;
        taskStage = event.stage ?? event.action ?? taskStage;
        taskStep = Number(event.step ?? taskStep);
        taskStepTotal = Number(event.step_total ?? taskStepTotal);
        taskCancellable = event.cancellable !== undefined ? Boolean(event.cancellable) : taskCancellable;
        progressReliable = event.progress_reliable === true;
        taskSummary = event.summary ?? event.message ?? taskSummary;
        technicalDetails = event.technical_details ?? event.message ?? technicalDetails;
        if (event.progress !== undefined)
            operationProgress = Number(event.progress);
        if (event.message)
            output += (output.length ? "\n" : "") + event.message;
        if (event.error)
            output += (output.length ? "\n" : "") + event.error;
        if (event.event === "finished") {
            lastResult = event;
            if (event.summary)
                taskSummary = event.summary;
        }
        changed();
    }

    Component.onDestruction: cancelCurrent()

    Timer {
        id: toastTimer
        interval: 4200
        repeat: false
        onTriggered: root.toastMessage = ""
    }

    Process {
        id: snapshotProc
        stdout: StdioCollector { id: snapshotOut }
        onExited: (code, status) => {
            root.lastResult = root.parse(snapshotOut.text);
            root.snapshotData = root.lastResult;
            root.finish();
        }
    }

    Process {
        id: statusProc
        property int requestId: 0
        stdout: StdioCollector { id: statusOut }
        onExited: {
            const result = root.parse(statusOut.text);
            if (result.requestId === statusProc.requestId)
                root.statusData = result;
        }
    }

    Process {
        id: actionProc
        stdout: StdioCollector { id: actionOut }
        stderr: StdioCollector { id: actionErr }
        onExited: (code, status) => {
            const result = root.parse(actionOut.text);
            root.lastResult = result;
            root.output = result.output ?? result.error ?? actionErr.text;
            root.technicalDetails = root.output;
            root.taskSummary = result.humanSummary ?? (root.taskState === "success" ? "Action completed" : "Action failed");
            root.taskState = result.state ?? (code === 0 ? "success" : "error");
            result.state = root.taskState;
            root.finish();
            if (root.statusModule)
                root.refreshStatus(root.statusModule);
        }
    }

    Process {
        id: authProc
        stdinEnabled: true
        stdout: StdioCollector { id: authOut }
        stderr: StdioCollector { id: authErr }
        onExited: (code, status) => {
            const result = root.parse(authOut.text);
            root.lastResult = result;
            root.output = result.output ?? result.error ?? authErr.text;
            root.technicalDetails = root.output;
            root.taskSummary = result.humanSummary ?? (root.taskState === "success" ? "Action completed" : "Action failed");
            root.taskState = result.state ?? (code === 0 ? "success" : "error");
            result.state = root.taskState;
            root.finish();
            if (root.statusModule)
                root.refreshStatus(root.statusModule);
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
                root.technicalDetails = root.output;
            }
        }
        onExited: (code, status) => {
            if (root.taskState === "loading")
                root.taskState = code === 0 ? "success" : (code === 143 ? "cancelled" : "error");
            root.finish();
        }
    }
}
