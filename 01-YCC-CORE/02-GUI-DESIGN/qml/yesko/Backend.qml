pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import "TaskProtocol.js" as TaskProtocol
import "MetadataQueue.js" as MetadataQueue

Item {
    id: root

    // reapply installs this stable launcher in the user's bin directory, so
    // a clean checkout or ZIP extraction never depends on this repository's
    // absolute build path.  An environment override keeps disposable tests
    // and packaged launchers explicit.
    readonly property string executable: Quickshell.env("YESKO_CONTROL_EXECUTABLE") || (Quickshell.env("HOME") + "/.local/bin/yesko-control")
    property var snapshotData: ({})
    readonly property bool reducedMotion: snapshotData.ui_preferences?.reduced_motion === true
    property var statusByModule: ({})
    property bool taskTerminalReceived: false
    property var statusData: ({})
    property string statusModule: ""
    property string output: ""
    property string taskState: "idle"
    property string taskStage: ""
    property bool busy
    property string operationKind: ""
    property string operationLabel: ""
    property string operationModule: ""
    property string operationTaskId: ""
    property string operationOwner: ""
    property int operationRequestId: 0
    property int operationStep: 0
    property int operationStepTotal: 0
    property bool operationCancellable: false
    property bool operationCritical: false
    property int requestSequence: 0
    property int snapshotRequestId: 0
    property int statusRequestId: 0
    property string lastOperationModule: ""
    property string lastOperationTaskId: ""
    property string operationStartedAt: ""
    property real operationProgress: -1
    property bool operationProgressReliable
    property var lastResult: ({})
    property var featureDrafts: ({})
    property string savingFeatureKey: ""
    property var formState: ({
        hotkeys: { key: "", text: "", id: "" },
        macros: { slot: "5", name: "Macro 5", saved: "false", event_count: "0", duration_us: "0" },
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
    signal changed
    signal operationFinished

    Timer {
        id: featureSaveDelay
        interval: 320
        onTriggered: root.flushFeatureDrafts()
    }

    function queueFeatureDraft(key: string, expected: string, value: var): void {
        featureDrafts = MetadataQueue.enqueue(featureDrafts, key, {
            dataset: "features", key: key, expected: expected, value: JSON.stringify(value)
        });
        featureSaveDelay.restart();
    }

    function flushFeatureDrafts(): void {
        if (busy || featureSaveDelay.running)
            return;
        const key = MetadataQueue.nextKey(featureDrafts);
        if (!key)
            return;
        const next = Object.assign({}, featureDrafts);
        next[key] = Object.assign({}, next[key], { state: "saving" });
        featureDrafts = next;
        savingFeatureKey = key;
        runAction("metadata", "save", next[key].params);
    }

    function discardFeatureDraft(key: string): void {
        if (featureDrafts[key]?.state === "saving")
            return;
        const next = Object.assign({}, featureDrafts);
        delete next[key];
        featureDrafts = next;
    }

    function parse(raw: string): var {
        try {
            return JSON.parse(raw);
        } catch (error) {
            return { ok: false, state: "error", error: "Invalid backend response", output: raw };
        }
    }

    function terminalResult(raw: string, code: int, expectedRequestId: int, allowStale = false): var {
        const result = parse(raw);
        if (Number(result.requestId) === expectedRequestId) {
            if (code !== 0 && result.ok === true) {
                result.ok = false; result.state = "error";
                result.error = "Backend exit disagreed with its response";
            }
            return result;
        }
        // A process can fail before the CLI writes its envelope (exec error,
        // abrupt interpreter failure).  This request has no competing action
        // process, so recover it as the current request instead of leaving
        // busy=true forever.  Stale responses with another explicit id remain
        // ignored by the caller.
        if (result.requestId === undefined || result.requestId === null) {
            result.requestId = expectedRequestId;
            result.ok = false;
            result.state = "error";
            result.error = result.error || (code === 0 ? "Backend returned no response" : "Backend process failed (" + code + ")");
            return result;
        }
        if (allowStale)
            return null;
        return { ok: false, state: "error", requestId: expectedRequestId,
            module: root.operationModule, error: "Backend response request ID mismatch" };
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
        if (statusByModule[moduleName])
            return statusByModule[moduleName];
        return snapshotData.modules?.[moduleName] ?? {};
    }

    function canStart(): bool { return !busy; }

    function begin(kind: string, label: string, moduleName = "", cancellable = false, critical = false): bool {
        if (!canStart())
            return false;
        lastResult = {};
        taskTerminalReceived = false;
        operationKind = kind;
        operationLabel = label;
        operationModule = moduleName;
        operationTaskId = Date.now().toString(36) + Math.random().toString(36).slice(2, 8);
        operationRequestId = ++requestSequence;
        operationOwner = moduleName;
        operationStep = 0;
        operationStepTotal = 0;
        operationCancellable = cancellable;
        operationCritical = critical;
        operationStartedAt = new Date().toLocaleTimeString();
        operationProgress = -1;
        operationProgressReliable = false;
        busy = true;
        return true;
    }

    function finish(): void {
        if (!busy)
            return;
        lastOperationModule = operationModule;
        lastOperationTaskId = operationTaskId;
        busy = false;
        operationKind = "";
        operationLabel = "";
        operationModule = "";
        operationCancellable = false;
        operationCritical = false;
        if (savingFeatureKey) {
            featureDrafts = MetadataQueue.settle(featureDrafts, savingFeatureKey, lastResult);
            savingFeatureKey = "";
        }
        operationFinished();
        changed();
        Qt.callLater(root.flushFeatureDrafts);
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
        if (snapshotProc.running || !begin("snapshot", "Refreshing status", "overview", false))
            return;
        snapshotRequestId = ++requestSequence;
        snapshotProc.exec([executable, "snapshot", "--json", "--request-id", String(snapshotRequestId)]);
    }

    function refreshStatus(moduleName: string): void {
        if (statusProc.running)
            statusProc.signal(15);
        statusModule = moduleName;
        statusRequestId = ++requestSequence;
        statusProc.exec([executable, "status", moduleName, "--json", "--request-id", String(statusRequestId)]);
    }

    function runAction(moduleName: string, actionName: string, values: var): void {
        if (!begin("action", moduleName + " · " + actionName, moduleName, false))
            return;
        runActionConfirmed(moduleName, actionName, values);
    }

    function runActionConfirmed(moduleName: string, actionName: string, values: var): void {
        output = "";
        const command = params([executable, "action", moduleName, actionName], values ?? {});
        command.push("--json", "--request-id", String(operationRequestId));
        actionProc.exec(command);
    }

    function runActionWithInput(moduleName: string, actionName: string, values: var, inputText: string): void {
        if (!inputText.length || !begin("action", moduleName + " · " + actionName, moduleName, false))
            return;
        output = "";
        const command = params([executable, "action", moduleName, actionName], values ?? {});
        command.push("--input-stdin", "--json", "--request-id", String(operationRequestId));
        actionProc.exec(command);
        actionProc.write(inputText + "\n");
        inputText = "";
    }

    function purposeFor(moduleName: string, actionName: string): string {
        const purposes = {
            "battery/full": "Change the battery charge limit to 100%.",
            "battery/safe": "Restore the battery's 80% protection limit.",
            "battery/auto": "Enable automatic 100% to 80% battery protection.",
            "network/dns_on": "Enable the managed NextDNS policy.",
            "network/dns_off": "Disable the managed NextDNS policy.",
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
        operationRequestId = ++requestSequence;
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
        operationRequestId = ++requestSequence;
        operationTaskId = Date.now().toString(36) + Math.random().toString(36).slice(2, 8);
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
        if (moduleName === "updates" && actionName === "rollback") {
            // The confirmation itself occupies the busy slot; release it
            // before starting the actual rollback operation.
            busy = false;
            runUpdateOperation("rollback", values);
        } else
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
        lastResult = {};
        taskTerminalReceived = false;
        output = "";
        if (pendingIsUpdate) {
            taskState = "loading";
            taskStage = "authentication";
            taskProc.exec([executable, "update", "run", "--auth-stdin", "--json-lines", "--request-id", String(operationRequestId)]);
            taskProc.write(password + "\n");
        } else {
            const command = params([executable, "action", pendingModule, pendingAction], pendingParams);
            command.push("--auth-stdin", "--json", "--request-id", String(operationRequestId));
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
        if (!begin("task", moduleName + " · " + actionName, moduleName, true))
            return;
        output = "";
        taskState = "loading";
        taskStage = actionName;
        const command = params([executable, "task", moduleName, actionName], values ?? {});
        command.push("--json-lines", "--request-id", String(operationRequestId));
        taskProc.exec(command);
    }

    function runUpdateOperation(operation: string, values): void {
        if (!begin("update", "Update · " + operation, "updates", false, operation === "rollback"))
            return;
        output = "";
        const command = [executable, "update", operation];
        if (operation === "rollback" && values?.snapshot)
            command.push("--snapshot", String(values.snapshot));
        command.push("--json", "--request-id", String(operationRequestId));
        actionProc.exec(command);
    }

    function cancelTask(): void { cancelCurrent(); }

    function cancelCurrent(): void {
        // A rollback may be the only live process while its staged restore is
        // being committed.  Never terminate that process from close/destruct
        // paths; a partial filesystem restore is worse than waiting for it.
        if (!operationCritical) {
            for (const process of [snapshotProc, actionProc, authProc, taskProc]) {
                if (process.running)
                    process.signal(15);
            }
        }
        if (authVisible)
            cancelAuth();
        if (confirmationVisible)
            cancelConfirmation();
    }

    function appendOutput(text: string): void {
        output = ((output.length ? output + "\n" : "") + text).slice(-131072);
    }

    function consumeEvent(raw: string): void {
        if (!raw.trim())
            return;
        const event = parse(raw);
        if (event.requestId === undefined || Number(event.requestId) !== operationRequestId)
            return;
        if (event.task_id)
            operationTaskId = String(event.task_id);
        if (event.owner)
            operationOwner = String(event.owner);
        if (event.critical !== undefined)
            operationCritical = event.critical === true;
        if (event.cancellable !== undefined)
            operationCancellable = event.cancellable === true;
        if (event.step !== undefined)
            operationStep = Number(event.step);
        if (event.step_total !== undefined)
            operationStepTotal = Number(event.step_total);
        taskState = event.event === "finished" ? (event.state ?? "error") : "loading";
        taskStage = event.stage ?? event.action ?? taskStage;
        if (event.progress !== undefined) {
            operationProgress = Number(event.progress);
            operationProgressReliable = event.progress_reliable === true;
        }
        if (event.message)
            appendOutput(event.message);
        if (event.error)
            appendOutput(event.error);
        if (event.event === "finished") {
            taskTerminalReceived = true;
            lastResult = event;
        }
        changed();
    }

    Component.onDestruction: {
        cancelCurrent();
    }

    Process {
        id: snapshotProc
        stdout: StdioCollector { id: snapshotOut }
        onExited: (code, status) => {
            const result = root.terminalResult(snapshotOut.text, code, root.snapshotRequestId);
            if (result === null)
                return;
            root.lastResult = result;
            root.snapshotData = result;
            root.statusByModule = {};
            root.finish();
        }
    }

    Process {
        id: statusProc
        stdout: StdioCollector { id: statusOut }
        onExited: (code, status) => {
            const result = root.terminalResult(statusOut.text, code, root.statusRequestId, true);
            if (result === null)
                return;
            result.module = result.module || root.statusModule;
            root.statusData = result;
            const next = Object.assign({}, root.statusByModule);
            next[result.module] = result;
            root.statusByModule = next;
        }
    }

    Process {
        id: actionProc
        stdinEnabled: true
        stdout: StdioCollector { id: actionOut }
        stderr: StdioCollector { id: actionErr }
        onExited: (code, status) => {
            const result = root.terminalResult(actionOut.text, code, root.operationRequestId);
            if (result === null)
                return;
            const completedModule = result.module ?? root.operationModule;
            root.lastResult = result;
            root.output = result.output ?? result.error ?? actionErr.text;
            root.taskState = result.state ?? (code === 0 ? "success" : "error");
            result.state = root.taskState;
            root.finish();
            if (completedModule && completedModule !== "metadata")
                root.refreshStatus(completedModule);
        }
    }

    Process {
        id: authProc
        stdinEnabled: true
        stdout: StdioCollector { id: authOut }
        stderr: StdioCollector { id: authErr }
        onExited: (code, status) => {
            const result = root.terminalResult(authOut.text, code, root.operationRequestId);
            if (result === null)
                return;
            root.lastResult = result;
            root.output = result.output ?? result.error ?? authErr.text;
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
                    root.appendOutput(data);
            }
        }
        onExited: (code, status) => {
            root.lastResult = TaskProtocol.finish(root.lastResult, root.taskTerminalReceived,
                code, root.operationRequestId, root.operationModule);
            root.taskState = root.lastResult.state;
            root.finish();
        }
    }
}
