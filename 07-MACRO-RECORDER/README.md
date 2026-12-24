# YESKO code combos

- Alt+1…9 pastes clipboard-history item 1…9; Alt+0 pastes item 10.
- Alt+Caps+0…9 runs the matching AI-authored `combos/<digit>.py`.
- Top-row and keypad numbers behave identically regardless of Num Lock.
- Caps alone toggles Caps Lock. Alt+letters retains saved text shortcuts.

The shared native Caps engine owns shortcuts. `yesko-macro status --json` lists
10 slots without executing code; `check --slot N` validates a slot and
`play --slot N` executes it. Recording, input-device capture,
and UI editing have been removed. Existing recordings remain inert in their
old state directory and are included in the pre-change archive.

See `combos/README.md` for the code contract. No daemon is used.
