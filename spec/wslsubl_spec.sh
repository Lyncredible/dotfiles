#!/bin/sh
# shellcheck shell=bash disable=SC2016,SC2317,SC2329

setup() {
  create_test_root
  WSLSUBL_PATH="$TEST_BIN:/bin:/usr/bin"
}

cleanup() {
  cleanup_test_root
}

run_wslsubl() {
  PATH="$WSLSUBL_PATH" WINDOWS_SUBL="$TEST_HOME/Sublime Text/subl.exe" \
    zsh "$SHELLSPEC_PROJECT_ROOT/.local/bin/wslsubl" "$@"
}

Describe 'wslsubl'
  Before 'setup'
  After 'cleanup'

  It 'is installed when subl.exe is on PATH'
    printf '#!/bin/sh\n' | make_stub subl.exe
    When run run_wslsubl --installed
    The status should be success
  End

  It 'is installed when Sublime Text is in its default Windows folder'
    mkdir -p "$TEST_HOME/Sublime Text"
    printf '#!/bin/sh\n' > "$TEST_HOME/Sublime Text/subl.exe"
    chmod +x "$TEST_HOME/Sublime Text/subl.exe"
    When run run_wslsubl --installed
    The status should be success
  End

  It 'is not installed without Windows Sublime Text, quietly'
    When run run_wslsubl --installed
    The status should be failure
    The stderr should equal ''
  End

  It 'opens the file with its Windows path'
    make_stub wslpath <<'STUB'
#!/bin/sh
printf 'C:\\win\\%s\n' "$2"
STUB
    make_stub subl.exe <<'STUB'
#!/bin/sh
printf '%s\n' "$*"
STUB
    When run run_wslsubl -n -w notes.txt
    The status should be success
    The output should equal '-n -w C:\win\notes.txt'
  End

  It 'explains when Windows Sublime Text is missing'
    When run run_wslsubl notes.txt
    The status should be failure
    The stderr should include 'Windows Sublime Text not found'
  End
End
