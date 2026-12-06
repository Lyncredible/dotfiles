#!/bin/sh
# shellcheck shell=bash disable=SC2016,SC2088

antigravity_statusline() {
  printf '%s\n' "$1" | USERPROFILE='' HOME=/home/test \
    jq -r -f "$SHELLSPEC_PROJECT_ROOT/antigravity/statusline.jq"
}

Describe 'antigravity/statusline.jq'
  It 'shows a fallback model before the first turn'
    When call antigravity_statusline '{"model":null,"cwd":"/home/test/project"}'
    The status should be success
    The output should include 'Antigravity'
    The output should include '~/project'
    The output should not include 'ctx'
  End

  It 'shows effort, context, tokens, and Gemini quota'
    payload='{
      "workspace":{"current_dir":"/home/test2/project"},
      "model":{"display_name":"Gemini 4 Neon","effort":"high"},
      "context_window":{"used_percentage":72.4,"context_window_size":1048576,
                        "total_input_tokens":5200,"total_output_tokens":400},
      "quota":{"gemini-5h":{"remaining_fraction":0.25},"gemini-weekly":{"remaining_fraction":0},
               "3p-5h":{"remaining_fraction":0.98}}
    }'
    When call antigravity_statusline "$payload"
    The status should be success
    The output should include 'Gemini 4 Neon'
    The output should include 'high'
    The output should include '/home/test2/project'
    The output should include 'ctx 72% of 1M'
    The output should include 'in 5k out 400'
    The output should include '5h 25% left'
    The output should include '7d 0% left'
    The output should not include '98% left'
  End

  It 'uses Claude and GPT quota and skips disabled or amount-based buckets'
    payload='{
      "model":{"display_name":"Claude Sonnet (High)","effort":"high"},
      "context_window":{"used_percentage":0,"context_window_size":0},
      "quota":{"gemini-5h":{"remaining_fraction":0.98},
               "3p-5h":{"remaining_fraction":0.2,"disabled":true},
               "3p-weekly":{"remaining_amount":1000}},
      "cost":{"total_usd":0.4213}
    }'
    When call antigravity_statusline "$payload"
    The status should be success
    The output should include 'Claude Sonnet (High)'
    The output should not include 'high'
    The output should include 'ctx 0%'
    The output should not include 'ctx 0% of'
    The output should not include '% left'
    The output should include 'est $0.42'
  End

  It 'shows available third-party percentage quota'
    payload='{
      "model":{"id":"gpt"},
      "quota":{"3p-weekly":{"remaining_fraction":0.75},"gemini-weekly":{"remaining_fraction":1}}
    }'
    When call antigravity_statusline "$payload"
    The status should be success
    The output should include '7d 75% left'
    The output should not include '100% left'
  End
End
