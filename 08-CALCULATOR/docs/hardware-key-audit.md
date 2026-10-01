# Physical Calculator-key audit

The live audit identified the key on `/dev/input/event2` (`AT Translated Set 2
keyboard`) as `KEY_CALC (140)`, which maps to the XKB key symbol
`XF86Calculator`.

The original read-only audit command was:

```bash
libinput debug-events --show-keycodes
```

The active Hyprland user configuration now contains the minimal bind:

```lua
hl.bind("SUPER + XF86Calculator", hl.dsp.exec_cmd("~/.local/bin/yesko-win-calc"))
```

The executable's QLocalServer singleton means repeated presses do not create
duplicate processes: the key toggles the existing window between shown and
hidden states.
