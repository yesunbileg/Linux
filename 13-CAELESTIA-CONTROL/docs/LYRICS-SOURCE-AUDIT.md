# Lyrics source audit

## Built-in lookup order

Caelestia's native `Lyrics` service receives the active player's artist, title,
album, and duration. It debounces the load, cancels an older request, restores
the per-track preference, then searches LRCLIB and NetEase for candidates.

When the preferred backend is `Auto`, the playback path is:

    Local -> LRCLIB -> NetEase -> no lyrics

The chain only advances after a request error, an empty result, or a result
without parseable synced lines. If the user selects a concrete backend in the
Services settings, that backend does not fall through to the others.

## Source details

- Local first checks the configured lyrics directory for
  `Artist - Title.lrc`, then recursively scans for a matching filename.
- LRCLIB `/api/get` uses artist, title, optional album, and rounded duration.
  Candidate search uses `/api/search`; only entries with lyrics are listed.
- NetEase searches five songs, picks the first artist substring match, then
  requests `/api/song/lyric`.
- LRCLIB and NetEase responses are cached under
  `$XDG_CACHE_HOME/caelestia/lyrics/<backend>/`; the selected candidate is
  remembered per track under `$XDG_STATE_HOME/caelestia/lyrics/lyrics_map.json`.
- A selected online candidate is loaded from cache first, then fetched by id.

## Why a song can have no lyrics

1. Player metadata is empty, abbreviated, remixed, or uses a different artist
   spelling than the provider.
2. Local filenames do not match the exact sanitized artist/title pattern.
3. LRCLIB has a record but no `syncedLyrics`, only plain lyrics, or a duration
   mismatch.
4. NetEase's five-result search has no artist substring match.
5. Network/API failure, rate limiting, stale cookies, or a provider response
   that has no parseable timestamps.
6. A concrete preferred backend was selected, so native fallback is disabled.

## Added YouTube caption path

The `YouTube` action in the Lyrics menu invokes the owned
`13-CAELESTIA-CONTROL/bin/lyrics-library youtube-captions` helper. It searches the
first five yt-dlp results, scores artist/title similarity, penalizes karaoke,
cover, and instrumental results, and refuses a weak match. It prefers authored
captions, falls back to auto-captions, converts VTT cues to timestamped LRC,
and atomically saves `Artist - Title.lrc` into `/mnt/work/media/lyrics/`.

This path deliberately becomes a local file after import. That keeps the
stock Caelestia backend ABI unchanged, makes the result available offline, and
avoids treating an uncertain YouTube match as an automatically trusted live
lyrics backend.

## Change boundary

Untouched original behavior:

- The native `Lyrics` engine and its Local/LRCLIB/NetEase priority chain.
- `LyricList.qml`, including line selection and timestamp seek.
- Native cache, offset, candidate selection, and per-track preference storage.

Added around the engine:

- `LyricsInfo.qml` UI grouping and manual buttons.
- `LocalLyrics.qml` bridge plus the owned `lyrics-library` helper.
- Floating panel drag/resize/transparent-surface controls.
- Tear-off integration in `LyricsAndSelector`, `Interactions`, and `Regions`.

There is no watcher or track-change hook that invokes import, paste, save, or
yt-dlp. Those paths are reachable only from an explicit user action in the
Lyrics menu.
