#!/usr/bin/env bash
set -euo pipefail
source "${DOT_ROOT:?}/lib/dot.sh"

apps_dir=${DOT_APPS_DIR:-/Applications}
data="${DOT_MODULE_DIR:-$(dirname "$0")}/data/launch.tsv"
desktop="$HOME/Library/Application Support/Claude/claude_desktop_config.json"
remote="$HOME/Library/Application Support/Claude/remote-control-state.json"
desktop_data="${DOT_MODULE_DIR:-$(dirname "$0")}/data/claude-desktop.json"
desktop_kind() { jq -r 'if type == "object" and (.preferences | type | IN("object", "null")) then "object" else "other" end' "$desktop" 2>/dev/null; }
desktop_drift() { jq -r --slurpfile want "$desktop_data" '. as $have | $want[0] | [paths(type != "object") as $p | select(getpath($p) != (try ($have | getpath($p)) catch null)) | $p[1:] | join(".")] | join(", ")' 2>/dev/null; }

# The app writes `off` once the user turns it off or declines it, and `unprompted` before that.
remote_serve() {
  if [[ ! -e $remote ]]; then
    echo unprompted
    return 0
  fi
  jq -er '[.identities[].serve] | if index("on") then "on" elif index("off") then "off" elif all(. == "unprompted") then "unprompted" else empty end' "$remote" 2>/dev/null || echo unreadable
}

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

  if command -v jq >/dev/null 2>&1; then
    case $(remote_serve) in
      on) ok Claude 'Remote Control is on' ;;
      off) dim Claude 'Remote Control is off, by your choice in the app' ;;
      unprompted)
        warn Claude 'Remote Control was never set up -- the app cannot be reached from your phone'
        dim 'by hand, once per Mac: dot can open the app, but not turn this on for you'
        dim 'do not want it? turn Remote Control off in the app, and this goes quiet'
        todo 55 wait 'Claude app' 'sign in, then Settings > Remote Control: Continue and start, and add each repo, not ~/Developer' 'open -a Claude'
        todo 56 wait 'Claude app' 'still in Remote Control: Worktree and "Allow sessions with no folder" off'
        todo 57 wait 'Claude app' 'elsewhere in Settings: start at login, and appearance System'
        todo 58 wait 'Claude app' 'for your account: turn on Require trusted devices'
        ;;
      *) warn Claude 'could not tell whether Remote Control is on -- its state file was not understood' ;;
    esac
  fi
fi
