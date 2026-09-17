// ==UserScript==
// @name         YESKO ChatGPT Shortcut Audit v3
// @namespace    yesko
// @version      3.0.0
// @description  Deterministic content-context shortcut popup audit. Button exists only while ChatGPT Keyboard shortcuts popup is visible.
// @match        https://chatgpt.com/*
// @match        https://www.chatgpt.com/*
// @match        https://chat.openai.com/*
// @grant        GM_info
// @inject-into  content
// @run-at       document-idle
// @noframes
// ==/UserScript==

(() => {
    'use strict';

    const VERSION = '3.0.0';
    const BUTTON_ID = 'yesko-shortcut-audit-v3';
    const TARGETS = [
        'Toggle sidebar',
        'Set custom instructions',
        'Copy last code block',
        'Delete chat',
    ];

    const state = {
        running: false,
        startedAt: null,
        stoppedAt: null,
        before: null,
        after: null,
        events: [],
        resourcesBefore: new Set(),
        resourcesAfter: [],
        errors: [],
    };

    const MAX_EVENTS = 300;
    const MAX_TEXT = 16000;

    // ---------------------------------------------------------
    // helpers
    // ---------------------------------------------------------

    const now = () => new Date().toISOString();

    function text(el) {
        return String(el?.innerText || el?.textContent || '').trim();
    }

    function clip(value, max = MAX_TEXT) {
        const s = String(value ?? '');
        return s.length <= max ? s : `${s.slice(0, max)}…[TRUNCATED]`;
    }

    function visible(el) {
        if (!(el instanceof Element) || !el.isConnected) return false;

        const r = el.getBoundingClientRect();
        if (r.width <= 0 || r.height <= 0) return false;

        const s = getComputedStyle(el);
        return (
            s.display !== 'none' &&
            s.visibility !== 'hidden' &&
            Number(s.opacity || 1) !== 0
        );
    }

    function pushError(area, error) {
        if (state.errors.length >= 100) return;
        state.errors.push({
            at: now(),
            area,
            error: String(error?.stack || error?.message || error),
        });
    }

    function safe(area, fn, fallback = null) {
        try {
            return fn();
        } catch (error) {
            pushError(area, error);
            return fallback;
        }
    }

    // ---------------------------------------------------------
    // robust exact visible-text lookup
    //
    // This deliberately does NOT assume h1/div/span structure.
    // It scans text nodes and returns their visible parent element.
    // ---------------------------------------------------------

    function exactVisibleTextElements(wanted) {
        const out = [];
        const root = document.body;
        if (!root) return out;

        const walker = document.createTreeWalker(
            root,
            NodeFilter.SHOW_TEXT,
            {
                acceptNode(node) {
                    const value = node.nodeValue?.trim();
                    if (value !== wanted) return NodeFilter.FILTER_REJECT;

                    const parent = node.parentElement;
                    if (!parent || !visible(parent)) {
                        return NodeFilter.FILTER_REJECT;
                    }

                    return NodeFilter.FILTER_ACCEPT;
                },
            }
        );

        let node;
        while ((node = walker.nextNode())) {
            if (node.parentElement) out.push(node.parentElement);
        }

        // Deduplicate.
        return [...new Set(out)];
    }

    function smallestVisible(elements) {
        return [...elements]
            .filter(visible)
            .sort((a, b) => {
                const ar = a.getBoundingClientRect();
                const br = b.getBoundingClientRect();
                return ar.width * ar.height - br.width * br.height;
            })[0] || null;
    }

    function nearestPopupFromAnchors(titleEl, restoreEl) {
        if (!titleEl) return null;

        let node = titleEl;

        while (
            node &&
            node !== document.body &&
            node !== document.documentElement
        ) {
            if (!visible(node)) {
                node = node.parentElement;
                continue;
            }

            const r = node.getBoundingClientRect();

            const containsRestore =
                !restoreEl || node.contains(restoreEl);

            const t = text(node);

            const hasKnownShortcut =
                TARGETS.some(label => t.includes(label));

            const popupSized =
                r.width >= 450 &&
                r.width <= Math.min(1400, innerWidth * 0.95) &&
                r.height >= 300 &&
                r.height <= innerHeight * 0.98;

            if (
                containsRestore &&
                hasKnownShortcut &&
                popupSized
            ) {
                return node;
            }

            node = node.parentElement;
        }

        return null;
    }

    function findPopup() {
        const titleEl = smallestVisible(
            exactVisibleTextElements('Keyboard shortcuts')
        );

        if (!titleEl) return null;

        const restoreEl = smallestVisible(
            exactVisibleTextElements('Restore defaults')
        );

        // 1) Try semantic modal containers first.
        const semantic = [
            ...document.querySelectorAll(
                '[role="dialog"], [aria-modal="true"], dialog'
            ),
        ]
            .filter(el => {
                if (!visible(el)) return false;

                const t = text(el);

                return (
                    el.contains(titleEl) &&
                    TARGETS.some(label => t.includes(label))
                );
            })
            .sort((a, b) => {
                const ar = a.getBoundingClientRect();
                const br = b.getBoundingClientRect();
                return ar.width * ar.height - br.width * br.height;
            })[0];

        if (semantic) {
            return {
                popup: semantic,
                titleEl,
                restoreEl,
                fallback: false,
            };
        }

        // 2) Find smallest common popup-like ancestor.
        const popup = nearestPopupFromAnchors(titleEl, restoreEl);

        if (popup) {
            return {
                popup,
                titleEl,
                restoreEl,
                fallback: false,
            };
        }

        // 3) LAST RESORT:
        // We still know the popup is open because the exact visible
        // "Keyboard shortcuts" title exists. Return anchors so the
        // YESKO button can be positioned visibly even if wrappers changed.
        return {
            popup: null,
            titleEl,
            restoreEl,
            fallback: true,
        };
    }

    // ---------------------------------------------------------
    // position button
    // ---------------------------------------------------------

    function positionButton(button, info) {
        if (!button?.isConnected || !info?.titleEl?.isConnected) return;

        let left;
        let top;

        if (info.popup?.isConnected) {
            const r = info.popup.getBoundingClientRect();

            // Requested bottom-left position inside popup.
            left = r.left + 28;
            top = r.bottom - 70;
        } else if (info.restoreEl?.isConnected) {
            // Fallback: put YESKO directly left of Restore defaults.
            // This guarantees visibility without guessing the modal wrapper.
            const rr = info.restoreEl.getBoundingClientRect();

            left = Math.max(12, rr.left - 165);
            top = rr.top + Math.max(0, (rr.height - 46) / 2);
        } else {
            // Last fallback: directly below the Keyboard shortcuts title.
            const tr = info.titleEl.getBoundingClientRect();

            left = Math.max(12, tr.left);
            top = Math.min(innerHeight - 60, tr.bottom + 16);
        }

        button.style.left = `${Math.round(left)}px`;
        button.style.top = `${Math.round(top)}px`;
    }

    // ---------------------------------------------------------
    // row / DOM snapshot
    // ---------------------------------------------------------

    function exactLabel(root, label) {
        if (!root) return null;

        const matches = [...root.querySelectorAll('*')]
            .filter(el => visible(el) && el.textContent?.trim() === label)
            .sort((a, b) => {
                const ar = a.getBoundingClientRect();
                const br = b.getBoundingClientRect();
                return ar.width * ar.height - br.width * br.height;
            });

        return matches[0] || null;
    }

    function findRow(root, labelEl, label) {
        if (!root || !labelEl) return null;

        const rootRect = root.getBoundingClientRect();
        let node = labelEl;

        while (node && node !== root) {
            const r = node.getBoundingClientRect();
            const t = text(node);

            if (
                t.includes(label) &&
                r.width >= rootRect.width * 0.55 &&
                r.height >= 35 &&
                r.height <= 150
            ) {
                return node;
            }

            node = node.parentElement;
        }

        return labelEl.parentElement;
    }

    function elementInfo(el) {
        if (!el) return null;

        const r = el.getBoundingClientRect();

        return {
            tag: el.tagName,
            id: el.id || null,
            role: el.getAttribute('role'),
            ariaLabel: el.getAttribute('aria-label'),
            ariaModal: el.getAttribute('aria-modal'),
            dataTestid: el.getAttribute('data-testid'),
            tabindex: el.getAttribute('tabindex'),
            className: clip(
                typeof el.className === 'string' ? el.className : '',
                800
            ),
            text: clip(text(el), 2000),
            rect: {
                x: Math.round(r.x),
                y: Math.round(r.y),
                width: Math.round(r.width),
                height: Math.round(r.height),
            },
        };
    }

    function currentSnapshot() {
        const info = findPopup();

        if (!info) {
            return {
                at: now(),
                popupFound: false,
            };
        }

        const root = info.popup || document.body;

        const result = {
            at: now(),
            popupFound: true,
            fallbackDetector: info.fallback,
            title: elementInfo(info.titleEl),
            restore: elementInfo(info.restoreEl),
            popup: elementInfo(info.popup),
            popupText: info.popup ? clip(text(info.popup)) : null,
            rows: {},
        };

        for (const label of TARGETS) {
            const labelEl = exactLabel(root, label);
            const row = findRow(root, labelEl, label);

            result.rows[label] = {
                label: elementInfo(labelEl),
                row: elementInfo(row),
                innerText: row ? clip(row.innerText || '', 5000) : null,
                textContent: row ? clip(row.textContent || '', 5000) : null,
                outerHTML: row ? clip(row.outerHTML || '', 20000) : null,
            };
        }

        return result;
    }

    // ---------------------------------------------------------
    // trusted real-user event capture
    // ---------------------------------------------------------

    function eventInPopup(event) {
        const info = findPopup();
        if (!info) return false;

        const target = event.target;
        if (!(target instanceof Node)) return false;

        if (info.popup) return info.popup.contains(target);

        // Fallback detector: popup title is visible, so record events whose
        // target is in the central viewport region containing the dialog.
        const el = target instanceof Element ? target : target.parentElement;
        if (!el) return false;

        const r = el.getBoundingClientRect();
        const titleRect = info.titleEl.getBoundingClientRect();

        return (
            r.top >= titleRect.top - 40 &&
            r.left >= Math.max(0, titleRect.left - 400) &&
            r.right <= Math.min(innerWidth, titleRect.right + 600)
        );
    }

    function pathInfo(event) {
        return safe(
            'event-path',
            () =>
                event
                    .composedPath()
                    .filter(x => x instanceof Element)
                    .slice(0, 8)
                    .map(elementInfo),
            []
        );
    }

    function recordKeyboard(event) {
        if (!state.running || !eventInPopup(event)) return;
        if (state.events.length >= MAX_EVENTS) return;

        state.events.push({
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
            target: elementInfo(
                event.target instanceof Element ? event.target : null
            ),
            path: pathInfo(event),
        });
    }

    function recordPointer(event) {
        if (!state.running || !eventInPopup(event)) return;
        if (state.events.length >= MAX_EVENTS) return;

        state.events.push({
            at: now(),
            family: 'pointer',
            type: event.type,
            button: event.button,
            isTrusted: event.isTrusted,
            defaultPrevented: event.defaultPrevented,
            target: elementInfo(
                event.target instanceof Element ? event.target : null
            ),
            path: pathInfo(event),
        });
    }

    window.addEventListener('keydown', recordKeyboard, true);
    window.addEventListener('keyup', recordKeyboard, true);
    window.addEventListener('pointerdown', recordPointer, true);
    window.addEventListener('click', recordPointer, true);

    // ---------------------------------------------------------
    // ResourceTiming audit
    //
    // In content context we intentionally DO NOT monkey-patch page fetch/XHR.
    // Instead we record resource URLs that appear after audit start.
    // This avoids breaking page injection and avoids false claims.
    // ---------------------------------------------------------

    function resourceKey(entry) {
        return `${entry.initiatorType || ''}|${entry.name || ''}|${entry.startTime || 0}`;
    }

    function captureResourceBaseline() {
        state.resourcesBefore.clear();

        for (const entry of performance.getEntriesByType('resource')) {
            state.resourcesBefore.add(resourceKey(entry));
        }
    }

    function captureNewResources() {
        const out = [];

        for (const entry of performance.getEntriesByType('resource')) {
            if (state.resourcesBefore.has(resourceKey(entry))) continue;

            out.push({
                name: clip(entry.name, 3000),
                initiatorType: entry.initiatorType || null,
                startTime: Number(entry.startTime || 0),
                duration: Number(entry.duration || 0),
            });
        }

        return out;
    }

    // ---------------------------------------------------------
    // report
    // ---------------------------------------------------------

    function buildReport() {
        return {
            audit: 'YESKO ChatGPT Shortcut Audit',
            version: VERSION,
            injection: safe(
                'GM_info',
                () => ({
                    injectInto: GM_info?.injectInto ?? null,
                    scriptName: GM_info?.script?.name ?? null,
                    scriptVersion: GM_info?.script?.version ?? null,
                }),
                null
            ),
            page: {
                origin: location.origin,
                pathname: location.pathname,
                userAgent: navigator.userAgent,
            },
            startedAt: state.startedAt,
            stoppedAt: state.stoppedAt,
            before: state.before,
            after: state.after,
            events: state.events,
            newResources: state.resourcesAfter,
            errors: state.errors,
            note:
                'v3 intentionally runs in Violentmonkey content context so the popup button is deterministic. It records trusted DOM input events and ResourceTiming URLs, but does not claim to intercept ChatGPT page-context fetch/XHR payloads.',
        };
    }

    function fallbackCopy(value) {
        const ta = document.createElement('textarea');

        ta.value = value;

        Object.assign(ta.style, {
            position: 'fixed',
            left: '-100000px',
            top: '0',
            opacity: '0',
        });

        document.body.appendChild(ta);
        ta.focus();
        ta.select();

        let ok = false;

        try {
            ok = document.execCommand('copy');
        } catch {}

        ta.remove();
        return ok;
    }

    async function copyReport(button) {
        const report = buildReport();
        const json = JSON.stringify(report, null, 2);

        console.log('[YESKO AUDIT v3 REPORT]', report);

        let copied = false;

        try {
            await navigator.clipboard.writeText(json);
            copied = true;
        } catch {}

        if (!copied) copied = fallbackCopy(json);

        if (copied) {
            button.textContent = 'COPIED ✓';
            button.style.background = '#16a34a';
            button.title = 'Paste the copied JSON back into ChatGPT';
        } else {
            button.textContent = 'COPY FAILED';
            button.style.background = '#b45309';
            button.title = 'Open DevTools Console and inspect [YESKO AUDIT v3 REPORT]';
        }
    }

    // ---------------------------------------------------------
    // audit start/stop
    // ---------------------------------------------------------

    async function startAudit(button) {
        const info = findPopup();

        if (!info) {
            button.remove();
            return;
        }

        state.events.length = 0;
        state.errors.length = 0;
        state.resourcesAfter = [];

        state.startedAt = now();
        state.stoppedAt = null;

        captureResourceBaseline();

        state.before = currentSnapshot();
        state.after = null;
        state.running = true;

        button.textContent = 'STOP & COPY';
        button.style.background = '#dc2626';
        button.title = 'Make the manual shortcut change, then click STOP & COPY';
    }

    async function stopAudit(button) {
        state.after = currentSnapshot();
        state.resourcesAfter = captureNewResources();
        state.stoppedAt = now();
        state.running = false;

        await copyReport(button);
    }

    // ---------------------------------------------------------
    // button
    // ---------------------------------------------------------

    function makeButton(info) {
        let button = document.getElementById(BUTTON_ID);

        if (button) {
            positionButton(button, info);
            return button;
        }

        button = document.createElement('button');
        button.id = BUTTON_ID;
        button.type = 'button';
        button.textContent = state.running ? 'STOP & COPY' : 'YESKO AUDIT';

        Object.assign(button.style, {
            position: 'fixed',
            zIndex: '2147483647',
            minWidth: '132px',
            height: '46px',
            padding: '0 16px',
            border: '2px solid rgba(255,255,255,.55)',
            borderRadius: '23px',
            background: state.running ? '#dc2626' : '#2563eb',
            color: '#fff',
            fontFamily: 'system-ui, sans-serif',
            fontSize: '13px',
            fontWeight: '800',
            cursor: 'pointer',
            boxShadow: '0 6px 24px rgba(0,0,0,.5)',
            userSelect: 'none',
            pointerEvents: 'auto',
        });

        button.addEventListener('click', async event => {
            event.preventDefault();
            event.stopPropagation();

            button.disabled = true;

            try {
                if (state.running) {
                    await stopAudit(button);
                } else {
                    await startAudit(button);
                }
            } catch (error) {
                pushError('button-click', error);
                console.error('[YESKO AUDIT v3]', error);

                button.textContent = 'ERROR';
                button.style.background = '#b91c1c';
                button.title = String(error);
            } finally {
                button.disabled = false;
            }
        });

        document.body.appendChild(button);
        positionButton(button, info);

        return button;
    }

    // ---------------------------------------------------------
    // sync
    // ---------------------------------------------------------

    function sync() {
        const info = findPopup();
        const button = document.getElementById(BUTTON_ID);

        if (!info) {
            if (button) button.remove();
            return;
        }

        const current = button || makeButton(info);

        // Do not overwrite COPIED state unless audit is running.
        if (state.running) {
            current.textContent = 'STOP & COPY';
            current.style.background = '#dc2626';
        }

        positionButton(current, info);
    }

    let queued = false;

    function scheduleSync() {
        if (queued) return;

        queued = true;

        requestAnimationFrame(() => {
            queued = false;
            safe('sync', sync);
        });
    }

    // MutationObserver handles popup open/close and virtualized rows.
    const observer = new MutationObserver(scheduleSync);

    observer.observe(document.documentElement, {
        childList: true,
        subtree: true,
        characterData: true,
    });

    // Layout changes can happen without DOM mutations.
    window.addEventListener('resize', scheduleSync, { passive: true });
    window.addEventListener('scroll', scheduleSync, true);

    const timer = setInterval(scheduleSync, 350);

    window.addEventListener(
        'pagehide',
        () => clearInterval(timer),
        { once: true }
    );

    console.info(
        `[YESKO AUDIT ${VERSION}] loaded in ${safe(
            'GM_info.injectInto',
            () => GM_info?.injectInto,
            'unknown'
        )} context`
    );

    scheduleSync();
})();
