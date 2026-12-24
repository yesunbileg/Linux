# ANIME-ENGLISH

Timeline-aware English-learning overlay backend for YCC.

## Goal

Use Caelestia's active MPRIS player position to select the matching anime subtitle cue.

The page keeps the existing `Learning file` row for enriched `.learning.json`/`.json`
data and adds a separate visible `Subtitle file (.srt)` row. Choosing a file from either
row makes that source active while preserving the other saved path. Enriched JSON keeps
the existing two-popup experience; plain SRT uses the same MPRIS timeline but shows
subtitle text in the translation-style popup and hides the empty study table. The Anime
English On/Off control, `Ctrl+Alt+E` overlay toggle, and pause-with-overlay setting apply to
both source types.

Each enriched cue may contain:

- original English subtitle
- full Mongolian translation
- vocabulary / phrases
- grammar explanation

The GUI will expose two independent floating/resizable panels:

1. Study panel: vocabulary + grammar
2. Mongolian translation panel

This feature owns its backend/data/config/tests. Stock Caelestia source is not modified.

## Data flow

Brave / MPRIS
→ Caelestia `Players.active.position`
→ current seconds
→ ANIME-ENGLISH timeline matcher
→ current learning cue
→ YCC overlay

No idle daemon and no external playerctl polling loop are required.

## Starred sentences

The study overlay has a `☆` / `⭐` toggle for the current subtitle cue.

Star writes follow the normal YESKO boundary:

`AnimeStudyPanel -> WindowFactory.backend -> yesko-control -> anime-learning`

Saved content lives under:

`data/starred/YYYY-MM-DD.json`

Each daily file contains the full learning material needed to review the
sentence later: English, Mongolian translation, vocabulary and grammar.

Storage rules:

- one stable cue identity per learning file + cue timeline + English text;
- starring the same cue again does not create a duplicate;
- unstar removes that cue from the date on which it was originally saved;
- `index.json` maps the stable cue key to its saved date for UI state;
- writes use a same-directory temporary file plus `os.replace`;
- `.backup.json` files are live recovery copies, not historical archives;
- malformed live daily data may recover from its valid live recovery copy;
- no daemon, polling service or Archive dependency is used;
- tests use `YESKO_ANIME_STARRED_DIR` so they never create live starred data.

Historical backups remain outside the checkout under the central
`/mnt/work/ARCHIVE` policy. Runtime code does not read from Archive.
