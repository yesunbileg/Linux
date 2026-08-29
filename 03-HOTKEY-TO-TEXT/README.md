# HOTKEY-TO-TEXT

Standalone Hyprland text injection without a daemon or systemd service.

## Mappings

- `Alt+1` through `Alt+4` paste the first through fourth newest clipboard
  records in exact newest-first order.
- Text and image records occupy the same sequence; images are decoded and
  pasted as images rather than skipped.
- Only `alt-<letter>.txt` and `alt-f<key>.txt` files in
  `config/runtime/snippets/` become saved-text actions. Numeric keys are
  reserved: `Alt+1…4` for clipboard history and `Alt+5…0` for action macros.

Hold Alt and press the mapped key. The selected clipboard record is inserted
immediately. Text payload bytes are unchanged: a newline is pasted only when it
was present in the copied text.

The helper temporarily saves the active clipboard, pastes the mapped text or
image, and restores the previous clipboard immediately after the paste handoff.
Terminal windows use Ctrl+Shift+V; other applications use Ctrl+V.

The text injection helper has no UI, daemon, or systemd service. It runs only
while a hotkey is being handled; the existing clipboard-history watchers remain
the only clipboard watchers. `Alt+1…4` temporarily swap the clipboard, paste,
and restore it without adding that swap to history.

The hotkey path does not wait for clipboard-history acknowledgements before it
inserts text, so a key press is handled immediately.

Paste uses the small native IPC client with a 100 ms reply limit. There is no
fallback dispatch: after the complete shortcut request has been sent, a missing
reply is treated as an uncertain acknowledgement and never triggers a second
paste. Terminals receive `Ctrl+Shift+V`; normal apps receive `Ctrl+V`.

## Stability and diagnostics

The hotkey has no daemon, timer, or idle process. It is a one-shot handler:
the helper starts only after an Alt binding is pressed, resolves the active
Hyprland session if necessary, pastes, then exits.

The resolver is owned by `01-YCC-CORE/04-YESKO-RUNTIME/lib/hyprland-session.sh`, so this
project does not depend on Dashboard UI code to reach the live compositor.
The normal path reads the validated runtime cache, including the config-provider
type captured once at session start, and dispatches through the small native IPC
helper. It does not run `systeminfo` for each key. `pgrep`, `jq`, and
`hyprctl instances` run only for session discovery after a missing or stale
cache; none of them dispatches paste.

Run this read-only probe after an update or if a binding appears inactive:

    thk --probe

It checks the live Lua bindings, the one-shot runner, and the Hyprland session
bridge without changing the clipboard or sending a key. For the focused
terminal-only paste check, use:

    doc --hotkey-test

Only failures are appended to `~/.local/state/yesko/hotkey.log`; normal key
presses do not write a log or leave a process running.

`hypr/text-hotkeys.lua` is generated from those snippets. Hyprland loads only
that file through the small `~/.config/caelestia/hypr-user.lua` integration;
runtime code and mutable snippets remain inside this project.

Caelestia's text and image clipboard watchers both run the project-local
`bin/cliphist-store-filter`. Outside a hotkey transaction it delegates directly
to `cliphist store`; during `Alt+1…4` it acknowledges and ignores the temporary
clipboard swap so the original mixed text/image order is preserved.
