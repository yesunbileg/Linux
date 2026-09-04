# Y Editor

Y Editor is YESKO's locally modified build of
[Swappy](https://github.com/jtheoof/swappy). It is selected through a small
`swappy` compatibility launcher, so existing screenshot integrations keep
calling the standard command name.

The vendored upstream source and YESKO modifications live in `upstream/`.
The imported upstream base is commit `ff7d641` (Swappy 1.8.0).
Notable local behavior includes fully opaque drawing by default and optional
shape-then-text keyboard shortcuts. The generated executable lives outside the
repository at `~/.local/bin/y-editor`.

Use `bin/y-editor-control status --json` or `set on|off`. The control file is
written atomically to `~/.config/yesko/swappy-enabled`. When disabled, the
compatibility launcher delegates to `/usr/bin/swappy`.
