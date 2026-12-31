#!/usr/bin/env bash
set -euo pipefail
source "${DOT_ROOT:?}/lib/dot.sh"

mise_data=${MISE_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mise}
npmrc="$HOME/.npmrc"
short=${npmrc/#$HOME/\~}

# uninstall.sh runs this on every Mac; the still-linked config is the proof this module ran.
if [[ $(readlink "$HOME/.config/mise/config.toml" 2>/dev/null) != "${DOT_MODULE_DIR:-$(dirname "$0")}/home/.config/mise/config.toml" ]]; then
  exit 0
fi

if [[ -f $npmrc ]]; then
  file=$npmrc
  if [[ -L $npmrc ]]; then file=$(readlink -f "$npmrc"); fi
  ours=$(grep -v '^#' "${DOT_MODULE_DIR:-$(dirname "$0")}/data/npmrc" | grep .)
  found=0
  grep -qxF "$ours" "$file" 2>/dev/null || found=$?
  if ((found == 2)); then
    fail 'left alone' "$short -- could not be read"
  elif ((found == 0)); then
    info write "$short (this module's lines out)"
    if [[ $DOT_DRY_RUN != 1 ]]; then
      tmp=''
      # The trailing `.` keeps the file's last newlines, which $(...) would strip.
      if ! { rest=$(awk 'NR == FNR { ours[$0]; next } !($0 in ours)' - "$file" <<<"$ours" && printf .) &&
        tmp=$(mktemp "$file.XXXXXX") && chmod "$(stat -f '%Lp' "$file")" "$tmp" &&
        printf '%s' "${rest%.}" >"$tmp" && mv "$tmp" "$file"; } 2>/dev/null; then
        if [[ -n $tmp ]]; then rm -f "$tmp"; fi
        fail 'left alone' "$short -- could not be written"
      fi
    fi
  fi
fi

if [[ -d $mise_data && ${DOT_PURGE:-0} != 1 ]]; then
  warn 'left alone' "${mise_data/#$HOME/\~} -- language runtimes"
  dim 'Other projects resolve their toolchains from here. To remove it all:'
  dim '  mise implode'
  dim "or, once mise is gone: rm -rf ${mise_data/#$HOME/\~}"
fi
