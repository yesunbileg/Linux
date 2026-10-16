# AI-authored combos

Create `0.py` through `9.py` here. Each file defines `NAME = "..."` and
`def run(): ...`. Alt+Caps+digit runs that file on demand. Top-row and keypad
numbers select the same slot, independently of Num Lock. No file means an empty
slot. YCC lists and plays combos; there is no recording or code editor in its UI.
Status reads Python syntax/NAME without importing or executing the file.

Use explicit argument lists with `subprocess`, explicit workspace paths, and
raise an exception on failure. Wait for actual readiness where a next action
depends on a window/process. Do not use fixed sleep delays as readiness checks.
No resident AI process or input capture is started by this feature.

For two Codex CLIs, AI can define `run()` to launch two terminal processes with
`subprocess.Popen(["kitty", "--directory", "/absolute/workspace", "codex"])`.
Choose the real workspace when authoring the combo; this is an example, not an
installed action.
