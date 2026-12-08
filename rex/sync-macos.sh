#!/bin/sh
# macOS imports Ghostty terminal colors; its native UI derives its own theme surfaces.
set -e

[ "$("${UNAME_BIN:-uname}" -s)" = Darwin ] || exit 0
repo=${1:-"$HOME/.dotfiles"}
source_theme="$repo/rex/themes/dimmed_monokai.ini"
[ -f "$source_theme" ] || exit 0
rex_bin=${REX_BIN:-rex}
command -v "$rex_bin" >/dev/null 2>&1 || exit 0
state_dir=${REX_THEME_STATE_DIR:-"$HOME/Library/Application Support/dotfiles/rex"}
stamp="$state_dir/.imported-theme.ini"
script_stamp="$state_dir/.imported-sync.sh"
if cmp -s "$source_theme" "$stamp" && cmp -s "$0" "$script_stamp"; then exit 0; fi
mkdir -p "$state_dir"
# Rex names an imported theme after the file. Never feed it Windows-only UI keys.
theme_file="$state_dir/Dimmed Monokai"
awk '
  $1 == "background" || $1 == "foreground" { print $1 " = " $3 }
  $1 == "cursor" { print "cursor-color = " $3 }
  $1 == "cursor_text" { print "cursor-text = " $3 }
  $1 == "terminal_selection_background" { print "selection-background = " $3 }
  $1 == "terminal_selection_foreground" { print "selection-foreground = " $3 }
  $1 ~ /^colors\[[0-9]+\]$/ {
    index_text = $1
    gsub(/[^0-9]/, "", index_text)
    print "palette = " index_text "=" $3
  }
' "$source_theme" > "$theme_file"
# A stopped app or an older client leaves the stamp untouched, so startup retries.
if "$rex_bin" 'do' client.theme.import "path=$theme_file" >/dev/null 2>&1 &&
   "$rex_bin" 'do' client.setting.themes.dark.palette 'value=Dimmed Monokai' >/dev/null 2>&1 &&
   "$rex_bin" 'do' client.setting.interface.appearance.scheme value=dark >/dev/null 2>&1 &&
   "$rex_bin" 'do' client.setting.interface.appearance.style value=classic >/dev/null 2>&1 &&
   "$rex_bin" 'do' client.setting.interface.appearance.tint value=true >/dev/null 2>&1 &&
   "$rex_bin" 'do' client.setting.terminal.colors.contrast value=false >/dev/null 2>&1 &&
   "$rex_bin" 'do' client.setting.terminal.colors.display_p3 value=false >/dev/null 2>&1; then
  cp "$source_theme" "$stamp"
  cp "$0" "$script_stamp"
else
  printf '%s\n' 'Rex theme sync pending; open Rex and start a new shell to retry.' >&2
fi
