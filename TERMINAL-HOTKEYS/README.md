# TERMINAL-HOTKEYS

Standalone Hyprland text injection without a UI, daemon, or systemd service.

## Mappings

- Alt+2: former F1+2 text
- Alt+F: complex-task audit and planning prompt
- Alt+C: former F5+C text
- Alt+7: former F5+7 text

Hold Alt and press the mapped key. The complete text is inserted immediately;
releasing the key is not required to trigger the action.

The helper temporarily saves the active text clipboard, pastes the mapped text,
and restores the previous clipboard. The existing text-history watcher ignores
both temporary clipboard changes, so Super+V history stays unchanged. Terminal
windows use Ctrl+Shift+V; other applications use Ctrl+V.

The text injection helper has no UI, daemon, or systemd service. It runs only
while a hotkey is being handled; the existing clipboard-history watcher remains
the only clipboard watcher.
