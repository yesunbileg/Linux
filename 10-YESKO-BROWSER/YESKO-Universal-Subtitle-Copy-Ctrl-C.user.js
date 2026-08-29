// ==UserScript==
// @name         YESKO Universal Subtitle Copy Ctrl+C
// @namespace    yesko
// @version      8.0.0
// @description  Ctrl+C = copy currently visible subtitle + compact Copied popup
// @match        *://*/*
// @grant        GM_setClipboard
// @run-at       document-start
// ==/UserScript==

(() => {
    'use strict';

    const TAG = '[YESKO COPY v8]';

    const clean = text =>
        String(text || '')
            .replace(/\s+/g, ' ')
            .trim();

    function visible(el) {
        if (!el) return false;

        try {
            const style = getComputedStyle(el);
            const rect = el.getBoundingClientRect();

            return (
                style.display !== 'none' &&
                style.visibility !== 'hidden' &&
                Number(style.opacity || 1) > 0 &&
                rect.width > 0 &&
                rect.height > 0
            );
        } catch {
            return false;
        }
    }

    function joinVisible(selector) {
        const seen = new Set();
        const texts = [];

        for (const el of document.querySelectorAll(selector)) {
            if (!visible(el)) continue;

            const text = clean(
                el.innerText ||
                el.textContent
            );

            if (!text || seen.has(text)) continue;

            seen.add(text);
            texts.push(text);
        }

        return clean(texts.join(' '));
    }

    function fromNativeTextTrack() {
        try {
            for (const video of document.querySelectorAll('video')) {
                for (const track of video.textTracks || []) {
                    if (!track.activeCues?.length) continue;

                    const text = clean(
                        [...track.activeCues]
                            .map(cue =>
                                cue.text ||
                                cue.getCueAsHTML?.()?.textContent ||
                                ''
                            )
                            .join(' ')
                    );

                    if (text) return text;
                }
            }
        } catch {}

        return '';
    }

    function fromKnownPlayers() {
        const selectors = [
            '.art-subtitle',
            '.ytp-caption-segment',
            '.jw-text-track-cue',
            '.vjs-text-track-cue',
            '.plyr__captions span',
            '.shaka-text-container span',
            '.mejs__captions-text',
            '.dplayer-subtitle'
        ];

        for (const selector of selectors) {
            const text = joinVisible(selector);

            if (text) return text;
        }

        return '';
    }

    function fromGenericDOM() {
        const selectors = [
            '[class*="subtitle" i]',
            '[class*="caption" i]',
            '[id*="subtitle" i]',
            '[id*="caption" i]'
        ];

        const candidates = [];

        for (const selector of selectors) {
            for (const el of document.querySelectorAll(selector)) {
                if (!visible(el)) continue;

                const text = clean(
                    el.innerText ||
                    el.textContent
                );

                if (
                    text.length < 2 ||
                    text.length > 500
                ) {
                    continue;
                }

                const rect = el.getBoundingClientRect();

                candidates.push({
                    text,
                    score:
                        rect.top +
                        (
                            rect.width /
                            Math.max(innerWidth, 1)
                        ) * 500
                });
            }
        }

        candidates.sort(
            (a, b) => b.score - a.score
        );

        return candidates[0]?.text || '';
    }

    function getSubtitle() {
        return (
            fromNativeTextTrack() ||
            fromKnownPlayers() ||
            fromGenericDOM()
        );
    }

    function showCopiedPopup() {
        document
            .getElementById('__yesko_copy_popup__')
            ?.remove();

        const popup = document.createElement('div');

        popup.id = '__yesko_copy_popup__';
        popup.textContent = 'Copied';

        Object.assign(popup.style, {
            position: 'fixed',
            left: '50%',
            bottom: '76px',

            transform:
                'translate(-50%, 8px) scale(.96)',

            opacity: '0',
            zIndex: '2147483647',

            padding: '7px 11px',
            borderRadius: '999px',

            background:
                'rgba(18,18,22,.92)',

            color: '#fff',

            fontFamily:
                'system-ui, sans-serif',

            fontSize: '12px',
            fontWeight: '600',
            lineHeight: '1',

            boxShadow:
                '0 6px 22px rgba(0,0,0,.28)',

            backdropFilter: 'blur(10px)',
            pointerEvents: 'none',

            transition:
                'opacity .18s ease, transform .18s ease'
        });

        (
            document.body ||
            document.documentElement
        ).appendChild(popup);

        requestAnimationFrame(() => {
            requestAnimationFrame(() => {
                popup.style.opacity = '1';

                popup.style.transform =
                    'translate(-50%, 0) scale(1)';
            });
        });

        setTimeout(() => {
            popup.style.opacity = '0';

            popup.style.transform =
                'translate(-50%, -4px) scale(.97)';
        }, 850);

        setTimeout(() => {
            popup.remove();
        }, 1100);
    }

    function isEditing() {
        const el = document.activeElement;

        return (
            el?.tagName === 'INPUT' ||
            el?.tagName === 'TEXTAREA' ||
            el?.isContentEditable
        );
    }

    function handleHotkey(e) {
        // Physical Ctrl + C
        if (
            !e.ctrlKey ||
            e.altKey ||
            e.shiftKey ||
            e.metaKey ||
            e.code !== 'KeyC'
        ) {
            return;
        }

        // Mouse-аар текст сонгосон бол жирийн Ctrl+C
        const selected = clean(
            window.getSelection()?.toString()
        );

        if (selected) return;

        // Input / textarea дээр жирийн Ctrl+C
        if (isEditing()) return;

        const subtitle = getSubtitle();

        if (!subtitle) {
            console.log(
                TAG,
                'No subtitle found'
            );

            return;
        }

        e.preventDefault();
        e.stopImmediatePropagation();

        GM_setClipboard(
            subtitle,
            'text'
        );

        showCopiedPopup();

        console.log(
            TAG,
            'COPIED:',
            subtitle
        );
    }

    window.addEventListener(
        'keydown',
        handleHotkey,
        true
    );

    console.log(
        TAG,
        'Ctrl+C READY:',
        location.href,
        'frame:',
        window.top !== window
    );
})();
