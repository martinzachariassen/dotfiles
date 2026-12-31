#!/usr/bin/env bash
set -euo pipefail
source "${DOT_ROOT:?}/lib/dot.sh"

desktop="$HOME/Library/Application Support/Claude/claude_desktop_config.json"
desktop_data="${DOT_MODULE_DIR:-$(dirname "$0")}/data/claude-desktop.json"
desktop_kind() { jq -r 'if type == "object" and (.preferences | type | IN("object", "null")) then "object" else "other" end' "$desktop" 2>/dev/null; }
claude_running() { "${DOT_PGREP_BIN:-/usr/bin/pgrep}" -a -x Claude >/dev/null 2>&1; }

# uninstall.sh runs this on every Mac, and nothing but the enabled list shows that apps ever wrote here.
if ! grep -qxF apps < <(modules_enabled); then exit 0; fi
[[ -f $desktop ]] || exit 0

short=${desktop/#$HOME/\~}
if ! command -v jq >/dev/null 2>&1; then
  warn 'left alone' "$short -- jq is not installed"
  exit "$DOT_STATUS_WARN"
fi
if [[ $(desktop_kind) != object ]]; then
  warn 'left alone' "$short is not a JSON object this repo can edit"
  exit "$DOT_STATUS_WARN"
fi

have=$(cat "$desktop")
ours=$(jq -r --slurpfile want "$desktop_data" '. as $have | $want[0] | [paths(type != "object") as $p | select(getpath($p) == (try ($have | getpath($p)) catch null)) | $p[1:] | join(".")] | join(", ")' <<<"$have")
[[ -n $ours ]] || exit 0

running=0
claude_running || running=$?
case $running in
  0)
    fail Claude "is running, and would write its settings back ($ours) -- quit it, then re-run"
    exit 1
    ;;
  1) ;;
  *)
    fail Claude "could not tell whether it is running, so its settings were left ($ours)"
    exit 1
    ;;
esac

info remove "this module's keys from $short ($ours)"
if [[ $DOT_DRY_RUN == 1 ]]; then exit 0; fi

file=$desktop
if [[ -L $desktop ]]; then file=$(readlink -f "$desktop"); fi
if ! tmp=$(mktemp "$file.XXXXXX"); then
  fail Claude "$short could not be written"
  exit 1
fi
chmod "$(stat -f '%Lp' "$file")" "$tmp"

if ! { jq --slurpfile want "$desktop_data" '
  def at($p): try getpath($p) catch null;
  $want[0] as $w
  | reduce ($w | paths(type != "object")) as $p (.; if at($p) == ($w | getpath($p)) then delpaths([$p]) else . end)
  | reduce ([$w | paths(type == "object")] | sort_by(length) | reverse | .[]) as $p (.; if at($p) == {} then delpaths([$p]) else . end)
' <<<"$have" >"$tmp" 2>/dev/null && mv "$tmp" "$file"; }; then
  rm -f "$tmp"
  fail Claude "$short could not be written -- it was left as it was"
  exit 1
fi
