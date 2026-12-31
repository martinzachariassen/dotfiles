#!/usr/bin/env bash
set -euo pipefail
source "${DOT_ROOT:?}/lib/dot.sh"

extensions="${DOT_MODULE_DIR:-$(dirname "$0")}/data/vscode-extensions"
installed_extensions() { jq -r '.[].identifier.id // empty' "$HOME/.vscode/extensions/extensions.json" 2>/dev/null | tr '[:upper:]' '[:lower:]'; }
settings='Library/Application Support/Code/User/settings.json'

# uninstall.sh runs this on every Mac, and VS Code is on many that never enabled vscode; the still-linked file is the proof it ran.
[[ $(readlink "$HOME/$settings" 2>/dev/null) == "${DOT_MODULE_DIR:-$(dirname "$0")}/home/$settings" ]] || exit 0
if [[ ${DOT_PURGE:-0} == 1 ]]; then exit 0; fi

have=$(installed_extensions) || have=''
kept=()
while IFS= read -r id; do
  if [[ -z $id || $id == '#'* ]]; then continue; fi
  if grep -qxF "${id,,}" <<<"$have"; then kept+=("$id"); fi
done <"$extensions"

if ((${#kept[@]} > 0)); then
  warn 'left alone' "$(ui_count "${#kept[@]}" 'VS Code extension')"
  ui_list extensions "${kept[@]}"
  dim 'code --uninstall-extension <id>'
fi
