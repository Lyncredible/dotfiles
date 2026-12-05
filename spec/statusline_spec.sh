#!/bin/sh
# shellcheck shell=bash disable=SC2016

setup() {
  create_test_root
  /bin/mkdir -p "$TEST_HOME/.claude"
  echo '{}' > "$TEST_HOME/.claude/settings.json"
}

cleanup() {
  cleanup_test_root
}

statusline() {
  printf '%s' "$1" | HOME="$TEST_HOME" sh "$SHELLSPEC_PROJECT_ROOT/claude/statusline-command.sh"
}

Describe 'claude/statusline-command.sh'
  Before 'setup'
  After 'cleanup'

  It 'shows the model even when no effort is set anywhere'
    When call statusline '{"model":{"display_name":"Opus"},"cwd":"/tmp"}'
    The status should be success
    The output should include 'Opus'
    The output should include '/tmp'
  End

  It 'shows the effort level when given'
    When call statusline '{"model":{"display_name":"Opus"},"effort":{"level":"high"}}'
    The status should be success
    The output should include 'high'
  End

  It 'finds a winget jq that is not on PATH yet'
    jq_dir="$TEST_HOME/AppData/Local/Microsoft/WinGet/Packages/jqlang.jq_Source"
    /bin/mkdir -p "$jq_dir"
    printf '#!/bin/sh\necho winget-jq\n' > "$jq_dir/jq.exe"
    /bin/cp "$jq_dir/jq.exe" "$jq_dir/jq"
    /bin/chmod +x "$jq_dir/jq.exe" "$jq_dir/jq"
    /bin/ln -s "$(command -v cat)" "$TEST_BIN/cat"
    statusline_without_jq() {
      printf '{}' | HOME="$TEST_HOME" PATH="$TEST_BIN" \
        /bin/sh "$SHELLSPEC_PROJECT_ROOT/claude/statusline-command.sh"
    }
    When call statusline_without_jq
    The status should be success
    The output should equal 'winget-jq'
  End

  It 'falls back to effortLevel from settings.json'
    echo '{"effortLevel":"low"}' > "$TEST_HOME/.claude/settings.json"
    When call statusline '{"model":{"display_name":"Opus"}}'
    The status should be success
    The output should include 'low'
  End
End
