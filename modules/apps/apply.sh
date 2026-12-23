#!/usr/bin/env bash
set -euo pipefail
source "${DOT_ROOT:?}/lib/dot.sh"

apps_dir=${DOT_APPS_DIR:-/Applications}
open_bin=${DOT_OPEN_BIN:-/usr/bin/open}
data="${DOT_MODULE_DIR:-$(dirname "$0")}/data/launch.tsv"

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
  if ! "$open_bin" -a "$apps_dir/$app.app" 2>/dev/null; then
    warn "$app" "did not open -- is anyone logged in at the screen? Run: open -a $app"
  fi
done <"$data"

if ((opened)); then ok opened "$(ui_count "$opened" app) opened once"; fi
