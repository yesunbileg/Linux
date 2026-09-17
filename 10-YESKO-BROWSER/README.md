# YESKO-BROWSER

Canonical source for YESKO browser userscripts and browser-side workflow audits.

The scripts are standalone browser integrations; YCC only presents editable
reference cards and does not execute userscript logic inside QML. Current source
includes ChatGPT shortcut/export helpers, universal subtitle copy, and the
`yt-dlp` command builder.

Userscript installation/runtime remains browser-owned. Keep canonical editable
source in this folder and do not duplicate the script logic in the Control
Center backend or GUI.
