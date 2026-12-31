#!/usr/bin/env bash
set -euo pipefail
source "${DOT_ROOT:?}/lib/dot.sh"

apps_dir=${DOT_APPS_DIR:-/Applications}
open_bin=${DOT_OPEN_BIN:-/usr/bin/open}
data="${DOT_MODULE_DIR:-$(dirname "$0")}/data/launch.tsv"
open_wait=${DOT_OPEN_WAIT:-10}
desktop="$HOME/Library/Application Support/Claude/claude_desktop_config.json"
desktop_data="${DOT_MODULE_DIR:-$(dirname "$0")}/data/claude-desktop.json"
desktop_kind() { jq -r 'if type == "object" and (.preferences | type | IN("object", "null")) then "object" else "other" end' "$desktop" 2>/dev/null; }
claude_running() { "${DOT_PGREP_BIN:-/usr/bin/pgrep}" -a -x Claude >/dev/null 2>&1; }
desktop_drift() { jq -r --slurpfile want "$desktop_data" '. as $have | $want[0] | [paths(type != "object") as $p | select(getpath($p) != (try ($have | getpath($p)) catch null)) | $p[1:] | join(".")] | join(", ")' 2>/dev/null; }

# `open` returns only once macOS's first-launch dialog is answered. It is left
# running so the answer still counts, off the group's pipe so the run can end.
open_app() {
  local pid until=$((SECONDS + open_wait))
  env "${__DOT_PRIVATE[@]}" "$open_bin" -a "$1" </dev/null >/dev/null 2>&1 3>&- 4>&- &
  pid=$!
  while kill -0 "$pid" 2>/dev/null; do
    if ((SECONDS >= until)); then return 2; fi
    sleep 0.1
  done
  wait "$pid" || return 1
}

opened=0
while IFS=$'\t' read -r app _ domain _; do
  if [[ -z $app || $app == '#'* ]]; then continue; fi

  if [[ ! -d $apps_dir/$app.app ]]; then continue; fi

  if [[ -e $HOME/Library/Preferences/$domain.plist ]]; then
    opened=$((opened + 1))
    continue
  fi

  info open "$app -- then turn on its own \"launch at login\""
  if [[ $DOT_DRY_RUN == 1 ]]; then continue; fi
  ui_busy opening "$app"
  status=0
  open_app "$apps_dir/$app.app" || status=$?
  case $status in
    1) warn "$app" "did not open -- is anyone logged in at the screen? Run: open -a $app" ;;
    2) dim "$app" 'macOS has not opened it yet -- answer its dialog, if there is one' ;;
  esac
done <"$data"

if ((opened)); then ok opened "$(ui_count "$opened" app) opened once"; fi

claude_settings() {
  local short=${desktop/#$HOME/\~} have='{}' drift running=0 file tmp
  if [[ ! -d $apps_dir/Claude.app ]]; then return 0; fi
  if ! command -v jq >/dev/null 2>&1; then
    fail Claude 'its settings wait for jq, which is not installed -- run: dot apply'
    return 0
  fi

  if [[ -e $desktop ]]; then
    if [[ $(desktop_kind) != object ]]; then
      fail Claude "$short is not a JSON object this repo can edit -- fix it, then: dot apply"
      return 0
    fi
    have=$(cat "$desktop")
  fi
  drift=$(desktop_drift <<<"$have")
  if [[ -z $drift ]]; then
    ok Claude 'app settings in place'
    return 0
  fi

  # Claude reads the file at launch and rewrites it from memory, so an edit made while it runs is lost.
  claude_running || running=$?
  case $running in
    0)
      warn Claude "is running, so its settings were not written ($drift) -- quit it, then: dot apply"
      return 0
      ;;
    1) ;;
    *)
      warn Claude "could not tell whether it is running, so its settings were not written ($drift)"
      return 0
      ;;
  esac

  info write "$short ($drift)"
  if [[ $DOT_DRY_RUN == 1 ]]; then return 0; fi

  file=$desktop
  if [[ -L $desktop ]]; then file=$(readlink -f "$desktop"); fi
  if [[ ! -d $(dirname "$file") ]] && ! (umask 077 && mkdir -p "$(dirname "$file")"); then
    fail Claude "$short could not be written"
    return 0
  fi
  if ! tmp=$(mktemp "$file.XXXXXX"); then
    fail Claude "$short could not be written"
    return 0
  fi
  if [[ -f $file ]]; then chmod "$(stat -f '%Lp' "$file")" "$tmp"; fi
  if ! { jq --slurpfile want "$desktop_data" '. * $want[0]' <<<"$have" >"$tmp" 2>/dev/null && mv "$tmp" "$file"; }; then
    rm -f "$tmp"
    fail Claude "$short could not be written -- it was left as it was"
  fi
}

claude_settings
