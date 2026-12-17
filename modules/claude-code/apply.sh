#!/usr/bin/env bash
set -euo pipefail
source "${DOT_ROOT:?}/lib/dot.sh"

dest="$HOME/.claude/settings.json"
data="${DOT_MODULE_DIR:-$(dirname "$0")}/data/settings.json"
plugins="${DOT_MODULE_DIR:-$(dirname "$0")}/data/claude-plugins"
installed_plugins() { jq -r '.plugins // {} | to_entries[] | select(any(.value[]?; .scope == "user")) | .key' "$HOME/.claude/plugins/installed_plugins.json" 2>/dev/null; }
want=$(jq --arg home "$HOME" '.statusLine.command = $home + "/.claude/statusline.sh"' "$data")

claude=${DOT_CLAUDE_BIN:-claude}
have=$(installed_plugins) || have=''
wanted=0 missing=()
while IFS= read -r id; do
  if [[ -z $id || $id == '#'* ]]; then continue; fi
  wanted=$((wanted + 1))
  grep -qxF "$id" <<<"$have" || missing+=("$id")
done <"$plugins"

if ((${#missing[@]} == 0)); then
  ok plugins "$(ui_count "$wanted" 'Claude Code plugin') installed"
else
  for id in "${missing[@]}"; do
    info plugin "$id"
    if [[ $DOT_DRY_RUN == 1 ]]; then continue; fi
    if ! command -v "$claude" >/dev/null 2>&1; then
      fail plugin "$id waits for the claude CLI -- the claude-code cask did not install. Run: dot apply"
      continue
    fi
    began=$(ui_now)
    if "$claude" plugin install "$id" --scope user 2>&1 |
      awk '/[Ii]nstall(ed|ing) plugin/ { next } { print; fflush() }' |
      ui_quote; then
      ok installed "plugin $id"$'\t'"$(ui_duration $(($(ui_now) - began)))"
    else
      fail plugin "$id did not install -- try: claude plugin install $id"
    fi
  done
fi

# A list of strings is a set the user adds to (permission rules): ours go in beside theirs, never over them.
merge='def set: type == "array" and all(type == "string");
def merge($b): if type == "object" and ($b|type) == "object" then reduce ($b|keys_unsorted[]) as $k (.; .[$k] |= merge($b[$k])) elif type == "array" and ($b|set) then . + ($b - .) else $b end;'

# `jq -r type`, not `jq -e .`: -e reports `null` and `false` as unparseable.
kind=object
if [[ -f $dest ]]; then kind=$(jq -r 'type' "$dest" 2>/dev/null) || kind='unparseable text'; fi

if [[ $kind != object ]]; then
  fail settings "${dest/#$HOME/\~} is $kind, not a JSON object -- fix it or move it aside, then: dot apply"
  exit 1
fi

changed=$(
  if [[ -f $dest ]]; then cat "$dest"; else printf '{}\n'; fi |
    jq -r --argjson want "$want" "$merge"' . as $have | ($have | merge($want)) as $next
      | [$want | keys_unsorted[] | select($have[.] != $next[.])] | join(", ")'
)

if [[ -z $changed ]]; then
  ok settings "settings.json holds all $(jq -r 'keys_unsorted | length' <<<"$want") keys"
  exit 0
fi

info write "${dest/#$HOME/\~} ($changed)"
if [[ $DOT_DRY_RUN == 1 ]]; then exit 0; fi

# The user's own file, so a link there stays a link: edit where it points.
file=$dest
if [[ -L $dest ]]; then file=$(readlink -f "$dest"); fi
mkdir -p "$(dirname "$file")"
[[ -f $file ]] || printf '{}\n' >"$file"

tmp="$(mktemp "${file}.XXXXXX")"
# mktemp creates 0600, and `mv` would carry that onto the user's file.
chmod "$(stat -f '%Lp' "$file")" "$tmp"

# `if`, never `jq ... && mv` alone: set -e ignores a non-final member of an
# && list, so a jq that dies mid-merge would report success.
if ! { jq --argjson want "$want" "$merge"' merge($want)' "$file" >"$tmp" && mv "$tmp" "$file"; }; then
  rm -f "$tmp"
  fail settings "jq could not rewrite ${dest/#$HOME/\~} -- it was left as it was"
  exit 1
fi
