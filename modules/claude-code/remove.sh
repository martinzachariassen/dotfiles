#!/usr/bin/env bash
set -euo pipefail
source "${DOT_ROOT:?}/lib/dot.sh"

dest="$HOME/.claude/settings.json"
data="${DOT_MODULE_DIR:-$(dirname "$0")}/data/settings.json"
plugins="${DOT_MODULE_DIR:-$(dirname "$0")}/data/claude-plugins"
installed_plugins() { jq -r '.plugins // {} | to_entries[] | select(any(.value[]?; .scope == "user")) | .key' "$HOME/.claude/plugins/installed_plugins.json" 2>/dev/null; }

# uninstall.sh runs this on every Mac, and Claude Code is on many that never enabled claude-code; the still-linked file is the proof it ran.
ran=0
if [[ $(readlink "$HOME/.claude/statusline.sh" 2>/dev/null) == "${DOT_MODULE_DIR:-$(dirname "$0")}/home/.claude/statusline.sh" ]]; then
  ran=1
fi

if ((ran)); then
  have=$(installed_plugins) || have=''
  kept=()
  while IFS= read -r id; do
    if [[ -z $id || $id == '#'* ]]; then continue; fi
    if grep -qxF "$id" <<<"$have"; then kept+=("$id"); fi
  done <"$plugins"

  if ((${#kept[@]} > 0)); then
    warn 'left alone' "Claude Code plugins: ${kept[*]}"
    for id in "${kept[@]}"; do dim "  claude plugin uninstall $id"; done
  fi
fi

[[ -f $dest ]] || exit 0
# Before the first jq: uninstall.sh runs every remove.sh, enabled or not, and
# jq comes from this module's own Brewfile.
if ! command -v jq >/dev/null 2>&1; then
  ((ran)) || exit 0
  warn 'left alone' "${dest/#$HOME/\~} -- jq is not installed"
  exit "$DOT_STATUS_WARN"
fi

want=$(jq --arg home "$HOME" '.statusLine.command = $home + "/.claude/statusline.sh"' "$data")

kind=$(jq -r 'type' "$dest" 2>/dev/null) || kind='unparseable text'
if [[ $kind != object ]]; then
  ((ran)) || exit 0
  warn 'left alone' "${dest/#$HOME/\~} is $kind, not a JSON object"
  exit "$DOT_STATUS_WARN"
fi

if ! stripped=$(jq --argjson want "$want" '
  def leaves($p): to_entries[] | ($p + [.key]) as $q | if (.value|type) == "object" then (.value|leaves($q)) else $q end;
  def objs($p):   to_entries[] | ($p + [.key]) as $q | if (.value|type) == "object" then $q, (.value|objs($q)) else empty end;
  def set: type == "array" and all(type == "string");
  reduce ($want | leaves([])) as $p (.; ($want|getpath($p)) as $w
    | if ($w|set) and (getpath($p)|type) == "array" then (getpath($p) - $w) as $rest | if $rest == getpath($p) then . elif $rest == [] then delpaths([$p]) else setpath($p; $rest) end
      elif getpath($p) == $w then delpaths([$p]) else . end)
  | reduce ([$want | objs([])] | sort_by(length) | reverse | .[]) as $p (.; if getpath($p) == {} then delpaths([$p]) else . end)
' "$dest"); then
  warn 'left alone' "${dest/#$HOME/\~} -- jq could not rewrite it"
  exit "$DOT_STATUS_WARN"
fi
if [[ $(jq -S . <<<"$stripped") == "$(jq -S . "$dest")" ]]; then exit 0; fi

if [[ $DOT_DRY_RUN == 1 ]]; then
  info remove "this module's keys from ~/.claude/settings.json"
  exit 0
fi

tmp="$(mktemp "${dest}.XXXXXX")"
chmod "$(stat -f '%Lp' "$dest")" "$tmp"

if printf '%s\n' "$stripped" >"$tmp" && mv "$tmp" "$dest"; then
  ok removed "this module's keys from ~/.claude/settings.json"
else
  rm -f "$tmp"
  warn 'left alone' "${dest/#$HOME/\~} -- could not be written"
  exit "$DOT_STATUS_WARN"
fi
