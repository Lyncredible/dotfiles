#!/bin/sh
# shellcheck shell=bash disable=SC2016,SC2154,SC2317,SC2329

setup() {
  create_test_root
  ZSH_BIN=$(command -v zsh)
  TEST_PATH="$TEST_BIN:/bin:/usr/bin"
  PROC_VERSION_FILE="$TEST_HOME/proc-version"
  export PROC_VERSION_FILE
  unset SSH_CONNECTION TMUX TEST_RUN_DOTFILES_UPDATED TEST_RUN_NO_UV TERM COLORTERM
  unset SSH_TTY DISPLAY WAYLAND_DISPLAY TEST_OSTYPE

  mkdir -p \
    "$TEST_HOME/.dotfiles/claude" \
    "$TEST_HOME/.claude" \
    "$TEST_HOME/.dotfiles/.codex" \
    "$TEST_HOME/.antigen" \
    "$TEST_HOME/no-fzf"

  cp "$SHELLSPEC_PROJECT_ROOT/main.zshrc" "$TEST_HOME/.dotfiles/main.zshrc"
  cp "$SHELLSPEC_PROJECT_ROOT/common.sh" "$TEST_HOME/.dotfiles/common.sh"

  cat > "$TEST_HOME/.dotfiles/.aliases" <<'FILE'
# test aliases
alias dotfiles_test_alias="alias works"
FILE

  cat > "$TEST_HOME/.dotfiles/.p10k.zsh" <<'FILE'
# test p10k
printf 'p10k\n' >> "$HOME/.startup_order"
FILE

  cat > "$TEST_HOME/.dotfiles/claude/settings.json" <<'JSON'
{
  "attribution": { "commit": "", "pr": "" },
  "model": "claude-opus-4-6"
}
JSON

  cat > "$TEST_HOME/.claude/settings.json" <<'JSON'
{
  "attribution": { "commit": "", "pr": "" },
  "model": "claude-opus-4-6",
  "enabledPlugins": ["foo"]
}
JSON

  cat > "$TEST_HOME/.dotfiles/.codex/config.toml.dist" <<'TOML'
plan_mode_reasoning_effort = "high"
TOML

  cat > "$TEST_HOME/.antigen/antigen.zsh" <<'FILE'
[[ ${TEST_ANTIGEN_SOURCE_FAIL:-0} == 1 ]] && return 23
antigen() {
  printf '%s\n' "$*" >> "$HOME/.antigen_calls"
  printf 'antigen:%s\n' "$*" >> "$HOME/.startup_order"
  if [[ ${TEST_VERIFY_ANTIGEN_LOCK:-0} == 1 ]]; then
    if zsh -fc '
      source "$HOME/.dotfiles/common.sh"
      ANTIGEN_LOCK_TIMEOUT=0.05
      acquire_antigen_cache_lock
    ' 2>/dev/null; then
      print -u2 -- "Unprotected Antigen command: $*"
      return 1
    fi
    printf '%s\n' "$*" >> "$HOME/.protected_antigen_calls"
  fi
  [[ ${TEST_ANTIGEN_FAIL:-} == "$*" ]] && return 23
  return 0
}
FILE

  make_stub git <<'STUB'
#!/bin/sh
printf '%s\n' "$*" >> "$HOME/.git_calls"
if [ "$1" = "clone" ]; then
  repo=${2##*/}
  repo=${repo%.git}
  mkdir -p "$repo"
fi
exit 0
STUB

  make_stub tmux <<'STUB'
#!/bin/sh
if [ "$1" = 'show-environment' ]; then
  printf 'SSH_AUTH_SOCK=%s\n' "${MOCK_SSH_AUTH_SOCK:-/tmp/mock.sock}"
fi
STUB

  make_stub nodenv <<'STUB'
#!/bin/sh
if [ "$1" = 'init' ] && [ "$2" = '-' ]; then
  printf 'export NODENV_INIT_RAN=1\n'
fi
STUB

  make_stub rbenv <<'STUB'
#!/bin/sh
if [ "$1" = 'init' ] && [ "$2" = '-' ]; then
  printf 'export RBENV_INIT_RAN=1\n'
fi
STUB

  write_fake_grep

  make_stub podman <<'STUB'
#!/bin/sh
printf '%s\n' "$*"
STUB

  make_stub hostname <<'STUB'
#!/bin/sh
echo "test-host"
STUB

  make_stub fzf <<'STUB'
#!/bin/sh
exit 0
STUB

  cat > "$TEST_HOME/.fzf.zsh" <<'FILE'
printf 'fzf-brew\n' >> "$HOME/.startup_order"
FILE

  mkdir -p "$TEST_HOME/usr-share/doc/fzf/examples"
  cat > "$TEST_HOME/usr-share/doc/fzf/examples/key-bindings.zsh" <<'FILE'
printf 'fzf-apt\n' >> "$HOME/.startup_order"
FILE

  cat > "$PROC_VERSION_FILE" <<'FILE'
Linux version
FILE
}

cleanup() {
  cleanup_test_root
}

run_main_eval() {
  HOME="$TEST_HOME" \
  XDG_CONFIG_HOME="$TEST_HOME/.config" \
  PATH="$TEST_PATH" \
  DOTFILES_UPDATED="${TEST_RUN_DOTFILES_UPDATED:-0}" \
  NO_UV="${TEST_RUN_NO_UV:-true}" \
  SSH_CONNECTION="${SSH_CONNECTION:-}" \
  SSH_TTY="${SSH_TTY:-}" \
  DISPLAY="${DISPLAY:-}" \
  WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-}" \
  DOTFILES_OSTYPE="${TEST_OSTYPE:-linux-gnu}" \
  SUBL_BIN="$TEST_BIN/subl" \
  MACOS_SUBL="$TEST_HOME/Sublime Text.app/subl" \
  TMUX="${TMUX:-}" \
  TERM="${TERM:-}" \
  COLORTERM="${COLORTERM:-}" \
  PROC_VERSION_FILE="$PROC_VERSION_FILE" \
  GIT_BIN="$TEST_BIN/git" \
  GREP_BIN="$TEST_BIN/grep" \
  TMUX_BIN="$TEST_BIN/tmux" \
  FZF_APT_KEY_BINDINGS="$TEST_HOME/usr-share/doc/fzf/examples/key-bindings.zsh" \
  "$ZSH_BIN" -c "
    hash -r
    source \"\$HOME/.dotfiles/common.sh\"
    source \"\$HOME/.dotfiles/main.zshrc\"
    $1
  "
}

Describe 'main.zshrc helper behavior'
  Before 'setup'
  After 'cleanup'

  stub_subl() {
    make_stub subl <<'STUB'
#!/bin/sh
exit 0
STUB
  }

  stub_wslsubl() {
    printf '#!/bin/sh\nexit %s\n' "$1" | make_stub wslsubl
  }

  It 'sets EDITOR to subl on a Linux desktop with Sublime Text'
    stub_subl
    WAYLAND_DISPLAY=wayland-0
    When run run_main_eval 'print -r -- "$EDITOR"'
    The status should be success
    The output should equal "$TEST_BIN/subl -n -w"
  End

  It 'sets EDITOR to vim over SSH, even with X forwarding'
    stub_subl
    SSH_CONNECTION=1
    DISPLAY=localhost:10.0
    When run run_main_eval 'print -r -- "$EDITOR"'
    The status should be success
    The output should equal 'vim'
  End

  It 'sets EDITOR to vim when only SSH_TTY marks the session as SSH'
    stub_subl
    SSH_TTY=/dev/pts/1
    DISPLAY=:0
    When run run_main_eval 'print -r -- "$EDITOR"'
    The status should be success
    The output should equal 'vim'
  End

  It 'sets EDITOR to vim on Linux without a display'
    stub_subl
    When run run_main_eval 'print -r -- "$EDITOR"'
    The status should be success
    The output should equal 'vim'
  End

  It 'sets EDITOR to vim on a desktop without Sublime Text'
    DISPLAY=:0
    When run run_main_eval 'print -r -- "$EDITOR"'
    The status should be success
    The output should equal 'vim'
  End

  It 'ignores a subl shell function, which git cannot run'
    DISPLAY=:0
    When run run_main_eval 'subl() { :; }; selected_editor'
    The status should be success
    The output should equal 'vim'
  End

  It 'sets EDITOR to wslsubl when WSL is detected and Windows Sublime Text exists'
    stub_wslsubl 0
    cat > "$PROC_VERSION_FILE" <<'FILE'
Linux version Microsoft
FILE
    When run run_main_eval 'print -r -- "$EDITOR"'
    The status should be success
    The output should equal 'wslsubl -n -w'
  End

  It 'detects WSL2, whose kernel version is lowercase'
    stub_wslsubl 0
    cat > "$PROC_VERSION_FILE" <<'FILE'
Linux version 6.6.0-microsoft-standard-WSL2
FILE
    When run run_main_eval 'print -r -- "$EDITOR"'
    The status should be success
    The output should equal 'wslsubl -n -w'
  End

  It 'sets EDITOR to vim on WSL without Windows Sublime Text'
    stub_wslsubl 1
    cat > "$PROC_VERSION_FILE" <<'FILE'
Linux version 6.6.0-microsoft-standard-WSL2
FILE
    When run run_main_eval 'print -r -- "$EDITOR"'
    The status should be success
    The output should equal 'vim'
  End

  It 'uses the app bundle subl on macOS when subl is not on PATH'
    TEST_OSTYPE=darwin25.0
    mkdir -p "$TEST_HOME/Sublime Text.app"
    printf '#!/bin/sh\n' > "$TEST_HOME/Sublime Text.app/subl"
    chmod +x "$TEST_HOME/Sublime Text.app/subl"
    When run run_main_eval 'print -r -- "$EDITOR"'
    The status should be success
    The output should equal "${TEST_HOME}/Sublime\\ Text.app/subl -n -w"
  End

  It 'raises a low open-file limit'
    When run run_main_eval 'ulimit -n 256; configure_ulimit; ulimit -n'
    The status should be success
    The output should equal '2560'
  End

  It 'keeps a higher open-file limit'
    When run run_main_eval 'ulimit -n 3000; configure_ulimit; ulimit -n'
    The status should be success
    The output should equal '3000'
  End

  It 'prepends the expected path entries and preserves existing PATH'
    When run run_main_eval '
      print -r -- "${path[1]}"
      print -r -- "${path[2]}"
      print -r -- "${path[3]}"
      print -r -- "${path[4]}"
      print -r -- "${path[5]}"
      print -r -- "${(j:\n:)path}"
    '
    The status should be success
    The output should include "$(printf '%s\n' \
      "$TEST_HOME/bin" \
      "$TEST_HOME/.local/bin" \
      '/usr/local/bin' \
      '/usr/local/sbin' \
      '/opt/homebrew/bin')"
    The output should include '/bin'
    The output should include '/usr/bin'
  End

  It 'runs nodenv init only when ~/.nodenv exists'
    mkdir -p "$TEST_HOME/.nodenv"
    When run run_main_eval 'print -r -- "${NODENV_INIT_RAN:-unset}"'
    The status should be success
    The output should equal '1'
  End

  It 'does not run nodenv init when ~/.nodenv is absent'
    When run run_main_eval 'print -r -- "${NODENV_INIT_RAN:-unset}"'
    The status should be success
    The output should equal 'unset'
  End

  It 'sets GOPATH and appends GOPATH/bin to PATH when go is installed'
    unset GOPATH
    make_stub go <<'STUB'
#!/bin/sh
STUB
    When run run_main_eval '
      print -r -- "$GOPATH"
      print -r -- "${path[-1]}"
    '
    The status should be success
    The output should equal "$(printf '%s\n' \
      "$TEST_HOME/go" \
      "$TEST_HOME/go/bin")"
  End

  It 'keeps a GOPATH that is already set'
    make_stub go <<'STUB'
#!/bin/sh
STUB
    export GOPATH="$TEST_HOME/custom-go"
    When run run_main_eval 'print -r -- "$GOPATH"'
    The status should be success
    The output should equal "$TEST_HOME/custom-go"
  End

  It 'leaves GOPATH unset without go'
    unset GOPATH
    export GO_BIN="$TEST_BIN/no-go"
    When run run_main_eval 'print -r -- "${GOPATH:-unset}"'
    The status should be success
    The output should equal 'unset'
  End

  It 'runs rbenv init only when ~/.rbenv exists'
    mkdir -p "$TEST_HOME/.rbenv"
    When run run_main_eval 'print -r -- "${RBENV_INIT_RAN:-unset}"'
    The status should be success
    The output should equal '1'
  End

  It 'does not run rbenv init when ~/.rbenv is absent'
    When run run_main_eval 'print -r -- "${RBENV_INIT_RAN:-unset}"'
    The status should be success
    The output should equal 'unset'
  End

  It 'sets Homebrew environment variables'
    When run run_main_eval '
      print -r -- "$HOMEBREW_NO_ANALYTICS"
      print -r -- "$HOMEBREW_NO_ENV_HINTS"
    '
    The status should be success
    The output should equal "$(printf '1\n1')"
  End

  It 'exports COLORTERM=truecolor for Ghostty SSH sessions when unset'
    SSH_CONNECTION=1
    TERM=xterm-ghostty
    When run run_main_eval 'print -r -- "${COLORTERM:-unset}"'
    The status should be success
    The output should equal 'truecolor'
  End

  It 'preserves existing COLORTERM for Ghostty SSH sessions'
    SSH_CONNECTION=1
    TERM=xterm-ghostty
    COLORTERM=24bit
    When run run_main_eval 'print -r -- "${COLORTERM:-unset}"'
    The status should be success
    The output should equal '24bit'
  End

  It 'does not export COLORTERM outside SSH'
    TERM=xterm-ghostty
    When run run_main_eval 'print -r -- "${COLORTERM:-unset}"'
    The status should be success
    The output should equal 'unset'
  End

  It 'does not export COLORTERM for non-Ghostty SSH sessions'
    SSH_CONNECTION=1
    TERM=xterm-256color
    When run run_main_eval 'print -r -- "${COLORTERM:-unset}"'
    The status should be success
    The output should equal 'unset'
  End

  It 'creates Claude settings from the repo file when settings.json is missing'
    rm -f "$TEST_HOME/.claude/settings.json"
    When run run_main_eval 'test -f "$HOME/.claude/settings.json" && print ok'
    The status should be success
    The output should include 'ok'
    Assert json_value_should_eq \
      "$TEST_HOME/.claude/settings.json" \
      '.model' \
      'claude-opus-4-6'
    The file "$TEST_HOME/.claude/.dotfiles-settings.json" should be exist
  End

  It 'merges the Antigravity status line on startup and keeps other settings'
    mkdir -p "$TEST_HOME/.dotfiles/antigravity" "$TEST_HOME/.gemini/antigravity-cli"
    ln -s "$(command -v jq)" "$TEST_BIN/jq"
    cp "$SHELLSPEC_PROJECT_ROOT/antigravity/settings.json" "$TEST_HOME/.dotfiles/antigravity/"
    settings="$TEST_HOME/.gemini/antigravity-cli/settings.json"
    printf '%s\n' '{"vimMode":true,"statusLine":{"padding":1}}' > "$settings"
    When run run_main_eval 'jq -r ".statusLine.type, .vimMode, .statusLine.padding" \
      "$HOME/.gemini/antigravity-cli/settings.json"'
    The status should be success
    The line 1 of output should equal 'command'
    The line 2 of output should equal 'true'
    The line 3 of output should equal '1'
    The file "$TEST_HOME/.gemini/antigravity-cli/.dotfiles-settings.json" should be exist
  End

  It 'merges the OpenCode CLI settings on startup and keeps other settings'
    mkdir -p "$TEST_HOME/.dotfiles/opencode" "$TEST_HOME/.config/opencode"
    ln -s "$(command -v jq)" "$TEST_BIN/jq"
    cp "$SHELLSPEC_PROJECT_ROOT/opencode/cli.json" "$TEST_HOME/.dotfiles/opencode/"
    cp -R "$SHELLSPEC_PROJECT_ROOT/opencode/themes" "$TEST_HOME/.dotfiles/opencode/"
    printf '%s\n' '{"animations":true,"session":{"sidebar":"auto","scrollbar":false}}' \
      > "$TEST_HOME/.config/opencode/cli.json"
    When run run_main_eval '
      jq -r ".session.sidebar, .animations, .session.scrollbar, .theme.name, .theme.mode" \
        "$HOME/.config/opencode/cli.json"'
    The status should be success
    The line 1 of output should equal 'hide'
    The line 2 of output should equal 'true'
    The line 3 of output should equal 'false'
    The line 4 of output should equal 'dimmed-monokai'
    The line 5 of output should equal 'dark'
    The file "$TEST_HOME/.config/opencode/.dotfiles-cli.json" should be exist
    The path "$TEST_HOME/.config/opencode/themes/dimmed-monokai.json" should be symlink
  End

  It 'repairs the OpenCode theme link and preserves local theme choices on repeat sync'
    mkdir -p "$TEST_HOME/.dotfiles/opencode" "$TEST_HOME/.config/opencode/themes"
    ln -s "$(command -v jq)" "$TEST_BIN/jq"
    cp -R "$SHELLSPEC_PROJECT_ROOT/opencode/." "$TEST_HOME/.dotfiles/opencode/"
    printf '%s\n' '{}' > "$TEST_HOME/.config/opencode/themes/local.json"
    When run run_main_eval '
      config="$HOME/.config/opencode/cli.json"
      jq ".theme.name = \"local\"" "$config" > "$config.tmp"
      mv "$config.tmp" "$config"
      rm "$HOME/.config/opencode/themes/dimmed-monokai.json"
      sync_opencode_settings
      jq -r .theme.name "$config"
      cmp "$HOME/.dotfiles/opencode/themes/dimmed-monokai.json" \
        "$HOME/.config/opencode/themes/dimmed-monokai.json"'
    The status should be success
    The output should equal 'local'
    The file "$TEST_HOME/.config/opencode/themes/local.json" should be exist
    The path "$TEST_HOME/.config/opencode/themes/dimmed-monokai.json" should be symlink
  End

  It 'creates Codex config from dist when config.toml is missing'
    rm -rf "$TEST_HOME/.codex"
    When run run_main_eval 'test -f "$HOME/.codex/config.toml" && print ok'
    The status should be success
    The output should include 'ok'
    The contents of file "$TEST_HOME/.codex/config.toml" \
      should equal 'plan_mode_reasoning_effort = "high"'
  End

  It 'preserves unmanaged Codex config while enforcing the plan mode default'
    mkdir -p "$TEST_HOME/.codex"
    cat > "$TEST_HOME/.codex/config.toml" <<'TOML'
model = "gpt-5.4"
plan_mode_reasoning_effort = "medium"

[projects."/Users/yuan"]
trust_level = "trusted"
TOML
    When run run_main_eval 'cat "$HOME/.codex/config.toml"'
    The status should be success
    The output should include 'model = "gpt-5.4"'
    The output should include 'plan_mode_reasoning_effort = "high"'
    The output should not include 'plan_mode_reasoning_effort = "medium"'
    The output should include '[projects."/Users/yuan"]'
  End

  It 'runs antigen update commands when DOTFILES_UPDATED=1'
    TEST_RUN_DOTFILES_UPDATED=1
    When run run_main_eval 'true'
    The status should be success
    The output should include 'Updating antigen...'
    The contents of file "$TEST_HOME/.antigen_calls" should include 'selfupdate'
    The contents of file "$TEST_HOME/.antigen_calls" should include 'update'
  End

  It 'does not run antigen update commands when DOTFILES_UPDATED=0'
    When run run_main_eval 'true'
    The status should be success
    The contents of file "$TEST_HOME/.antigen_calls" should not include 'selfupdate'
    The contents of file "$TEST_HOME/.antigen_calls" should not include 'update'
  End

  It 'holds the lock through configuration, selfupdate, and update'
    When run run_main_eval '
      TEST_VERIFY_ANTIGEN_LOCK=1
      DOTFILES_UPDATED=1
      configure_antigen
    '
    The status should be success
    The output should equal 'Updating antigen...'
    The contents of file "$TEST_HOME/.protected_antigen_calls" should include 'use oh-my-zsh'
    The contents of file "$TEST_HOME/.protected_antigen_calls" should include 'apply'
    The contents of file "$TEST_HOME/.protected_antigen_calls" should include 'selfupdate'
    The contents of file "$TEST_HOME/.protected_antigen_calls" should include 'update'
  End

  Describe 'Antigen failure cleanup'
    Parameters
      'bundle git' 'theme romkatv/powerlevel10k' ''
      'apply' 'selfupdate' ''
      'update' 'never-called' 'Updating antigen...'
    End

    It "releases the lock and propagates an Antigen failure: $1"
      When run run_main_eval "
        : > \"\$HOME/.antigen_calls\"
        TEST_ANTIGEN_FAIL='$1'
        DOTFILES_UPDATED=1
        configure_antigen
        result=\$?
        [[ -z \${_ANTIGEN_DOTFILES_LOCK_FD:-} ]] || exit 1
        acquire_antigen_cache_lock || exit 1
        release_antigen_cache_lock || exit 1
        exit \"\$result\"
      "
      The status should equal 23
      The output should equal "$3"
      The contents of file "$TEST_HOME/.antigen_calls" should not include "$2"
    End
  End

  It 'releases the lock when sourcing Antigen fails'
    When run run_main_eval '
      TEST_ANTIGEN_SOURCE_FAIL=1
      configure_antigen
      result=$?
      [[ -z ${_ANTIGEN_DOTFILES_LOCK_FD:-} ]] || exit 1
      acquire_antigen_cache_lock || exit 1
      release_antigen_cache_lock || exit 1
      exit "$result"
    '
    The status should equal 23
  End

  It 'preserves existing EXIT, INT, and TERM traps on success and failure'
    When run run_main_eval '
      trap "print EXIT-preserved" EXIT
      trap "print INT-preserved" INT
      trap "print TERM-preserved" TERM
      before=$(trap)
      configure_antigen || exit 1
      [[ $(trap) == $before ]] || exit 1
      TEST_ANTIGEN_FAIL=apply
      configure_antigen && exit 1
      [[ $(trap) == $before ]]
    '
    The status should be success
    The output should equal 'EXIT-preserved'
  End

  It 'does not source or invoke Antigen when locking is unavailable'
    When run run_main_eval '
      : > "$HOME/.antigen_calls"
      zmodload() { return 1; }
      configure_antigen
    '
    The status should equal 1
    The stderr should include 'Native file locking is unavailable'
    The stderr should include 'cannot proceed safely'
    The contents of file "$TEST_HOME/.antigen_calls" should equal ''
  End

  It 'registers _update_ssh_agent in precmd_functions when TMUX is set'
    TMUX=1
    When run run_main_eval 'print -r -- "${precmd_functions[*]}"'
    The status should be success
    The output should include '_update_ssh_agent'
  End

  It 'updates SSH_AUTH_SOCK from tmux environment'
    TMUX=1
    When run run_main_eval '_update_ssh_agent; print -r -- "$SSH_AUTH_SOCK"'
    The status should be success
    The output should equal '/tmp/mock.sock'
  End

  It 'does not register _update_ssh_agent in precmd_functions without TMUX'
    When run run_main_eval 'print -r -- "${precmd_functions[*]}"'
    The status should be success
    The output should not include '_update_ssh_agent'
  End

  It 'rewrites GitHub host and configures local git identity in lynclone'
    When run run_main_eval '
      cd "$HOME"
      lynclone git@github.com:org/repo.git
      pwd
    '
    The status should be success
    The output should equal "$TEST_HOME/repo"
    The contents of file "$TEST_HOME/.git_calls" should include 'clone git@github.lync:org/repo.git'
    The contents of file "$TEST_HOME/.git_calls" should include 'config user.name Yuan Liu'
    The contents of file "$TEST_HOME/.git_calls" \
      should include 'config user.email lyncredible@outlook.com'
    The contents of file "$TEST_HOME/.git_calls" should include 'config commit.gpgsign false'
  End

  It 'sources aliases from ~/.dotfiles/.aliases'
    When run run_main_eval 'alias dotfiles_test_alias'
    The status should be success
    The output should include 'dotfiles_test_alias='\''alias works'\'''
  End

  It 'prints uv warning when uv is missing and NO_UV is not true'
    TEST_RUN_NO_UV=false
    When run env \
      HOME="$TEST_HOME" \
      PATH="$TEST_HOME/no-fzf" \
      DOTFILES_UPDATED=0 \
      NO_UV=false \
      PROC_VERSION_FILE="$PROC_VERSION_FILE" \
      GIT_BIN="$TEST_BIN/git" \
      GREP_BIN="$TEST_BIN/grep" \
      TMUX_BIN="$TEST_BIN/tmux" \
      MKDIR_BIN="$(command -v mkdir)" \
      SLEEP_BIN="$(command -v sleep)" \
      UV_BIN="$TEST_HOME/no-fzf/uv" \
      FZF_BIN="$TEST_HOME/no-fzf/fzf" \
      "$ZSH_BIN" -c '
        source "$HOME/.dotfiles/common.sh"
        source "$HOME/.dotfiles/main.zshrc"
      '
    The status should be success
    The output should include 'WARNING: uv is not installed'
  End

  It 'prints fzf warning when fzf is missing'
    When run env \
      HOME="$TEST_HOME" \
      PATH="$TEST_HOME/no-fzf" \
      DOTFILES_UPDATED=0 \
      NO_UV=true \
      PROC_VERSION_FILE="$PROC_VERSION_FILE" \
      GIT_BIN="$TEST_BIN/git" \
      GREP_BIN="$TEST_BIN/grep" \
      TMUX_BIN="$TEST_BIN/tmux" \
      MKDIR_BIN="$(command -v mkdir)" \
      SLEEP_BIN="$(command -v sleep)" \
      FZF_BIN="$TEST_HOME/no-fzf/fzf" \
      "$ZSH_BIN" -c '
        source "$HOME/.dotfiles/common.sh"
        source "$HOME/.dotfiles/main.zshrc"
        warn_if_fzf_missing
      '
    The status should be success
    The output should include 'WARNING: fzf is not installed'
  End

  It 'defines interactive helper functions and autosuggest clear widget'
    When run run_main_eval '
      print -r -- \
        "${+functions[pasteinit]} ${+functions[pastefinish]} ${+functions[reset-terminal]}"
      print -r -- "${ZSH_AUTOSUGGEST_CLEAR_WIDGETS[*]}"
    '
    The status should be success
    The output should include '1 1 1'
    The output should include 'bracketed-paste'
  End

  It 'configures paste zstyles'
    When run run_main_eval '
      zstyle -L :bracketed-paste-magic | sed -n "1,2p"
    '
    The status should be success
    The output should include 'zstyle :bracketed-paste-magic paste-init pasteinit'
    The output should include 'zstyle :bracketed-paste-magic paste-finish pastefinish'
  End

  It 'drops the PORTS and COMMAND columns from a bare podman ps'
    When run run_main_eval 'podman ps'
    The status should be success
    The output should include '--format'
    The output should include '{{.Names}}'
    The output should not include '{{.Ports}}'
    The output should not include '{{.Command}}'
  End

  It 'shortens the image column to repo/name:tag'
    When run run_main_eval 'podman ps'
    The status should be success
    The output should include 'index (split .Image "@") 0'
    The output should include 'join (slice (split $i "/") 1) "/"'
    The output should not include '{{.Image}}'
  End

  It 'passes extra podman ps arguments through'
    When run run_main_eval 'podman ps --all'
    The status should be success
    The output should include '--all'
    The output should include '{{.Names}}'
  End

  It 'leaves an explicit podman ps format alone'
    When run run_main_eval 'podman ps --format json'
    The status should be success
    The output should equal 'ps --format json'
  End

  It 'leaves podman ps -q alone'
    When run run_main_eval 'podman ps -q'
    The status should be success
    The output should equal 'ps -q'
  End

  It 'does not touch other podman subcommands'
    When run run_main_eval 'podman images'
    The status should be success
    The output should equal 'images'
  End

  It 'registers the reset-terminal widget and keybinding'
    When run run_main_eval '
      zle -l reset-terminal
      bindkey "^Z"
    '
    The status should be success
    The output should include 'reset-terminal'
    The output should include '"^Z" reset-terminal'
  End

  It 'applies antigen before sourcing p10k config'
    When run run_main_eval '
      startup_order=$(cat "$HOME/.startup_order")
      case "$startup_order" in
        *"antigen:apply
p10k"*) print -r -- ok ;;
        *) print -r -- fail ;;
      esac
    '
    The status should be success
    The output should equal 'ok'
  End

  It 'uses fzf --zsh when available and working'
    # Setup: Create fzf stub that supports --zsh
    make_stub fzf <<'STUB'
#!/bin/sh
if [ "$1" = "--zsh" ]; then
  printf 'printf '\''fzf-modern\\n'\'' >> "$HOME/.startup_order"\n'
  exit 0
fi
exit 0
STUB

    # Remove legacy fzf files to ensure modern method is used
    rm -f "$TEST_HOME/.fzf.zsh"
    rm -rf "$TEST_HOME/usr-share"

    When run run_main_eval 'tail -n 1 "$HOME/.startup_order"'
    The status should be success
    The output should equal 'fzf-modern'
  End

  It 'falls back to ~/.fzf.zsh when fzf --zsh fails'
    # Setup: Create fzf stub that does NOT support --zsh
    make_stub fzf <<'STUB'
#!/bin/sh
if [ "$1" = "--zsh" ]; then
  exit 1
fi
exit 0
STUB

    # Remove apt file to ensure homebrew fallback is used
    rm -rf "$TEST_HOME/usr-share"

    When run run_main_eval 'tail -n 1 "$HOME/.startup_order"'
    The status should be success
    The output should equal 'fzf-brew'
  End

  It 'falls back to apt keybindings when fzf --zsh and ~/.fzf.zsh are unavailable'
    # Setup: Create fzf stub that does NOT support --zsh
    make_stub fzf <<'STUB'
#!/bin/sh
if [ "$1" = "--zsh" ]; then
  exit 1
fi
exit 0
STUB

    # Remove homebrew file to ensure apt fallback is used
    rm -f "$TEST_HOME/.fzf.zsh"

    When run run_main_eval 'tail -n 1 "$HOME/.startup_order"'
    The status should be success
    The output should equal 'fzf-apt'
  End

  It 'does not source multiple fzf configurations'
    # Setup: Create fzf stub that supports --zsh
    make_stub fzf <<'STUB'
#!/bin/sh
if [ "$1" = "--zsh" ]; then
  printf 'printf '\''fzf-modern\\n'\'' >> "$HOME/.startup_order"\n'
  exit 0
fi
exit 0
STUB

    When run run_main_eval 'grep -c "^fzf-" "$HOME/.startup_order"'
    The status should be success
    The output should equal '1'
  End

  It 'silently continues when fzf is not available'
    # Setup: Remove fzf command and all config files
    rm -f "$TEST_BIN/fzf"
    rm -f "$TEST_HOME/.fzf.zsh"
    rm -rf "$TEST_HOME/usr-share"

    When run run_main_eval 'print ok'
    The status should be success
    The output should include 'ok'
  End

  It 'exports WHEREAMI variable'
    When run run_main_eval 'print -r -- "$WHEREAMI"'
    The status should be success
    The output should not equal ''
  End

  It 'uses whereami-resolve when available on PATH'
    mkdir -p "$TEST_HOME/.local/bin"
    cat > "$TEST_HOME/.local/bin/whereami" <<'SCRIPT'
#!/bin/sh
set -e
get_short_hostname() { hostname | cut -d. -f1; }
get_identifier() {
    if command -v whereami-resolve >/dev/null 2>&1; then
        result=$(whereami-resolve 2>/dev/null) && [ -n "$result" ] && echo "$result" && return
    fi
    get_short_hostname
}
get_identifier
SCRIPT
    chmod +x "$TEST_HOME/.local/bin/whereami"
    make_stub whereami-resolve <<'STUB'
#!/bin/sh
echo "test-box.qa"
STUB
    When run run_main_eval 'print -r -- "$WHEREAMI"'
    The status should be success
    The output should include 'test-box.qa'
  End

  It 'registers terminal title hooks in precmd and preexec'
    When run run_main_eval 'print -r -- "${precmd_functions[*]} ${preexec_functions[*]}"'
    The status should be success
    The output should include '_set_terminal_title_precmd'
    The output should include '_set_terminal_title_preexec'
  End

  It 'skips preexec title update inside tmux'
    TMUX=1
    When run run_main_eval '_set_terminal_title_preexec vim'
    The status should be success
    The output should equal ''
  End

  It 'disables oh-my-zsh auto title'
    When run run_main_eval 'print -r -- "$DISABLE_AUTO_TITLE"'
    The status should be success
    The output should equal 'true'
  End
End
