#!/usr/bin/env bash
set -Eeuo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
script="$root/bin/screen-to-text"
preprocess="$root/bin/preprocess-image.py"
tsv_to_text="$root/bin/tsv-to-text.py"
area_config="$root/bin/area-config.py"

bash -n "$script"
help_output="$($script --help)"
grep -Fq 'Super+Shift+T' <<<"$help_output"
grep -Fq 'Super+R' <<<"$help_output"
grep -Fq -- '--saved-area' <<<"$help_output"
grep -Fq 'constant padding' <<<"$help_output"
grep -Fq 'SCREEN_TO_TEXT_PSM' <<<"$help_output"
grep -Fq 'default: 3' <<<"$help_output"
grep -Fq 'SCREEN_TO_TEXT_SELECTION_TIMEOUT      default: 60' <<<"$help_output"
grep -Fq 'SCREEN_TO_TEXT_CAPTURE_TIMEOUT        default: 10' <<<"$help_output"
python3 - "$preprocess" "$tsv_to_text" "$area_config" <<'PY'
import ast
import sys
for source in sys.argv[1:]:
    ast.parse(open(source, encoding="utf-8").read(), filename=source)
PY

fake_bin="$(mktemp -d)"
trap 'rm -rf -- "$fake_bin"' EXIT
for command_name in awk grep mktemp timeout wc tr mkdir rmdir stat date; do
    printf '#!/usr/bin/env bash\nexec /usr/bin/%s "$@"\n' "$command_name" >"$fake_bin/$command_name"
    chmod +x "$fake_bin/$command_name"
done

# The single saved area is schema-validated, atomically replaced, and backed
# up before each update.
python3 "$area_config" self-test | grep -Fq 'PASS:'
area_file="$fake_bin/capture-area.json"
SCREEN_TO_TEXT_AREA_FILE="$area_file" "$script" --area-status \
    | grep -Fq '"configured":false'
SCREEN_TO_TEXT_AREA_FILE="$area_file" "$script" --area-save -12 34 640 240 \
    | grep -Fq '"configured":true'
SCREEN_TO_TEXT_AREA_FILE="$area_file" python3 "$area_config" geometry \
    | grep -Fxq -- '-12,34 640x240'
[[ -f "$fake_bin/capture-area.backup.json" ]] || {
    printf 'saved-area backup was not created\n' >&2
    exit 1
}
if SCREEN_TO_TEXT_AREA_FILE="$area_file" "$script" --area-save 0 0 0 240 >/dev/null 2>&1; then
    printf 'invalid saved-area width unexpectedly passed\n' >&2
    exit 1
fi

# Preprocessing: fixed padding, fixed 1.5x default, tiny RGB image, and RGBA.
fixture="$fake_bin/fixture.png"
python3 - "$fixture" <<'PY'
from PIL import Image
import sys
Image.new("RGB", (2, 3), "white").save(sys.argv[1], format="PNG")
PY
prepared="$fake_bin/prepared.png"
SCREEN_TO_TEXT_PADDING=20 SCREEN_TO_TEXT_SCALE=1.5 \
    python3 "$preprocess" "$fixture" "$prepared"
python3 - "$prepared" <<'PY'
from PIL import Image
import sys
image = Image.open(sys.argv[1])
assert image.size == (63, 64), image.size
assert image.mode == "RGB", image.mode
PY
rgba="$fake_bin/rgba.png"
python3 - "$rgba" <<'PY'
from PIL import Image
import sys
Image.new("RGBA", (1, 1), (255, 255, 255, 128)).save(sys.argv[1], format="PNG")
PY
python3 "$preprocess" --padding 0 --scale 1.5 "$rgba" "$fake_bin/rgba-out.png"
python3 - "$fake_bin/rgba-out.png" <<'PY'
from PIL import Image
import sys
image = Image.open(sys.argv[1])
assert image.size == (2, 2), image.size
assert image.mode == "RGBA", image.mode
PY
python3 "$preprocess" --padding 0 --scale 2 "$fixture" "$fake_bin/tiny-out.png"
python3 - "$fake_bin/tiny-out.png" <<'PY'
from PIL import Image
import sys
assert Image.open(sys.argv[1]).size == (4, 6)
PY
if python3 "$preprocess" --padding -1 "$fixture" "$fake_bin/invalid.png" >/dev/null 2>&1; then
    printf 'negative padding unexpectedly passed\n' >&2
    exit 1
fi
if python3 "$preprocess" --scale 0 "$fixture" "$fake_bin/invalid-scale.png" >/dev/null 2>&1; then
    printf 'zero scale unexpectedly passed\n' >&2
    exit 1
fi

# TSV layout/confidence: low-confidence words remain in a readable sentence;
# line breaks, paragraph gaps, Unicode, and blank word rows are preserved.
layout_tsv="$fake_bin/layout.tsv"
python3 - "$layout_tsv" <<'PY'
from pathlib import Path
import sys
rows = [
    "level page_num block_num par_num line_num word_num left top width height conf text",
    "5 1 1 1 1 1 0 0 10 10 95.0 First",
    "5 1 1 1 1 2 12 0 10 10 20.0 low",
    "5 1 1 1 2 1 0 20 10 10 90.0 Second",
    "5 1 1 2 1 1 0 40 10 10 92.0 New",
    "5 1 1 2 1 2 12 40 10 10 91.0 paragraph",
    "5 1 1 2 1 3 24 40 10 10 90.0 Монгол",
    "5 1 1 2 1 4 36 40 10 10 90.0 ",
]
Path(sys.argv[1]).write_text("\n".join("\t".join(row.split(" ")) for row in rows) + "\n", encoding="utf-8")
PY
layout_text="$fake_bin/layout.txt"
python3 "$tsv_to_text" --min-confidence 35 "$layout_tsv" "$layout_text"
[[ "$(<"$layout_text")" == $'First low\nSecond\n\nNew paragraph Монгол' ]] || {
    printf 'TSV layout output mismatch: %q\n' "$(<"$layout_text")" >&2
    exit 1
}
bad_tsv="$fake_bin/bad.tsv"
python3 - "$bad_tsv" <<'PY'
from pathlib import Path
import sys
Path(sys.argv[1]).write_text(
    "level\tpage_num\tblock_num\tpar_num\tline_num\tword_num\tleft\ttop\twidth\theight\tconf\ttext\n"
    "5\t1\t1\t1\t1\t1\t0\t0\t10\t10\t10\tgarbled\n", encoding="utf-8")
PY
python3 "$tsv_to_text" --min-confidence 35 "$bad_tsv" "$fake_bin/bad.txt"
[[ ! -s "$fake_bin/bad.txt" ]] || { printf 'globally bad OCR was accepted\n' >&2; exit 1; }
python3 "$tsv_to_text" --min-confidence 35 /dev/null "$fake_bin/empty.txt"
[[ ! -s "$fake_bin/empty.txt" ]] || { printf 'empty OCR was accepted\n' >&2; exit 1; }
if python3 "$tsv_to_text" --min-confidence 101 "$layout_tsv" "$fake_bin/invalid-conf.txt" >/dev/null 2>&1; then
    printf 'invalid confidence unexpectedly passed\n' >&2
    exit 1
fi
if python3 "$tsv_to_text" --min-confidence nan "$layout_tsv" "$fake_bin/invalid-nan-conf.txt" >/dev/null 2>&1; then
    printf 'NaN confidence unexpectedly passed\n' >&2
    exit 1
fi

cat >"$fake_bin/tesseract" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "--list-langs" ]]; then
    printf 'List of available languages in /tmp:\neng\nmon\n'
    exit 0
fi
if [[ "${!#:-}" == "tsv" ]]; then
    if [[ -n "${SCREEN_TO_TEXT_TEST_EXPECTED_PSM:-}" && " $* " != *" --psm ${SCREEN_TO_TEXT_TEST_EXPECTED_PSM} "* ]]; then
        exit 42
    fi
    if [[ "${SCREEN_TO_TEXT_TEST_OCR:-good}" == "bad" ]]; then
        cat <<'TSV'
level	page_num	block_num	par_num	line_num	word_num	left	top	width	height	conf	text
5	1	1	1	1	1	0	0	10	10	10.0	unreadable
TSV
    else
        cat <<'TSV'
level	page_num	block_num	par_num	line_num	word_num	left	top	width	height	conf	text
1	1	0	0	0	0	0	0	40	30	-1
5	1	1	1	1	1	0	0	10	10	95.0	Hello
5	1	1	1	1	2	12	0	10	10	20.0	ignored
5	1	1	1	2	1	0	12	10	10	90.0	world
TSV
    fi
fi
EOF
chmod +x "$fake_bin/tesseract"
cat >"$fake_bin/slurp" <<'EOF'
#!/usr/bin/env bash
[[ "${SCREEN_TO_TEXT_TEST_NO_SLURP:-0}" != "1" ]] || exit 88
printf '0,0 40x30\n'
EOF
chmod +x "$fake_bin/slurp"

# YCC's Set area action opens slurp and persists the selected geometry without
# running OCR or requiring the user to know X/Y values.
selected_area_file="$fake_bin/selected-area.json"
PATH="$fake_bin:$PATH" SCREEN_TO_TEXT_AREA_FILE="$selected_area_file" \
    "$script" --area-select-save | grep -Fq '"configured":true'
SCREEN_TO_TEXT_AREA_FILE="$selected_area_file" python3 "$area_config" geometry \
    | grep -Fxq '0,0 40x30'

cat >"$fake_bin/grim" <<'EOF'
#!/usr/bin/env bash
[[ -z "${SCREEN_TO_TEXT_TEST_GRIM_ARGS:-}" ]] || printf '%s\n' "$*" >"$SCREEN_TO_TEXT_TEST_GRIM_ARGS"
cp -- "$SCREEN_TO_TEXT_TEST_IMAGE" "${!#}"
EOF
chmod +x "$fake_bin/grim"
cat >"$fake_bin/wl-copy" <<'EOF'
#!/usr/bin/env bash
cat >"$SCREEN_TO_TEXT_TEST_CLIPBOARD"
EOF
chmod +x "$fake_bin/wl-copy"
cat >"$fake_bin/notify-send" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"${SCREEN_TO_TEXT_TEST_NOTIFICATIONS:-/dev/null}"
EOF
chmod +x "$fake_bin/notify-send"

# Full pipeline uses PSM 3 by default, retains the low-confidence word, and
# writes only recognized text to the clipboard.
PATH="$fake_bin:$PATH" "$script" --self-test | grep -Fq 'PASS:'
for invalid in 'eng;bad'; do
    if PATH="$fake_bin:$PATH" SCREEN_TO_TEXT_LANGUAGES="$invalid" "$script" --self-test >/dev/null 2>&1; then
        printf 'invalid language selection unexpectedly passed\n' >&2
        exit 1
    fi
done
for invalid_var in \
    'SCREEN_TO_TEXT_PADDING=-1' \
    'SCREEN_TO_TEXT_SCALE=0' \
    'SCREEN_TO_TEXT_MIN_CONF=101' \
    'SCREEN_TO_TEXT_PSM=99'; do
    if env "$invalid_var" PATH="$fake_bin:$PATH" "$script" --self-test >/dev/null 2>&1; then
        printf 'invalid configuration unexpectedly passed: %s\n' "$invalid_var" >&2
        exit 1
    fi
done
PATH="$fake_bin:$PATH" SCREEN_TO_TEXT_PSM=7 "$script" --self-test | grep -Fq 'PASS:'

clipboard="$fake_bin/clipboard.txt"
notifications="$fake_bin/notifications-pipeline.txt"
PATH="$fake_bin:$PATH" XDG_RUNTIME_DIR="$fake_bin/runtime-pipeline" \
    SCREEN_TO_TEXT_TEST_IMAGE="$fixture" SCREEN_TO_TEXT_TEST_CLIPBOARD="$clipboard" \
    SCREEN_TO_TEXT_TEST_NOTIFICATIONS="$notifications" \
    SCREEN_TO_TEXT_TEST_EXPECTED_PSM=3 \
    "$script" >/dev/null 2>&1
[[ "$(<"$clipboard")" == $'Hello ignored\nworld' ]] || {
    printf 'pipeline output mismatch: %q\n' "$(<"$clipboard")" >&2
    exit 1
}
[[ "$(/usr/bin/wc -l <"$notifications")" -eq 1 ]] || {
    printf 'successful OCR did not send exactly one notification\n' >&2
    exit 1
}
grep -Fq 'Text copied' "$notifications"

# Super+R's saved-area mode must use the persisted geometry directly and must
# never invoke slurp.
saved_clipboard="$fake_bin/clipboard-saved.txt"
grim_args="$fake_bin/grim-args.txt"
PATH="$fake_bin:$PATH" XDG_RUNTIME_DIR="$fake_bin/runtime-saved" \
    SCREEN_TO_TEXT_AREA_FILE="$area_file" SCREEN_TO_TEXT_TEST_NO_SLURP=1 \
    SCREEN_TO_TEXT_TEST_GRIM_ARGS="$grim_args" SCREEN_TO_TEXT_TEST_IMAGE="$fixture" \
    SCREEN_TO_TEXT_TEST_CLIPBOARD="$saved_clipboard" \
    SCREEN_TO_TEXT_TEST_NOTIFICATIONS="$fake_bin/notifications-saved.txt" \
    "$script" --saved-area >/dev/null 2>&1
[[ "$(<"$saved_clipboard")" == $'Hello ignored\nworld' ]] || {
    printf 'saved-area OCR output mismatch\n' >&2
    exit 1
}
grep -Fq -- '-g -12,34 640x240 ' "$grim_args"

# An unconfigured saved area is a bounded error and must not touch clipboard.
printf 'sentinel' >"$saved_clipboard"
if PATH="$fake_bin:$PATH" XDG_RUNTIME_DIR="$fake_bin/runtime-unconfigured" \
    SCREEN_TO_TEXT_AREA_FILE="$fake_bin/not-configured.json" \
    SCREEN_TO_TEXT_TEST_NO_SLURP=1 SCREEN_TO_TEXT_TEST_IMAGE="$fixture" \
    SCREEN_TO_TEXT_TEST_CLIPBOARD="$saved_clipboard" \
    SCREEN_TO_TEXT_TEST_NOTIFICATIONS="$fake_bin/notifications-unconfigured.txt" \
    "$script" --saved-area >/dev/null 2>&1; then
    printf 'unconfigured saved area unexpectedly passed\n' >&2
    exit 1
fi
[[ "$(<"$saved_clipboard")" == sentinel ]] || {
    printf 'unconfigured saved area overwrote the clipboard\n' >&2
    exit 1
}
grep -Fq 'Saved OCR area is not configured' "$fake_bin/notifications-unconfigured.txt"

# Unreadable OCR must never overwrite an existing clipboard.
printf 'sentinel' >"$clipboard"
PATH="$fake_bin:$PATH" XDG_RUNTIME_DIR="$fake_bin/runtime-bad" \
    SCREEN_TO_TEXT_TEST_IMAGE="$fixture" SCREEN_TO_TEXT_TEST_CLIPBOARD="$clipboard" \
    SCREEN_TO_TEXT_TEST_NOTIFICATIONS="$fake_bin/notifications-bad.txt" \
    SCREEN_TO_TEXT_TEST_OCR=bad "$script" >/dev/null 2>&1
[[ "$(<"$clipboard")" == sentinel ]] || {
    printf 'unreadable OCR overwrote the clipboard\n' >&2
    exit 1
}
[[ "$(/usr/bin/wc -l <"$fake_bin/notifications-bad.txt")" -eq 1 ]] || {
    printf 'unreadable OCR did not send exactly one notification\n' >&2
    exit 1
}
grep -Fq 'No readable text found' "$fake_bin/notifications-bad.txt"

# Capture timeout is bounded and reported as a backend failure.
cat >"$fake_bin/grim" <<'EOF'
#!/usr/bin/env bash
exec sleep 10
EOF
chmod +x "$fake_bin/grim"
if PATH="$fake_bin:$PATH" XDG_RUNTIME_DIR="$fake_bin/runtime-capture-timeout" \
    SCREEN_TO_TEXT_CAPTURE_TIMEOUT=1 SCREEN_TO_TEXT_TEST_NOTIFICATIONS="$fake_bin/notifications-capture-timeout.txt" \
    "$script" >/dev/null 2>&1; then
    printf 'capture timeout unexpectedly passed\n' >&2
    exit 1
fi
grep -Fq 'Screen to Text failed' "$fake_bin/notifications-capture-timeout.txt"

# A cancelled selector must not leave the single-capture workflow hanging.
cat >"$fake_bin/slurp" <<'EOF'
#!/usr/bin/env bash
exec sleep 10
EOF
chmod +x "$fake_bin/slurp"
if ! PATH="$fake_bin:$PATH" XDG_RUNTIME_DIR="$fake_bin/runtime-timeout" \
    SCREEN_TO_TEXT_SELECTION_TIMEOUT=1 \
    /usr/bin/timeout 5s "$script" >/dev/null 2>&1; then
    printf 'selector timeout did not release the OCR workflow\n' >&2
    exit 1
fi

# If the launcher is killed while slurp is open, the next run must reclaim the
# stale PID lock instead of reporting a permanently busy capture.
marker="$fake_bin/selector-starts"
cat >"$fake_bin/slurp" <<'EOF'
#!/usr/bin/env bash
printf 'started\n' >>"$SCREEN_TO_TEXT_TEST_MARKER"
exec sleep 2
EOF
chmod +x "$fake_bin/slurp"
PATH="$fake_bin:$PATH" XDG_RUNTIME_DIR="$fake_bin/runtime-stale" \
    SCREEN_TO_TEXT_TEST_MARKER="$marker" SCREEN_TO_TEXT_SELECTION_TIMEOUT=20 \
    /usr/bin/timeout 1s "$script" >/dev/null 2>&1 || true
if ! PATH="$fake_bin:$PATH" XDG_RUNTIME_DIR="$fake_bin/runtime-stale" \
    SCREEN_TO_TEXT_TEST_MARKER="$marker" SCREEN_TO_TEXT_SELECTION_TIMEOUT=1 \
    /usr/bin/timeout 5s "$script" >/dev/null 2>&1; then
    printf 'stale PID lock could not be reclaimed\n' >&2
    exit 1
fi
if [[ ! -s "$marker" ]] || [[ "$(/usr/bin/wc -l <"$marker")" -lt 2 ]]; then
    printf 'stale-lock test did not start a second capture\n' >&2
    exit 1
fi

# Contention is an internal guard, not a user-facing notification storm.
mkdir -p "$fake_bin/runtime-stale/screen-to-text.lock.d"
lock_output="$(PATH="$fake_bin:$PATH" XDG_RUNTIME_DIR="$fake_bin/runtime-stale" "$script" 2>&1)"
if [[ -n "$lock_output" ]]; then
    printf 'lock contention unexpectedly produced user-facing output\n' >&2
    exit 1
fi
printf 'PASS: screen-to-text checks\n'
