// ==UserScript==
// @name         YESKO ChatGPT Shortcut Deep Audit
// @namespace    yesko
// @version      2.0.0
// @description  Robust audit for ChatGPT keyboard-shortcut persistence. The button exists only while the Keyboard shortcuts popup is open.
// @match        https://chatgpt.com/*
// @match        https://www.chatgpt.com/*
// @match        https://chat.openai.com/*
// @grant        none
// @inject-into  auto
// @run-at       document-end
// @noframes
// ==/UserScript==

(() => {
    'use strict';

    // =========================================================
    // CONFIG
    // =========================================================

    const VERSION = '2.0.0';
    const BUTTON_ID = 'yesko-shortcut-audit-v2';
    const MAX_ITEMS = 300;
    const MAX_TEXT = 12000;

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

        events: [],
        network: [],
        resources: [],
        storage: [],
        indexedDB: [],
        broadcasts: [],
        errors: [],

        hooksInstalled: false,
        performanceObserver: null,
    };

    // =========================================================
    // GENERIC HELPERS
    // =========================================================

    const sleep = (ms) => new Promise(resolve => setTimeout(resolve, ms));

    function now() {
        return new Date().toISOString();
    }

    function pushLimited(array, item) {
        if (array.length < MAX_ITEMS) array.push(item);
    }

    function trimText(value, max = MAX_TEXT) {
        const text = String(value ?? '');
        if (text.length <= max) return text;
        return `${text.slice(0, max)}…[TRUNCATED ${text.length - max}]`;
    }

    function safeError(area, error) {
        pushLimited(state.errors, {
            at: now(),
            area,
            message: String(error?.stack || error?.message || error),
        });
    }

    function safeRun(area, fn, fallback = undefined) {
        try {
            return fn();
        } catch (error) {
            safeError(area, error);
            return fallback;
        }
    }

    function isVisible(el) {
        if (!(el instanceof Element) || !el.isConnected) return false;

        const rect = el.getBoundingClientRect();
        if (rect.width <= 0 || rect.height <= 0) return false;

        const style = getComputedStyle(el);
        return (
            style.display !== 'none' &&
            style.visibility !== 'hidden' &&
            style.opacity !== '0'
        );
    }

    // =========================================================
    // PRIVACY / REDACTION
    // =========================================================

    const SECRET_KEY_RE =
        /(authorization|cookie|token|secret|password|passwd|csrf|session[_-]?id|device[_-]?id|account[_-]?id|user[_-]?id|email)/i;

    const SECRET_HEADER_RE =
        /(authorization|cookie|set-cookie|token|csrf|session|device)/i;

    function sanitizeString(value) {
        return trimText(String(value ?? ''))
            .replace(/\bBearer\s+[A-Za-z0-9._~+/=-]+/gi, 'Bearer [REDACTED]')
            .replace(
                /\beyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\b/g,
                '[JWT REDACTED]'
            );
    }

    function sanitize(value, depth = 0, seen = new WeakSet()) {
        if (depth > 6) return '[MAX DEPTH]';

        if (
            value === null ||
            value === undefined ||
            typeof value === 'boolean' ||
            typeof value === 'number'
        ) {
            return value;
        }

        if (typeof value === 'string') return sanitizeString(value);

        if (typeof value === 'function' || typeof value === 'symbol') {
            return `[${typeof value}]`;
        }

        if (typeof Blob !== 'undefined' && value instanceof Blob) {
            return {
                kind: 'Blob',
                type: value.type,
                size: value.size,
            };
        }

        if (typeof FormData !== 'undefined' && value instanceof FormData) {
            const out = {};
            for (const [key, val] of value.entries()) {
                out[key] = SECRET_KEY_RE.test(key)
                    ? '[REDACTED]'
                    : sanitize(val, depth + 1, seen);
            }
            return out;
        }

        if (
            typeof URLSearchParams !== 'undefined' &&
            value instanceof URLSearchParams
        ) {
            const out = {};
            for (const [key, val] of value.entries()) {
                out[key] = SECRET_KEY_RE.test(key)
                    ? '[REDACTED]'
                    : sanitizeString(val);
            }
            return out;
        }

        if (typeof value === 'object') {
            if (seen.has(value)) return '[CIRCULAR]';
            seen.add(value);

            if (Array.isArray(value)) {
                return value
                    .slice(0, 100)
                    .map(item => sanitize(item, depth + 1, seen));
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
        if (body == null) return null;

        if (
            (typeof FormData !== 'undefined' && body instanceof FormData) ||
            (typeof URLSearchParams !== 'undefined' &&
                body instanceof URLSearchParams) ||
            (typeof Blob !== 'undefined' && body instanceof Blob)
        ) {
            return sanitize(body);
        }

        if (typeof body !== 'string') return sanitize(body);

        const text = body.trim();
        if (!text) return '';

        try {
            return sanitize(JSON.parse(text));
        } catch {}

        return sanitizeString(text);
    }

    function safeURL(input) {
        try {
            const source =
                typeof Request !== 'undefined' && input instanceof Request
                    ? input.url
                    : String(input);

            const url = new URL(source, location.href);

            for (const [key] of [...url.searchParams]) {
                if (SECRET_KEY_RE.test(key)) {
                    url.searchParams.set(key, '[REDACTED]');
                }
            }

            return `${url.pathname}${url.search || ''}`;
        } catch {
            return sanitizeString(input);
        }
    }

    function safeHeaders(input) {
        const result = {};

        safeRun('safeHeaders', () => {
            const headers = new Headers(input || {});
            headers.forEach((value, key) => {
                result[key] = SECRET_HEADER_RE.test(key)
                    ? '[REDACTED]'
                    : sanitizeString(value);
            });
        });

        return result;
    }

    // =========================================================
    // KEYBOARD SHORTCUT POPUP DETECTION
    // =========================================================

    function textOf(el) {
        return String(el?.innerText || el?.textContent || '');
    }

    function exactTextNodes(text) {
        return [...document.querySelectorAll('h1,h2,h3,h4,h5,div,span,p')]
            .filter(el => isVisible(el) && el.textContent?.trim() === text)
            .sort((a, b) => {
                const ar = a.getBoundingClientRect();
                const br = b.getBoundingClientRect();
                return ar.width * ar.height - br.width * br.height;
            });
    }

    function shortcutSurfaceScore(el) {
        if (!isVisible(el)) return -Infinity;

        const rect = el.getBoundingClientRect();
        const text = textOf(el);

        let score = 0;

        if (text.includes('Keyboard shortcuts')) score += 50;
        if (text.includes('Restore defaults')) score += 20;

        let targetCount = 0;
        for (const target of TARGETS) {
            if (text.includes(target)) targetCount += 1;
        }
        score += targetCount * 12;

        // Popup-like geometry.
        if (rect.width >= 450 && rect.width <= Math.max(1300, innerWidth * 0.9)) {
            score += 5;
        }
        if (rect.height >= 300 && rect.height <= Math.max(1100, innerHeight * 0.95)) {
            score += 5;
        }

        // Penalize whole-page containers.
        const viewportArea = Math.max(1, innerWidth * innerHeight);
        const areaRatio = (rect.width * rect.height) / viewportArea;

        if (areaRatio > 0.9) score -= 100;
        else if (areaRatio > 0.75) score -= 30;

        return score;
    }

    function findShortcutPopup() {
        const candidates = new Set();

        // Accessible modal/dialog containers.
        for (const el of document.querySelectorAll(
            '[role="dialog"], [aria-modal="true"], dialog'
        )) {
            if (isVisible(el)) candidates.add(el);
        }

        // Heading-driven fallback. This is intentionally independent
        // of role/dialog markup because ChatGPT changes its wrappers often.
        const headings = exactTextNodes('Keyboard shortcuts');

        for (const heading of headings) {
            let node = heading;

            for (let depth = 0; node && depth < 12; depth++) {
                if (
                    node !== document.body &&
                    node !== document.documentElement &&
                    isVisible(node)
                ) {
                    candidates.add(node);
                }
                node = node.parentElement;
            }
        }

        const ranked = [...candidates]
            .map(el => ({
                el,
                score: shortcutSurfaceScore(el),
                rect: el.getBoundingClientRect(),
            }))
            .filter(item => {
                const text = textOf(item.el);
                const hasHeading = text.includes('Keyboard shortcuts');

                let targetCount = 0;
                for (const target of TARGETS) {
                    if (text.includes(target)) targetCount++;
                }

                // We do NOT require "Restore defaults".
                // Heading + at least one known shortcut is sufficient.
                return hasHeading && targetCount >= 1 && item.score > 0;
            })
            .sort((a, b) => {
                if (b.score !== a.score) return b.score - a.score;

                const areaA = a.rect.width * a.rect.height;
                const areaB = b.rect.width * b.rect.height;
                return areaA - areaB;
            });

        return ranked[0]?.el || null;
    }

    function findScroller(popup) {
        if (!popup) return null;

        const candidates = [popup, ...popup.querySelectorAll('*')]
            .filter(el => {
                if (!isVisible(el)) return false;
                if (el.scrollHeight <= el.clientHeight + 20) return false;

                const style = getComputedStyle(el);
                return (
                    style.overflowY === 'auto' ||
                    style.overflowY === 'scroll'
                );
            })
            .sort((a, b) => {
                const aOverflow = a.scrollHeight - a.clientHeight;
                const bOverflow = b.scrollHeight - b.clientHeight;
                return bOverflow - aOverflow;
            });

        return candidates[0] || popup;
    }

    function findExactLabel(root, label) {
        if (!root) return null;

        const matches = [...root.querySelectorAll('*')]
            .filter(el => isVisible(el) && el.textContent?.trim() === label)
            .sort((a, b) => {
                const ar = a.getBoundingClientRect();
                const br = b.getBoundingClientRect();
                return ar.width * ar.height - br.width * br.height;
            });

        return matches[0] || null;
    }

    function findRow(popup, labelEl, label) {
        if (!popup || !labelEl) return null;

        const popupRect = popup.getBoundingClientRect();
        let node = labelEl;

        while (node && node !== popup) {
            const rect = node.getBoundingClientRect();
            const text = textOf(node);

            if (
                text.includes(label) &&
                rect.width >= popupRect.width * 0.55 &&
                rect.height >= 35 &&
                rect.height <= 150
            ) {
                return node;
            }

            node = node.parentElement;
        }

        return labelEl.parentElement;
    }

    async function locateRow(popup, label) {
        const scroller = findScroller(popup);

        let labelEl = findExactLabel(popup, label);
        if (labelEl) return findRow(popup, labelEl, label);

        if (!scroller) return null;

        const original = scroller.scrollTop;
        const max = Math.max(0, scroller.scrollHeight - scroller.clientHeight);
        const step = Math.max(100, Math.floor(scroller.clientHeight * 0.45));

        for (let y = 0; y <= max; y += step) {
            scroller.scrollTop = Math.min(y, max);
            await sleep(60);

            labelEl = findExactLabel(popup, label);
            if (labelEl) {
                const row = findRow(popup, labelEl, label);
                if (row) return row;
            }
        }

        scroller.scrollTop = max;
        await sleep(60);

        labelEl = findExactLabel(popup, label);

        if (!labelEl) {
            scroller.scrollTop = original;
            return null;
        }

        return findRow(popup, labelEl, label);
    }

    // =========================================================
    // DOM SNAPSHOT
    // =========================================================

    function elementInfo(el) {
        if (!el) return null;

        const rect = el.getBoundingClientRect();

        return {
            tag: el.tagName,
            id: el.id || null,
            role: el.getAttribute('role'),
            ariaLabel: el.getAttribute('aria-label'),
            ariaModal: el.getAttribute('aria-modal'),
            dataTestid: el.getAttribute('data-testid'),
            tabindex: el.getAttribute('tabindex'),
            className: trimText(
                typeof el.className === 'string' ? el.className : '',
                500
            ),
            text: trimText(textOf(el), 1200),
            rect: {
                x: Math.round(rect.x),
                y: Math.round(rect.y),
                width: Math.round(rect.width),
                height: Math.round(rect.height),
            },
        };
    }

    function leafInfo(root) {
        if (!root) return [];

        return [...root.querySelectorAll('*')]
            .filter(el => isVisible(el) && el.children.length === 0)
            .slice(0, 120)
            .map(el => {
                let before = '';
                let after = '';

                safeRun('pseudo-style', () => {
                    before = getComputedStyle(el, '::before').content || '';
                    after = getComputedStyle(el, '::after').content || '';
                });

                return {
                    ...elementInfo(el),
                    before: trimText(before, 120),
                    after: trimText(after, 120),
                };
            });
    }

    async function popupSnapshot() {
        const popup = findShortcutPopup();

        if (!popup) {
            return {
                at: now(),
                popupFound: false,
                headingCount: exactTextNodes('Keyboard shortcuts').length,
            };
        }

        const scroller = findScroller(popup);
        const originalScroll = scroller?.scrollTop ?? 0;

        const result = {
            at: now(),
            popupFound: true,
            popup: elementInfo(popup),
            popupInnerText: trimText(textOf(popup), 20000),
            scroller: elementInfo(scroller),
            rows: {},
        };

        for (const label of TARGETS) {
            const row = await locateRow(popup, label);

            result.rows[label] = {
                row: elementInfo(row),
                innerText: row ? trimText(row.innerText || '', 4000) : null,
                textContent: row ? trimText(row.textContent || '', 4000) : null,
                outerHTML: row ? trimText(row.outerHTML || '', 16000) : null,
                leaves: row ? leafInfo(row) : [],
            };
        }

        if (scroller) scroller.scrollTop = originalScroll;

        return result;
    }

    // =========================================================
    // REAL USER INPUT CAPTURE
    // =========================================================

    function eventIsInsidePopup(event) {
        const popup = findShortcutPopup();
        return (
            popup &&
            event.target instanceof Node &&
            popup.contains(event.target)
        );
    }

    function eventTargetInfo(event) {
        return elementInfo(
            event.target instanceof Element ? event.target : null
        );
    }

    function eventPathInfo(event) {
        return safeRun(
            'eventPathInfo',
            () =>
                event
                    .composedPath()
                    .filter(node => node instanceof Element)
                    .slice(0, 10)
                    .map(elementInfo),
            []
        );
    }

    function recordKeyboardEvent(event) {
        if (!state.armed || !eventIsInsidePopup(event)) return;

        pushLimited(state.events, {
            at: now(),
            family: 'keyboard',
            type: event.type,
            key: event.key,
            code: event.code,
            ctrlKey: event.ctrlKey,
            shiftKey: event.shiftKey,
            altKey: event.altKey,
            metaKey: event.metaKey,
            repeat: event.repeat,
            isTrusted: event.isTrusted,
            defaultPrevented: event.defaultPrevented,
            target: eventTargetInfo(event),
            path: eventPathInfo(event),
        });
    }

    function recordPointerEvent(event) {
        if (!state.armed || !eventIsInsidePopup(event)) return;

        pushLimited(state.events, {
            at: now(),
            family: 'pointer',
            type: event.type,
            button: event.button,
            isTrusted: event.isTrusted,
            defaultPrevented: event.defaultPrevented,
            target: eventTargetInfo(event),
            path: eventPathInfo(event),
        });
    }

    window.addEventListener('keydown', recordKeyboardEvent, true);
    window.addEventListener('keyup', recordKeyboardEvent, true);
    window.addEventListener('pointerdown', recordPointerEvent, true);
    window.addEventListener('click', recordPointerEvent, true);

    // =========================================================
    // OPTIONAL RUNTIME HOOKS
    //
    // IMPORTANT:
    // These hooks are installed only AFTER the user clicks
    // YESKO AUDIT. A failure here cannot prevent the UI button
    // from appearing.
    // =========================================================

    function installPerformanceObserver() {
        if (state.performanceObserver || typeof PerformanceObserver === 'undefined') {
            return;
        }

        safeRun('PerformanceObserver', () => {
            const observer = new PerformanceObserver(list => {
                if (!state.armed) return;

                for (const entry of list.getEntries()) {
                    pushLimited(state.resources, {
                        at: now(),
                        name: safeURL(entry.name),
                        initiatorType: entry.initiatorType || null,
                        duration: Number(entry.duration || 0),
                        transferSize:
                            typeof entry.transferSize === 'number'
                                ? entry.transferSize
                                : null,
                    });
                }
            });

            observer.observe({
                type: 'resource',
                buffered: false,
            });

            state.performanceObserver = observer;
        });
    }

    function installFetchHook() {
        if (typeof window.fetch !== 'function') return;

        safeRun('installFetchHook', () => {
            const original = window.fetch;
            if (original.__yeskoAuditWrapped) return;

            async function wrappedFetch(...args) {
                let entry = null;

                if (state.armed) {
                    const [input, init = {}] = args;

                    let method = 'GET';

                    safeRun('fetch-method', () => {
                        method = String(
                            init.method ||
                                (typeof Request !== 'undefined' &&
                                input instanceof Request
                                    ? input.method
                                    : 'GET')
                        ).toUpperCase();
                    });

                    entry = {
                        at: now(),
                        transport: 'fetch',
                        method,
                        url: safeURL(input),
                        headers: safeHeaders(
                            init.headers ||
                                (typeof Request !== 'undefined' &&
                                input instanceof Request
                                    ? input.headers
                                    : undefined)
                        ),
                        body:
                            init.body !== undefined
                                ? parseBody(init.body)
                                : null,
                        status: null,
                    };

                    pushLimited(state.network, entry);
                }

                try {
                    const response = await original.apply(this, args);

                    if (entry) {
                        entry.status = response.status;
                    }

                    return response;
                } catch (error) {
                    if (entry) entry.error = String(error);
                    throw error;
                }
            }

            Object.defineProperty(wrappedFetch, '__yeskoAuditWrapped', {
                value: true,
            });

            window.fetch = wrappedFetch;
        });
    }

    function installXHRHook() {
        if (typeof XMLHttpRequest === 'undefined') return;

        safeRun('installXHRHook', () => {
            const proto = XMLHttpRequest.prototype;

            if (proto.open.__yeskoAuditWrapped) return;

            const originalOpen = proto.open;
            const originalSend = proto.send;
            const originalSetHeader = proto.setRequestHeader;

            function wrappedOpen(method, url, ...rest) {
                this.__yeskoAuditMeta = {
                    method: String(method || 'GET').toUpperCase(),
                    url: safeURL(url),
                    headers: {},
                };

                return originalOpen.call(this, method, url, ...rest);
            }

            function wrappedSetHeader(name, value) {
                const meta = this.__yeskoAuditMeta;

                if (meta) {
                    meta.headers[name] = SECRET_HEADER_RE.test(name)
                        ? '[REDACTED]'
                        : sanitizeString(value);
                }

                return originalSetHeader.call(this, name, value);
            }

            function wrappedSend(body) {
                const meta = this.__yeskoAuditMeta;

                if (state.armed && meta) {
                    const entry = {
                        at: now(),
                        transport: 'xhr',
                        method: meta.method,
                        url: meta.url,
                        headers: meta.headers,
                        body: parseBody(body),
                        status: null,
                    };

                    pushLimited(state.network, entry);

                    this.addEventListener(
                        'loadend',
                        () => {
                            entry.status = this.status;
                        },
                        { once: true }
                    );
                }

                return originalSend.call(this, body);
            }

            Object.defineProperty(wrappedOpen, '__yeskoAuditWrapped', {
                value: true,
            });

            proto.open = wrappedOpen;
            proto.send = wrappedSend;
            proto.setRequestHeader = wrappedSetHeader;
        });
    }

    function installStorageHook() {
        if (typeof Storage === 'undefined') return;

        safeRun('installStorageHook', () => {
            const proto = Storage.prototype;

            if (proto.setItem.__yeskoAuditWrapped) return;

            const originalSet = proto.setItem;
            const originalRemove = proto.removeItem;
            const originalClear = proto.clear;

            function storageName(area) {
                try {
                    if (area === localStorage) return 'localStorage';
                    if (area === sessionStorage) return 'sessionStorage';
                } catch {}
                return 'Storage';
            }

            function wrappedSetItem(key, value) {
                if (state.armed) {
                    pushLimited(state.storage, {
                        at: now(),
                        operation: 'setItem',
                        area: storageName(this),
                        key: sanitizeString(key),
                        value: SECRET_KEY_RE.test(String(key))
                            ? '[REDACTED]'
                            : parseBody(value),
                    });
                }

                return originalSet.call(this, key, value);
            }

            function wrappedRemoveItem(key) {
                if (state.armed) {
                    pushLimited(state.storage, {
                        at: now(),
                        operation: 'removeItem',
                        area: storageName(this),
                        key: sanitizeString(key),
                    });
                }

                return originalRemove.call(this, key);
            }

            function wrappedClear() {
                if (state.armed) {
                    pushLimited(state.storage, {
                        at: now(),
                        operation: 'clear',
                        area: storageName(this),
                    });
                }

                return originalClear.call(this);
            }

            Object.defineProperty(wrappedSetItem, '__yeskoAuditWrapped', {
                value: true,
            });

            proto.setItem = wrappedSetItem;
            proto.removeItem = wrappedRemoveItem;
            proto.clear = wrappedClear;
        });
    }

    function installIndexedDBHook() {
        if (typeof IDBObjectStore === 'undefined') return;

        for (const operation of ['add', 'put', 'delete', 'clear']) {
            safeRun(`installIndexedDBHook:${operation}`, () => {
                const proto = IDBObjectStore.prototype;
                const original = proto[operation];

                if (
                    typeof original !== 'function' ||
                    original.__yeskoAuditWrapped
                ) {
                    return;
                }

                function wrappedOperation(...args) {
                    if (state.armed) {
                        pushLimited(state.indexedDB, {
                            at: now(),
                            operation,
                            store: String(this.name || ''),
                            args: sanitize(args),
                        });
                    }

                    return original.apply(this, args);
                }

                Object.defineProperty(wrappedOperation, '__yeskoAuditWrapped', {
                    value: true,
                });

                proto[operation] = wrappedOperation;
            });
        }
    }

    function installBroadcastHook() {
        if (
            typeof BroadcastChannel === 'undefined' ||
            typeof BroadcastChannel.prototype.postMessage !== 'function'
        ) {
            return;
        }

        safeRun('installBroadcastHook', () => {
            const proto = BroadcastChannel.prototype;
            const original = proto.postMessage;

            if (original.__yeskoAuditWrapped) return;

            function wrappedPostMessage(message) {
                if (state.armed) {
                    pushLimited(state.broadcasts, {
                        at: now(),
                        channel: this.name,
                        message: sanitize(message),
                    });
                }

                return original.call(this, message);
            }

            Object.defineProperty(wrappedPostMessage, '__yeskoAuditWrapped', {
                value: true,
            });

            proto.postMessage = wrappedPostMessage;
        });
    }

    function installRuntimeHooks() {
        if (state.hooksInstalled) return;

        // Every hook is isolated. One failure does NOT stop the rest.
        installPerformanceObserver();
        installFetchHook();
        installXHRHook();
        installStorageHook();
        installIndexedDBHook();
        installBroadcastHook();

        state.hooksInstalled = true;
    }

    // =========================================================
    // STORAGE KEY SNAPSHOT
    // =========================================================

    function storageKeySnapshot() {
        const result = {
            localStorage: [],
            sessionStorage: [],
        };

        safeRun('localStorage-keys', () => {
            for (let i = 0; i < localStorage.length; i++) {
                result.localStorage.push(localStorage.key(i));
            }
        });

        safeRun('sessionStorage-keys', () => {
            for (let i = 0; i < sessionStorage.length; i++) {
                result.sessionStorage.push(sessionStorage.key(i));
            }
        });

        return result;
    }

    // =========================================================
    // REPORT
    // =========================================================

    function buildReport() {
        return {
            audit: 'YESKO ChatGPT Shortcut Deep Audit',
            version: VERSION,

            page: {
                origin: location.origin,
                pathname: location.pathname,
                userAgent: navigator.userAgent,
                language: navigator.language,
            },

            startedAt: state.startedAt,
            stoppedAt: state.stoppedAt,

            before: state.before,
            after: state.after,

            events: state.events,
            network: state.network,
            resources: state.resources,
            storage: state.storage,
            indexedDB: state.indexedDB,
            broadcasts: state.broadcasts,
            errors: state.errors,

            note:
                'If network/storage arrays are empty but trusted input events and DOM snapshots exist, the userscript likely ran in an isolated/content context or ChatGPT persisted the setting through a mechanism not captured by these hooks.',
        };
    }

    function fallbackCopy(text) {
        const textarea = document.createElement('textarea');

        textarea.value = text;

        Object.assign(textarea.style, {
            position: 'fixed',
            left: '-100000px',
            top: '0',
            opacity: '0',
        });

        document.body.appendChild(textarea);
        textarea.focus();
        textarea.select();

        let ok = false;

        try {
            ok = document.execCommand('copy');
        } catch {}

        textarea.remove();
        return ok;
    }

    async function copyReport(button) {
        const report = buildReport();
        const json = JSON.stringify(report, null, 2);

        // Useful console fallback.
        window.__YESKO_AUDIT_REPORT__ = report;
        console.log('[YESKO AUDIT REPORT]', report);

        let copied = false;

        try {
            await navigator.clipboard.writeText(json);
            copied = true;
        } catch {}

        if (!copied) copied = fallbackCopy(json);

        if (copied) {
            setButtonVisual(button, 'copied');
        } else {
            setButtonVisual(button, 'console');
        }
    }

    // =========================================================
    // AUDIT CONTROL
    // =========================================================

    function resetCapturedData() {
        state.events.length = 0;
        state.network.length = 0;
        state.resources.length = 0;
        state.storage.length = 0;
        state.indexedDB.length = 0;
        state.broadcasts.length = 0;
        state.errors.length = 0;
    }

    async function startAudit(button) {
        const popup = findShortcutPopup();

        if (!popup) {
            button.remove();
            return;
        }

        resetCapturedData();

        state.startedAt = now();
        state.stoppedAt = null;
        state.before = {
            dom: await popupSnapshot(),
            storageKeys: storageKeySnapshot(),
        };
        state.after = null;

        // Install hooks only now, after the UI is already proven alive.
        installRuntimeHooks();

        state.armed = true;

        setButtonVisual(button, 'armed');
    }

    async function stopAudit(button) {
        state.after = {
            dom: await popupSnapshot(),
            storageKeys: storageKeySnapshot(),
        };

        state.stoppedAt = now();
        state.armed = false;

        await copyReport(button);
    }

    // =========================================================
    // BUTTON UI
    // =========================================================

    function setButtonVisual(button, mode) {
        if (!button) return;

        const visual = {
            idle: {
                text: 'YESKO AUDIT',
                bg: '#2563eb',
                title: 'Start shortcut audit',
            },
            armed: {
                text: 'STOP & COPY',
                bg: '#dc2626',
                title: 'Audit running. Make the manual shortcut change, then click here.',
            },
            copied: {
                text: 'COPIED ✓',
                bg: '#16a34a',
                title: 'Audit report copied to clipboard',
            },
            console: {
                text: 'SEE CONSOLE',
                bg: '#b45309',
                title: 'Clipboard failed. Use window.__YESKO_AUDIT_REPORT__ in DevTools.',
            },
        }[mode];

        button.textContent = visual.text;
        button.style.background = visual.bg;
        button.title = visual.title;
    }

    function positionButton(button, popup) {
        if (!button?.isConnected || !popup?.isConnected) return;

        const rect = popup.getBoundingClientRect();

        // Bottom-left INSIDE the popup, matching the requested green area.
        const left = Math.max(8, rect.left + 28);
        const top = Math.max(8, rect.bottom - 70);

        button.style.left = `${Math.round(left)}px`;
        button.style.top = `${Math.round(top)}px`;
    }

    function createButton(popup) {
        let button = document.getElementById(BUTTON_ID);

        if (button) {
            positionButton(button, popup);
            return button;
        }

        button = document.createElement('button');
        button.id = BUTTON_ID;
        button.type = 'button';

        Object.assign(button.style, {
            position: 'fixed',
            zIndex: '2147483647',
            minWidth: '132px',
            height: '46px',
            padding: '0 16px',
            border: '1px solid rgba(255,255,255,.28)',
            borderRadius: '23px',
            color: '#fff',
            fontFamily: 'system-ui, sans-serif',
            fontSize: '13px',
            fontWeight: '700',
            cursor: 'pointer',
            boxShadow: '0 6px 24px rgba(0,0,0,.35)',
            userSelect: 'none',
            pointerEvents: 'auto',
        });

        setButtonVisual(button, state.armed ? 'armed' : 'idle');

        button.addEventListener('click', async event => {
            event.preventDefault();
            event.stopPropagation();

            const currentPopup = findShortcutPopup();

            if (!currentPopup) {
                button.remove();
                return;
            }

            button.disabled = true;

            try {
                if (!state.armed) {
                    await startAudit(button);
                } else {
                    await stopAudit(button);
                }
            } catch (error) {
                safeError('button-click', error);
                console.error('[YESKO AUDIT]', error);
                button.textContent = 'ERROR';
                button.style.background = '#b91c1c';
                button.title = String(error);
            } finally {
                button.disabled = false;
            }
        });

        document.body.appendChild(button);
        positionButton(button, popup);

        return button;
    }

    function syncButton() {
        const popup = findShortcutPopup();
        const button = document.getElementById(BUTTON_ID);

        // Requirement: no popup -> absolutely no YESKO button.
        if (!popup) {
            if (button) button.remove();
            return;
        }

        const currentButton = button || createButton(popup);

        if (state.armed) {
            setButtonVisual(currentButton, 'armed');
        }

        positionButton(currentButton, popup);
    }

    // =========================================================
    // DOM WATCHER
    // =========================================================

    let syncPending = false;

    function scheduleSync() {
        if (syncPending) return;

        syncPending = true;

        requestAnimationFrame(() => {
            syncPending = false;

            safeRun('syncButton', syncButton);
        });
    }

    const observer = new MutationObserver(scheduleSync);

    observer.observe(document.documentElement, {
        childList: true,
        subtree: true,
        characterData: true,
    });

    window.addEventListener('resize', scheduleSync, { passive: true });
    window.addEventListener('scroll', scheduleSync, true);

    // Popup animations or portal movement can happen without useful mutations.
    const timer = setInterval(scheduleSync, 500);

    window.addEventListener(
        'pagehide',
        () => {
            clearInterval(timer);

            if (state.performanceObserver) {
                safeRun('disconnect-performance-observer', () => {
                    state.performanceObserver.disconnect();
                });
            }
        },
        { once: true }
    );

    // Initial pass.
    scheduleSync();

    console.info(
        `[YESKO AUDIT ${VERSION}] loaded. The button will appear only inside the Keyboard shortcuts popup.`
    );
})();
