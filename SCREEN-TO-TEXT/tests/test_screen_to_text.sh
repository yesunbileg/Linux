#!/usr/bin/env bash
set -Eeuo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
script="$root/bin/screen-to-text"

bash -n "$script"
help_output="$($script --help)"
grep -Fq 'SCREEN_TO_TEXT_LANGUAGES' <<<"$help_output"

fake_bin="$(mktemp -d)"
trap 'rm -rf -- "$fake_bin"' EXIT
for command_name in grim slurp tesseract wl-copy notify-send awk grep mktemp flock wc tr; do
    printf '#!/usr/bin/env bash\nexit 0\n' >"$fake_bin/$command_name"
    chmod +x "$fake_bin/$command_name"
done
cat >"$fake_bin/tesseract" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "--list-langs" ]]; then
    printf 'List of available languages in /tmp:\neng\nmon\n'
fi
EOF
chmod +x "$fake_bin/tesseract"
PATH="$fake_bin:$PATH" "$script" --self-test | grep -Fq 'PASS:'
if PATH="$fake_bin:$PATH" SCREEN_TO_TEXT_LANGUAGES='eng;bad' "$script" --self-test; then
    printf 'invalid language selection unexpectedly passed\n' >&2
    exit 1
fi
printf 'PASS: screen-to-text checks\n'
