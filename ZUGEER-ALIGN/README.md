# ZUGEER-ALIGN

`zugeer-align` aligns transparent PNG sprite frames while leaving source files unchanged.

- Runtime source: `bin/zugeer-align`
- Direct command: `zugeer-align <png-frame-folder>`
- Dashboard route: YESKO Own Tool 6
- `--self-test` confirms that ImageMagick and the required local commands are available.

The only system-side integration is the command symlink at
`~/.local/bin/zugeer-align`, which points back to this project-local source.
