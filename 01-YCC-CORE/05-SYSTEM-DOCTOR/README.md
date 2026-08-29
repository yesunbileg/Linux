# 05-SYSTEM-DOCTOR

`bin/doc` is the on-demand health and diagnosis helper for YESKO.

## Modes

```text
doc --self-test
doc
doc --full
doc --json
doc --ai [codex|gemini|hermes] [question]
doc --ai [codex|gemini|hermes] --full [question]
```

`--json` emits a bounded, machine-readable report. `--ai` runs the normal
read-only checks once, then gives the report to one installed AI CLI for
evidence-based diagnosis and a safe remediation plan. The provider is selected
explicitly, or from `YESKO_DOCTOR_AI`, then falls back to the first available
provider (`codex`, `gemini`, `hermes`).

The AI invocation is isolated to one process: Codex uses `read-only` and
`--ephemeral`, Gemini uses `plan`, and Hermes uses `--safe-mode`. The prompt
forbids commands, edits, installs, service changes, and password requests.
System Doctor has no daemon, timer, watcher, polling loop, or resident AI
process; idle cost is zero. It never changes the machine unless a separate,
explicit command is run by the user.
