#!/bin/sh
# shellcheck disable=SC2016

check_palette() {
  jq -e -s '
      .[0] as $theme | .[1] as $palette |
      $theme.base.text.base == $palette.foreground and
      $theme.base.background.base == $palette.background and
      $theme.base.background.selection == $palette.selection and
      $theme.base.syntax.keyword == $palette.ansi[1] and
      $theme.base.syntax.function == $palette.ansi[2] and
      $theme.base.syntax.string == $palette.ansi[3] and
      $theme.base.syntax.number == $palette.ansi[5] and
      $theme.base.syntax.type == $palette.ansi[6] and
      $theme.base.text.muted == $palette.ansi[8] and
      ($theme.dark.hue | keys | length) == 11 and
      ([$theme.dark.hue[] | select(type == "object") |
        keys == ["100","200","300","400","500","600","700","800","900"]] | all)
    ' opencode/themes/dimmed-monokai.json herdr/themes/dimmed-monokai.json
}

check_formfield() {
  jq -e -s '
      .[0] as $theme |
      $theme.base.text.formfield."$focused" != $theme.base.text.formfield.base and
      $theme.base.text.formfield."$focused" == $theme.dark.hue.cyan["300"] and
      $theme.base.text.formfield."$selected" == $theme.dark.hue.green["400"] and
      $theme.base.text.formfield."$disabled" == $theme.base.text.muted
    ' opencode/themes/dimmed-monokai.json
}

Describe 'OpenCode Dimmed Monokai theme'
  It 'matches the shared terminal palette and has complete dark hue scales'
    When run check_palette
    The status should be success
    The output should equal 'true'
  End

  It 'gives form fields a focused state distinct from base text'
    When run check_formfield
    The status should be success
    The output should equal 'true'
  End
End
