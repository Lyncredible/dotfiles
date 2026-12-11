#!/bin/sh
# Stub-driven macOS theme import, runnable on macOS, Linux and Git Bash.
set -eu
repo=$(CDPATH='' cd -- "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
mkdir -p "$tmp/bin" "$tmp/dots/rex/themes"
cp "$repo/rex/themes/dimmed_monokai.ini" "$tmp/dots/rex/themes/"
export REX_THEME_STATE_DIR="$tmp/state with spaces" REX_TEST_CALLS="$tmp/calls"
export REX_BIN="$tmp/bin/rex" UNAME_BIN="$tmp/bin/uname"
cat > "$UNAME_BIN" <<'STUB'
#!/bin/sh
echo "${REX_TEST_OS:-Darwin}"
STUB
cat > "$REX_BIN" <<'STUB'
#!/bin/sh
printf '%s\n' "$*" >> "$REX_TEST_CALLS"
[ "${REX_TEST_FAIL:-0}" = 0 ]
STUB
chmod +x "$REX_BIN" "$UNAME_BIN"
sync_theme() { env "$@" sh "$repo/rex/sync-macos.sh" "$tmp/dots"; }
fail() { echo "FAIL: $*" >&2; exit 1; }

sync_theme REX_TEST_OS=Linux
[ ! -e "$tmp/calls" ] || fail 'Linux invoked a client action'
sync_theme REX_BIN="$tmp/missing"
[ ! -e "$REX_THEME_STATE_DIR" ] || fail 'missing app created state'
sync_theme REX_TEST_FAIL=1 2> "$tmp/warning"
[ ! -e "$REX_THEME_STATE_DIR/.imported-theme.ini" ] || fail 'failed import was stamped'
grep -q 'sync pending' "$tmp/warning" || fail 'missing retry message'
: > "$tmp/calls"
sync_theme
[ "$(wc -l < "$tmp/calls" | tr -d ' ')" = 7 ] || fail 'missing client actions'
cmp -s "$tmp/dots/rex/themes/dimmed_monokai.ini" \
  "$REX_THEME_STATE_DIR/.imported-theme.ini" || fail 'stamp differs'
theme="$REX_THEME_STATE_DIR/Dimmed Monokai"
[ "$(grep -c '^palette = ' "$theme")" = 16 ] || fail 'missing ANSI colors'
grep -q '^palette = 6=#578fa4$' "$theme" || fail 'prompt teal changed'
grep -q '^background = #1f1f1f$' "$theme" || fail 'background changed'
grep -q '^cursor-color = #f83e19$' "$theme" || fail 'cursor changed'
if grep -q 'surface_color\|text_color' "$theme"; then fail 'Windows UI keys leaked'; fi
sync_theme
[ "$(wc -l < "$tmp/calls" | tr -d ' ')" = 7 ] || fail 'unchanged theme reimported'
echo '# update' >> "$tmp/dots/rex/themes/dimmed_monokai.ini"
sync_theme
[ "$(wc -l < "$tmp/calls" | tr -d ' ')" = 14 ] || fail 'update not imported'
echo 'Rex macOS theme integration passed'
