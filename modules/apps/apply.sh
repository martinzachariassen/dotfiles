#!/usr/bin/env bash
set -euo pipefail
source "${DOT_ROOT:?}/lib/dot.sh"

apps_dir=${DOT_APPS_DIR:-/Applications}
open_bin=${DOT_OPEN_BIN:-/usr/bin/open}
data="${DOT_MODULE_DIR:-$(dirname "$0")}/data/launch.tsv"
open_wait=${DOT_OPEN_WAIT:-10}

# `open` returns only once macOS's first-launch dialog is answered. It is left
# running so the answer still counts, off the group's pipe so the run can end.
open_app() {
  local pid until=$((SECONDS + open_wait))
  "$open_bin" -a "$1" </dev/null >/dev/null 2>&1 3>&- 4>&- &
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
