#!/usr/bin/env bats

load helper

setup() {
  setup_sandbox
  SCRIPT="$DOT_ROOT/modules/claude-code/home/.claude/hooks/doc-guard.sh"
  REPO="$DOT_TMP/repo"
  export TMPDIR="$DOT_TMP"
  git init -q -b main "$REPO"
  mkdir -p "$REPO/.claude" "$REPO/lib" "$REPO/docs"
  printf 'lib/*.sh\t(fail|warn) \tdocs/trouble.md\n' >"$REPO/.claude/doc-map.tsv"
  printf 'ok x done\n' >"$REPO/lib/a.sh"
  printf '# Trouble\n' >"$REPO/docs/trouble.md"
  repo_git add -A
  repo_git commit -qm init
  repo_git switch -qc feat/x
}

teardown() { teardown_sandbox; }

repo_git() { git -C "$REPO" -c user.name=t -c user.email=t@t "$@"; }

stop() {
  run "$BASH" -c 'jq -nc --arg d "$1" --argjson a "$2" \
    "{hook_event_name: \"Stop\", session_id: \"s1\", cwd: \$d, stop_hook_active: \$a}" | "$3"' \
    _ "$REPO" "${1:-false}" "$SCRIPT"
  [ "$status" -eq 0 ]
}

commit() {
  run "$BASH" -c 'jq -nc --arg d "$1" --arg c "$2" \
    "{hook_event_name: \"PreToolUse\", session_id: \"s1\", cwd: \$d, tool_input: {command: \$c}}" | "$3"' \
    _ "$REPO" "$1" "$SCRIPT"
  [ "$status" -eq 0 ]
}

@test "doc-guard: a stop with a new message and no doc change is held once, with the doc named" {
  printf 'fail x "broke"\n' >>"$REPO/lib/a.sh"
  stop
  [ "$(jq -r .decision <<<"$output")" = block ]
  [[ $(jq -r .reason <<<"$output") == *'lib/a.sh changed, but not docs/trouble.md'* ]]

  stop
  [ -z "$output" ]
}

@test "doc-guard: the same stop is held again once the change moves on" {
  printf 'fail x "broke"\n' >>"$REPO/lib/a.sh"
  stop
  [ -n "$output" ]
  printf 'warn x "also"\n' >>"$REPO/lib/a.sh"
  stop
  [ "$(jq -r .decision <<<"$output")" = block ]
}

@test "doc-guard: committed work on the branch counts, not only the working tree" {
  printf 'fail x "broke"\n' >>"$REPO/lib/a.sh"
  repo_git commit -qam 'feat: break'
  stop
  [ "$(jq -r .decision <<<"$output")" = block ]
}

@test "doc-guard: an untracked file counts at a stop" {
  printf 'warn y "new"\n' >"$REPO/lib/b.sh"
  stop
  [[ $(jq -r .reason <<<"$output") == *lib/b.sh* ]]
}

@test "doc-guard: a stop lets through what the map does not ask about" {
  printf 'ok x still fine\n' >>"$REPO/lib/a.sh"
  stop
  [ -z "$output" ]

  printf 'fail x "broke"\n' >>"$REPO/lib/a.sh"
  printf 'broke\n' >>"$REPO/docs/trouble.md"
  stop
  [ -z "$output" ]
}

@test "doc-guard: a stop the hook already continued is never held" {
  printf 'fail x "broke"\n' >>"$REPO/lib/a.sh"
  stop true
  [ -z "$output" ]
}

@test "doc-guard: a repo without a map is left alone" {
  rm "$REPO/.claude/doc-map.tsv"
  printf 'fail x "broke"\n' >>"$REPO/lib/a.sh"
  stop
  [ -z "$output" ]
}

@test "doc-guard: a commit of a staged message without its doc is denied once" {
  printf 'fail x "broke"\n' >>"$REPO/lib/a.sh"
  repo_git add lib/a.sh
  commit 'git commit -m "fix: x"'
  [ "$(jq -r .hookSpecificOutput.permissionDecision <<<"$output")" = deny ]
  [[ $output == *doc-guard:* ]]

  commit 'git commit -m "fix: x"'
  [ -z "$output" ]
}

@test "doc-guard: a commit reads the index, or every tracked change with -a" {
  printf 'fail x "broke"\n' >>"$REPO/lib/a.sh"
  commit 'git commit -m "fix: x"'
  [ -z "$output" ]

  commit 'git commit -am "fix: x"'
  [ "$(jq -r .hookSpecificOutput.permissionDecision <<<"$output")" = deny ]
}

@test "doc-guard: a commit with its doc staged, or any other command, goes through" {
  printf 'fail x "broke"\n' >>"$REPO/lib/a.sh"
  printf 'broke\n' >>"$REPO/docs/trouble.md"
  repo_git add -A
  commit 'git commit -m "fix: x"'
  [ -z "$output" ]

  printf 'warn x "more"\n' >>"$REPO/lib/a.sh"
  repo_git add lib/a.sh
  commit 'git status'
  [ -z "$output" ]
  commit 'echo git commit'
  [ -z "$output" ]
}
