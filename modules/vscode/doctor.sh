#!/usr/bin/env bash
set -euo pipefail
source "${DOT_ROOT:?}/lib/dot.sh"

extensions="${DOT_MODULE_DIR:-$(dirname "$0")}/data/vscode-extensions"
installed_extensions() { jq -r '.[].identifier.id // empty' "$HOME/.vscode/extensions/extensions.json" 2>/dev/null | tr '[:upper:]' '[:lower:]'; }
folder="$HOME/.vscode/extensions"
state="$HOME/Library/Application Support/Code/User/globalStorage/state.vscdb"

# Every module's list, enabled or not, as brew_unmanaged reads every Brewfile.
report_unlisted() {
  local file id need edges
  local -A listed=() needs=()
  local -a queue=() extra=()
  for file in "$DOT_ROOT"/modules/*/data/vscode-extensions; do
    while IFS= read -r id; do
      if [[ -z $id || $id == '#'* ]]; then continue; fi
      listed[${id,,}]=1
    done <"$file"
  done
  if ! edges=$(jq -r '(.publisher + "." + .name | ascii_downcase) as $id
      | ((.extensionPack // []) + (.extensionDependencies // []))[]
      | [$id, ascii_downcase] | @tsv' "$folder"/*/package.json 2>/dev/null); then
    dim unlisted 'not looked for -- an extension has a package.json jq cannot read'
    return 0
  fi
  while IFS=$'\t' read -r id need; do
    if [[ -n $id ]]; then needs[$id]+="$need "; fi
  done <<<"$edges"
  # What a listed extension brings along, as a pack or a dependency, is no surprise.
  queue=("${!listed[@]}")
  while ((${#queue[@]})); do
    id=${queue[0]} queue=("${queue[@]:1}")
    for need in ${needs[$id]:-}; do
      if [[ -z ${listed[$need]:-} ]]; then listed[$need]=1 queue+=("$need"); fi
    done
  done
  while IFS= read -r id; do
    if [[ -n $id && -z ${listed[$id]:-} ]]; then extra+=("$id"); fi
  done <<<"$have"
  if ((${#extra[@]})); then
    info unlisted "$(ui_count "${#extra[@]}" extension) no module lists"
    ui_list ' ' "${extra[@]}"
    dim 'keep one: add it to data/vscode-extensions; drop one: code --uninstall-extension <id>'
  fi
}

if ! command -v jq >/dev/null 2>&1; then
  warn extensions 'not checked -- jq is not installed. Run: dot apply'
elif [[ -e $folder/extensions.json ]] && ! jq -e 'type == "array"' "$folder/extensions.json" >/dev/null 2>&1; then
  warn extensions 'not checked -- ~/.vscode/extensions/extensions.json could not be read'
else
  have=$(installed_extensions) || have=''
  wanted=0 missing=()
  while IFS= read -r id; do
    if [[ -z $id || $id == '#'* ]]; then continue; fi
    wanted=$((wanted + 1))
    grep -qxF "${id,,}" <<<"$have" || missing+=("$id")
  done <"$extensions"
  if ((${#missing[@]} == 0)); then
    ok extensions "$(ui_count "$wanted" 'VS Code extension') installed"
  else
    fail extensions "not in VS Code: ${missing[*]} -- run: dot apply"
  fi
  if [[ -n $have ]]; then report_unlisted; fi
fi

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
