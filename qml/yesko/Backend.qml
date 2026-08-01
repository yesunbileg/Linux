pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import qs.services

Item {
    id: root

    readonly property string executable: "/home/home/YESKO-CONTROL-CENTER/bin/yesko-control"

    property var snapshotData: ({})
    property var statusData: ({})
    property string statusModule: ""
    property var statusCache: ({})
    property var latestStatusRequestIds: ({})
    property int statusRequestSequence: 0
    property string activeStatusModule: ""
    property int activeStatusRequestId: 0
    property string pendingStatusModule: ""
    property int pendingStatusRequestId: 0
    property var statusQueue: []

    property string output: ""
    property string taskState: "idle" // Legacy UI compatibility: idle/loading/success/error/cancelled.
    property string taskStage: ""
    property bool busy

    property int operationSequence: 0
    property string operationId: ""
    property string operationKind: ""
    property string operationLabel: ""
    property string operationModule: ""
    property string operationOwnerPage: ""
    property string operationAction: ""
    property string operationState: "idle"
    property string lastOperationModule: ""
    property string lastOperationOwnerPage: ""
    property string lastOperationAction: ""
    property string operationStartedAt: ""
    property real operationProgress: -1
    property bool operationProgressReliable: false
    property int operationStepIndex: 0
    property int operationStepCount: 0
    property bool operationCancellable: false
    property string operationClosePolicy: "confirm-cancel"
    property string operationSummary: ""
    property string operationErrorCode: ""
    property var operationDetail: ({})
    property string operationSnapshot: ""
    property bool operationRollbackAvailable: false
    property var operationStageStates: ({})
    property var operationHistory: []
    property string requestedFocusPage: ""
    property string requestedFocusControl: ""
    property bool reducedMotion: false
    property string motionPreference: "unknown"
    property string motionPreferenceSource: "default"
    property bool motionPreferenceReliable: false

    readonly property var activeOperation: ({
        id: operationId,
        kind: operationKind,
        module: operationModule,
        ownerPage: operationOwnerPage,
        action: operationAction,
        label: operationLabel,
        state: operationState,
        stage: taskStage,
        stepIndex: operationStepIndex,
        stepCount: operationStepCount,
        progress: operationProgress,
        progressReliable: operationProgressReliable,
        startedAt: operationStartedAt,
        cancellable: operationCancellable,
        closePolicy: operationClosePolicy,
        summary: operationSummary,
        errorCode: operationErrorCode,
        detail: operationDetail,
        snapshot: operationSnapshot,
        rollbackAvailable: operationRollbackAvailable,
        stageStates: operationStageStates,
        technicalLog: output
    })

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
    property string pendingOwnerPage: ""
    property var pendingParams: ({})
    property bool pendingIsUpdate
    property string authPurpose: ""

    signal changed
    signal operationFinished

    function parse(raw: string): var {
        try {
            return JSON.parse(raw);
        } catch (error) {
            return { ok: false, state: "error", error: "Invalid backend response", output: raw };
        }
    }

    function clone(value: var): var {
        return JSON.parse(JSON.stringify(value));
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

    function ownerForModule(moduleName: string): string {
        const owners = {
            overview: "home",
            hotkeys: "input",
            touchpad: "input",
            media: "media",
            downloads: "media",
            battery: "power",
            network: "network",
            updates: "maintenance",
            health: "maintenance",
            tools: "tools"
        };
        return owners[moduleName] ?? moduleName;
    }

    function moduleData(moduleName: string): var {
        const cached = statusCache[moduleName];
        if (cached?.data && Object.keys(cached.data).length)
            return cached.data;
        return snapshotData.modules?.[moduleName] ?? {};
    }

    function canStart(): bool { return !busy; }

    function requestPageFocus(pageId: string, controlId: string): void {
        requestedFocusPage = pageId;
        requestedFocusControl = controlId;
        changed();
    }

    function clearPageFocus(pageId: string, controlId: string): void {
        if (requestedFocusPage === pageId && requestedFocusControl === controlId) {
            requestedFocusPage = "";
            requestedFocusControl = "";
            changed();
        }
    }

    function begin(kind: string, label: string, moduleName = "", ownerPage = "", actionName = "",
                   cancellable = false, closePolicy = "confirm-cancel", state = "running"): bool {
        if (!canStart())
            return false;
        operationSequence += 1;
        operationId = "op-" + operationSequence;
        operationKind = kind;
        operationLabel = label;
        operationModule = moduleName;
        operationOwnerPage = ownerPage.length ? ownerPage : ownerForModule(moduleName);
        operationAction = actionName;
        operationState = state;
        operationStartedAt = new Date().toLocaleTimeString();
        operationProgress = -1;
        operationProgressReliable = false;
        operationStepIndex = 0;
        operationStepCount = 0;
        operationCancellable = cancellable;
        operationClosePolicy = closePolicy;
        operationSummary = "";
        operationErrorCode = "";
        operationDetail = {};
        operationSnapshot = "";
        operationRollbackAvailable = false;
        operationStageStates = {};
        taskState = state === "error" ? "error" : state === "cancelled" ? "cancelled" : "loading";
        taskStage = actionName;
        output = "";
        busy = true;
        changed();
        return true;
    }

    function normalizedOperationState(state: string): string {
        if (state === "success") return "success";
        if (state === "error" || state === "incompatible") return "error";
        if (state === "cancelled") return "cancelled";
        if (state === "warning" || state === "warn") return "warning";
        if (state === "auth") return "auth";
        if (state === "confirming") return "confirming";
        if (state === "waiting") return "waiting";
        return "running";
    }

    function finish(): void {
        if (!busy)
            return;
        const completed = clone(activeOperation);
        const history = operationHistory.slice();
        history.unshift(completed);
        operationHistory = history.slice(0, 50);
        lastOperationModule = operationModule;
        lastOperationOwnerPage = operationOwnerPage;
        lastOperationAction = operationAction;
        busy = false;
        operationKind = "";
        operationLabel = "";
        operationModule = "";
        operationOwnerPage = "";
        operationAction = "";
        operationState = "idle";
        operationCancellable = false;
        operationClosePolicy = "confirm-cancel";
        operationFinished();
        changed();
    }

    function formValue(form: string, key: string, fallback = ""): string {
        return formState[form]?.[key] ?? fallback;
    }

    function setFormValue(form: string, key: string, value: string): void {
        const next = clone(formState);
        if (!next[form])
            next[form] = {};
        next[form][key] = value;
        formState = next;
    }

    function isValidHttpUrl(value: string): bool {
        const text = String(value ?? "").trim();
        return /^https?:\/\/[^\/\s?#]+(?::\d+)?\/[^\s]+$/i.test(text);
    }

    function refreshSnapshot(): void {
        if (snapshotProc.running || !begin("snapshot", "Refreshing status", "overview", "home", "snapshot", true, "safe-background"))
            return;
        snapshotProc.exec([executable, "snapshot", "--json"]);
    }

    function refreshStatus(moduleName: string): void {
        statusRequestSequence += 1;
        const requestId = statusRequestSequence;
        const latest = clone(latestStatusRequestIds);
        latest[moduleName] = requestId;
        latestStatusRequestIds = latest;

        // Keep only the newest queued request per module without dropping requests for other modules.
        const queue = statusQueue.filter(entry => entry.module !== moduleName);
        queue.push({ module: moduleName, requestId: requestId });
        statusQueue = queue;
        pendingStatusModule = queue[0]?.module ?? "";
        pendingStatusRequestId = queue[0]?.requestId ?? 0;
        if (!statusProc.running)
            startPendingStatus();
    }

    function startPendingStatus(): void {
        if (!statusQueue.length || statusProc.running)
            return;
        const queue = statusQueue.slice();
        const next = queue.shift();
        statusQueue = queue;
        activeStatusModule = next.module;
        activeStatusRequestId = next.requestId;
        pendingStatusModule = queue[0]?.module ?? "";
        pendingStatusRequestId = queue[0]?.requestId ?? 0;
        statusProc.exec([executable, "status", activeStatusModule, "--json"]);
    }

    function cacheStatus(moduleName: string, requestId: int, result: var): void {
        if ((latestStatusRequestIds[moduleName] ?? 0) !== requestId)
            return;
        const cache = clone(statusCache);
        cache[moduleName] = {
            data: result,
            state: result.state ?? (result.ok ? "ready" : "error"),
            updatedAt: result.updatedAt ?? result.updated_at ?? new Date().toISOString(),
            error: result.humanSummary ?? result.error ?? "",
            errorCode: result.errorCode ?? "",
            humanSummary: result.humanSummary ?? "",
            technicalDetails: result.technicalDetails ?? result.output ?? "",
            requestId: requestId
        };
        statusCache = cache;
        statusModule = moduleName;
        statusData = result;
        changed();
    }

    function runAction(moduleName: string, actionName: string, values: var, ownerPage = ""): void {
        if (!begin("action", moduleName + " · " + actionName, moduleName, ownerPage, actionName, true, "confirm-cancel"))
            return;
        runActionConfirmed(moduleName, actionName, values);
    }

    function runActionConfirmed(moduleName: string, actionName: string, values: var): void {
        operationKind = "action";
        operationModule = moduleName;
        operationOwnerPage = operationOwnerPage.length ? operationOwnerPage : ownerForModule(moduleName);
        operationAction = actionName;
        operationState = "running";
        taskState = "loading";
        taskStage = actionName;
        output = "";
        const command = params([executable, "action", moduleName, actionName], values ?? {});
        command.push("--json");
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
            "network/sudo_5": "Set the managed sudo cache timeout to 5 minutes.",
            "network/sudo_15": "Set the managed sudo cache timeout to 15 minutes.",
            "network/sudo_30": "Set the managed sudo cache timeout to 30 minutes.",
            "network/sudo_reset": "Remove the YESKO sudo timeout policy.",
            "updates/run": "Run the Caelestia package update and reapply the YESKO layer."
        };
        return purposes[moduleName + "/" + actionName] ?? "Authorize this system action.";
    }

    function requestAuth(moduleName: string, actionName: string, values: var, isUpdate: bool, ownerPage = ""): void {
        if (!canStart() && operationKind !== "confirmation")
            return;
        if (!busy) {
            begin("auth", purposeFor(moduleName, actionName), moduleName, ownerPage, actionName, false, "confirm-cancel", "auth");
        } else {
            operationKind = "auth";
            operationLabel = purposeFor(moduleName, actionName);
            operationModule = moduleName;
            operationOwnerPage = ownerPage.length ? ownerPage : (operationOwnerPage.length ? operationOwnerPage : ownerForModule(moduleName));
            operationAction = actionName;
            operationState = "auth";
            taskState = "loading";
        }
        pendingModule = moduleName;
        pendingAction = actionName;
        pendingOwnerPage = operationOwnerPage;
        pendingParams = values ?? {};
        pendingIsUpdate = isUpdate ?? false;
        authPurpose = purposeFor(moduleName, actionName);
        authVisible = true;
        changed();
    }

    function requestConfirmation(moduleName: string, actionName: string, values: var, privileged: bool,
                                 title: string, detail: string, impact: string, rollbackText: string,
                                 isUpdate = false, ownerPage = ""): void {
        if (!begin("confirmation", title, moduleName, ownerPage, actionName, false, "confirm-cancel", "confirming"))
            return;
        pendingModule = moduleName;
        pendingAction = actionName;
        pendingOwnerPage = operationOwnerPage;
        pendingParams = values ?? {};
        pendingIsUpdate = isUpdate;
        confirmationPrivileged = privileged;
        confirmationTitle = title;
        confirmationText = detail;
        confirmationImpact = impact;
        confirmationRollback = rollbackText;
        confirmationVisible = true;
    }

    function confirmAction(): void {
        if (!confirmationVisible)
            return;
        confirmationVisible = false;
        if (confirmationPrivileged) {
            requestAuth(pendingModule, pendingAction, pendingParams, pendingIsUpdate, pendingOwnerPage);
            return;
        }
        const moduleName = pendingModule;
        const actionName = pendingAction;
        const values = pendingParams;
        pendingModule = "";
        pendingAction = "";
        pendingOwnerPage = "";
        pendingParams = {};
        pendingIsUpdate = false;
        if (moduleName === "updates")
            runUpdateConfirmed(actionName, values);
        else
            runActionConfirmed(moduleName, actionName, values);
    }

    function cancelConfirmation(): void {
        confirmationVisible = false;
        pendingModule = "";
        pendingAction = "";
        pendingOwnerPage = "";
        pendingParams = {};
        pendingIsUpdate = false;
        taskState = "cancelled";
        operationState = "cancelled";
        finish();
    }

    function cancelAuth(): void {
        pendingModule = "";
        pendingAction = "";
        pendingOwnerPage = "";
        pendingParams = {};
        pendingIsUpdate = false;
        authPurpose = "";
        authVisible = false;
        taskState = "cancelled";
        operationState = "cancelled";
        finish();
    }

    function submitPassword(password: string): void {
        if (!password.length)
            return;
        authVisible = false;
        output = "";
        operationState = "running";
        taskState = "loading";
        if (pendingIsUpdate) {
            operationKind = "update";
            operationModule = "updates";
            operationOwnerPage = "maintenance";
            operationAction = "run";
            operationCancellable = true;
            operationClosePolicy = "confirm-cancel";
            taskStage = "authentication";
            operationStepIndex = 1;
            operationStepCount = 6;
            operationStageStates = { authentication: "running" };
            taskProc.exec([executable, "update", "run", "--auth-stdin", "--json-lines"]);
            taskProc.write(password + "\n");
        } else {
            operationKind = "action";
            operationModule = pendingModule;
            operationOwnerPage = pendingOwnerPage.length ? pendingOwnerPage : ownerForModule(pendingModule);
            operationAction = pendingAction;
            operationCancellable = true;
            operationClosePolicy = "confirm-cancel";
            taskStage = pendingAction;
            const command = params([executable, "action", pendingModule, pendingAction], pendingParams);
            command.push("--auth-stdin", "--json");
            authProc.exec(command);
            authProc.write(password + "\n");
        }
        password = "";
        pendingModule = "";
        pendingAction = "";
        pendingOwnerPage = "";
        pendingParams = {};
        pendingIsUpdate = false;
        changed();
    }

    function runTask(moduleName: string, actionName: string, values: var, ownerPage = ""): void {
        if (!begin("task", moduleName + " · " + actionName, moduleName, ownerPage, actionName, true, "safe-background"))
            return;
        taskState = "loading";
        taskStage = actionName;
        const command = params([executable, "task", moduleName, actionName], values ?? {});
        command.push("--json-lines");
        taskProc.exec(command);
    }

    function runUpdateOperation(operation: string, values = ({})): void {
        const label = operation === "backup" ? "Creating backup"
                    : operation === "check" ? "Checking compatibility"
                    : operation === "reapply" ? "Restoring YESKO integration"
                    : operation === "rollback" ? "Restoring backup"
                    : "Update · " + operation;
        if (!begin("update", label, "updates", "maintenance", operation, true, "confirm-cancel"))
            return;
        runUpdateConfirmed(operation, values);
    }

    function runUpdateConfirmed(operation: string, values = ({})): void {
        operationKind = "update";
        operationModule = "updates";
        operationOwnerPage = "maintenance";
        operationAction = operation;
        operationState = "running";
        taskState = "loading";
        taskStage = operation;
        operationCancellable = true;
        operationClosePolicy = "confirm-cancel";
        output = "";
        const command = [executable, "update", operation];
        if (values?.snapshot)
            command.push("--snapshot", String(values.snapshot));
        command.push("--json");
        actionProc.exec(command);
        changed();
    }

    function cancelTask(): void { cancelCurrent(); }

    function cancelCurrent(): void {
        let signalled = false;
        for (const process of [snapshotProc, actionProc, authProc, taskProc]) {
            if (process.running) {
                process.signal(15);
                signalled = true;
            }
        }
        if (authVisible) {
            cancelAuth();
            return;
        }
        if (confirmationVisible) {
            cancelConfirmation();
            return;
        }
        if (busy && !signalled) {
            taskState = "cancelled";
            operationState = "cancelled";
            finish();
        }
    }

    function updateStageIndex(stage: string): int {
        const stages = { authentication: 1, snapshot: 2, preflight: 3, update: 4, reapply: 5, verify: 6, complete: 6 };
        return stages[stage] ?? 0;
    }

    function boundedTechnicalLog(text: string): string {
        const maximumCharacters = 262144;
        const maximumLines = 2000;
        let value = String(text ?? "");
        const lines = value.split("\n");
        if (lines.length > maximumLines)
            value = lines.slice(lines.length - maximumLines).join("\n");
        if (value.length > maximumCharacters)
            value = value.slice(value.length - maximumCharacters);
        return value;
    }

    function appendOutput(text: string): void {
        if (!String(text ?? "").length)
            return;
        output = boundedTechnicalLog(output + (output.length ? "\n" : "") + String(text));
    }

    function consumeEvent(raw: string): void {
        if (!raw.trim())
            return;
        const event = parse(raw);
        const finished = event.event === "finished";
        taskStage = event.stage ?? event.action ?? taskStage;
        if (operationKind === "update" && event.stage) {
            operationStepIndex = updateStageIndex(event.stage);
            operationStepCount = 6;
            const states = clone(operationStageStates);
            const eventState = String(event.state ?? "loading");
            states[event.stage] = eventState === "success" ? "success"
                                : eventState === "warning" || eventState === "warn" ? "warning"
                                : eventState === "cancelled" ? "cancelled"
                                : eventState === "error" || eventState === "incompatible" ? "error"
                                : "running";
            operationStageStates = states;
        }
        if (event.detail !== undefined)
            operationDetail = event.detail;
        if (event.snapshot !== undefined)
            operationSnapshot = String(event.snapshot);
        if (event.rollback_available !== undefined)
            operationRollbackAvailable = event.rollback_available === true;
        if (event.progress !== undefined && (event.progress_reliable === true || event.progressReliable === true)) {
            operationProgress = Number(event.progress);
            operationProgressReliable = true;
        } else if (event.progress !== undefined) {
            operationProgress = -1;
            operationProgressReliable = false;
        }
        if (finished) {
            const finalState = event.state ?? taskState;
            taskState = finalState === "incompatible" ? "error" : finalState;
            operationState = normalizedOperationState(finalState);
        } else {
            taskState = "loading";
            operationState = "running";
        }
        if (event.humanSummary || event.message) {
            operationSummary = event.humanSummary ?? event.message;
        }
        if (event.technicalDetails || event.message)
            appendOutput(event.technicalDetails ?? event.message);
        if (event.error) {
            operationSummary = event.humanSummary ?? event.error;
            operationErrorCode = String(event.errorCode ?? event.exit_code ?? "");
            appendOutput(event.technicalDetails ?? event.error);
        }
        changed();
    }

    Component.onDestruction: cancelCurrent()

    Process {
        id: snapshotProc
        stdout: StdioCollector { id: snapshotOut }
        onExited: (code, status) => {
            root.lastResult = root.parse(snapshotOut.text);
            root.snapshotData = root.lastResult;
            const uiPreferences = root.lastResult.ui_preferences ?? {};
            root.reducedMotion = uiPreferences.reduced_motion === true;
            root.motionPreference = String(uiPreferences.motion_preference ?? "unknown");
            root.motionPreferenceSource = String(uiPreferences.source ?? "default");
            root.motionPreferenceReliable = uiPreferences.reliable === true;
            if (root.lastResult.modules) {
                const cache = root.clone(root.statusCache);
                for (const moduleName of Object.keys(root.lastResult.modules)) {
                    root.statusRequestSequence += 1;
                    cache[moduleName] = {
                        data: root.lastResult.modules[moduleName],
                        state: root.lastResult.modules[moduleName].state ?? "ready",
                        updatedAt: root.lastResult.modules[moduleName].updatedAt ?? root.lastResult.modules[moduleName].updated_at ?? root.lastResult.generated_at,
                        error: root.lastResult.modules[moduleName].humanSummary ?? root.lastResult.modules[moduleName].error ?? "",
                        errorCode: root.lastResult.modules[moduleName].errorCode ?? "",
                        humanSummary: root.lastResult.modules[moduleName].humanSummary ?? "",
                        technicalDetails: root.lastResult.modules[moduleName].technicalDetails ?? root.lastResult.modules[moduleName].output ?? "",
                        requestId: root.statusRequestSequence
                    };
                }
                root.statusCache = cache;
            }
            root.taskState = root.lastResult.ok === false ? "error" : "success";
            root.operationState = root.normalizedOperationState(root.taskState);
            root.operationSummary = root.lastResult.humanSummary ?? root.lastResult.error ?? "Status refreshed";
            root.finish();
        }
    }

    Process {
        id: statusProc
        stdout: StdioCollector { id: statusOut }
        onExited: (code, status) => {
            const moduleName = root.activeStatusModule;
            const requestId = root.activeStatusRequestId;
            const result = root.parse(statusOut.text);
            root.activeStatusModule = "";
            root.activeStatusRequestId = 0;
            root.cacheStatus(moduleName, requestId, result);
            root.startPendingStatus();
        }
    }

    Process {
        id: actionProc
        stdout: StdioCollector { id: actionOut }
        stderr: StdioCollector { id: actionErr }
        onExited: (code, status) => {
            const completedModule = root.operationModule;
            const result = root.parse(actionOut.text);
            root.lastResult = result;
            root.output = root.boundedTechnicalLog(result.technicalDetails ?? result.output ?? result.error ?? actionErr.text);
            root.taskState = result.state ?? (code === 0 ? "success" : "error");
            root.operationState = root.normalizedOperationState(root.taskState);
            root.operationSummary = result.humanSummary ?? result.error ?? (code === 0 ? "Completed" : "Action failed");
            root.operationErrorCode = String(result.errorCode ?? (code === 0 ? "" : code));
            root.operationDetail = result.data ?? result.detail ?? result;
            root.operationSnapshot = String(result.snapshot ?? "");
            root.operationRollbackAvailable = result.rollback_available === true || result.safety_snapshot !== undefined;
            root.finish();
            if (completedModule.length)
                root.refreshStatus(completedModule);
        }
    }

    Process {
        id: authProc
        stdinEnabled: true
        stdout: StdioCollector { id: authOut }
        stderr: StdioCollector { id: authErr }
        onExited: (code, status) => {
            const completedModule = root.operationModule;
            const result = root.parse(authOut.text);
            root.lastResult = result;
            root.output = root.boundedTechnicalLog(result.technicalDetails ?? result.output ?? result.error ?? authErr.text);
            root.taskState = result.state ?? (code === 0 ? "success" : "error");
            root.operationState = root.normalizedOperationState(root.taskState);
            root.operationSummary = result.humanSummary ?? result.error ?? (code === 0 ? "Completed" : "Action failed");
            root.operationErrorCode = String(result.errorCode ?? (code === 0 ? "" : code));
            root.finish();
            if (completedModule.length)
                root.refreshStatus(completedModule);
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
            const completedModule = root.operationModule;
            if (root.taskState === "loading")
                root.taskState = code === 0 ? "success" : (code === 143 ? "cancelled" : "error");
            root.operationState = root.normalizedOperationState(root.taskState);
            if (root.operationKind === "update" && root.operationAction === "run" && root.taskStage.length && ["cancelled", "error"].includes(root.operationState)) {
                const states = root.clone(root.operationStageStates);
                states[root.taskStage] = root.operationState;
                root.operationStageStates = states;
            }
            root.operationErrorCode = code === 0 ? "" : String(code);
            if (!root.operationSummary.length)
                root.operationSummary = root.taskState === "success" ? "Completed" : root.taskState === "cancelled" ? "Cancelled" : "Task failed";
            root.finish();
            if (completedModule.length)
                root.refreshStatus(completedModule);
        }
    }
}
