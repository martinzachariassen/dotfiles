#!/usr/bin/env bash
set -euo pipefail

command -v jq >/dev/null 2>&1 || exit 0

input=$(cat)
event=$(jq -r '.hook_event_name // empty' <<<"$input")
cwd=$(jq -r '.cwd // empty' <<<"$input")
session=$(jq -r '.session_id // "none"' <<<"$input")

root=$(git -C "${cwd:-.}" rev-parse --show-toplevel 2>/dev/null) || exit 0
map="$root/.claude/doc-map.tsv"
[[ -f $map ]] || exit 0

g() { git -C "$root" "$@"; }

case $event in
  Stop)
    if [[ $(jq -r '.stop_hook_active // false' <<<"$input") == true ]]; then exit 0; fi
    base=$(g symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null) || base=
    if [[ -z $base ]]; then
      for b in main master; do
        if g rev-parse -q --verify "$b" >/dev/null; then
          base=$b
          break
        fi
      done
    fi
    [[ -n $base ]] || exit 0
    range=$(g merge-base HEAD "$base" 2>/dev/null) || exit 0
    range=("$range")
    ;;
  PreToolUse)
    cmd=$(jq -r '.tool_input.command // empty' <<<"$input")
    commit_re='(^|[;&|(])[[:space:]]*git([[:space:]]+-[cC][[:space:]]+[^[:space:]]+)*[[:space:]]+commit([[:space:]]|$)'
    all_re='[[:space:]](--all|-[[:alnum:]]*a[[:alnum:]]*)([[:space:]]|$)'
    [[ $cmd =~ $commit_re ]] || exit 0
    # `commit -a` takes in every tracked change, not only what is staged.
    if [[ $cmd =~ $all_re ]]; then
      range=(HEAD)
    else
      range=(--cached)
    fi
    ;;
  *) exit 0 ;;
esac

changed=$(g diff --name-only "${range[@]}" --)
untracked=
if [[ $event == Stop ]]; then
  untracked=$(g ls-files --others --exclude-standard)
fi
all=$(printf '%s\n%s\n' "$changed" "$untracked" | sed '/^$/d')
[[ -n $all ]] || exit 0

# A rule fires when a changed file matches one of its globs and, if it names a
# pattern, a changed line in those files matches it. It is met when every doc
# it names is changed too.
reasons=()
while IFS=$'\t' read -r globs pattern docs || [[ -n $globs ]]; do
  [[ -n $globs && $globs != \#* && -n ${docs:-} ]] || continue
  read -ra globlist <<<"$globs"
  read -ra doclist <<<"$docs"
  hits=()
  while IFS= read -r file; do
    for glob in "${globlist[@]}"; do
      # shellcheck disable=SC2254 # the map's globs are patterns by design
      case $file in
        $glob)
          hits+=("$file")
          break
          ;;
      esac
    done
  done <<<"$all"
  ((${#hits[@]})) || continue

  if [[ -n $pattern && $pattern != - ]]; then
    lines=$(
      g diff "${range[@]}" -- "${hits[@]}" | sed -n '/^[-+][^-+]/s/^.//p'
      for file in "${hits[@]}"; do
        if grep -qxF -- "$file" <<<"$untracked"; then cat "$root/$file"; fi
      done
    )
    grep -qE -- "$pattern" <<<"$lines" || continue
  fi

  missing=()
  for doc in "${doclist[@]}"; do
    grep -qxF -- "$doc" <<<"$all" || missing+=("$doc")
  done
  ((${#missing[@]})) || continue
  reasons+=("- ${hits[*]} changed, but not ${missing[*]}")
done <"$map"

((${#reasons[@]})) || exit 0

# Say it once per state of the change: a second stop or commit with nothing new
# goes through, so a rule that does not apply cannot trap the session.
state="${TMPDIR:-/tmp}/doc-guard-${session//[^A-Za-z0-9_-]/}-$event"
print=$(
  printf '%s\n' "${reasons[@]}"
  g diff "${range[@]}" | cksum
)
if [[ -f $state && $(<"$state") == "$print" ]]; then exit 0; fi
printf '%s\n' "$print" >"$state"

why="doc-guard: these changes usually come with a doc update (.claude/doc-map.tsv):
$(printf '%s\n' "${reasons[@]}")"

if [[ $event == Stop ]]; then
  jq -nc --arg why "$why
Update those docs, or tell the user why none of them applies." '{decision: "block", reason: $why}'
else
  jq -nc --arg why "$why
Stage the doc in the same commit, or run the same commit again if none applies and say why in its body." \
    '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $why}}'
fi
