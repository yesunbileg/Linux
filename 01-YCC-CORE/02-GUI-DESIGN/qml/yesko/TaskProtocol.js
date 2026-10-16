.pragma library

function finish(result, received, code, requestId, moduleName) {
    if (received && Number(result.requestId) === requestId && !(code !== 0 && result.ok === true))
        return result;
    return {
        ok: false, state: code === 143 || code === -15 ? "cancelled" : "error",
        module: moduleName, requestId: requestId, exit_code: code,
        error: received ? "Task process exit disagreed with its final response"
                        : "Task ended without a matching final response"
    };
}
