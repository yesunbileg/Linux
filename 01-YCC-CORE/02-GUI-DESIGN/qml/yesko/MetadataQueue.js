.pragma library

function enqueue(queue, key, params) {
    const next = Object.assign({}, queue);
    // A preceding save may have advanced this queued draft's revision.
    const expected = queue[key]?.params.expected ?? params.expected;
    const values = Object.values(JSON.parse(params.value));
    const valid = values.every(value => typeof value === "string" && value.trim().length > 0 && value.length <= 16384);
    next[key] = { params: Object.assign({}, params, { expected: expected }), state: valid ? "queued" : "invalid",
        error: valid ? "" : "Fill in every field to save these changes." };
    return next;
}

function nextKey(queue) {
    return Object.keys(queue).find(key => queue[key].state === "queued") ?? "";
}

function settle(queue, key, result) {
    const next = Object.assign({}, queue);
    const entry = next[key];
    if (!entry)
        return next;
    if (result.ok === true && result.module === "metadata" && result.dataset === "features" && result.key === key) {
        delete next[key];
        // Rebase only revisions changed by our own acknowledged save. An
        // unrelated external edit still fails the backend revision check.
        for (const other of Object.keys(next)) {
            if (next[other].params.expected === entry.params.expected)
                next[other] = Object.assign({}, next[other], {
                    params: Object.assign({}, next[other].params, { expected: result.content })
                });
        }
    } else {
        next[key] = Object.assign({}, entry, { state: "failed",
            error: result.error || "Feature information could not be saved; your draft remains available." });
    }
    return next;
}
