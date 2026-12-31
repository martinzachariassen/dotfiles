#!/usr/bin/env bash
set -euo pipefail
source "${DOT_ROOT:?}/lib/dot.sh"

apps_dir=${DOT_APPS_DIR:-/Applications}
data="${DOT_MODULE_DIR:-$(dirname "$0")}/data/launch.tsv"
desktop="$HOME/Library/Application Support/Claude/claude_desktop_config.json"
desktop_data="${DOT_MODULE_DIR:-$(dirname "$0")}/data/claude-desktop.json"
desktop_kind() { jq -r 'if type == "object" and (.preferences | type | IN("object", "null")) then "object" else "other" end' "$desktop" 2>/dev/null; }
desktop_drift() { jq -r --slurpfile want "$desktop_data" '. as $have | $want[0] | [paths(type != "object") as $p | select(getpath($p) != (try ($have | getpath($p)) catch null)) | $p[1:] | join(".")] | join(", ")' 2>/dev/null; }

while IFS=$'\t' read -r app _ domain lost; do
  if [[ -z $app || $app == '#'* ]]; then continue; fi

  if [[ ! -d $apps_dir/$app.app ]]; then continue; fi

  if [[ -e $HOME/Library/Preferences/$domain.plist ]]; then
    ok "$app" 'opened at least once'
  else
    warn "$app" "installed but never opened -- no $lost"
    dim "open -a $app, then turn on its own \"launch at login\""
  fi
done <"$data"

if [[ -d $apps_dir/Claude.app ]]; then
  short=${desktop/#$HOME/\~}
  if ! command -v jq >/dev/null 2>&1; then
    warn Claude 'its settings were not checked -- jq is not installed (run: dot apply)'
  elif [[ ! -e $desktop ]]; then
    fail Claude "$short does not exist -- quit Claude, then: dot apply"
  elif [[ $(desktop_kind) != object ]]; then
    fail Claude "$short is not a JSON object this repo can edit -- fix it, then: dot apply"
  else
    drift=$(desktop_drift <"$desktop")
    if [[ -z $drift ]]; then
      ok Claude 'app settings in place'
    else
      fail Claude "app settings differ from data/claude-desktop.json ($drift) -- quit Claude, then: dot apply"
    fi
  fi
fi
