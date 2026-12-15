#!/usr/bin/env bash
set -euo pipefail
source "${DOT_ROOT:?}/lib/dot.sh"

mise_data=${MISE_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mise}
npmrc="$HOME/.npmrc"
short=${npmrc/#$HOME/\~}

# uninstall.sh runs this on every Mac; the still-linked config is the proof this module ran, and wrote those lines.
if [[ -f $npmrc && $(readlink "$HOME/.config/mise/config.toml" 2>/dev/null) == "${DOT_MODULE_DIR:-$(dirname "$0")}/home/.config/mise/config.toml" ]]; then
  rest=$(awk 'NR == FNR { if (!/^#/ && NF) ours[$0]; next }
    { line = $0; gsub(/^[ \t]+|[ \t]+$/, "", line); sub(/[ \t]*=[ \t]*/, "=", line) } !(line in ours)' \
    "${DOT_MODULE_DIR:-$(dirname "$0")}/data/npmrc" "$npmrc")
  if [[ $rest != "$(cat "$npmrc")" ]]; then
    info write "$short (this module's lines out)"
    if [[ $DOT_DRY_RUN != 1 ]]; then
      tmp=$(mktemp "$npmrc.XXXXXX")
      if ! { chmod "$(stat -f '%Lp' "$npmrc")" "$tmp" && printf '%s' "${rest:+$rest$'\n'}" >"$tmp" && mv "$tmp" "$npmrc"; }; then
        rm -f "$tmp"
        warn 'left alone' "$short -- could not be written"
      fi
    fi
  fi
fi

if [[ -d $mise_data ]]; then
  warn 'left alone' "${mise_data/#$HOME/\~} -- language runtimes"
  dim 'Other projects resolve their toolchains from here. To remove it all:'
  dim '  mise implode'
fi
