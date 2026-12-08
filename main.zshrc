GREP_BIN="${GREP_BIN:-grep}"
TMUX_BIN="${TMUX_BIN:-tmux}"
GIT_BIN="${GIT_BIN:-git}"
PROC_VERSION_FILE="${PROC_VERSION_FILE:-/proc/version}"
UV_BIN="${UV_BIN:-uv}"
FZF_BIN="${FZF_BIN:-fzf}"
GO_BIN="${GO_BIN:-go}"
SUBL_BIN="${SUBL_BIN:-subl}"
DOTFILES_OSTYPE="${DOTFILES_OSTYPE:-$OSTYPE}"
MACOS_SUBL="${MACOS_SUBL:-/Applications/Sublime Text.app/Contents/SharedSupport/bin/subl}"
FZF_APT_KEY_BINDINGS="${FZF_APT_KEY_BINDINGS:-/usr/share/doc/fzf/examples/key-bindings.zsh}"

configure_antigen() {
  if ! acquire_antigen_cache_lock; then
    printf 'Error: Failed to acquire antigen lock, cannot proceed safely\n' >&2
    return 1
  fi

  # Zsh's always block releases on return, failure, and interruption without
  # replacing the caller's traps. Process exit also releases the native lock.
  {
    source ~/.antigen/antigen.zsh || return

    # Keep our custom terminal title instead of oh-my-zsh's termsupport title.
    DISABLE_AUTO_TITLE="true"

    antigen use oh-my-zsh || return

    # Plugins from oh-my-zsh
    antigen bundle command-not-found || return
    antigen bundle common-aliases || return
    antigen bundle colored-man-pages || return
    antigen bundle extract || return
    antigen bundle git || return
    antigen bundle sublime || return
    antigen bundle z || return

    # Plugins from zsh-users
    antigen bundle zsh-users/zsh-autosuggestions || return
    antigen bundle zsh-users/zsh-completions || return
    antigen bundle zsh-users/zsh-syntax-highlighting || return

    antigen theme romkatv/powerlevel10k || return
    antigen apply || return
    wait_for_antigen_compile

    # Updates reset caches and modify bundles, so they share initialization's lock.
    if [[ "${DOTFILES_UPDATED:-0}" -eq 1 ]]; then
      printf 'Updating antigen...\n'
      antigen selfupdate
      antigen update
    fi
  } always {
    release_antigen_cache_lock
  }
}

is_wsl() {
  # WSL1 writes "Microsoft", WSL2 "microsoft".
  [[ -r "$PROC_VERSION_FILE" && "$(<"$PROC_VERSION_FILE")" == *[Mm]icrosoft* ]]
}

# A desktop you sit at: macOS, WSL (the Windows desktop), or Linux with a display.
# SSH sessions are CLI, even with X forwarding.
has_gui() {
  [[ -z "$SSH_CONNECTION" && -z "$SSH_TTY" ]] || return 1
  [[ "$DOTFILES_OSTYPE" == darwin* || -n "$DISPLAY" || -n "$WAYLAND_DISPLAY" ]] || is_wsl
}

# Sublime Text in a GUI session when it is installed, else vim. whence -p skips the
# oh-my-zsh sublime plugin's subl function, which git can't run from EDITOR.
selected_editor() {
  if has_gui; then
    if is_wsl; then
      if wslsubl --installed; then
        printf 'wslsubl -n -w\n'
        return
      fi
    elif whence -p "$SUBL_BIN" >/dev/null; then
      printf '%s -n -w\n' "${(q)SUBL_BIN}"
      return
    elif [[ "$DOTFILES_OSTYPE" == darwin* && -x "$MACOS_SUBL" ]]; then
      printf '%s -n -w\n' "${(q)MACOS_SUBL}"
      return
    fi
  fi
  printf 'vim\n'
}

configure_editor() {
  export EDITOR
  EDITOR="$(selected_editor)"
}

setup_path() {
  path=(
    "$HOME/bin"
    "$HOME/.local/bin"
    "/usr/local/bin"
    "/usr/local/sbin"
    "/opt/homebrew/bin"
    $path
  )
}

setup_node() {
  if [ -d "$HOME/.nodenv" ]; then
    export PATH="$HOME/.nodenv/bin:$PATH"
    eval "$(nodenv init -)"
  fi
}

setup_go() {
  command_exists "$GO_BIN" || return 0
  export GOPATH="${GOPATH:-$HOME/go}"
  export PATH="$PATH:$GOPATH/bin"
}

setup_ruby() {
  if [ -d "$HOME/.rbenv" ]; then
    export PATH="$HOME/.rbenv/bin:$PATH"
    eval "$(rbenv init -)"
  fi
}

warn_if_uv_missing() {
  if [[ "$NO_UV" != "true" ]] && ! command_exists "$UV_BIN"; then
    printf 'WARNING: uv is not installed\n'
  fi
}

configure_homebrew() {
  export HOMEBREW_NO_ANALYTICS=1
  export HOMEBREW_NO_ENV_HINTS=1
}

configure_terminal_capabilities() {
  # SSH preserves TERM but often drops richer terminal hints like COLORTERM.
  # Restore truecolor detection for Ghostty-launched TUIs in remote shells.
  if [[ -n "$SSH_CONNECTION" && "$TERM" == "xterm-ghostty" && -z "$COLORTERM" ]]; then
    export COLORTERM=truecolor
  fi
}

sync_claude_settings() {
  merge_dotfiles_json_settings \
    "$HOME/.dotfiles/claude/settings.json" \
    "$HOME/.claude/settings.json" \
    "$HOME/.claude/.dotfiles-settings.json"
}

sync_antigravity_settings() {
  local config_dir="$HOME/.gemini/antigravity-cli"
  merge_dotfiles_json_settings \
    "$HOME/.dotfiles/antigravity/settings.json" \
    "$config_dir/settings.json" \
    "$config_dir/.dotfiles-settings.json"
}

sync_opencode_settings() {
  local config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/opencode"
  local theme="$HOME/.dotfiles/opencode/themes/dimmed-monokai.json"
  if [[ -f "$theme" ]]; then
    "$MKDIR_BIN" -p "$config_dir/themes"
    ln -sfn "$theme" "$config_dir/themes/dimmed-monokai.json"
  fi
  merge_dotfiles_json_settings \
    "$HOME/.dotfiles/opencode/cli.json" \
    "$config_dir/cli.json" \
    "$config_dir/.dotfiles-cli.json"
}

sync_codex_settings() {
  merge_codex_settings \
    "$HOME/.dotfiles/.codex/config.toml.dist" \
    "$HOME/.codex/config.toml"
}

# Personalized clone when multiple github keys are present
function lynclone() {
  local git_url="$1"
  local lync_url="${git_url/github.com:/github.lync:}"
  local repo_name="${git_url##*/}"
  repo_name="${repo_name%.git}"

  "$GIT_BIN" clone "$lync_url" || return 1
  cd "$repo_name" || return 1
  "$GIT_BIN" config user.name 'Yuan Liu'
  "$GIT_BIN" config user.email lyncredible@outlook.com
  "$GIT_BIN" config commit.gpgsign false
}

# Update SSH agent on every command prompt in TMUX
_update_ssh_agent() {
  local var
  var=$("$TMUX_BIN" show-environment | "$GREP_BIN" '^SSH_AUTH_SOCK=') || return 0
  eval "export $var"
}

register_tmux_ssh_hook() {
  if [[ -n "$TMUX" ]]; then
    precmd_functions+=(_update_ssh_agent)
  fi
}

configure_ulimit() {
  # Raise a low open-file limit (macOS defaults to 256); never lower a higher one.
  local wanted=2560
  if [[ "$(ulimit -n)" != unlimited ]] && (( $(ulimit -n) < wanted )); then
    ulimit -n "$wanted" 2>/dev/null
  fi
  return 0
}

source_aliases() {
  # aliases - note there is a hard-coded assumption of .dotfiles directory
  source ~/.dotfiles/.aliases
}

source_p10k() {
  # Load Powerlevel10k
  [[ ! -f ~/.dotfiles/.p10k.zsh ]] || source ~/.dotfiles/.p10k.zsh
}

source_fzf() {
  # Modern fzf integration (fzf >= 0.48.0)
  # This method is preferred as it's maintained by fzf itself
  if command_exists fzf && fzf --zsh >/dev/null 2>&1; then
    eval "$(fzf --zsh)"
  # Fallback: fzf via Homebrew
  elif [ -f ~/.fzf.zsh ]; then
    source ~/.fzf.zsh
  # Fallback: fzf via apt on Ubuntu
  elif [ -f "$FZF_APT_KEY_BINDINGS" ]; then
    source "$FZF_APT_KEY_BINDINGS"
  fi
}

warn_if_fzf_missing() {
  if ! command_exists "$FZF_BIN"; then
    printf 'WARNING: fzf is not installed\n'
  fi
}

pasteinit() {
  # This speeds up pasting w/ autosuggest
  # https://github.com/zsh-users/zsh-autosuggestions/issues/238
  OLD_SELF_INSERT=${${(s.:.)widgets[self-insert]}[2,3]}
  zle -N self-insert url-quote-magic # I wonder if you'd need `.url-quote-magic`?
}

pastefinish() {
  zle -N self-insert "$OLD_SELF_INSERT"
}
configure_paste_behavior() {
  zstyle :bracketed-paste-magic paste-init pasteinit
  zstyle :bracketed-paste-magic paste-finish pastefinish

  # https://github.com/zsh-users/zsh-autosuggestions/issues/351
  ZSH_AUTOSUGGEST_CLEAR_WIDGETS+=(bracketed-paste)
}

function reset-terminal() {
  # Reset the prompt, useful after abnormal exit from tmux
  stty sane < /dev/tty
  tput reset
  zle redisplay
}
configure_reset_terminal() {
  zle -N reset-terminal
  bindkey '^Z' reset-terminal
}

# `podman ps` is far wider than a terminal: it publishes every pod port on the
# pod's infra container, and prints fully qualified image names carrying a
# registry and sometimes a sha256 digest. Drop PORTS and COMMAND, and shorten
# IMAGE to repo/name:tag, unless the caller asked for a specific output shape.
podman() {
  if [[ "$1" == ps && "$*" != *--format* && "$*" != *-q* ]]; then
    shift
    local img='{{$i := index (split .Image "@") 0}}'
    img+='{{if gt (len (split $i "/")) 1}}'
    img+='{{join (slice (split $i "/") 1) "/"}}'
    img+='{{else}}{{$i}}{{end}}'
    command podman ps --format \
      "table {{.ID}}\t${img}\t{{.CreatedHuman}}\t{{.Status}}\t{{.Names}}" "$@"
  else
    command podman "$@"
  fi
}

setup_whereami() {
  export WHEREAMI=$("$HOME/.local/bin/whereami" 2>/dev/null \
    || hostname -s 2>/dev/null || echo "unknown")
}

set_terminal_title() {
  precmd_functions+=(_set_terminal_title_precmd)
  preexec_functions+=(_set_terminal_title_preexec)
}

_set_terminal_title_precmd() {
  print -Pn "\e]0;%n@${WHEREAMI}:%~\a"
}

_set_terminal_title_preexec() {
  # Inside tmux, set-titles-string handles appending the command
  [ -n "$TMUX" ] && return
  local cmd="${1%% *}"
  case "$cmd" in
    zsh|bash|sh|fish|less|more|cat) return ;;
    *) print -Pn "\e]0;%n@${WHEREAMI}:%~:${cmd}\a" ;;
  esac
}

configure_editor
setup_path
setup_whereami
setup_node
setup_go
setup_ruby
warn_if_uv_missing
configure_homebrew
configure_terminal_capabilities
sync_claude_settings
sync_antigravity_settings
sync_opencode_settings
sync_codex_settings
if [[ -f "$HOME/.dotfiles/rex/sync-macos.sh" ]]; then
  sh "$HOME/.dotfiles/rex/sync-macos.sh" "$HOME/.dotfiles"
fi
register_tmux_ssh_hook
set_terminal_title
configure_ulimit
source_aliases
configure_antigen
source_p10k
source_fzf
warn_if_fzf_missing
configure_paste_behavior
configure_reset_terminal
