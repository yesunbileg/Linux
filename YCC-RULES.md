# YESKO CONTROL CENTER — CANONICAL RULES

**Version: 2026-08-29 · v6**

YCC = YESKO Control Center. YESKO Linux дээр өөрийн хийсэн жижиг feature/tool-үүдээ хадгалж, зохион байгуулж, ашигладаг personal system; GitHub нь backup + version history.

1. **Structure:** `01-YCC-CORE/` дотор CLI design, GUI design, shared control adapter, on-demand runtime, System Doctor/DNS байна. Бие даасан feature бүр root-ийн нэг canonical numbered folder-т backend/source/config/runtime/test/docs-оо бүхэлд нь хадгална; nested эсвэл duplicate implementation үүсгэхгүй. `09-MACRO-RECORDER`-ийн logic зөвхөн өөрийн folder-т, browser userscript logic зөвхөн `10-YESKO-BROWSER-SCRIFTS/`-т байна. `OTHER` root folder байхгүй; `Others` зөвхөн GUI tab.

2. **Architecture:** `GUI → ~/.local/bin/yesko-control → Python backend → feature backend`. GUI шууд system command ажиллуулахгүй. `PageRegistry` ба `PageCompRegistry` ижил дараалалтай. YESKO Runtime нь daemon/polling/хэрэггүй timer үүсгэхгүй.

3. **Navigation/data:** Top-level canonical дараалал нь `Input`, `Macros`, `Browser Scripts`, `Others`; Media болон in-app Commits/Git action байхгүй. `Browser Scripts` нь `10-YESKO-BROWSER-SCRIFTS/` доторх fixed userscript бүрийг Input-ийн saved-hotkey загвартай editable card/detail хэлбэрээр харуулна, script logic ажиллуулахгүй. `Others` нь `Features` ба `Hotkeys` гэсэн хоёр section-тэй; Power нь 3 charging mode, NextDNS нь нэг on/off toggle, Syncthing нь нэг Open action-аар энд ажиллана. Жижиг feature detail дээр зөвхөн зайлшгүй action байж болно. Editable data-г `01-YCC-CORE/03-CONTROL-BACKEND/data/` дотор atomic хадгална.

4. **Integration:** Stock Caelestia source-г шууд өөрчлөхгүй; import/reuse/adapter/YESKO integration layer ашиглана. Touchpad swipe ownership Caelestia/Hyprland-д байна: tracked native preference болох 3-хуруу дээшийн last-special reopen нэмэгдэж, 3-хуруу доош Caelestia default хэвээр байна. `04-TOUCHPAD-GESTURES` зөвхөн хөдөлгөөнгүй 4-хуруу tap-ийг OCR selector-т холбоно; бусад tap/swipe-г барихгүй. `09-MACRO-RECORDER` input device-г зөвхөн armed recording/playback үед нээнэ; raw finger/touch coordinates хадгалахгүй, gesture-ийг semantic action болгож, mouse/touchpad-ийн device-independent screen cursor path-ийг зөвхөн хөдөлж байх үед хамгийн ихдээ 60 Hz sample хийнэ. `Super+Y` нь singleton YCC нээнэ. `yesko-control` canonical CLI: `snapshot`, `status`, `action`, `task`, `update`.

5. **Safety/state:** Duplicate task start/output mixing-ээс хамгаална. Active task close нэг safety flow ашиглана; `Escape` task stop хийхгүй. GUI fake success/status/% харуулахгүй; real % байхгүй бол stage/`Step X of Y`, unknown бол neutral/loading. Page state navigation хооронд хадгалагдана. Macro state нь atomic metadata index + тусдаа checksum-тай compact per-slot payload ашиглаж, rename/status үед бусад slot-ийг rewrite/decompress хийхгүй; хуучин schema migration original backup үлдээнэ.

6. **Backup/update:** Restore-оос өмнө safety snapshot авна; backup schema compatibility хадгална. Update: `authentication → snapshot → preflight → update → reapply → verify`; partial failure-г success гэж үзэхгүй.

7. **Git:** Бүх custom source/design/config/docs/user data/backup/history Git-д орно. Зөвхөн generated cache, `__pycache__`, temporary/runtime file, machine-specific secret/token Git-д орохгүй.

8. **Change rule:** Зөв folder-т, duplicate code-гүй өөрчилнө. Commit-ийн өмнө `git status → make -C 01-YCC-CORE/03-CONTROL-BACKEND check → validators`; Git commit/push-ийг terminal-аас хийнэ, YCC GUI дотор Git action байхгүй. Save нь atomic, өөрчлөлт backup/compatibility/rollback-тай байна; шалгалт амжилттай болсны дараа apply/reapply хийнэ.

9. **Stability/performance:** Feature бүрийг аль болох simple, stable, predictable байлгана. GUI алдаа гарвал заавал мэдэгдэнэ; гацахгүй, хуучин/буруу state-ийг зөв мэт харуулахгүй, failure үед safe/neutral state руу шилжинэ. Ерөнхий goal нь маш stable ажиллах ба idle CPU/RAM/GPU/background activity-ийг аль болох ~0-д ойр байлгах; хэрэггүй polling/timer/animation/background process үүсгэхгүй.
