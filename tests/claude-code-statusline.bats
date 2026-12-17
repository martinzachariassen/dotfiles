#!/usr/bin/env bats

load helper

setup() {
  setup_sandbox
  SCRIPT="$DOT_ROOT/modules/claude-code/home/.claude/statusline.sh"
  WORK="$DOT_TMP/work/myproject"
  mkdir -p "$WORK"
}

teardown() { teardown_sandbox; }

render() {
  run env TMPDIR="$DOT_TMP" "$BASH" -c \
    '"$1" <<<"$2" | sed -E $'"'"'s/\x1b\\[[0-9;]*m//g; s/\x1b\\]8;;[^\x1b]*\x1b\\\\//g'"'" \
    _ "$SCRIPT" "$1"
}

@test "statusline: both lines carry every field of a full record" {
  render "$(jq -nc --arg dir "$WORK" '{
    model: {display_name: "Opus"},
    workspace: {current_dir: $dir},
    session_id: "s1", session_name: "fix bug",
    effort: {level: "medium"},
    context_window: {used_percentage: 42.7, total_input_tokens: 84000,
                     context_window_size: 200000},
    cost: {total_lines_added: 12, total_lines_removed: 3},
    pr: {number: 7, url: "https://example.com/pr/7", review_state: "approved"},
    rate_limits: {five_hour: {used_percentage: 15, resets_at: (now + 7200)},
                  seven_day: {used_percentage: 91, resets_at: (now + 90000)}}
  }')"
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 2 ]
  [[ ${lines[0]} == Opus\ med* ]]
  [[ ${lines[0]} == *myproject* ]]
  [[ ${lines[0]} == *"fix bug"* ]]
  [[ ${lines[0]} == *+12/-3* ]]
  [[ ${lines[0]} == *"#7"* ]]
  [[ ${lines[1]} == *" 42%"* ]]
  [[ ${lines[1]} == *84k/200k* ]]
  [[ ${lines[1]} == *5h:15%* ]]
  [[ ${lines[1]} == *7d:91%* ]]
}

@test "statusline: a record without rate_limits still renders, with no quota" {
  render '{"model":{"display_name":"Sonnet"},"context_window":{"used_percentage":5}}'
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 2 ]
  [ "${lines[0]}" = Sonnet ]
  [[ ${lines[1]} == *" 5%" ]]
  [[ ${lines[1]} != *5h* ]]
  [[ ${lines[1]} != *7d* ]]
}

@test "statusline: an empty record falls back rather than failing" {
  render '{}'
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 2 ]
  [ "${lines[0]}" = '?' ]
  [[ ${lines[1]} == *" 0%" ]]
}

@test "statusline: a control character in a value cannot shift the fields" {
  render "$(jq -nc '{model: {display_name: "A\u001fB"}, session_name: "x\ny",
    context_window: {used_percentage: 33}}')"
  [ "$status" -eq 0 ]
  [[ ${lines[0]} == "A B"* ]]
  [[ ${lines[1]} == *" 33%"* ]]
}

@test "statusline: every icon is a glyph, not an empty string" {
  local name value
  while IFS= read -r name; do
    value=$(env -i LC_ALL=en_US.UTF-8 "$BASH" -c "$(grep "^$name=" "$SCRIPT"); printf %s \"\$$name\"")
    [ -n "$value" ] || {
      echo "$name is empty"
      return 1
    }
  done < <(grep -oE '^I_[A-Z_]+' "$SCRIPT")
}

@test "statusline: quota usage ahead of the window's pace is flagged" {
  render "$(jq -nc '{rate_limits: {
    five_hour: {used_percentage: 15, resets_at: (now + 7200)},
    seven_day: {used_percentage: 62, resets_at: (now + 439200)}}}')"
  [ "$status" -eq 0 ]
  [[ ${lines[1]} == *"5h:15% "$'▼'"45"* ]]
  [[ ${lines[1]} == *"7d:62% "$'▲'"35"* ]]
}

@test "statusline: quota usage on pace carries no mark" {
  render "$(jq -nc '{rate_limits: {seven_day: {used_percentage: 50, resets_at: (now + 302400)}}}')"
  [ "$status" -eq 0 ]
  [[ ${lines[1]} != *$'▲'* ]]
  [[ ${lines[1]} != *$'▼'* ]]
}

@test "statusline: quota without a reset time shows usage and no pace or countdown" {
  render '{"rate_limits":{"five_hour":{"used_percentage":90},"seven_day":{"used_percentage":3}}}'
  [ "$status" -eq 0 ]
  [[ ${lines[1]} == *"5h:90%"* ]]
  [[ ${lines[1]} == *"7d:3%"* ]]
  [[ ${lines[1]} != *$'▲'* ]]
  [[ ${lines[1]} != *$'▼'* ]]
  [[ ${lines[1]} != *$'\uf021'* ]]
}

@test "statusline: a warm prompt cache counts down to its expiry, a cold one says so" {
  render "$(jq -nc '{prompt_cache: {warm: true, expires_at: (now + 1830)}}')"
  [ "$status" -eq 0 ]
  [[ ${lines[1]} == *" 30m" ]]

  render '{"prompt_cache":{"warm":false}}'
  [[ ${lines[1]} == *" cold" ]]

  render '{}'
  [[ ${lines[1]} != *cold* ]]
}

@test "statusline: worktree, agent and fast mode appear only when set" {
  render "$(jq -nc '{model: {display_name: "Opus"}, fast_mode: true,
    worktree: {name: "fix-ui"}, agent: {name: "check-runner"}}')"
  [ "$status" -eq 0 ]
  [[ ${lines[0]} == Opus\ * ]]
  [[ ${lines[0]} == *fix-ui* ]]
  [[ ${lines[0]} == *check-runner* ]]

  render '{"model":{"display_name":"Opus"},"fast_mode":false}'
  [ "${lines[0]}" = Opus ]
}

@test "statusline: a rebase in conflict still shows git state" {
  local repo="$DOT_TMP/work/rebasing"
  git init -q -b main "$repo"
  git -C "$repo" -c user.name=t -c user.email=t@t commit -q --allow-empty -m base
  printf 'a\n' >"$repo/f"
  git -C "$repo" add f
  git -C "$repo" -c user.name=t -c user.email=t@t commit -q -m main
  git -C "$repo" checkout -q -b topic HEAD~1
  printf 'b\n' >"$repo/f"
  git -C "$repo" add f
  git -C "$repo" -c user.name=t -c user.email=t@t commit -q -m topic
  ! git -C "$repo" -c user.name=t -c user.email=t@t rebase -q main >/dev/null 2>&1

  render "$(jq -nc --arg dir "$repo" '{workspace: {current_dir: $dir}, session_id: "rb"}')"
  [ "$status" -eq 0 ]
  [[ ${lines[0]} == *"@"* ]]
  [[ ${lines[0]} == *"REBASE 1/1"* ]]
  [[ ${lines[0]} == *"✗1"* ]]
}

@test "statusline: the context bar has eighth-cell resolution" {
  render '{"context_window":{"used_percentage":42}}'
  [[ ${lines[1]} == *"█████"$'▉'"░░░░░░░░ 42%"* ]]
  render '{"context_window":{"used_percentage":100}}'
  [[ ${lines[1]} == *"██████████████ 100%"* ]]
}

@test "statusline: a string in a number field is never evaluated as code" {
  render "$(jq -nc --arg x "x[\$(touch $DOT_TMP/PWNED)]" '{
    model: {display_name: "Opus"},
    cost: {total_lines_added: $x, total_lines_removed: $x},
    context_window: {used_percentage: $x, total_input_tokens: $x, context_window_size: $x},
    rate_limits: {five_hour: {used_percentage: $x, resets_at: $x}}
  }')"
  [ "$status" -eq 0 ]
  [ ! -e "$DOT_TMP/PWNED" ]
  [[ ${lines[0]} == Opus* ]]
}

@test "statusline: huge, negative and fractional numbers draw a bar that fits" {
  local value
  for value in 1e30 -5 0.5 99999999999999999999; do
    render "$(jq -nc --argjson v "$value" '{
      model: {display_name: "Opus"},
      context_window: {used_percentage: $v, total_input_tokens: $v, context_window_size: $v},
      cost: {total_lines_added: $v, total_lines_removed: $v},
      rate_limits: {five_hour: {used_percentage: $v, resets_at: $v}}
    }')"
    [ "$status" -eq 0 ] || {
      echo "crashed on $value: $output"
      return 1
    }
    [ "${#lines[@]}" -eq 2 ]
  done
}

@test "statusline: a record that is not JSON still draws a line" {
  render 'not json at all'
  [ "$status" -eq 0 ]
  [ -n "$output" ]
}
