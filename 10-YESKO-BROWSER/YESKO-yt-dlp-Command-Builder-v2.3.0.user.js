// ==UserScript==
// @name         YESKO yt-dlp Command Builder Ctrl+Shift+A
// @namespace    yesko
// @version      2.3.0
// @description  Ctrl+Shift+A = Opus Max / Video quality + thumbnail + playlist + Zenity folder picker
// @match        *://*/*
// @grant        GM_setClipboard
// @grant        GM_getValue
// @grant        GM_setValue
// @noframes
// @run-at       document-start
// ==/UserScript==

(() => {
    'use strict';

    const TAG = '[YESKO DL]';

    const STORAGE = {
        mode: 'yesko_dl_mode',
        quality: 'yesko_dl_quality',
        thumbnail: 'yesko_dl_thumbnail',
        playlist: 'yesko_dl_playlist',
    };

    const DEFAULTS = {
        mode: 'audio',
        quality: '1080',
        thumbnail: true,
        playlist: false,
    };

    const VIDEO_QUALITIES = [
        { value: 'best', label: 'BEST', sub: 'Maximum available + Best Audio' },
        { value: '2160', label: '2160P', sub: '4K + Best Audio' },
        { value: '1440', label: '1440P', sub: '2K + Best Audio' },
        { value: '1080', label: '1080P', sub: 'Full HD + Best Audio' },
        { value: '720', label: '720P', sub: 'HD + Best Audio' },
        { value: '480', label: '480P', sub: '480P + Best Audio' },
        { value: '360', label: '360P', sub: '360P + Best Audio' },
    ];

    const state = {
        mode: load(STORAGE.mode, DEFAULTS.mode),
        quality: load(STORAGE.quality, DEFAULTS.quality),
        thumbnail: load(STORAGE.thumbnail, DEFAULTS.thumbnail),
        playlist: load(STORAGE.playlist, DEFAULTS.playlist),
    };

    let root = null;
    let panel = null;
    let backdrop = null;
    let hostText = null;
    let pageTitleText = null;
    let audioModeButton = null;
    let videoModeButton = null;
    let videoModeDescription = null;
    let qualitySection = null;
    let qualityList = null;
    let thumbnailButton = null;
    let playlistButton = null;
    let summaryTitle = null;
    let summaryText = null;
    let isOpen = false;

    function load(key, fallback) {
        try {
            return GM_getValue(key, fallback);
        } catch {
            return fallback;
        }
    }

    function saveState() {
        try {
            GM_setValue(STORAGE.mode, state.mode);
            GM_setValue(STORAGE.quality, state.quality);
            GM_setValue(STORAGE.thumbnail, state.thumbnail);
            GM_setValue(STORAGE.playlist, state.playlist);
        } catch (err) {
            console.warn(TAG, 'State save failed:', err);
        }
    }

    function shellQuote(value) {
        return "'" + String(value).replace(/'/g, "'\\''") + "'";
    }

    function audioFormat() {
        return 'bestaudio[acodec^=opus]/bestaudio';
    }

    function videoFormat(quality) {
        if (quality === 'best') {
            return 'bestvideo+bestaudio/best';
        }

        const height = Number(quality);
        return `bestvideo[height<=${height}]+bestaudio/best[height<=${height}]`;
    }

    function buildCommand() {
        const args = ['yt-dlp'];

        if (state.playlist) {
            args.push('--yes-playlist');
        } else {
            args.push('--no-playlist');
        }

        if (state.mode === 'audio') {
            args.push(
                '-f',
                `"${audioFormat()}"`,
                '-x',
                '--audio-format',
                'opus',
                '--audio-quality',
                '0'
            );
        } else {
            args.push(
                '-f',
                `"${videoFormat(state.quality)}"`,
                '--merge-output-format',
                'mp4'
            );
        }

        if (state.thumbnail) {
            args.push('--embed-thumbnail');
        }

        args.push('-P', '"$DIR"');
        args.push(shellQuote(location.href));

        return (
            `DIR="$(zenity --file-selection --directory --title='Download folder')" && ` +
            `[ -n "$DIR" ] && ` +
            args.join(' ')
        );
    }

    function selectedQualityInfo() {
        return (
            VIDEO_QUALITIES.find(item => item.value === state.quality) ||
            VIDEO_QUALITIES.find(item => item.value === DEFAULTS.quality)
        );
    }

    function el(tag, className = '', text = '') {
        const node = document.createElement(tag);
        if (className) node.className = className;
        if (text !== '') node.textContent = text;
        return node;
    }

    function createModeButton(mode, title, description) {
        const button = el('button', 'yesko-mode');
        button.type = 'button';
        button.dataset.mode = mode;

        const top = el('div', 'yesko-mode-top');
        const radio = el('span', 'yesko-radio');
        const name = el('span', 'yesko-mode-name', title);
        top.append(radio, name);

        const desc = el('div', 'yesko-mode-desc', description);
        button.append(top, desc);

        button.addEventListener('click', event => {
            event.stopPropagation();
            state.mode = mode;
            saveState();
            render();
        });

        return { button, description: desc };
    }

    function createSwitchOption(key, name, description) {
        const button = el('button', 'yesko-option');
        button.type = 'button';
        button.dataset.option = key;

        const textBox = el('div');
        textBox.append(
            el('div', 'yesko-option-name', name),
            el('div', 'yesko-option-desc', description)
        );

        const switchNode = el('span', 'yesko-switch');
        switchNode.appendChild(el('span', 'yesko-switch-knob'));
        button.append(textBox, switchNode);

        button.addEventListener('click', event => {
            event.stopPropagation();
            state[key] = !state[key];
            saveState();
            render();
        });

        return button;
    }

    function createQualityButton(quality) {
        const button = el('button', 'yesko-quality');
        button.type = 'button';
        button.dataset.quality = quality.value;
        button.append(
            el('div', 'yesko-quality-name', quality.label),
            el('div', 'yesko-quality-desc', quality.sub)
        );

        button.addEventListener('click', event => {
            event.stopPropagation();
            state.quality = quality.value;
            state.mode = 'video';
            saveState();
            render();
        });

        return button;
    }

    function createStyle() {
        const style = document.createElement('style');
        style.textContent = `
#__yesko_dl_root__ {
    position: fixed;
    inset: 0;
    z-index: 2147483647;
    pointer-events: none;
    font-family: Inter, ui-sans-serif, system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif;
}

#__yesko_dl_root__ * { box-sizing: border-box; }

.yesko-backdrop {
    position: absolute;
    inset: 0;
    opacity: 0;
    background: rgba(0, 0, 0, .42);
    backdrop-filter: blur(4px);
    transition: opacity 150ms ease;
}

.yesko-panel {
    position: absolute;
    left: 50%;
    top: 50%;
    width: min(440px, calc(100vw - 28px));
    max-height: calc(100vh - 28px);
    overflow-y: auto;
    transform: translate(-50%, -47%) scale(.95);
    opacity: 0;
    padding: 20px;
    color: #f7f7f8;
    background: linear-gradient(180deg, rgba(31, 32, 36, .99), rgba(18, 19, 22, .99));
    border: 1px solid rgba(255, 255, 255, .09);
    border-radius: 22px;
    box-shadow: 0 30px 90px rgba(0, 0, 0, .55);
    transition: opacity 150ms ease, transform 180ms cubic-bezier(.2, .8, .2, 1);
}

#__yesko_dl_root__.open { pointer-events: auto; }
#__yesko_dl_root__.open .yesko-backdrop { opacity: 1; }
#__yesko_dl_root__.open .yesko-panel {
    opacity: 1;
    transform: translate(-50%, -50%) scale(1);
}

.yesko-header {
    display: flex;
    justify-content: space-between;
    align-items: flex-start;
    gap: 20px;
    margin-bottom: 16px;
}

.yesko-eyebrow {
    margin-bottom: 3px;
    color: rgba(255, 255, 255, .43);
    font-size: 10px;
    font-weight: 800;
    letter-spacing: .18em;
}

.yesko-title {
    font-size: 21px;
    font-weight: 850;
    letter-spacing: -.025em;
}

.yesko-hotkey {
    flex: 0 0 auto;
    padding: 6px 8px;
    color: rgba(255, 255, 255, .56);
    background: rgba(255, 255, 255, .055);
    border: 1px solid rgba(255, 255, 255, .075);
    border-radius: 8px;
    font-size: 9px;
    font-weight: 800;
    letter-spacing: .08em;
}

.yesko-source {
    display: flex;
    align-items: center;
    gap: 10px;
    min-width: 0;
    padding: 10px 12px;
    margin-bottom: 20px;
    background: rgba(255, 255, 255, .035);
    border: 1px solid rgba(255, 255, 255, .055);
    border-radius: 12px;
}

.yesko-source-dot {
    flex: 0 0 auto;
    width: 8px;
    height: 8px;
    border-radius: 50%;
    background: #72e6a1;
    box-shadow: 0 0 16px rgba(114, 230, 161, .45);
}

.yesko-source-text { min-width: 0; }

.yesko-host {
    margin-bottom: 1px;
    color: rgba(255, 255, 255, .48);
    font-size: 10px;
    font-weight: 700;
    text-transform: uppercase;
    letter-spacing: .08em;
}

.yesko-page-title {
    overflow: hidden;
    color: rgba(255, 255, 255, .84);
    font-size: 12px;
    font-weight: 650;
    white-space: nowrap;
    text-overflow: ellipsis;
}

.yesko-label {
    margin: 0 0 8px 2px;
    color: rgba(255, 255, 255, .40);
    font-size: 10px;
    font-weight: 850;
    letter-spacing: .13em;
}

.yesko-modes {
    display: grid;
    grid-template-columns: repeat(2, minmax(0, 1fr));
    gap: 9px;
    margin-bottom: 18px;
}

.yesko-mode {
    min-width: 0;
    padding: 13px 13px 12px;
    text-align: left;
    color: rgba(255, 255, 255, .70);
    background: rgba(255, 255, 255, .035);
    border: 1px solid rgba(255, 255, 255, .07);
    border-radius: 14px;
    cursor: pointer;
    transition: transform 100ms ease, border-color 120ms ease, background 120ms ease;
}

.yesko-mode:hover {
    transform: translateY(-1px);
    background: rgba(255, 255, 255, .055);
}

.yesko-mode.active {
    color: #fff;
    background: rgba(114, 230, 161, .08);
    border-color: rgba(114, 230, 161, .52);
}

.yesko-mode-top {
    display: flex;
    align-items: center;
    gap: 8px;
}

.yesko-radio {
    position: relative;
    flex: 0 0 auto;
    width: 13px;
    height: 13px;
    border: 1.5px solid rgba(255, 255, 255, .30);
    border-radius: 50%;
}

.yesko-mode.active .yesko-radio { border-color: #72e6a1; }
.yesko-mode.active .yesko-radio::after {
    content: '';
    position: absolute;
    inset: 3px;
    background: #72e6a1;
    border-radius: 50%;
}

.yesko-mode-name {
    font-size: 13px;
    font-weight: 850;
}

.yesko-mode-desc {
    overflow: hidden;
    margin: 7px 0 0 21px;
    color: rgba(255, 255, 255, .42);
    font-size: 10px;
    font-weight: 600;
    white-space: nowrap;
    text-overflow: ellipsis;
}

.yesko-quality-section {
    overflow: hidden;
    max-height: 0;
    opacity: 0;
    margin-bottom: 0;
    transition: max-height 220ms ease, opacity 150ms ease, margin 180ms ease;
}

.yesko-quality-section.visible {
    max-height: 380px;
    opacity: 1;
    margin-bottom: 19px;
}

.yesko-quality-list {
    display: grid;
    grid-template-columns: repeat(2, minmax(0, 1fr));
    gap: 7px;
}

.yesko-quality {
    min-width: 0;
    padding: 10px 11px;
    text-align: left;
    color: rgba(255, 255, 255, .68);
    background: rgba(255, 255, 255, .025);
    border: 1px solid rgba(255, 255, 255, .065);
    border-radius: 11px;
    cursor: pointer;
}

.yesko-quality:hover { background: rgba(255, 255, 255, .05); }
.yesko-quality.active {
    color: #fff;
    background: rgba(114, 230, 161, .075);
    border-color: rgba(114, 230, 161, .40);
}

.yesko-quality-name {
    font-size: 12px;
    font-weight: 850;
}

.yesko-quality-desc {
    margin-top: 2px;
    color: rgba(255, 255, 255, .36);
    font-size: 9px;
    font-weight: 600;
}

.yesko-options {
    overflow: hidden;
    border: 1px solid rgba(255, 255, 255, .065);
    border-radius: 14px;
}

.yesko-option {
    display: flex;
    width: 100%;
    align-items: center;
    justify-content: space-between;
    gap: 20px;
    padding: 12px 13px;
    text-align: left;
    color: #fff;
    background: rgba(255, 255, 255, .025);
    border: 0;
    cursor: pointer;
}

.yesko-option + .yesko-option {
    border-top: 1px solid rgba(255, 255, 255, .055);
}

.yesko-option:hover { background: rgba(255, 255, 255, .045); }

.yesko-option-name {
    font-size: 12px;
    font-weight: 750;
}

.yesko-option-desc {
    margin-top: 2px;
    color: rgba(255, 255, 255, .37);
    font-size: 9px;
    font-weight: 600;
}

.yesko-switch {
    position: relative;
    flex: 0 0 auto;
    width: 35px;
    height: 21px;
    background: rgba(255, 255, 255, .11);
    border: 1px solid rgba(255, 255, 255, .08);
    border-radius: 999px;
}

.yesko-switch-knob {
    position: absolute;
    left: 3px;
    top: 3px;
    width: 13px;
    height: 13px;
    background: rgba(255, 255, 255, .72);
    border-radius: 50%;
    transition: transform 150ms ease, background 140ms ease;
}

.yesko-option.active .yesko-switch {
    background: rgba(114, 230, 161, .23);
    border-color: rgba(114, 230, 161, .35);
}

.yesko-option.active .yesko-switch-knob {
    transform: translateX(14px);
    background: #72e6a1;
}

.yesko-summary {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 16px;
    margin-top: 16px;
    padding: 12px 13px;
    background: rgba(114, 230, 161, .055);
    border: 1px solid rgba(114, 230, 161, .14);
    border-radius: 13px;
}

.yesko-summary-left { min-width: 0; }

.yesko-summary-title {
    color: #72e6a1;
    font-size: 9px;
    font-weight: 900;
    letter-spacing: .13em;
}

.yesko-summary-text {
    overflow: hidden;
    margin-top: 3px;
    color: rgba(255, 255, 255, .69);
    font-size: 10px;
    font-weight: 650;
    white-space: nowrap;
    text-overflow: ellipsis;
}

.yesko-enter {
    display: flex;
    gap: 3px;
}

.yesko-enter span {
    padding: 3px 5px;
    color: rgba(255, 255, 255, .48);
    background: rgba(255, 255, 255, .06);
    border: 1px solid rgba(255, 255, 255, .07);
    border-radius: 5px;
    font-size: 7px;
    font-weight: 850;
}

.yesko-folder-note {
    margin-top: 10px;
    padding: 8px 10px;
    color: rgba(255, 255, 255, .43);
    background: rgba(255, 255, 255, .025);
    border-radius: 9px;
    font-size: 9px;
    font-weight: 600;
}

.yesko-footer {
    display: flex;
    justify-content: space-between;
    margin-top: 11px;
    padding: 0 2px;
    color: rgba(255, 255, 255, .25);
    font-size: 9px;
    font-weight: 650;
}

@media (max-width: 520px) {
    .yesko-panel { padding: 16px; border-radius: 18px; }
    .yesko-hotkey { display: none; }
    .yesko-quality-list { grid-template-columns: 1fr; }
    .yesko-modes { grid-template-columns: 1fr; }
}
`;
        return style;
    }

    function createUI() {
        if (root) return;

        root = el('div');
        root.id = '__yesko_dl_root__';
        root.appendChild(createStyle());

        backdrop = el('div', 'yesko-backdrop');
        panel = el('section', 'yesko-panel');
        panel.setAttribute('role', 'dialog');
        panel.setAttribute('aria-modal', 'true');
        panel.setAttribute('aria-label', 'YESKO yt-dlp command builder');

        const header = el('header', 'yesko-header');
        const headerLeft = el('div');
        headerLeft.append(
            el('div', 'yesko-eyebrow', 'YESKO'),
            el('div', 'yesko-title', 'MEDIA DOWNLOAD')
        );
        header.append(
            headerLeft,
            el('div', 'yesko-hotkey', 'CTRL + SHIFT + A')
        );

        const source = el('div', 'yesko-source');
        const sourceText = el('div', 'yesko-source-text');
        hostText = el('div', 'yesko-host');
        pageTitleText = el('div', 'yesko-page-title');
        sourceText.append(hostText, pageTitleText);
        source.append(el('span', 'yesko-source-dot'), sourceText);

        const modes = el('div', 'yesko-modes');
        const audio = createModeButton('audio', 'OPUS MAX', 'Best Opus audio');
        const video = createModeButton('video', 'VIDEO', '1080P + Best Audio');
        audioModeButton = audio.button;
        videoModeButton = video.button;
        videoModeDescription = video.description;
        modes.append(audio.button, video.button);

        qualitySection = el('div', 'yesko-quality-section');
        qualitySection.appendChild(el('div', 'yesko-label', 'VIDEO QUALITY'));
        qualityList = el('div', 'yesko-quality-list');
        for (const quality of VIDEO_QUALITIES) {
            qualityList.appendChild(createQualityButton(quality));
        }
        qualitySection.appendChild(qualityList);

        const options = el('div', 'yesko-options');
        thumbnailButton = createSwitchOption(
            'thumbnail',
            'Embed Thumbnail',
            'Add cover art to output'
        );
        playlistButton = createSwitchOption(
            'playlist',
            'Playlist / Album',
            'Download every item'
        );
        options.append(thumbnailButton, playlistButton);

        const summary = el('div', 'yesko-summary');
        const summaryLeft = el('div', 'yesko-summary-left');
        summaryTitle = el('div', 'yesko-summary-title', 'READY');
        summaryText = el('div', 'yesko-summary-text');
        summaryLeft.append(summaryTitle, summaryText);

        const enter = el('div', 'yesko-enter');
        enter.append(
            el('span', '', 'CTRL'),
            el('span', '', 'SHIFT'),
            el('span', '', 'A')
        );
        summary.append(summaryLeft, enter);

        const folderNote = el(
            'div',
            'yesko-folder-note',
            '📁 Terminal дээр paste → folder сонгоно → download'
        );

        const footer = el('div', 'yesko-footer');
        footer.append(
            el('span', '', 'Esc = cancel'),
            el('span', '', 'Ctrl+Shift+A = copy')
        );

        panel.append(
            header,
            source,
            el('div', 'yesko-label', 'MODE'),
            modes,
            qualitySection,
            el('div', 'yesko-label', 'OPTIONS'),
            options,
            summary,
            folderNote,
            footer
        );

        root.append(backdrop, panel);
        backdrop.addEventListener('click', closePanel);

        const mount = document.documentElement || document.body;
        if (!mount) throw new Error('Document root unavailable');
        mount.appendChild(root);

        render();
    }

    function render() {
        if (!root) return;

        audioModeButton.classList.toggle('active', state.mode === 'audio');
        videoModeButton.classList.toggle('active', state.mode === 'video');
        qualitySection.classList.toggle('visible', state.mode === 'video');

        const quality = selectedQualityInfo();
        videoModeDescription.textContent = quality.sub;

        for (const button of qualityList.querySelectorAll('.yesko-quality')) {
            button.classList.toggle('active', button.dataset.quality === state.quality);
        }

        thumbnailButton.classList.toggle('active', state.thumbnail);
        playlistButton.classList.toggle('active', state.playlist);

        const parts = [];
        if (state.mode === 'audio') {
            parts.push('Opus Max');
        } else {
            parts.push(`${quality.label} + Best Audio`);
        }
        if (state.thumbnail) parts.push('Thumbnail');
        parts.push(state.playlist ? 'Playlist' : 'Single');
        parts.push('Folder Picker');

        summaryText.textContent = parts.join(' • ');
        hostText.textContent = location.hostname;
        pageTitleText.textContent = document.title || location.href;
    }

    function openPanel() {
        try {
            createUI();
            render();
            isOpen = true;
            requestAnimationFrame(() => root.classList.add('open'));
            console.log(TAG, 'Popup opened');
        } catch (err) {
            console.error(TAG, 'Popup creation failed:', err);
        }
    }

    function closePanel() {
        if (!root) return;
        isOpen = false;
        root.classList.remove('open');
    }

    function confirmAndCopy() {
        const command = buildCommand();

        try {
            GM_setClipboard(command, 'text');
            saveState();
            console.log(TAG, 'COPIED:', command);

            summaryTitle.textContent = 'COPIED';
            summaryText.textContent = 'Paste into terminal → choose folder';

            setTimeout(() => {
                closePanel();
                summaryTitle.textContent = 'READY';
                render();
            }, 250);
        } catch (err) {
            console.error(TAG, 'Clipboard failed:', err);
        }
    }

    function hotkeyHandler(event) {
        if (
            !event.ctrlKey ||
            !event.shiftKey ||
            event.altKey ||
            event.metaKey ||
            event.repeat ||
            String(event.key).toLowerCase() !== 'a'
        ) {
            return;
        }

        event.preventDefault();
        event.stopImmediatePropagation();

        if (isOpen) {
            confirmAndCopy();
        } else {
            openPanel();
        }
    }

    function escapeHandler(event) {
        if (!isOpen || event.key !== 'Escape') return;
        event.preventDefault();
        event.stopImmediatePropagation();
        closePanel();
    }

    window.addEventListener('keydown', hotkeyHandler, true);
    window.addEventListener('keydown', escapeHandler, true);

    console.log(TAG, 'v2.3.0 Ctrl+Shift+A ready — Trusted Types safe');
})();
