.pragma library

function finish(result, received, code, requestId, moduleName) {
    if (received && result && result.requestId === requestId && typeof result.ok === "boolean"
            && typeof result.state === "string" && result.state.length > 0
            && (result.ok || result.state !== "success") && !(code !== 0 && result.ok))
        return result;
    return {
        ok: false, state: code === 143 || code === -15 ? "cancelled" : "error",
        module: moduleName, requestId: requestId, exit_code: code,
        error: received ? "Task process exit disagreed with its final response"
                        : "Task ended without a matching final response"
    };
}
