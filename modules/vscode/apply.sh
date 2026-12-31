#!/usr/bin/env bash
set -euo pipefail
source "${DOT_ROOT:?}/lib/dot.sh"

extensions="${DOT_MODULE_DIR:-$(dirname "$0")}/data/vscode-extensions"
installed_extensions() { jq -r '.[].identifier.id // empty' "$HOME/.vscode/extensions/extensions.json" 2>/dev/null | tr '[:upper:]' '[:lower:]'; }

code=${DOT_CODE_BIN:-code}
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
  # VS Code's Electron ignores NODE_OPTIONS when another program starts it, so Node's warnings are dropped here.
  extension_noise() { [[ $1 =~ ^\(node:[0-9]+\)\ |--trace-deprecation|^Installing\ extensions?|successfully\ installed|\ is\ already\ installed ]]; }
  done_so_far=0
  for id in "${missing[@]}"; do
    info extension "$id"
    if [[ $DOT_DRY_RUN == 1 ]]; then continue; fi
    if ! command -v "$code" >/dev/null 2>&1; then
      fail extension "$id waits for the code CLI -- the visual-studio-code cask did not install. Run: dot apply"
      continue
    fi
    began=$(ui_now)
    ui_busy installing "extension $id"
    ui_at "$done_so_far" "${#missing[@]}" count
    done_so_far=$((done_so_far + 1))
    if "$code" --install-extension "$id" 2>&1 | ui_quote extension_noise; then
      ok installed "extension $id"$'\t'"$(ui_duration $(($(ui_now) - began)))"
    else
      fail extension "$id did not install -- try: code --install-extension $id"
    fi
  done
fi
