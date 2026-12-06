def paint($code): "\u001b[" + $code + "m" + . + "\u001b[0m";
def clean: gsub("[[:cntrl:]]"; "");
def tokens:
  if . >= 1000000 then "\(. / 100000 | round / 10)M"
  elif . >= 1000 then "\(. / 1000 | round)k"
  else tostring end;
def abbreviate_home:
  ((env.USERPROFILE | select(length > 0)) // env.HOME // "") as $home
  | if $home == "" then .
    elif . == $home then "~"
    elif startswith($home + "/") or startswith($home + "\\") then "~" + .[$home | length:]
    else . end;
def quota_left($label):
  select(.disabled != true) | .remaining_fraction | numbers | (. * 100) as $left
  | "\($label) \($left | floor)% left"
  | paint(if $left <= 20 then "31" elif $left <= 50 then "33" else "32" end);

(.model.display_name // .model.id // "Antigravity" | clean) as $model
| (.model.effort // "" | clean) as $effort
| ($model | ascii_downcase | endswith("(\($effort | ascii_downcase))")) as $has_effort
| (.workspace.current_dir // .cwd // "" | abbreviate_home | clean) as $dir
| .context_window as $context
| (if $model | test("claude|gpt"; "i") then "3p"
   elif $model | test("gemini|orchestrator"; "i") then "gemini"
   else null end) as $pool
| [
    ($model | paint("1;35")) +
      (if $effort != "" and ($has_effort | not) then " " + ($effort | paint("2")) else "" end),
    ($dir | select(length > 0) | paint("1;36")),
    ($context.used_percentage | numbers | . as $used
      | ("ctx \(floor)%" +
         (if ($context.context_window_size // 0) > 0
          then " of \($context.context_window_size | tokens)" else "" end))
      | paint(if $used >= 80 then "31" elif $used >= 50 then "33" else "32" end)),
    ($context | select(.total_input_tokens != null or .total_output_tokens != null)
      | "in \(.total_input_tokens // 0 | tokens) out \(.total_output_tokens // 0 | tokens)"
      | paint("34")),
    (if $pool then
      (.quota[$pool + "-5h"] | quota_left("5h")),
      (.quota[$pool + "-weekly"] | quota_left("7d"))
     else empty end),
    (.cost.total_usd | numbers | ("est $\(. * 100 | round / 100)") | paint("33"))
  ]
| join(" " + ("\u00b7" | paint("2")) + " ")
