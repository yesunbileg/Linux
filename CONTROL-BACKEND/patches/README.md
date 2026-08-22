# Integration anchors

`yesko-control update reapply` owns three marked integration blocks:

- the `modules/yesko` import and `YeskoIntegration {}` instance in Caelestia's `shell.qml`;
- the `caelestia:yesko` global binding in Hyprland's generated `.conf` binding file;
- the equivalent `hl.bind` in the active Hyprland Lua binding file.

Everything else is copied from the project-owned `qml/yesko` overlay. Reapply fails closed when a required Nexus component or patch anchor is missing.

Reapply also installs three user-local runtime anchors without copying source
outside the repository unnecessarily:

- `~/.local/bin/yesko-control` links to the project launcher;
- `~/.local/libexec/yesko-control/auth-broker` is an atomically installed,
  generated native executable;
- `~/YESKO-CONTROL-CENTER` links to the active checkout so installed QML can
  reach project-local user data without a host-absolute source path.
