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

  It 'falls back to effortLevel from settings.json'
    echo '{"effortLevel":"low"}' > "$TEST_HOME/.claude/settings.json"
    When call statusline '{"model":{"display_name":"Opus"}}'
    The status should be success
    The output should include 'low'
  End
End
