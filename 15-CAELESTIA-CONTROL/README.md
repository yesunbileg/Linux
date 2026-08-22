# CAELESTIA-CONTROL

Caelestia dashboard-ийн update-safe хувийн өөрчлөлтүүдийг эзэмшинэ.

Lyrics source-ийн дараалал, fallback, missing-result шалтгаан, yt-dlp замын
тайлбар: `docs/LYRICS-SOURCE-AUDIT.md`.

## Floating lyrics

Media tab дахь `Lyrics` гарчгийг чирэхэд эхлээд хөнгөн header proxy pointer-ийг
1:1 дагана. Сулласны дараа л бүтэн lyric panel яг тэр байрлалд үүсэж, dashboard
хаагдана. Floating panel-ийн header-ийг дахин чирж байрлалыг солино; `×` нь
panel-ийг хаана. `DragHandler` absolute scene coordinate ашигладаг тул dashboard-
ийн deform transform болон hover-close нь drag-ийг таслахгүй.

Panel нь тусдаа layer window үүсгэдэггүй. Caelestia-ийн одоо байгаа `drawers`
surface дотор exact screen coordinate-оор байрлаж, зөвхөн өөрийн тэгш өнцөгтөд
input авна. Dashboard болон floating view хоёулаа stock `LyricList.qml`-ийг
ашигладаг тул lyric мөр дээр дарах seek logic нэг shared component хэвээр байна.
Floating panel-ийн баруун доод буланг чирж хэмжээг өөрчилж болно. Media tab-ийн
Lyrics menu дахь `Transparent background` toggle нь panel surface/border-ийг
шууд асааж, унтраана.

Runtime state:

    config/floating-lyrics.json

- `x`, `y`, `screen`: хамгийн сүүлд сулласан байрлал
- `width`, `height`: хамгийн сүүлд сонгосон panel хэмжээ
- `transparentBackground`: panel surface/border харагдах эсэх
- `visible`: floating lyric нээлттэй эсэх

Бүх drag тогтмол 1:1: pointer 1 px хөдлөхөд proxy/panel 1 px хөдөлнө. Edge clamp
нь зөвхөн drop дуусах үед хийгдэнэ.

## Local lyrics library

Synced local lyrics-ийн update-safe сан:

    /mnt/work/media/lyrics/

Caelestia config дахь `paths.lyricsDir` энэ замыг заана. Media tab-ийн `⋮`
цэснээс:

- timestamp-тай `.lrc` файл import хийх;
- synced LRC text paste хийж шинээр үүсгэх;
- сонгосон LRCLIB/NetEase хувилбарыг local сан руу хадгалах;
- yt-dlp-ээр тохирох YouTube video-ийн authored/auto captions-ийг local `.lrc`
  болгон хадгалах;
- lyric candidate хувилбар сонгох;
- sync offset-ийг ±250 ms өөрчлөх/тэглэх;
- санг нээх болон lyrics refresh хийх боломжтой.

Файл `Artist - Title.lrc` нэрээр atomic write хийгдэнэ. Timestamp байхгүй plain
text-ийг helper хадгалахгүй. Management helper:

    bin/lyrics-library

YouTube captions нь эхлээд artist/title-той хамгийн сайн тохирох эхний 5 search
result-ийг score хийж, karaoke/cover/instrumental үр дүнг бууруулна. Manual
caption-ийг auto-caption-оос түрүүлж сонгоно; баталгаатай match олдохгүй бол
хадгалахгүй.

Noninteractive шалгалт:

    tests/test_lyrics_library.py

`16-WALLPAPER-CONTROL/bin/caelestia-reapply-wallpaper-loop` нь package update-ийн
дараа wallpaper болон floating-lyrics patch-ийг хамтад нь compatibility шалгаж,
local Caelestia tree-д хэрэглэнэ.
