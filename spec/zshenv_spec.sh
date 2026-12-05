#!/bin/sh
# shellcheck shell=bash disable=SC2016

Describe '.zshenv'
  path_in_zsh() {
    HOME=/home/test PATH="/usr/bin:/bin:/home/test/.local/bin" \
      zsh -fc ". '$SHELLSPEC_PROJECT_ROOT/.zshenv'; print -r -- \$PATH"
  }

  It 'puts ~/.local/bin first on PATH, once'
    When call path_in_zsh
    The output should equal '/home/test/.local/bin:/usr/bin:/bin'
  End
End
