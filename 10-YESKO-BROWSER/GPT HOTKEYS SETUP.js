// ==UserScript==
// @name         YESKO ChatGPT Shortcut Deep Audit
// @namespace    yesko
// @version      1.1.0
// @description  One-time zero-guess audit of ChatGPT keyboard shortcut persistence. Button appears only while Keyboard shortcuts popup is open.
// @match        https://chatgpt.com/*
// @match        https://chat.openai.com/*
// @grant        none
// @inject-into  page
// @run-at       document-start
// @noframes
// ==/UserScript==

(() => {
    'use strict';

    const VERSION = '1.1.0';
    const MAX_EVENTS = 250;
    const MAX_TEXT = 6000;
    const AUDIT_BUTTON_ID = 'yesko-deep-audit';

    const TARGETS = [
        'Toggle sidebar',
        'Set custom instructions',
        'Copy last code block',
        'Delete chat',
    ];

    const state = {
        armed: false,
        startedAt: null,
        stoppedAt: null,

        before: null,
        after: null,

        network: [],
        storage: [],
        indexedDB: [],
        events: [],
        broadcasts: [],
        errors: [],
    };

    // =========================================================
    // SAFE / PRIVACY HELPERS
    // =========================================================

    const SECRET_KEY_RE =
        /(authorization|cookie|token|secret|password|passwd|csrf|session[_-]?id|device[_-]?id|account[_-]?id|user[_-]?id|email)/i;

    const SECRET_HEADER_RE =
        /(authorization|cookie|set-cookie|token|csrf|session|device)/i;

    function now() {
        return new Date().toISOString();
    }

    function trimText(value, max = MAX_TEXT) {
        const text = String(value ?? '');

        if (text.length <= max)
            return text;

        return `${text.slice(0, max)}…[TRUNCATED ${text.length - max}]`;
    }

    function sanitizeString(value) {
        return trimText(String(value ?? ''))
            .replace(
                /\bBearer\s+[A-Za-z0-9._~+/=-]+/gi,
                'Bearer [REDACTED]'
            )
            .replace(
                /\beyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\b/g,
                '[JWT REDACTED]'
            );
    }

    function sanitize(value, depth = 0, seen = new WeakSet()) {
        if (depth > 6)
            return '[MAX DEPTH]';

        if (
            value === null ||
            typeof value === 'undefined' ||
            typeof value === 'boolean' ||
            typeof value === 'number'
        ) {
            return value;
        }

        if (typeof value === 'string')
            return sanitizeString(value);

        if (
            typeof value === 'function' ||
            typeof value === 'symbol'
        ) {
            return `[${typeof value}]`;
        }

        if (value instanceof Blob) {
            return {
                type: value.type,
                size: value.size,
                kind: 'Blob',
            };
        }

        if (value instanceof FormData) {
            const out = {};

            for (const [key, val] of value.entries()) {
                out[key] = SECRET_KEY_RE.test(key)
                    ? '[REDACTED]'
                    : sanitize(val, depth + 1, seen);
            }

            return out;
        }

        if (value instanceof URLSearchParams) {
            const out = {};

            for (const [key, val] of value.entries()) {
                out[key] = SECRET_KEY_RE.test(key)
                    ? '[REDACTED]'
                    : sanitizeString(val);
            }

            return out;
        }

        if (typeof value === 'object') {
            if (seen.has(value))
                return '[CIRCULAR]';

            seen.add(value);

            if (Array.isArray(value)) {
                return value
                    .slice(0, 100)
                    .map(item =>
                        sanitize(item, depth + 1, seen)
                    );
            }

            const out = {};

            for (const [key, val] of Object.entries(value)) {
                out[key] = SECRET_KEY_RE.test(key)
                    ? '[REDACTED]'
                    : sanitize(val, depth + 1, seen);
            }

            return out;
        }

        return sanitizeString(value);
    }

    function parseBody(body) {
        if (body == null)
            return null;

        if (
            body instanceof FormData ||
            body instanceof URLSearchParams ||
            body instanceof Blob
        ) {
            return sanitize(body);
        }

        if (typeof body !== 'string')
            return sanitize(body);

        const text = body.trim();

        if (!text)
            return '';

        try {
            return sanitize(JSON.parse(text));
        } catch {}

        try {
            return sanitize(
                Object.fromEntries(
                    new URLSearchParams(text)
                )
            );
        } catch {}

        return sanitizeString(text);
    }

    function safeURL(input) {
        try {
            const url = new URL(
                input instanceof Request
                    ? input.url
                    : String(input),
                location.href
            );

            for (const [key] of [...url.searchParams]) {
                if (SECRET_KEY_RE.test(key)) {
                    url.searchParams.set(
                        key,
                        '[REDACTED]'
                    );
                }
            }

            return (
                url.pathname +
                (url.search || '')
            );
        } catch {
            return sanitizeString(input);
        }
    }

    function safeHeaders(input) {
        const result = {};

        try {
            const headers = new Headers(input || {});

            headers.forEach((value, key) => {
                result[key] =
                    SECRET_HEADER_RE.test(key)
                        ? '[REDACTED]'
                        : sanitizeString(value);
            });
        } catch {}

        return result;
    }

    function pushLimited(array, value) {
        if (array.length < MAX_EVENTS) {
            array.push(value);
        }
    }

    function logError(area, error) {
        pushLimited(state.errors, {
            at: now(),
            area,
            error: String(
                error?.stack ||
                error?.message ||
                error
            ),
        });
    }

    // =========================================================
    // NETWORK AUDIT
    // =========================================================

    function relevantNetwork(method, url) {
        method = String(method || 'GET').toUpperCase();

        if (
            method === 'POST' ||
            method === 'PUT' ||
            method === 'PATCH' ||
            method === 'DELETE'
        ) {
            return true;
        }

        return /setting|shortcut|keyboard|keybind|binding|preference|config/i.test(
            String(url)
        );
    }

    // ---------------- FETCH ----------------

    const nativeFetch = window.fetch;

    if (typeof nativeFetch === 'function') {
        window.fetch = function (...args) {
            const [input, init = {}] = args;

            let method = 'GET';

            try {
                method = String(
                    init.method ||
                    (input instanceof Request
                        ? input.method
                        : 'GET')
                ).toUpperCase();
            } catch {}

            const url = safeURL(input);

            let entry = null;

            if (
                state.armed &&
                relevantNetwork(method, url)
            ) {
                entry = {
                    at: now(),
                    transport: 'fetch',
                    method,
                    url,
                    headers: safeHeaders(
                        init.headers ||
                        (
                            input instanceof Request
                                ? input.headers
                                : undefined
                        )
                    ),
                    body:
                        init.body !== undefined
                            ? parseBody(init.body)
                            : null,
                    status: null,
                    response: null,
                };

                pushLimited(
                    state.network,
                    entry
                );

                if (
                    entry.body === null &&
                    input instanceof Request
                ) {
                    try {
                        input
                            .clone()
                            .text()
                            .then(text => {
                                if (text)
                                    entry.body =
                                        parseBody(text);
                            })
                            .catch(() => {});
                    } catch {}
                }
            }

            const result =
                nativeFetch.apply(this, args);

            if (entry) {
                Promise.resolve(result)
                    .then(response => {
                        entry.status =
                            response.status;

                        const type =
                            response.headers
                                ?.get('content-type') ||
                            '';

                        if (
                            /json|text/i.test(type)
                        ) {
                            response
                                .clone()
                                .text()
                                .then(text => {
                                    entry.response =
                                        parseBody(
                                            trimText(text)
                                        );
                                })
                                .catch(() => {});
                        }
                    })
                    .catch(error => {
                        entry.error =
                            String(error);
                    });
            }

            return result;
        };
    }

    // ---------------- XHR ----------------

    if (window.XMLHttpRequest) {
        const nativeOpen =
            XMLHttpRequest.prototype.open;

        const nativeSend =
            XMLHttpRequest.prototype.send;

        const nativeSetHeader =
            XMLHttpRequest.prototype.setRequestHeader;

        XMLHttpRequest.prototype.open =
            function (
                method,
                url,
                ...rest
            ) {
                this.__yeskoAudit = {
                    method:
                        String(method || 'GET')
                            .toUpperCase(),

                    url: safeURL(url),

                    headers: {},
                };

                return nativeOpen.call(
                    this,
                    method,
                    url,
                    ...rest
                );
            };

        XMLHttpRequest.prototype.setRequestHeader =
            function (name, value) {
                try {
                    if (this.__yeskoAudit) {
                        this.__yeskoAudit.headers[name] =
                            SECRET_HEADER_RE.test(name)
                                ? '[REDACTED]'
                                : sanitizeString(value);
                    }
                } catch {}

                return nativeSetHeader.call(
                    this,
                    name,
                    value
                );
            };

        XMLHttpRequest.prototype.send =
            function (body) {
                let entry = null;

                try {
                    const meta =
                        this.__yeskoAudit;

                    if (
                        state.armed &&
                        meta &&
                        relevantNetwork(
                            meta.method,
                            meta.url
                        )
                    ) {
                        entry = {
                            at: now(),
                            transport: 'xhr',
                            method: meta.method,
                            url: meta.url,
                            headers:
                                meta.headers,
                            body:
                                parseBody(body),
                            status: null,
                            response: null,
                        };

                        pushLimited(
                            state.network,
                            entry
                        );

                        this.addEventListener(
                            'loadend',
                            () => {
                                entry.status =
                                    this.status;

                                try {
                                    if (
                                        typeof this.responseText ===
                                        'string'
                                    ) {
                                        entry.response =
                                            parseBody(
                                                trimText(
                                                    this.responseText
                                                )
                                            );
                                    }
                                } catch {}
                            },
                            { once: true }
                        );
                    }
                } catch (error) {
                    logError(
                        'xhr.send',
                        error
                    );
                }

                return nativeSend.call(
                    this,
                    body
                );
            };
    }

    // ---------------- BEACON ----------------

    if (navigator.sendBeacon) {
        const nativeBeacon =
            navigator.sendBeacon.bind(
                navigator
            );

        navigator.sendBeacon =
            function (url, data) {
                if (state.armed) {
                    pushLimited(
                        state.network,
                        {
                            at: now(),
                            transport:
                                'sendBeacon',
                            method: 'POST',
                            url: safeURL(url),
                            body:
                                parseBody(data),
                        }
                    );
                }

                return nativeBeacon(
                    url,
                    data
                );
            };
    }

    // =========================================================
    // STORAGE AUDIT
    // =========================================================

    if (window.Storage) {
        const nativeSetItem =
            Storage.prototype.setItem;

        const nativeRemoveItem =
            Storage.prototype.removeItem;

        const nativeClear =
            Storage.prototype.clear;

        function storageName(area) {
            try {
                if (area === localStorage)
                    return 'localStorage';

                if (area === sessionStorage)
                    return 'sessionStorage';
            } catch {}

            return 'Storage';
        }

        Storage.prototype.setItem =
            function (key, value) {
                if (state.armed) {
                    pushLimited(
                        state.storage,
                        {
                            at: now(),
                            operation:
                                'setItem',

                            area:
                                storageName(this),

                            key:
                                sanitizeString(key),

                            value:
                                SECRET_KEY_RE.test(
                                    String(key)
                                )
                                    ? '[REDACTED]'
                                    : parseBody(value),
                        }
                    );
                }

                return nativeSetItem.call(
                    this,
                    key,
                    value
                );
            };

        Storage.prototype.removeItem =
            function (key) {
                if (state.armed) {
                    pushLimited(
                        state.storage,
                        {
                            at: now(),
                            operation:
                                'removeItem',

                            area:
                                storageName(this),

                            key:
                                sanitizeString(key),
                        }
                    );
                }

                return nativeRemoveItem.call(
                    this,
                    key
                );
            };

        Storage.prototype.clear =
            function () {
                if (state.armed) {
                    pushLimited(
                        state.storage,
                        {
                            at: now(),
                            operation: 'clear',
                            area:
                                storageName(this),
                        }
                    );
                }

                return nativeClear.call(this);
            };
    }

    // =========================================================
    // INDEXEDDB AUDIT
    // =========================================================

    if (window.IDBObjectStore) {
        for (const operation of [
            'add',
            'put',
            'delete',
            'clear',
        ]) {
            const native =
                IDBObjectStore
                    .prototype[operation];

            if (
                typeof native !==
                'function'
            ) {
                continue;
            }

            IDBObjectStore
                .prototype[operation] =
                function (...args) {
                    if (state.armed) {
                        try {
                            pushLimited(
                                state.indexedDB,
                                {
                                    at: now(),
                                    operation,

                                    store:
                                        String(
                                            this.name ||
                                            ''
                                        ),

                                    args:
                                        sanitize(
                                            args
                                        ),
                                }
                            );
                        } catch (error) {
                            logError(
                                `indexedDB.${operation}`,
                                error
                            );
                        }
                    }

                    return native.apply(
                        this,
                        args
                    );
                };
        }
    }

    // =========================================================
    // BROADCAST CHANNEL AUDIT
    // =========================================================

    if (
        window.BroadcastChannel &&
        BroadcastChannel.prototype
            .postMessage
    ) {
        const nativePost =
            BroadcastChannel.prototype
                .postMessage;

        BroadcastChannel.prototype
            .postMessage =
            function (message) {
                if (state.armed) {
                    pushLimited(
                        state.broadcasts,
                        {
                            at: now(),
                            channel:
                                this.name,
                            message:
                                sanitize(message),
                        }
                    );
                }

                return nativePost.call(
                    this,
                    message
                );
            };
    }

    // =========================================================
    // DOM / SHORTCUT POPUP AUDIT
    // =========================================================

    function visible(el) {
        if (
            !(el instanceof Element) ||
            !el.isConnected
        ) {
            return false;
        }

        const r =
            el.getBoundingClientRect();

        const s =
            getComputedStyle(el);

        return (
            r.width > 0 &&
            r.height > 0 &&
            s.display !== 'none' &&
            s.visibility !== 'hidden'
        );
    }

    function candidateScore(el) {
        const text =
            el.innerText ||
            el.textContent ||
            '';

        let score = 0;

        if (
            text.includes(
                'Keyboard shortcuts'
            )
        ) {
            score += 5;
        }

        if (
            text.includes(
                'Restore defaults'
            )
        ) {
            score += 5;
        }

        for (const target of TARGETS) {
            if (text.includes(target))
                score++;
        }

        return score;
    }

    function findDialog() {
        const found =
            new Set();

        for (
            const el of
            document.querySelectorAll(
                '[role="dialog"],' +
                '[aria-modal="true"],' +
                'dialog'
            )
        ) {
            if (
                visible(el) &&
                candidateScore(el) >= 8
            ) {
                found.add(el);
            }
        }

        const titles = [
            ...document.querySelectorAll(
                'h1,h2,h3,h4,div,span,p'
            ),
        ].filter(el =>
            visible(el) &&
            el.textContent?.trim() ===
                'Keyboard shortcuts'
        );

        for (const title of titles) {
            let node = title;

            while (
                node &&
                node !== document.body &&
                node !==
                    document.documentElement
            ) {
                if (
                    visible(node) &&
                    candidateScore(node) >= 8
                ) {
                    found.add(node);
                }

                node =
                    node.parentElement;
            }
        }

        const candidates =
            [...found]
                .map(el => {
                    const r =
                        el.getBoundingClientRect();

                    return {
                        el,
                        area:
                            r.width *
                            r.height,
                    };
                })
                .filter(x =>
                    x.area > 100000
                )
                .sort(
                    (a, b) =>
                        a.area -
                        b.area
                );

        return (
            candidates[0]?.el ||
            null
        );
    }

    function exactTextElement(
        root,
        text
    ) {
        const matches = [
            ...root.querySelectorAll('*'),
        ].filter(el =>
            visible(el) &&
            el.textContent?.trim() ===
                text
        );

        matches.sort((a, b) => {
            const ar =
                a.getBoundingClientRect();

            const br =
                b.getBoundingClientRect();

            return (
                ar.width * ar.height -
                br.width * br.height
            );
        });

        return matches[0] || null;
    }

    function findRow(
        dialog,
        labelEl,
        label
    ) {
        if (!labelEl)
            return null;

        const dr =
            dialog.getBoundingClientRect();

        let node = labelEl;

        while (
            node &&
            node !== dialog
        ) {
            const r =
                node.getBoundingClientRect();

            const text =
                node.innerText ||
                node.textContent ||
                '';

            if (
                text.includes(label) &&
                r.width >=
                    dr.width * 0.65 &&
                r.height >= 35 &&
                r.height <= 140
            ) {
                return node;
            }

            node =
                node.parentElement;
        }

        return (
            labelEl.parentElement ||
            null
        );
    }

    function elementInfo(el) {
        if (!el)
            return null;

        const r =
            el.getBoundingClientRect();

        return {
            tag:
                el.tagName,

            id:
                el.id || null,

            role:
                el.getAttribute('role'),

            ariaLabel:
                el.getAttribute(
                    'aria-label'
                ),

            dataTestid:
                el.getAttribute(
                    'data-testid'
                ),

            tabindex:
                el.getAttribute(
                    'tabindex'
                ),

            class:
                trimText(
                    el.className || '',
                    300
                ),

            text:
                trimText(
                    el.innerText ||
                    el.textContent ||
                    '',
                    500
                ),

            rect: {
                x:
                    Math.round(r.x),
                y:
                    Math.round(r.y),
                width:
                    Math.round(r.width),
                height:
                    Math.round(r.height),
            },
        };
    }

    function leafAudit(row) {
        if (!row)
            return [];

        return [
            ...row.querySelectorAll('*'),
        ]
            .filter(el =>
                visible(el) &&
                el.children.length === 0
            )
            .slice(0, 80)
            .map(el => {
                let before = '';
                let after = '';

                try {
                    before =
                        getComputedStyle(
                            el,
                            '::before'
                        ).content;

                    after =
                        getComputedStyle(
                            el,
                            '::after'
                        ).content;
                } catch {}

                return {
                    ...elementInfo(el),

                    before:
                        trimText(
                            before,
                            100
                        ),

                    after:
                        trimText(
                            after,
                            100
                        ),
                };
            });
    }

    function snapshot() {
        const dialog =
            findDialog();

        if (!dialog) {
            return {
                at: now(),
                dialogFound: false,
            };
        }

        const result = {
            at: now(),
            dialogFound: true,

            dialog:
                elementInfo(dialog),

            dialogInnerText:
                trimText(
                    dialog.innerText,
                    12000
                ),

            rows: {},
        };

        for (const label of TARGETS) {
            const labelEl =
                exactTextElement(
                    dialog,
                    label
                );

            const row =
                findRow(
                    dialog,
                    labelEl,
                    label
                );

            result.rows[label] = {
                labelElement:
                    elementInfo(
                        labelEl
                    ),

                row:
                    elementInfo(row),

                textContent:
                    row
                        ? trimText(
                            row.textContent,
                            3000
                        )
                        : null,

                innerText:
                    row
                        ? trimText(
                            row.innerText,
                            3000
                        )
                        : null,

                outerHTML:
                    row
                        ? trimText(
                            row.outerHTML,
                            12000
                        )
                        : null,

                leaves:
                    leafAudit(row),
            };
        }

        return result;
    }

    // =========================================================
    // REAL USER EVENT AUDIT
    // =========================================================

    function describePath(event) {
        try {
            return event
                .composedPath()
                .filter(
                    el =>
                        el instanceof
                        Element
                )
                .slice(0, 8)
                .map(elementInfo);
        } catch {
            return [];
        }
    }

    function eventInsideShortcutDialog(
        event
    ) {
        const dialog =
            findDialog();

        return (
            dialog &&
            event.target instanceof Node &&
            dialog.contains(
                event.target
            )
        );
    }

    function recordKey(event) {
        if (
            !state.armed ||
            !eventInsideShortcutDialog(
                event
            )
        ) {
            return;
        }

        pushLimited(
            state.events,
            {
                at: now(),
                type:
                    event.type,

                key:
                    event.key,

                code:
                    event.code,

                ctrlKey:
                    event.ctrlKey,

                shiftKey:
                    event.shiftKey,

                altKey:
                    event.altKey,

                metaKey:
                    event.metaKey,

                repeat:
                    event.repeat,

                isTrusted:
                    event.isTrusted,

                defaultPrevented:
                    event.defaultPrevented,

                target:
                    elementInfo(
                        event.target
                    ),

                path:
                    describePath(event),
            }
        );
    }

    function recordPointer(event) {
        if (
            !state.armed ||
            !eventInsideShortcutDialog(
                event
            )
        ) {
            return;
        }

        pushLimited(
            state.events,
            {
                at: now(),
                type:
                    event.type,

                button:
                    event.button,

                isTrusted:
                    event.isTrusted,

                defaultPrevented:
                    event.defaultPrevented,

                target:
                    elementInfo(
                        event.target
                    ),

                path:
                    describePath(event),
            }
        );
    }

    window.addEventListener(
        'keydown',
        recordKey,
        true
    );

    window.addEventListener(
        'keyup',
        recordKey,
        true
    );

    window.addEventListener(
        'pointerdown',
        recordPointer,
        true
    );

    window.addEventListener(
        'click',
        recordPointer,
        true
    );

    // =========================================================
    // STORAGE KEY SNAPSHOT
    // Values are deliberately NOT dumped here.
    // =========================================================

    function storageKeySnapshot() {
        const result = {
            localStorage: [],
            sessionStorage: [],
        };

        try {
            for (
                let i = 0;
                i < localStorage.length;
                i++
            ) {
                result.localStorage.push(
                    localStorage.key(i)
                );
            }
        } catch {}

        try {
            for (
                let i = 0;
                i < sessionStorage.length;
                i++
            ) {
                result.sessionStorage.push(
                    sessionStorage.key(i)
                );
            }
        } catch {}

        return result;
    }

    // =========================================================
    // REPORT / COPY
    // =========================================================

    function report() {
        return {
            audit:
                'YESKO ChatGPT Shortcut Deep Audit',

            version:
                VERSION,

            page: {
                origin:
                    location.origin,

                pathname:
                    location.pathname,

                userAgent:
                    navigator.userAgent,

                language:
                    navigator.language,
            },

            startedAt:
                state.startedAt,

            stoppedAt:
                state.stoppedAt,

            before:
                state.before,

            after:
                state.after,

            network:
                state.network,

            storage:
                state.storage,

            indexedDB:
                state.indexedDB,

            broadcasts:
                state.broadcasts,

            events:
                state.events,

            errors:
                state.errors,
        };
    }

    function fallbackCopy(text) {
        const textarea =
            document.createElement(
                'textarea'
            );

        textarea.value = text;

        Object.assign(
            textarea.style,
            {
                position: 'fixed',
                left: '-99999px',
                top: '0',
            }
        );

        document.body.appendChild(
            textarea
        );

        textarea.select();

        let ok = false;

        try {
            ok =
                document.execCommand(
                    'copy'
                );
        } catch {}

        textarea.remove();

        return ok;
    }

    async function copyReport(
        button
    ) {
        const data =
            JSON.stringify(
                report(),
                null,
                2
            );

        window.__YESKO_AUDIT_REPORT__ =
            report();

        console.log(
            '[YESKO AUDIT REPORT]',
            window.__YESKO_AUDIT_REPORT__
        );

        let copied = false;

        try {
            await navigator.clipboard
                .writeText(data);

            copied = true;
        } catch {}

        if (!copied)
            copied =
                fallbackCopy(data);

        button.textContent =
            copied
                ? 'COPIED ✓'
                : 'SEE CONSOLE';

        button.style.background =
            copied
                ? '#16a34a'
                : '#b45309';

        button.title =
            copied
                ? 'Paste the report into ChatGPT'
                : 'Console: window.__YESKO_AUDIT_REPORT__';
    }

    // =========================================================
    // AUDIT CONTROL
    // =========================================================

    function resetAudit() {
        state.startedAt =
            now();

        state.stoppedAt =
            null;

        state.network.length = 0;
        state.storage.length = 0;
        state.indexedDB.length = 0;
        state.events.length = 0;
        state.broadcasts.length = 0;
        state.errors.length = 0;

        state.before = {
            dom:
                snapshot(),

            storageKeys:
                storageKeySnapshot(),
        };

        state.after =
            null;
    }

    function startAudit(button) {
        const dialog =
            findDialog();

        if (!dialog) {
            button.remove();
            return;
        }

        resetAudit();

        state.armed = true;

        button.textContent =
            'STOP & COPY';

        button.style.background =
            '#dc2626';

        button.title =
            'Audit armed — make the manual shortcut change now';
    }

    async function stopAudit(
        button
    ) {
        state.after = {
            dom:
                snapshot(),

            storageKeys:
                storageKeySnapshot(),
        };

        state.stoppedAt =
            now();

        state.armed = false;

        await copyReport(
            button
        );
    }

    // =========================================================
    // AUDIT BUTTON — ONLY WHILE KEYBOARD SHORTCUT POPUP IS OPEN
    // =========================================================

    function positionAuditButton(button, dialog) {
        if (
            !button?.isConnected ||
            !dialog?.isConnected
        ) {
            return;
        }

        const rect =
            dialog.getBoundingClientRect();

        /*
          Button is fixed to viewport but positioned
          relative to the REAL Keyboard shortcuts popup.

          Bottom-left inside modal.
        */

        button.style.left =
            `${Math.round(rect.left + 28)}px`;

        button.style.top =
            `${Math.round(rect.bottom - 70)}px`;
    }

    function createAuditButton(dialog) {
        let button =
            document.getElementById(
                AUDIT_BUTTON_ID
            );

        if (button) {
            positionAuditButton(
                button,
                dialog
            );

            return button;
        }

        button =
            document.createElement(
                'button'
            );

        button.id =
            AUDIT_BUTTON_ID;

        button.type =
            'button';

        button.textContent =
            state.armed
                ? 'STOP & COPY'
                : 'YESKO AUDIT';

        button.title =
            state.armed
                ? 'Audit running'
                : 'Start keyboard shortcut audit';

        Object.assign(
            button.style,
            {
                position:
                    'fixed',

                zIndex:
                    '2147483647',

                minWidth:
                    '132px',

                height:
                    '46px',

                padding:
                    '0 16px',

                border:
                    '1px solid rgba(255,255,255,.28)',

                borderRadius:
                    '23px',

                background:
                    state.armed
                        ? '#dc2626'
                        : '#2563eb',

                color:
                    '#fff',

                fontFamily:
                    'system-ui, sans-serif',

                fontSize:
                    '13px',

                fontWeight:
                    '700',

                cursor:
                    'pointer',

                boxShadow:
                    '0 6px 24px rgba(0,0,0,.35)',

                userSelect:
                    'none'
            }
        );

        button.addEventListener(
            'click',
            async event => {
                event.preventDefault();
                event.stopPropagation();

                const currentDialog =
                    findDialog();

                if (!currentDialog) {
                    button.remove();
                    return;
                }

                if (!state.armed) {
                    startAudit(
                        button
                    );
                } else {
                    await stopAudit(
                        button
                    );
                }
            }
        );

        document.body.appendChild(
            button
        );

        positionAuditButton(
            button,
            dialog
        );

        return button;
    }

    // =========================================================
    // SYNC BUTTON WITH POPUP STATE
    // =========================================================

    function syncAuditButton() {
        const dialog =
            findDialog();

        const button =
            document.getElementById(
                AUDIT_BUTTON_ID
            );

        // Keyboard shortcuts popup CLOSED.
        if (!dialog) {
            if (button) {
                button.remove();
            }

            return;
        }

        // Keyboard shortcuts popup OPEN.
        const currentButton =
            button ||
            createAuditButton(
                dialog
            );

        positionAuditButton(
            currentButton,
            dialog
        );
    }

    // =========================================================
    // WATCH CHATGPT FOR POPUP OPEN / CLOSE
    // =========================================================

    let syncScheduled = false;

    function scheduleAuditSync() {
        if (syncScheduled)
            return;

        syncScheduled = true;

        requestAnimationFrame(() => {
            syncScheduled = false;

            syncAuditButton();
        });
    }

    const auditObserver =
        new MutationObserver(
            scheduleAuditSync
        );

    function boot() {
        if (!document.body) {
            const bootObserver =
                new MutationObserver(() => {
                    if (!document.body)
                        return;

                    bootObserver.disconnect();

                    boot();
                });

            bootObserver.observe(
                document.documentElement,
                {
                    childList: true,
                    subtree: true
                }
            );

            return;
        }

        auditObserver.observe(
            document.body,
            {
                childList: true,
                subtree: true
            }
        );

        window.addEventListener(
            'resize',
            scheduleAuditSync,
            {
                passive: true
            }
        );

        /*
          Backup positioning pass for popup animation,
          browser zoom, and layout movement.
        */
        const positionTimer =
            setInterval(() => {
                const dialog =
                    findDialog();

                const button =
                    document.getElementById(
                        AUDIT_BUTTON_ID
                    );

                if (
                    dialog &&
                    button
                ) {
                    positionAuditButton(
                        button,
                        dialog
                    );
                }

                if (
                    !dialog &&
                    button
                ) {
                    button.remove();
                }
            }, 400);

        window.addEventListener(
            'pagehide',
            () => {
                clearInterval(
                    positionTimer
                );
            },
            {
                once: true
            }
        );

        scheduleAuditSync();
    }

    boot();

})();
