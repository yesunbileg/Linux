# YESKO Control Center — Agent Rules

**Version: 2026-09-18 · v11**

YCC бол YESKO Linux-ийн personal feature/tool system; энэ repo нь canonical
source, GitHub нь backup + version history.

## Source ба бүтэц

- YCC-ийн өөрийн бичсэн жинхэнэ code бараг 100% энэ folder дотор байна. Гадна
  талд зөвхөн generated runtime, cache, temporary file, secret болон external
  dependency байж болно.
- `01-YCC-CORE/` нь GUI/CLI presentation, shared adapter/runtime, AI-only
  System Doctor болон DNS-ийг эзэмшинэ. Бие даасан feature бүр root-ийн нэг
  zero-padded numbered folder-т source/backend/config/runtime contract/test/docs-оо
  бүхэлд нь хадгална; nested эсвэл duplicate implementation үүсгэхгүй.
- Repo source нь canonical. `~/.config`/`~/.local` бол зөвхөн generated/reapplied
  runtime layer, source copy биш. Folder rename хийхдээ registry, manifest,
  docs, tests, installer бүх reference-ийг нэг өөрчлөлтөөр шинэчилнэ.
- Macro logic зөвхөн `09-MACRO-RECORDER/`, browser userscript logic зөвхөн
  `10-YESKO-BROWSER/` дотор байна. Root `OTHER` folder байхгүй; `Others` бол
  зөвхөн GUI tab.

## Architecture ба UI

- Canonical flow: `GUI → ~/.local/bin/yesko-control → Python backend → feature
  backend`. GUI system command шууд ажиллуулахгүй. `PageRegistry` ба
  `PageCompRegistry` ижил дараалалтай байна.
- Top-level дараалал: `Input`, `Macros`, `Phone`, `Insomnia`, `Browser
  Scripts`, `Anime English`, `Others`. Media болон in-app Git/Commits action
  байхгүй.
- `Browser Scripts` fixed userscript бүрийг editable reference card болгоно;
  script logic GUI дотор ажиллуулахгүй. `Others` нь `Features`/`Hotkeys`-тай:
  Power = 3 charging mode, NextDNS = нэг toggle, Syncthing = нэг Open action.
- System Doctor нь user page/feature биш, AI-ийн on-demand audit interface.
- Shared UI metadata-г `01-YCC-CORE/03-CONTROL-BACKEND/data/`, feature state-г
  тухайн canonical feature-ийн data contract-аар atomic хадгална.

## Feature invariants

- Wallpaper нь бүхэлдээ stock Caelestia-ийн ownership. Хуучин wallpaper
  patch/controller-ийг дахин суулгахгүй. Stock Caelestia source-г шууд patch хийхгүй; local adapter/overlay/rebuild
  ашиглана. Swipe ownership Caelestia/Hyprland-д үлдэнэ: 3-up last-special,
  3-down default. `04-TOUCHPAD-GESTURES` зөвхөн stationary 4-finger tap;
  ажиллуулах shortcut-ийг хэрэглэгч GUI-ээс record хийгээд atomic хадгална.
- `11-ANIME-ENGLISH`: `.learning.json`/`.json` source нь translation + study гэсэн
  хоёр popup-ыг ашиглана; plain `.srt` source нь subtitle text-ээ translation-style
  ганц popup дээр харуулна. On/Off, Alt+E overlay toggle, pause-with-overlay нь
  source type-оос үл хамааран ижил үйлчилнэ.
- `02-SCREEN-TO-TEXT`: зөвхөн silent one-off `Super+Shift+T → slurp → grim →
  padding → 1.5x → Tesseract eng+mon → normalize → wl-copy → copied
  notification`; saved area болон `Super+R` байхгүй.
- `14-Y-EDITOR` нь modified Swappy source, build, selector backend-ийг бүхэлд
  нь эзэмшинэ. Runtime `y-editor` binary generated; `swappy` launcher нь GUI
  toggle-ийн atomic state-аар Y Editor эсвэл system Swappy-г сонгоно.
- `15-INSOMNIA` нь timed awake session-ийг user systemd manager дахь түр
  sleep/idle/handle-lid-switch inhibitor ба calendar timer-аар удирдана.
  Байнгын daemon эсвэл privileged power тохиргоо нэмэхгүй. Таг хаахад
  компьютер сэрүүн үлдээж Codex/GPT зэрэг ажлыг үргэлжлүүл. Session идэвхтэй
  үед таг хаахад зөвхөн дотоод дэлгэцийг унтрааж, audio output-уудыг mute
  хийнэ; нээхэд өмнөх төлөвийг сэргээ. App freeze/blocklist, keyboard гэрэл,
  батарей/температурын удирдлага нэмэхгүй.
- `09-MACRO-RECORDER` owns AI-authored `combos/0.py` through `9.py`.
  Alt+Caps+number runs code on demand; Alt+number pastes clipboard history.
  Top-row/keypad numbers are equivalent independently of Num Lock. No input
  recorder or UI code editor. Status must not execute combo code. Old recording
  data stays inert; no daemon or resident AI is needed.
- `XF86Calculator` singleton YCC нээнэ; `Super+XF86Calculator` native Calculator
  нээнэ. Canonical CLI verbs: `snapshot`, `status`,
  `action`, `task`, `update`.

## Safety, update, Git

- Duplicate task/output mixing-ээс хамгаална. Active-task close нэг safety
  flow ашиглана; `Escape` task stop хийхгүй. Fake success/status/% хориглоно:
  real % байхгүй бол stage/`Step X of Y`, unknown бол neutral/loading.
- Save atomic байна. Restore-оос өмнө safety snapshot; schema compatibility,
  rollback хадгална. Update flow: `authentication → snapshot → update →
  stock-to-local rebuild check → current-target preflight → reapply → verify`.
  Status нь repair/mutation хийхгүй. Source/runtime hash зөрүүг ил тод харуулна.
  Partial failure-г success гэж үзэхгүй; шалгалт pass болсны дараа apply хийнэ.
- `/mnt/work/ARCHIVE` бол inert history only: normal runtime/status уншихгүй,
  boundary давсан symlink байхгүй, code execute/import/source хийхгүй. Restore
  хийсний дараа л live location дахь code ашиглагдана.
- Custom source/design/config/docs/user data Git-д орно. Historical backup нь
  checkout-д биш ARCHIVE-д; live recovery copy data contract-ын хэсэг бол Git-д
  үлдэнэ. Generated cache, `__pycache__`, temp/runtime, machine secret/token-ийг
  Git-д хийхгүй.
- Removal/refactor-ын өмнө source, runtime, registry, installer, docs, tests-ийн
  ownership/reference audit хийнэ; зөвшөөрсөн scope-оос гадуур устгахгүй.
- Commit-ийн өмнө `git status → make -C 01-YCC-CORE/03-CONTROL-BACKEND check →
  validators`. Commit/push зөвхөн terminal-аас хийнэ.
- YCC GUI-ийн privileged action бүр graphical password popup ашиглана. Dismiss
  хийсэн prompt-ийг хэрэглэгчээс асуулгүй дахин оролдохгүй. Retired sudoers
  `on`/`off` terminal commands болон helper-ийг дахин сэргээхгүй.

## Stability

- Simple, stable, predictable байлгаж, алдааг ил тод харуулан safe/neutral state
  руу шилжинэ. Idle CPU/RAM/GPU/background activity-ийг ~0-д ойр байлгаж,
  хэрэггүй daemon, polling, timer, animation, resident AI үүсгэхгүй.
