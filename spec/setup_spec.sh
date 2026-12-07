#!/bin/sh
# shellcheck shell=bash disable=SC2016,SC2317,SC2329

setup() {
  create_test_root
  mkdir -p "$TEST_HOME/.dotfiles"
  mkdir -p "$TEST_HOME/.dotfiles/claude/agents" "$TEST_HOME/.dotfiles/claude/rules"

  TEST_DOTFILES_DIR="$TEST_HOME/.dotfiles"
  TEST_CONFIG_DIR="$TEST_HOME/.config"
  TEST_ANTIGEN_DIR="$TEST_HOME/.antigen"
  TEST_PATH="$TEST_BIN:/bin:/usr/bin"
  TEST_SHELL="/bin/bash"
  unset TEST_SKIP_CHSH TEST_XDG_DATA_HOME TEST_FONT_DOWNLOAD_FAIL TEST_HERDR_APP_HOME

  write_fake_grep

  make_stub git <<'STUB'
#!/bin/sh
echo "$*" >> "$HOME/.setup_calls"
exit 0
STUB

  make_stub chsh <<'STUB'
#!/bin/sh
echo "chsh:$*" >> "$HOME/.setup_calls"
exit 0
STUB

  make_stub custom-chsh <<'STUB'
#!/bin/sh
echo "custom-chsh:$*" >> "$HOME/.setup_calls"
exit 0
STUB

  make_stub zsh <<'STUB'
#!/bin/sh
exit 0
STUB

  make_stub my-zsh <<'STUB'
#!/bin/sh
exit 0
STUB

  make_stub curl <<'STUB'
#!/bin/sh
[ "${FONT_DOWNLOAD_FAIL:-0}" = 0 ] || exit 1
while [ "$1" != --output ]; do shift; done
printf '%s\n' "$3" >> "$HOME/.font_downloads"
printf '%s\n' "$3" > "$2"
STUB

  make_stub fc-cache <<'STUB'
#!/bin/sh
exit 0
STUB

  unset TEST_UNAME TEST_ARCH TEST_JQ_BIN TEST_SHA256
  make_stub uname <<'STUB'
#!/bin/sh
if [ "$1" = -m ]; then echo "$FAKE_ARCH"; else echo "$FAKE_UNAME"; fi
STUB

  # The real sum of each jq release asset, keyed by the URL the curl stub wrote.
  make_stub sha256sum <<'STUB'
#!/bin/sh
case "$FAKE_SHA256:$(cat "$1")" in
  :*/jq-linux-amd64) sum=b1c22172dd303f3be49e935aa56aa48a8b7a46e0bc838b4997d3bb451495870f ;;
  :*/jq-linux-arm64) sum=8b85c817833814ddca00a144c33705546355afccf0cf39b188f3cdb48b852309 ;;
  :*/jq-macos-amd64) sum=e94b266e3c26690550006abe63152b782280f4e14374accdf04cbde844f00bc0 ;;
  :*/jq-macos-arm64) sum=2d75340ba57a4b4b4c8708a21c2dc8e958a48aaa8bba13b27f77f6e4c0eca07e ;;
  *) sum=$FAKE_SHA256 ;;
esac
echo "$sum  $1"
STUB

  make_stub installed-jq <<'STUB'
#!/bin/sh
exit 0
STUB
}

JQ_RELEASES=https://github.com/jqlang/jq/releases/download/jq-1.8.2

cleanup() {
  cleanup_test_root
}

run_setup() {
  HOME="$TEST_HOME" \
  PATH="$TEST_PATH" \
  SHELL="$TEST_SHELL" \
  DOTFILES_DIR="$TEST_DOTFILES_DIR" \
  CONFIG_DIR="$TEST_CONFIG_DIR" \
  HERDR_APP_HOME="${TEST_HERDR_APP_HOME:-}" \
  ANTIGEN_DIR="$TEST_ANTIGEN_DIR" \
  GIT_BIN="$TEST_BIN/git" \
  GREP_BIN="$TEST_BIN/grep" \
  ZSH_BIN="${TEST_ZSH_BIN:-$TEST_BIN/zsh}" \
  CHSH_BIN="${TEST_CHSH_BIN:-$TEST_BIN/chsh}" \
  SKIP_CHSH="${TEST_SKIP_CHSH:-}" \
  UNAME_BIN="$TEST_BIN/uname" \
  XDG_DATA_HOME="${TEST_XDG_DATA_HOME:-}" \
  FONT_DOWNLOAD_FAIL="${TEST_FONT_DOWNLOAD_FAIL:-}" \
  FAKE_UNAME="${TEST_UNAME:-Linux}" \
  FAKE_ARCH="${TEST_ARCH:-x86_64}" \
  JQ_BIN="${TEST_JQ_BIN:-missing-jq}" \
  FAKE_SHA256="${TEST_SHA256:-}" \
    /bin/sh "$SHELLSPEC_PROJECT_ROOT/setup.sh"
}

Describe 'setup.sh'
  Before 'setup'
  After 'cleanup'

  It 'creates wrapper files, links, antigen clone, and chsh'
    When run run_setup
    The status should be success
    The output should include 'Installing antigen...'
    The contents of file "$TEST_HOME/.zshrc" should include 'source ~/.zshrc_pre'
    The contents of file "$TEST_HOME/.zshrc" should include 'source ~/.dotfiles/.zshrc'
    The contents of file "$TEST_HOME/.zshrc" should include 'source ~/.zshrc_post'
    The file "$TEST_HOME/.zshrc_pre" should be exist
    The file "$TEST_HOME/.zshrc_post" should be exist
    Assert symlink_to "$TEST_HOME/.p10k.zsh" "$TEST_DOTFILES_DIR/.p10k.zsh"
    Assert symlink_to "$TEST_HOME/.vimrc" "$TEST_DOTFILES_DIR/.vimrc"
    Assert symlink_to "$TEST_HOME/.tmux.conf" "$TEST_DOTFILES_DIR/.tmux.conf"
    The path "$TEST_HOME/.hammerspoon" should not be exist
    The path "$TEST_HOME/.claude" should not be symlink
    The directory "$TEST_HOME/.claude" should be exist
    The line 2 of contents of file "$TEST_HOME/.claude/CLAUDE.md" \
      should equal "@$TEST_DOTFILES_DIR/claude/CLAUDE.md"
    Assert symlink_to "$TEST_HOME/.claude/agents" "$TEST_DOTFILES_DIR/claude/agents"
    Assert symlink_to "$TEST_HOME/.claude/rules" "$TEST_DOTFILES_DIR/claude/rules"
    Assert symlink_to "$TEST_HOME/.claude/skills" "$TEST_HOME/.agents/skills"
    The directory "$TEST_CONFIG_DIR" should be exist
    The path "$TEST_CONFIG_DIR/karabiner" should not be exist
    The contents of file "$TEST_CONFIG_DIR/ghostty/config.ghostty" \
      should include "config-file = \"$TEST_DOTFILES_DIR/ghostty/linux\""
    The contents of file "$TEST_HOME/.setup_calls" \
      should include 'clone https://github.com/zsh-users/antigen.git'
    The contents of file "$TEST_HOME/.setup_calls" \
      should include "chsh:-s $TEST_BIN/zsh"
    The contents of file "$TEST_HOME/.setup_calls" \
      should include "-C $TEST_DOTFILES_DIR config core.hooksPath hooks"
  End

  It 'installs the JetBrains Mono Nerd Font styles into the Linux user font directory'
    mkdir -p "$TEST_ANTIGEN_DIR"
    TEST_XDG_DATA_HOME="$TEST_HOME/data"
    When run run_setup
    The status should be success
    The file "$TEST_HOME/data/fonts/JetBrainsMonoNerdFontMono-Regular.ttf" should be exist
    The file "$TEST_HOME/data/fonts/JetBrainsMonoNerdFontMono-Bold.ttf" should be exist
    The file "$TEST_HOME/data/fonts/JetBrainsMonoNerdFontMono-Italic.ttf" should be exist
    The file "$TEST_HOME/data/fonts/JetBrainsMonoNerdFontMono-BoldItalic.ttf" should be exist
  End

  It 'installs the font on macOS and skips downloads on rerun'
    mkdir -p "$TEST_ANTIGEN_DIR"
    TEST_UNAME=Darwin
    run_setup >/dev/null
    rm "$TEST_HOME/.font_downloads"
    When run run_setup
    The status should be success
    The file "$TEST_HOME/Library/Fonts/JetBrainsMonoNerdFontMono-Regular.ttf" should be exist
    The path "$TEST_HOME/.font_downloads" should not be exist
  End

  It 'completes setup if font downloads are unavailable'
    mkdir -p "$TEST_ANTIGEN_DIR"
    TEST_FONT_DOWNLOAD_FAIL=1
    When run run_setup
    The status should be success
    The stderr should include 'Warning: could not install JetBrainsMono Nerd Font.'
    The path "$TEST_HOME/.local/share/fonts/JetBrainsMonoNerdFontMono-Regular.ttf" \
      should not be exist
  End

  It 'links Hammerspoon and Karabiner on macOS'
    TEST_UNAME=Darwin
    When run run_setup
    The status should be success
    The output should include 'Installing antigen...'
    Assert symlink_to "$TEST_HOME/.hammerspoon" "$TEST_DOTFILES_DIR/.hammerspoon"
    Assert symlink_to "$TEST_CONFIG_DIR/karabiner" "$TEST_DOTFILES_DIR/karabiner"
  End

  It 'removes Hammerspoon and Karabiner links an older setup made off macOS'
    mkdir -p "$TEST_CONFIG_DIR" "$TEST_HOME/my-karabiner"
    ln -s "$TEST_DOTFILES_DIR/.hammerspoon" "$TEST_HOME/.hammerspoon"
    ln -s "$TEST_HOME/my-karabiner" "$TEST_CONFIG_DIR/karabiner"
    When run run_setup
    The status should be success
    The output should include 'Installing antigen...'
    The path "$TEST_HOME/.hammerspoon" should not be exist
    The path "$TEST_HOME/.hammerspoon" should not be symlink
    # Not a link to the repo, so it stays.
    Assert symlink_to "$TEST_CONFIG_DIR/karabiner" "$TEST_HOME/my-karabiner"
  End

  It 'sets git include.path idempotently'
    mkdir -p "$TEST_ANTIGEN_DIR"
    When run run_setup
    The status should be success
    The contents of file "$TEST_HOME/.setup_calls" \
      should include "config --global include.path $TEST_DOTFILES_DIR/.gitconfig"
  End

  It 'skips antigen clone when antigen directory exists'
    mkdir -p "$TEST_ANTIGEN_DIR"
    When run run_setup
    The status should be success
    The contents of file "$TEST_HOME/.setup_calls" \
      should not include 'clone https://github.com/zsh-users/antigen.git'
  End

  It 'skips chsh when shell is already the resolved zsh path'
    mkdir -p "$TEST_ANTIGEN_DIR"
    TEST_SHELL="$TEST_BIN/zsh"
    When run run_setup
    The status should be success
    The contents of file "$TEST_HOME/.setup_calls" \
      should not include "chsh:-s $TEST_BIN/zsh"
  End

  It 'skips chsh when SKIP_CHSH is set'
    mkdir -p "$TEST_ANTIGEN_DIR"
    TEST_SKIP_CHSH=1
    When run run_setup
    The status should be success
    The contents of file "$TEST_HOME/.setup_calls" \
      should not include 'chsh:-s'
  End

  It 'backs up and replaces a real file with the correct symlink'
    mkdir -p "$TEST_ANTIGEN_DIR"
    echo local-vimrc > "$TEST_HOME/.vimrc"
    When run run_setup
    The status should be success
    Assert symlink_to "$TEST_HOME/.vimrc" "$TEST_DOTFILES_DIR/.vimrc"
    The contents of file "$TEST_HOME/.vimrc.bak" should equal 'local-vimrc'
  End

  It 'fixes a wrong symlink'
    mkdir -p "$TEST_ANTIGEN_DIR"
    ln -s /tmp/wrong "$TEST_HOME/.vimrc"
    When run run_setup
    The status should be success
    Assert symlink_to "$TEST_HOME/.vimrc" "$TEST_DOTFILES_DIR/.vimrc"
    The file "$TEST_HOME/.vimrc.bak" should be symlink
  End

  It 'is idempotent — correct symlinks are left unchanged'
    mkdir -p "$TEST_ANTIGEN_DIR"
    # Pre-create correct symlinks
    ln -s "$TEST_DOTFILES_DIR/.vimrc" "$TEST_HOME/.vimrc"
    ln -s "$TEST_DOTFILES_DIR/.tmux.conf" "$TEST_HOME/.tmux.conf"
    ln -s "$TEST_DOTFILES_DIR/.p10k.zsh" "$TEST_HOME/.p10k.zsh"
    When run run_setup
    The status should be success
    The file "$TEST_HOME/.vimrc.bak" should not be exist
    The file "$TEST_HOME/.tmux.conf.bak" should not be exist
    The file "$TEST_HOME/.p10k.zsh.bak" should not be exist
  End

  It 'uses DOTFILES_DIR override for links and include path'
    TEST_DOTFILES_DIR="$TEST_HOME/dotfiles-custom"
    mkdir -p "$TEST_DOTFILES_DIR"
    When run run_setup
    The status should be success
    The output should include 'Installing antigen...'
    Assert symlink_to "$TEST_HOME/.vimrc" "$TEST_DOTFILES_DIR/.vimrc"
    The contents of file "$TEST_HOME/.setup_calls" \
      should include "config --global include.path $TEST_DOTFILES_DIR/.gitconfig"
  End

  It 'uses CONFIG_DIR override for config links'
    TEST_CONFIG_DIR="$TEST_HOME/custom-config"
    TEST_UNAME=Darwin
    When run run_setup
    The status should be success
    The output should include 'Installing antigen...'
    Assert symlink_to "$TEST_CONFIG_DIR/karabiner" "$TEST_DOTFILES_DIR/karabiner"
    The file "$TEST_CONFIG_DIR/ghostty/config.ghostty" should be exist
  End

  It 'uses ANTIGEN_DIR override for clone target'
    TEST_ANTIGEN_DIR="$TEST_HOME/antigen-custom"
    When run run_setup
    The status should be success
    The output should include 'Installing antigen...'
    The contents of file "$TEST_HOME/.setup_calls" \
      should include "clone https://github.com/zsh-users/antigen.git $TEST_ANTIGEN_DIR"
  End

  It 'uses CHSH_BIN and ZSH_BIN overrides'
    mkdir -p "$TEST_ANTIGEN_DIR"
    TEST_CHSH_BIN="$TEST_BIN/custom-chsh"
    TEST_ZSH_BIN="$TEST_BIN/my-zsh"
    When run run_setup
    The status should be success
    The contents of file "$TEST_HOME/.setup_calls" \
      should include "custom-chsh:-s $TEST_BIN/my-zsh"
  End

  It 'fails when ZSH_BIN cannot be resolved'
    mkdir -p "$TEST_ANTIGEN_DIR"
    TEST_ZSH_BIN='missing-zsh'
    When run run_setup
    The status should be failure
    The contents of file "$TEST_HOME/.setup_calls" should not include 'chsh:-s'
  End

  It 'installs a checksummed jq into ~/.local/bin when none is on PATH'
    mkdir -p "$TEST_ANTIGEN_DIR"
    When run run_setup
    The status should be success
    The file "$TEST_HOME/.local/bin/jq" should be executable
    The contents of file "$TEST_HOME/.font_downloads" \
      should include "$JQ_RELEASES/jq-linux-amd64"
  End

  It 'downloads the macOS arm64 jq on Apple silicon'
    mkdir -p "$TEST_ANTIGEN_DIR"
    TEST_UNAME=Darwin
    TEST_ARCH=arm64
    When run run_setup
    The status should be success
    The file "$TEST_HOME/.local/bin/jq" should be executable
    The contents of file "$TEST_HOME/.font_downloads" \
      should include "$JQ_RELEASES/jq-macos-arm64"
  End

  It 'skips the jq download when jq is already on PATH'
    mkdir -p "$TEST_ANTIGEN_DIR"
    TEST_JQ_BIN=installed-jq
    When run run_setup
    The status should be success
    The path "$TEST_HOME/.local/bin/jq" should not be exist
    The contents of file "$TEST_HOME/.font_downloads" should not include 'jqlang'
  End

  It 'skips the jq download when ~/.local/bin/jq exists'
    mkdir -p "$TEST_ANTIGEN_DIR"
    run_setup >/dev/null
    rm "$TEST_HOME/.font_downloads"
    When run run_setup
    The status should be success
    The path "$TEST_HOME/.font_downloads" should not be exist
  End

  It 'discards a jq download whose checksum does not match'
    mkdir -p "$TEST_ANTIGEN_DIR"
    TEST_SHA256=0000
    When run run_setup
    The status should be success
    The stderr should include 'Warning: could not install jq.'
    The path "$TEST_HOME/.local/bin/jq" should not be exist
    The value "$(ls -A "$TEST_HOME/.local/bin")" should equal ''
  End

  It 'writes a ~/.zshenv wrapper that sources the repo .zshenv'
    mkdir -p "$TEST_ANTIGEN_DIR"
    When run run_setup
    The status should be success
    The line 2 of contents of file "$TEST_HOME/.zshenv" \
      should equal 'source ~/.dotfiles/.zshenv'
    The line 3 of contents of file "$TEST_HOME/.zshenv" \
      should equal '[[ -f ~/.zshenv_post ]] && source ~/.zshenv_post'
    The path "$TEST_HOME/.zshenv_post" should not be exist
  End

  It 'moves a hand-written ~/.zshenv to ~/.zshenv_post, once'
    mkdir -p "$TEST_ANTIGEN_DIR"
    echo '. "$HOME/.cargo/env"' > "$TEST_HOME/.zshenv"
    run_setup >/dev/null
    When run run_setup
    The status should be success
    The contents of file "$TEST_HOME/.zshenv_post" should equal '. "$HOME/.cargo/env"'
    The line 2 of contents of file "$TEST_HOME/.zshenv" \
      should equal 'source ~/.dotfiles/.zshenv'
    The path "$TEST_HOME/.zshenv.bak" should not be exist
  End

  It 'backs up a hand-written ~/.zshenv when ~/.zshenv_post exists'
    mkdir -p "$TEST_ANTIGEN_DIR"
    echo 'old-env' > "$TEST_HOME/.zshenv"
    echo 'existing-post' > "$TEST_HOME/.zshenv_post"
    When run run_setup
    The status should be success
    The contents of file "$TEST_HOME/.zshenv.bak" should equal 'old-env'
    The contents of file "$TEST_HOME/.zshenv_post" should equal 'existing-post'
  End

  It 'migrates .zshrc_local to .zshrc_post'
    mkdir -p "$TEST_ANTIGEN_DIR"
    echo 'export FOO=bar' > "$TEST_HOME/.zshrc_local"
    When run run_setup
    The status should be success
    The file "$TEST_HOME/.zshrc_local" should not be exist
    The contents of file "$TEST_HOME/.zshrc_post" should equal 'export FOO=bar'
  End

  It 'skips migration when .zshrc_post already exists'
    mkdir -p "$TEST_ANTIGEN_DIR"
    echo 'old-local' > "$TEST_HOME/.zshrc_local"
    echo 'existing-post' > "$TEST_HOME/.zshrc_post"
    When run run_setup
    The status should be success
    The contents of file "$TEST_HOME/.zshrc_local" should equal 'old-local'
    The contents of file "$TEST_HOME/.zshrc_post" should equal 'existing-post'
  End

  It 'symlinks .local/bin scripts'
    mkdir -p "$TEST_ANTIGEN_DIR"
    mkdir -p "$TEST_DOTFILES_DIR/.local/bin"
    echo '#!/bin/sh' > "$TEST_DOTFILES_DIR/.local/bin/whereami"
    echo '#!/bin/sh' > "$TEST_DOTFILES_DIR/.local/bin/whereami-color"
    When run run_setup
    The status should be success
    Assert symlink_to "$TEST_HOME/.local/bin/whereami" \
      "$TEST_DOTFILES_DIR/.local/bin/whereami"
    Assert symlink_to "$TEST_HOME/.local/bin/whereami-color" \
      "$TEST_DOTFILES_DIR/.local/bin/whereami-color"
  End

  It 'fixes stale .local/bin symlinks on re-run'
    mkdir -p "$TEST_ANTIGEN_DIR"
    mkdir -p "$TEST_DOTFILES_DIR/.local/bin"
    mkdir -p "$TEST_HOME/.local/bin"
    echo '#!/bin/sh' > "$TEST_DOTFILES_DIR/.local/bin/whereami"
    ln -s /tmp/wrong "$TEST_HOME/.local/bin/whereami"
    When run run_setup
    The status should be success
    Assert symlink_to "$TEST_HOME/.local/bin/whereami" \
      "$TEST_DOTFILES_DIR/.local/bin/whereami"
  End
  It 'replaces a stale ~/.claude/skills symlink'
    mkdir -p "$TEST_ANTIGEN_DIR" "$TEST_DOTFILES_DIR/.agents/skills/add-lync-skill"
    mkdir -p "$TEST_HOME/.claude"
    ln -s /tmp/wrong "$TEST_HOME/.claude/skills"
    When run run_setup
    The status should be success
    Assert symlink_to "$TEST_HOME/.claude/skills" "$TEST_HOME/.agents/skills"
  End

  It "moves Claude Code's state out of the repo when ~/.claude linked to it"
    mkdir -p "$TEST_ANTIGEN_DIR" "$TEST_DOTFILES_DIR/.claude/projects/p" \
      "$TEST_DOTFILES_DIR/.claude/rules"
    echo token > "$TEST_DOTFILES_DIR/.claude/.credentials.json"
    echo session > "$TEST_DOTFILES_DIR/.claude/projects/p/s.jsonl"
    : > "$TEST_DOTFILES_DIR/.claude/rules/.gitkeep"
    ln -s "$TEST_DOTFILES_DIR/.claude" "$TEST_HOME/.claude"
    When run run_setup
    The status should be success
    The path "$TEST_HOME/.claude" should not be symlink
    The contents of file "$TEST_HOME/.claude/.credentials.json" should equal 'token'
    The contents of file "$TEST_HOME/.claude/projects/p/s.jsonl" should equal 'session'
    The path "$TEST_DOTFILES_DIR/.claude" should not be exist
    The path "$TEST_HOME/.claude/rules.bak" should not be exist
    Assert symlink_to "$TEST_HOME/.claude/rules" "$TEST_DOTFILES_DIR/claude/rules"
  End

  It 'backs up a ~/.claude link that points somewhere else'
    mkdir -p "$TEST_ANTIGEN_DIR" "$TEST_HOME/elsewhere"
    ln -s "$TEST_HOME/elsewhere" "$TEST_HOME/.claude"
    When run run_setup
    The status should be success
    Assert symlink_to "$TEST_HOME/.claude.bak" "$TEST_HOME/elsewhere"
    The path "$TEST_HOME/.claude" should not be symlink
  End

  It 'keeps machine-local lines under the CLAUDE.md import, and backs up a hand-written one'
    mkdir -p "$TEST_ANTIGEN_DIR" "$TEST_HOME/.claude"
    echo '# mine' > "$TEST_HOME/.claude/CLAUDE.md"
    run_setup_twice() {
      run_setup >/dev/null
      echo '- local' >> "$TEST_HOME/.claude/CLAUDE.md"
      run_setup
    }
    When run run_setup_twice
    The status should be success
    The contents of file "$TEST_HOME/.claude/CLAUDE.md.bak" should equal '# mine'
    The line 3 of contents of file "$TEST_HOME/.claude/CLAUDE.md" should equal '- local'
  End

  It 'escapes spaces in the CLAUDE.md import path'
    TEST_DOTFILES_DIR="$TEST_HOME/dot files"
    mkdir -p "$TEST_ANTIGEN_DIR" "$TEST_DOTFILES_DIR/claude"
    When run run_setup
    The status should be success
    The line 2 of contents of file "$TEST_HOME/.claude/CLAUDE.md" \
      should equal "@$TEST_HOME/dot\\ files/claude/CLAUDE.md"
  End

  It 'writes a ghostty wrapper that includes config, linux, then config.local on Linux'
    mkdir -p "$TEST_ANTIGEN_DIR"
    When run run_setup
    The status should be success
    The line 1 of contents of file "$TEST_CONFIG_DIR/ghostty/config.ghostty" \
      should start with '# Generated by ~/.dotfiles/setup.sh.'
    The line 2 of contents of file "$TEST_CONFIG_DIR/ghostty/config.ghostty" \
      should equal "config-file = \"$TEST_DOTFILES_DIR/ghostty/config\""
    The line 3 of contents of file "$TEST_CONFIG_DIR/ghostty/config.ghostty" \
      should equal "config-file = \"$TEST_DOTFILES_DIR/ghostty/linux\""
    The line 4 of contents of file "$TEST_CONFIG_DIR/ghostty/config.ghostty" \
      should equal 'config-file = ?config.local'
  End

  It 'includes ghostty/macos on macOS'
    mkdir -p "$TEST_ANTIGEN_DIR"
    TEST_UNAME=Darwin
    When run run_setup
    The status should be success
    The line 3 of contents of file "$TEST_CONFIG_DIR/ghostty/config.ghostty" \
      should equal "config-file = \"$TEST_DOTFILES_DIR/ghostty/macos\""
  End

  It 'ships every ghostty file the wrappers include'
    When call ls "$SHELLSPEC_PROJECT_ROOT/ghostty/config" \
      "$SHELLSPEC_PROJECT_ROOT/ghostty/macos" "$SHELLSPEC_PROJECT_ROOT/ghostty/linux" \
      "$SHELLSPEC_PROJECT_ROOT/ghostty/windows" "$SHELLSPEC_PROJECT_ROOT/ghostty/keys-alt"
    The status should be success
    The output should include 'keys-alt'
  End

  It 'replaces the old ghostty directory symlink without touching the repo'
    mkdir -p "$TEST_ANTIGEN_DIR" "$TEST_CONFIG_DIR" "$TEST_DOTFILES_DIR/ghostty"
    echo 'theme = x' > "$TEST_DOTFILES_DIR/ghostty/config"
    ln -s "$TEST_DOTFILES_DIR/ghostty" "$TEST_CONFIG_DIR/ghostty"
    When run run_setup
    The status should be success
    The path "$TEST_CONFIG_DIR/ghostty" should not be symlink
    The file "$TEST_CONFIG_DIR/ghostty/config.ghostty" should be exist
    The file "$TEST_DOTFILES_DIR/ghostty/config.ghostty" should not be exist
    The contents of file "$TEST_DOTFILES_DIR/ghostty/config" should equal 'theme = x'
  End

  It 'backs up hand-written ghostty configs'
    mkdir -p "$TEST_ANTIGEN_DIR" "$TEST_CONFIG_DIR/ghostty"
    echo 'font-size = 20' > "$TEST_CONFIG_DIR/ghostty/config"
    echo 'font-size = 30' > "$TEST_CONFIG_DIR/ghostty/config.ghostty"
    When run run_setup
    The status should be success
    The contents of file "$TEST_CONFIG_DIR/ghostty/config.bak" should equal 'font-size = 20'
    The contents of file "$TEST_CONFIG_DIR/ghostty/config.ghostty.bak" \
      should equal 'font-size = 30'
    The file "$TEST_CONFIG_DIR/ghostty/config" should not be exist
  End

  It 'rewrites its own ghostty wrapper without a backup'
    mkdir -p "$TEST_ANTIGEN_DIR"
    run_setup >/dev/null
    When run run_setup
    The status should be success
    The file "$TEST_CONFIG_DIR/ghostty/config.ghostty.bak" should not be exist
  End

  It 'links repo herdr themes and keeps herdr own themes'
    mkdir -p "$TEST_ANTIGEN_DIR" "$TEST_DOTFILES_DIR/herdr/themes" \
      "$TEST_CONFIG_DIR/herdr-app/themes"
    echo '{}' > "$TEST_DOTFILES_DIR/herdr/themes/mine.json"
    echo '{}' > "$TEST_CONFIG_DIR/herdr-app/themes/atom-one-dark.json"
    When run run_setup
    The status should be success
    Assert symlink_to "$TEST_CONFIG_DIR/herdr-app/themes/mine.json" \
      "$TEST_DOTFILES_DIR/herdr/themes/mine.json"
    The file "$TEST_CONFIG_DIR/herdr-app/themes/atom-one-dark.json" should be exist
  End

  It 'links herdr themes under HERDR_APP_HOME'
    TEST_HERDR_APP_HOME="$TEST_HOME/herdr-home"
    mkdir -p "$TEST_ANTIGEN_DIR" "$TEST_DOTFILES_DIR/herdr/themes"
    echo '{}' > "$TEST_DOTFILES_DIR/herdr/themes/mine.json"
    When run run_setup
    The status should be success
    Assert symlink_to "$TEST_HERDR_APP_HOME/themes/mine.json" \
      "$TEST_DOTFILES_DIR/herdr/themes/mine.json"
  End

  herdr_layout_fixture() {
    TEST_JQ_BIN="$(command -v jq)"
    herdr="$TEST_CONFIG_DIR/herdr-app"
    mkdir -p "$TEST_ANTIGEN_DIR" "$TEST_DOTFILES_DIR/herdr/mods/files-plus" "$herdr/layouts"
    echo 'v1' > "$TEST_DOTFILES_DIR/herdr/mods/files-plus/main.js"
    printf '%s\n' '{"children":[{"content":{"mod":"files","props":{"bare":true}}},' \
      '{"content":{"mod":"changes"}}]}' > "$herdr/layouts/main.json"
    # Herdr shows the layout on the second try.
    make_stub herdr-app <<'STUB'
#!/bin/sh
echo "herdr-app:$*" >> "$HOME/.setup_calls"
[ -e "$HOME/.herdr_tried" ] &&
  echo '{"layout":"main-files-plus"}' > "$HOME/.config/herdr-app/shared.json"
touch "$HOME/.herdr_tried"
STUB
    make_stub sleep <<'STUB'
#!/bin/sh
exit 0
STUB
  }

  It 'copies repo herdr mods and replaces a stale copy'
    herdr_layout_fixture
    run_setup >/dev/null
    echo 'v2' > "$TEST_DOTFILES_DIR/herdr/mods/files-plus/main.js"
    When run run_setup
    The status should be success
    The path "$herdr/mods/files-plus" should not be symlink
    The contents of file "$herdr/mods/files-plus/main.js" should equal 'v2'
  End

  It 'builds the files-plus layout from main and switches to it once Herdr shows it'
    herdr_layout_fixture
    run_setup >/dev/null
    When run run_setup
    The status should be success
    The output should not include 'files-plus'
    The contents of file "$TEST_HOME/.setup_calls" should include \
      'herdr-app:do layout.switch --name main-files-plus'
    The value "$(grep -c herdr-app "$TEST_HOME/.setup_calls")" should equal 2
    The value "$(jq -c '[.. | .mod? // empty]' "$herdr/layouts/main-files-plus.json")" \
      should equal '["files-plus","changes"]'
    The value "$(jq -r .title "$herdr/layouts/main-files-plus.json")" \
      should equal 'Herdr (files-plus)'
    The value "$(jq -c .theme "$herdr/layouts/main-files-plus.json")" \
      should equal '{"light":"paper","dark":"dimmed-monokai"}'
  End

  It 'rebuilds the files-plus layout when Herdr updates main'
    herdr_layout_fixture
    run_setup >/dev/null
    echo '{"content":{"mod":"files"},"new":true}' > "$herdr/layouts/main.json"
    When run run_setup
    The status should be success
    The value "$(jq -c '[.new, .content.mod]' "$herdr/layouts/main-files-plus.json")" \
      should equal '[true,"files-plus"]'
  End

  sheet_tabs_fixture() {
    herdr_layout_fixture
    mkdir -p "$herdr/mods/sheet-tabs" "$TEST_DOTFILES_DIR/herdr/sheet-tabs-plus"
    echo 'items' > "$TEST_DOTFILES_DIR/herdr/sheet-tabs-plus/title-bar.js"
    echo 'x' > "$herdr/mods/sheet-tabs/sidebar.js"
    printf '%s\n' 'import { a } from "./sidebar.js";' 'class Tabs {' '  init() {' '  }' \
      '      .child(h_flex()' '        .when(panelIcons && enabled.includes("files"), el => el)' \
      > "$herdr/mods/sheet-tabs/main.js"
    echo '{"children":[{"id":"tabs","content":{"mod":"sheet-tabs"}}]}' \
      > "$herdr/layouts/main.json"
  }

  It 'builds sheet-tabs-plus and uses it while title-bar-items exists'
    sheet_tabs_fixture
    echo '600 echo hi' > "$herdr/title-bar-items"
    When run run_setup
    The status should be success
    The contents of file "$herdr/mods/sheet-tabs-plus/main.js" should equal "$(printf '%s\n' \
      'import { a } from "./sidebar.js";' \
      'import { startTitleBar, titleBarItems } from "./title-bar.js";' 'class Tabs {' \
      '  init(_props, cx) {' '    startTitleBar(this, cx);' '  }' '      .child(h_flex()' \
      '        .child(titleBarItems(this, t))' \
      '        .when(panelIcons && enabled.includes("files"), el => el)')"
    The contents of file "$herdr/mods/sheet-tabs-plus/title-bar.js" should equal 'items'
    The contents of file "$herdr/mods/sheet-tabs-plus/sidebar.js" should equal 'x'
    The value "$(jq -r '.children[0].content.mod' "$herdr/layouts/main-files-plus.json")" \
      should equal 'sheet-tabs-plus'
    The path "$herdr/.sheet-tabs-plus.tmp" should not be exist
  End

  It 'keeps the shipped sheet-tabs without title-bar-items'
    sheet_tabs_fixture
    When run run_setup
    The status should be success
    The path "$herdr/mods/sheet-tabs-plus" should not be exist
    The value "$(jq -r '.children[0].content.mod' "$herdr/layouts/main-files-plus.json")" \
      should equal 'sheet-tabs'
  End

  It 'falls back to sheet-tabs when Herdr moved the patch points'
    sheet_tabs_fixture
    echo '600 echo hi' > "$herdr/title-bar-items"
    echo 'class Tabs {}' > "$herdr/mods/sheet-tabs/main.js"
    When run run_setup
    The status should be success
    The stderr should include 'title-bar items are off'
    The path "$herdr/.sheet-tabs-plus.tmp" should not be exist
    The value "$(jq -r '.children[0].content.mod' "$herdr/layouts/main-files-plus.json")" \
      should equal 'sheet-tabs'
  End

  It 'skips the files-plus layout before Herdr has run'
    TEST_JQ_BIN="$(command -v jq)"
    mkdir -p "$TEST_ANTIGEN_DIR"
    When run run_setup
    The status should be success
    The path "$TEST_CONFIG_DIR/herdr-app/layouts" should not be exist
  End

  It 'tells the user to pick the layout when Herdr is not running'
    herdr_layout_fixture
    make_stub herdr-app <<'STUB'
#!/bin/sh
exit 1
STUB
    When run run_setup
    The status should be success
    The output should include 'Herdr (files-plus)'
  End

  It 'gives up after three tries when Herdr never shows the layout'
    herdr_layout_fixture
    make_stub herdr-app <<'STUB'
#!/bin/sh
echo "herdr-app:$*" >> "$HOME/.setup_calls"
STUB
    When run run_setup
    The status should be success
    The output should include 'Herdr (files-plus)'
    The value "$(grep -c herdr-app "$TEST_HOME/.setup_calls")" should equal 3
  End
End
