# YESKO CONTROL CENTER — CANONICAL RULES

**Version: 2026-08-25 · v4**

YCC = YESKO Control Center. YESKO Linux дээр өөрийн хийсэн жижиг feature/tool-үүдээ хадгалж, зохион байгуулж, ашигладаг personal system; GitHub нь backup + version history.

1. **Structure:** Root-ийн бүх feature 2-digit numbered folder-т байна (`01-CLI-DESIGN`, `02-GUI-DESIGN`, `03-SCREEN-TO-TEXT`, … `09-...`, `10-...`, … `16-MACRO-RECORDER`). **Нэг feature = нэг canonical numbered root folder:** шинэ feature-ийн backend/source/config/runtime/test/docs бүгд тухайн нэг folder дотроо байна; өөр feature folder дотор nested feature үүсгэхгүй, implementation-ийг олон folder-т тараахгүй. Shared GUI/backend/installer folder-т зөвхөн тухайн feature рүү холбох minimal registry, manifest, adapter, launcher integration байна; business logic болон duplicate code орохгүй. `OTHER` root folder байхгүй; `Others` зөвхөн GUI tab. Design folder-ууд presentation only.

2. **Architecture:** `GUI → ~/.local/bin/yesko-control → Python backend → feature backend`. GUI шууд system command ажиллуулахгүй. `PageRegistry` ба `PageCompRegistry` ижил дараалалтай. YESKO Runtime нь daemon/polling/хэрэггүй timer үүсгэхгүй.

3. **Others:** Нэг top-level tab дотор хоёр internal section байна. `Features` нь тусдаа launch/run action хийхгүй informational card-ууд; card бүрийн title, summary, folder/owner, details-ийг `Edit → Save/Cancel`-аар өөрчилж, `04-CONTROL-BACKEND/data/other-features.json`-д atomic хадгална. `Hotkeys` section нь хэрэглэгчийн байнга ашигладаг shortcut note-уудыг local файлд atomic байдлаар хадгалж, `Save/Edit/Delete` хийх боломжтой. Calculator, Screen to Text зэрэг feature-үүдийн backend ownership нь өөрийн numbered folder-т хэвээр.

4. **Integration:** Stock Caelestia source-г шууд өөрчлөхгүй; import/reuse/adapter/YESKO integration layer ашиглана. Touchpad-ийн gesture ownership Caelestia/Hyprland-д байна: зөвхөн tracked native preference болох 3-хуруу дээшийн last-special reopen нэмэгдэж, 3-хуруу доош Caelestia default хэвээр байна. `Super+Y` нь singleton YCC нээнэ. `yesko-control` canonical CLI: `snapshot`, `status`, `action`, `task`, `update`.

5. **Safety/state:** Duplicate task start/output mixing-ээс хамгаална. Active task close нэг safety flow ашиглана; `Escape` task stop хийхгүй. GUI fake success/status/% харуулахгүй; real % байхгүй бол stage/`Step X of Y`, unknown бол neutral/loading. Page state navigation хооронд хадгалагдана. Macro state нь atomic metadata index + тусдаа checksum-тай compact per-slot payload ашиглаж, rename/status үед бусад slot-ийг rewrite/decompress хийхгүй; хуучин schema migration original backup үлдээнэ.

6. **Backup/update:** Restore-оос өмнө safety snapshot авна; backup schema compatibility хадгална. Update: `authentication → snapshot → preflight → update → reapply → verify`; partial failure-г success гэж үзэхгүй.

7. **Git:** Бүх custom source/design/config/docs/user data/backup/history Git-д орно. Зөвхөн generated cache, `__pycache__`, temporary/runtime file, machine-specific secret/token Git-д орохгүй.

8. **Change rule:** Зөв folder-т, duplicate code-гүй өөрчилнө. Commit-ийн өмнө `git status → make -C 04-CONTROL-BACKEND check → validators`; дараа нь descriptive commit → `git push origin main`. Save нь atomic, өөрчлөлт backup/compatibility/rollback-тай байна; шалгалт амжилттай болсны дараа apply/reapply хийнэ.

9. **Stability/performance:** Feature бүрийг аль болох simple, stable, predictable байлгана. GUI алдаа гарвал заавал мэдэгдэнэ; гацахгүй, хуучин/буруу state-ийг зөв мэт харуулахгүй, failure үед safe/neutral state руу шилжинэ. Ерөнхий goal нь маш stable ажиллах ба idle CPU/RAM/GPU/background activity-ийг аль болох ~0-д ойр байлгах; хэрэггүй polling/timer/animation/background process үүсгэхгүй.
