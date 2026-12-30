# Linux Custom Тохиргоонууд

Энэ хавтсанд миний Linux системийн зөвхөн идэвхтэй ашиглаж буй бүх custom тохиргоо, скрипт, хэрэгслүүд болон нэмэлт файлууд хадгалагдана.

Байршил: /mnt/work/Code/Linux/
GitHub: https://github.com/yesunbileg/Linux

## Гол дүрэм

Энэ хавтсанд ажилладаггүй, хуучирсан, backup, түр зуурын болон илүүц кодуудыг ОГТ ХАДГАЛАХГҮЙ.

- Шинээр туршилт хийх эсвэл хуучин файл хадгалах шаардлагатай бол энэ хавтаснаас гадуур байрлуулна.
- Ашиглахаа больсон, эвдэрсэн эсвэл орлуулагдсан тохиргоо болон скриптийг шууд устгана.
- Зөвхөн одоогийн систем дээр бодитоор ажиллаж байгаа, цэгцтэй файлууд энд байна.

## Шинэчлэлтийн зарчим

- Системийн шинэчлэлт (yay, pacman) хийхэд суурь багцууд хэвийн шинэчлэгдэнэ; ямар нэгэн зөрчил гарвал зөвхөн энэ Linux хавтас доторх custom хэсэг л эвдэрнэ, үндсэн систем хэвийн ажиллана.
- Суурь болон custom тохиргоог тусгаарласнаар илүүц код байлгахгүй дүрэмтэй 100% нийцэж, update хийхэд чимээгүй хуучрахгүй.
- Нэг custom хэсэг эвдэрсэн ч үлдсэн систем хэвийн асаад явах бүтэцтэй байлгана.

## Хавтасны бүтэц

~~~text
/mnt/work/Code/Linux/
├── README.md
├── AGENTS.md
├── desktop/                (дэлгэцийн орчин ба тохиргоо)
│   ├── caelestia/          (quickshell, hypr-user.lua [pcall], hypr-vars.lua, yesko-restored.lua, systemd/)
│   ├── hyprland/           (идэвхтэй lua тохиргоо + scripts/switch-workspace-fast.sh)
│   └── wallpapers/         (тусдаа yesunbileg/Wallpapers repo — .gitignore)
├── core/                   (Control Center үндсэн систем)
│   ├── cli/                (yesko CLI ба dashboard)
│   ├── gui/                (QML GUI дизайн ба компонент)
│   ├── backend/            (yesko-control backend)
│   ├── runtime/            (Hyprland session болон IPC)
│   └── doctor/             (system doctor болон dnsctl)
├── features/               (бие даасан бүх feature/апп)
│   ├── screen-to-text/     (OCR дэлгэцээс текст унших)
│   ├── hotkey-to-text/     (Caps/Alt text hotkeys)
│   ├── touchpad/           (four-finger-ocr gesture)
│   ├── battery/            (батерейны цэнэглэлтийн хяналт)
│   ├── calculator/         (custom calculator)
│   ├── anime-english/      (Anime English overlay)
│   └── terminal-hotkeys/   (phone, pc, auto-copy-shell)
├── tools/                  (өдөр тутмын CLI, Thunar туслах скриптүүд)
└── NEW RUST FIRST/         (new-rust төсөл)
~~~
