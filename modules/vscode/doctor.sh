#!/usr/bin/env bash
set -euo pipefail
source "${DOT_ROOT:?}/lib/dot.sh"

state="$HOME/Library/Application Support/Code/User/globalStorage/state.vscdb"

# VS Code writes `true` or `false` once somebody has chosen; no row means off.
sync_state() {
  local value
  if [[ ! -e $state ]]; then
    echo unopened
    return 0
  fi
  value=$("${DOT_SQLITE_BIN:-/usr/bin/sqlite3}" -readonly -cmd '.timeout 2000' "$state" \
    "select value from ItemTable where key = 'sync.enable'" 2>/dev/null) || value=unreadable
  case $value in
    true) echo on ;;
    false | '') echo off ;;
    *) echo unreadable ;;
  esac
}

if module_setting_bool vscode sync_check true; then
  case $(sync_state) in
    unopened) dim 'Settings Sync' 'checked once VS Code has been opened' ;;
    off) ok 'Settings Sync' 'off, so this repo is the only source' ;;
    on)
      warn 'Settings Sync' 'is on, and writes through the link into this repo'
      dim 'want it on? set sync_check = false under [settings.vscode]'
      todo 30 wait 'VS Code' 'gear > Settings Sync is On > Turn Off; leave the box about cloud data unticked' \
        "open -a 'Visual Studio Code'"
      ;;
    *) warn 'Settings Sync' 'could not tell whether it is on -- its state file was not understood' ;;
  esac
fi
