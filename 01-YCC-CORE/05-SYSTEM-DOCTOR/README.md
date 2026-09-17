# 05-SYSTEM-DOCTOR

`bin/doc` is the on-demand health and diagnosis helper for YESKO.

## Modes

```text
doc --self-test
doc
doc --full
doc --json
doc --agent-report
doc --agent-report --full
doc --ai [codex|gemini] [question]
doc --ai [codex|gemini] --full [question]
```

`--agent-report` is the canonical interface for an AI actively auditing YCC.
It emits a compact, failure-first JSON hand-off: passing checks are counted but
not repeated, host paths are redacted, and no process remains after it exits.
Use normal mode first; use `--full` only when the listed evidence is not enough.
Live Hyprland checks resolve the session through `04-YESKO-RUNTIME`, so an
on-demand audit does not depend on the caller shell inheriting Hyprland variables.
The System Doctor Codex skill consumes this report before targeted inspection,
so routine audits use fewer tokens and avoid broad repository scans.

`--json` keeps the full bounded machine-readable report for scripts. `--ai`
runs the normal read-only checks once, then gives the compact report to one
installed AI CLI for evidence-based diagnosis and a minimal next investigation.
The provider is selected explicitly, or from `YESKO_DOCTOR_AI`, then falls back
to the first available provider (`codex`, `gemini`).

The AI invocation is isolated to one process: Codex uses `read-only` and
`--ephemeral`, and Gemini uses `plan`. The prompt forbids commands, edits,
installs, service changes, and password requests.
System Doctor is an AI maintenance tool, not a YCC user-facing feature. It has
no daemon, timer, watcher, polling loop, or resident AI process; idle cost is
zero. The Doctor itself never changes the machine. A calling agent may make a
separate repair only when the user's task authorizes it; the report is evidence,
not permission.
