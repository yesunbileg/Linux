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
    property string queuedStatusModule: ""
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
            const value = JSON.parse(raw);
            return value !== null && typeof value === "object" && !Array.isArray(value) ? value : null;
        } catch (error) {
            return null;
        }
    }

    function terminalResult(raw: string, code: int, expectedRequestId: int, allowStale = false): var {
        const result = parse(raw);
        const hasId = result !== null && Number.isSafeInteger(result.requestId) && result.requestId > 0;
        if (hasId && result.requestId !== expectedRequestId) {
            if (allowStale)
                return null;
            return { ok: false, state: "error", requestId: expectedRequestId,
                error: "Backend response request ID mismatch" };
        }
        const validState = result !== null && typeof result.state === "string" && result.state.length > 0;
        if (hasId && typeof result.ok === "boolean" && validState && !(code !== 0 && result.ok)) {
            if (!result.ok && result.state === "success")
                return Object.assign({}, result, { state: "error" });
            return result;
        }
        // Malformed or missing output still belongs to the owning process.
        // Do not reflect arbitrary stdout into UI fields.
        return { ok: false, state: "error", requestId: expectedRequestId,
            error: hasId && result.ok === true && code !== 0 ? "Backend exit disagreed with its response"
                : code !== 0 ? "Backend process failed (" + code + ")" : "Invalid backend response" };
    }

    function dispatch(process: var, command: list<string>): void {
        process.awaitingStart = true;
        process.exec(command);
    }

    function failedToStart(process: var): bool {
        if (!process.running && process.awaitingStart) {
            process.awaitingStart = false;
            return true;
        }
        return false;
    }

    function exitCode(code: int, status: int): int {
        return status !== 0 && code === 0 ? -1 : code;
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
        dispatch(snapshotProc, [executable, "snapshot", "--json", "--request-id", String(snapshotRequestId)]);
    }

    function refreshStatus(moduleName: string): void {
        if (statusProc.running || statusProc.awaitingStart) {
            queuedStatusModule = moduleName;
            return;
        }
        statusModule = moduleName;
        statusRequestId = ++requestSequence;
        dispatch(statusProc, [executable, "status", moduleName, "--json", "--request-id", String(statusRequestId)]);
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
        dispatch(actionProc, command);
    }

    function runActionWithInput(moduleName: string, actionName: string, values: var, inputText: string): void {
        if (!inputText.length || !begin("action", moduleName + " · " + actionName, moduleName, false))
            return;
        output = "";
        const command = params([executable, "action", moduleName, actionName], values ?? {});
        command.push("--input-stdin", "--json", "--request-id", String(operationRequestId));
        dispatch(actionProc, command);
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
            dispatch(taskProc, [executable, "update", "run", "--auth-stdin", "--json-lines", "--request-id", String(operationRequestId)]);
            taskProc.write(password + "\n");
        } else {
            const command = params([executable, "action", pendingModule, pendingAction], pendingParams);
            command.push("--auth-stdin", "--json", "--request-id", String(operationRequestId));
            dispatch(authProc, command);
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
        dispatch(taskProc, command);
    }

    function runUpdateOperation(operation: string, values): void {
        if (!begin("update", "Update · " + operation, "updates", false, operation === "rollback"))
            return;
        output = "";
        const command = [executable, "update", operation];
        if (operation === "rollback" && values?.snapshot)
            command.push("--snapshot", String(values.snapshot));
        command.push("--json", "--request-id", String(operationRequestId));
        dispatch(actionProc, command);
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
        if (event === null || event.requestId !== operationRequestId)
            return;
        if (event.event === "finished" && (typeof event.ok !== "boolean"
                || typeof event.state !== "string" || !event.state.length
                || (!event.ok && event.state === "success")))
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

    function settleSnapshot(raw: string, code: int): void {
        const result = terminalResult(raw, code, snapshotRequestId);
        lastResult = result;
        taskState = result.state;
        // A valid snapshot can report unhealthy components (ok=false);
        // display those diagnostics, but do not overwrite data with a protocol error.
        if (result.modules && typeof result.modules === "object" && !Array.isArray(result.modules)) {
            snapshotData = result;
            statusByModule = {};
        }
        finish();
    }

    function settleStatus(raw: string, code: int): void {
        const result = terminalResult(raw, code, statusRequestId, true);
        if (result !== null) {
            result.module = statusModule;
            statusData = result;
            const next = Object.assign({}, statusByModule);
            next[statusModule] = result;
            statusByModule = next;
        }
        const nextModule = queuedStatusModule;
        queuedStatusModule = "";
        if (nextModule)
            Qt.callLater(() => {
                if (!statusProc.running && !statusProc.awaitingStart)
                    root.refreshStatus(nextModule);
            });
    }

    function settleAction(raw: string, errorText: string, code: int): void {
        const result = terminalResult(raw, code, operationRequestId);
        const completedModule = operationModule;
        lastResult = result;
        output = typeof result.output === "string" ? result.output
            : typeof result.error === "string" ? result.error : errorText;
        taskState = result.state;
        finish();
        if (completedModule && completedModule !== "metadata")
            refreshStatus(completedModule);
    }

    function settleTask(code: int): void {
        lastResult = TaskProtocol.finish(lastResult, taskTerminalReceived,
            code, operationRequestId, operationModule);
        taskState = lastResult.state;
        finish();
    }

    Process {
        id: snapshotProc
        property bool awaitingStart
        stdout: StdioCollector { id: snapshotOut }
        onStarted: awaitingStart = false
        onRunningChanged: if (root.failedToStart(snapshotProc)) root.settleSnapshot("", -1)
        onExited: (code, status) => root.settleSnapshot(snapshotOut.text, root.exitCode(code, status))
    }

    Process {
        id: statusProc
        property bool awaitingStart
        stdout: StdioCollector { id: statusOut }
        onStarted: awaitingStart = false
        onRunningChanged: if (root.failedToStart(statusProc)) root.settleStatus("", -1)
        onExited: (code, status) => root.settleStatus(statusOut.text, root.exitCode(code, status))
    }

    Process {
        id: actionProc
        property bool awaitingStart
        stdinEnabled: true
        stdout: StdioCollector { id: actionOut }
        stderr: StdioCollector { id: actionErr }
        onStarted: awaitingStart = false
        onRunningChanged: if (root.failedToStart(actionProc)) root.settleAction("", "", -1)
        onExited: (code, status) => root.settleAction(actionOut.text, actionErr.text, root.exitCode(code, status))
    }

    Process {
        id: authProc
        property bool awaitingStart
        stdinEnabled: true
        stdout: StdioCollector { id: authOut }
        stderr: StdioCollector { id: authErr }
        onStarted: awaitingStart = false
        onRunningChanged: if (root.failedToStart(authProc)) root.settleAction("", "", -1)
        onExited: (code, status) => root.settleAction(authOut.text, authErr.text, root.exitCode(code, status))
    }

    Process {
        id: taskProc
        property bool awaitingStart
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
        onStarted: awaitingStart = false
        onRunningChanged: if (root.failedToStart(taskProc)) root.settleTask(-1)
        onExited: (code, status) => root.settleTask(root.exitCode(code, status))
    }
}
