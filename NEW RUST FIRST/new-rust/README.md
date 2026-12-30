# YESKO — Rust дээр дахин бүтээсэн хувилбар

Нэг on-demand binary (`yesko`, ~1.3MB, зөвхөн libc-д холбогддог) + жижиг Quickshell цонх + нэг Hyprland plugin.
Daemon нь зөвхөн 4 хуруут tap (event дээр блоклодог), timer нь зөвхөн "100% then 80%" идэвхтэй үед.

## Бүтэц

| Зам | Үүрэг |
|---|---|
| `src/hypr.rs` | Hyprland socket1 IPC, Lua provider (`eval`, `dispatch hl.dsp.*`) |
| `src/clip.rs` | Clipboard-ийн бүх MIME-ийг хадгалж → paste → сэргээх |
| `src/ocr.rs` | Caelestia picker → padding + 1.5x → Tesseract → clipboard |
| `src/hotkeys.rs`, `macros.rs` | Text/history/combo, plugin-ий Lua mapping, rollback |
| `src/battery.rs`, `dns.rs`, `root.rs` | sysfs, NextDNS, root helper (тогтмол verb л авна) |
| `src/touchpad.rs`, `phone.rs` | 4-finger tap, pointer тохиргоо, adb/scrcpy |
| `shell/` | `qs -c yesko` UI, Caelestia өнгөний template |
| `plugin/` | `caps-text.so` (Hyprland ABI тул C++) |

## Upstream-аас баталгаажуулсан зүйл (`../Other`)

- Socket1: `j/activewindow`, `reload`, `configerrors`, `eval`; Lua үед `dispatch X` = `hl.dispatch(X)`.
- `hl.dsp.send_shortcut({ mods, key, window })`.
- `caelestia screenshot region -q -s PATH` — stock picker, patch хэрэггүй.
- `~/.config/caelestia/templates/` → `~/.local/state/caelestia/theme/`.
- Plugin: `g_pInputManager` гэх мэт нь upstream-д `Input::mgr()`, `Seat::mgr()`, `SessionLock::mgr()` болсон.

## Суулгах (Arch + Hyprland Lua config)

```bash
sudo pacman -S --needed rust tesseract wl-clipboard cliphist slurp grim
cargo build --release
./target/release/yesko install
./target/release/yesko migrate ../Old
```

Дараа нь:

1. `~/.config/caelestia/hypr-user.lua`-аас **хуучин YESKO мөрүүдийг** (text-hotkeys, screen-to-text, action-macros,
   touchpad) устгана — үгүй бол хоёр caps plugin зэрэг ачаалагдана. Хуучин systemd unit, `~/.local/bin` link-үүдийг зогсооно.
2. `yesko install`-ийн хэвлэсэн `dofile(...)` мөрийг нэмнэ.
3. `make -C ~/.local/share/yesko/plugin && yesko hotkey apply`
4. `systemctl --user enable --now yesko-touchpad` (хэрэглэгч `input` group + `/dev/uinput` эрхтэй байх)
5. `yesko install --system`

`migrate` нь snippet, combo, tessdata, tap shortcut-ийг **хуулна**; хуучин файлд гар хүрэхгүй.
`hyprctl reload` амжилтгүй бол тохиргооны файл өмнөх хэвэндээ буцна.

## Шалгасан / шалгаагүй

Шалгасан: `cargo test` (17), `cargo clippy -D warnings`, caps state/keymap C++ тест,
`tests/e2e/clipboard.sh` (headless sway + хуурамч Hyprland socket), install/migrate/set/delete туршилт,
UI-г Quickshell **stub**-тай render хийсэн, Lua syntax.

**Шалгаагүй (жинхэнэ машин дээр шалгах ёстой):** `caps-text.so` compile (Hyprland header энд байхгүй),
жинхэнэ Quickshell, Hyprland, Caelestia picker, батерей, uinput/touchpad, pkexec, DNS, adb/scrcpy.

Upstream нь development хувилбарууд. Таны суулгасан хувилбар хуучин бол plugin compile болохгүй,
`caelestia screenshot` ажиллахгүй байж болно (OCR тэр үед `slurp`+`grim` руу шилжинэ).

## Хараахан ШИЛЖҮҮЛЭЭГҮЙ (`../Old`-д хэвээр)

- 06 Calculator (C++/Qt), 08 Anime English
- 09 terminal helpers (`yesko-auto-copy-shell` гэх мэт)
- Phone: хадгалсан төхөөрөмж, USB-ээр Wi-Fi тохируулах, audio unmute, TUI
- NextDNS auto-failover, System Doctor audit, updater/snapshot/restore
- CLI dashboard/pet, "Others" tab-ийн тэмдэглэл
- `caelestia-compat-057` доторх picker-ээс бусад өөрчлөлт (bar workspaces, window info, idle г.м.)

Эдгээрийг хэрэглэдэг бол хуучин checkout-оо устгаж болохгүй.

**Нууцлал:** хуучин repo-д таны snippet текстүүд git-д орсон байна. Шинэ хувилбар тэдгээрийг
`~/.local/share/yesko/` дотор, repo-оос гадуур хадгална. GitHub repo public бол шалгаарай.
