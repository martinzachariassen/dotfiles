#!/usr/bin/env bash
set -euo pipefail
source "${DOT_ROOT:?}/lib/dot.sh"

mise_data=${MISE_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mise}
mise_state=${MISE_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/mise}

if command -v mise >/dev/null 2>&1; then
  dir=${DOT_MODULE_DIR:-$(dirname "$0")}
  locked=0 missing=()
  while read -r tool version; do
    locked=$((locked + 1))
    [[ -d $mise_data/installs/$tool/$version && ! -e $mise_state/incomplete-installs/$tool/$version ]] || missing+=("$tool $version")
  done < <(awk -f "$dir/data/mise-lock.awk" "$dir/home/.config/mise/mise.lock" 2>/dev/null)

  if ((locked == 0)); then
    warn runtimes 'could not be checked -- mise.lock names no runtime'
  elif ((${#missing[@]} == 0)); then
    ok runtimes "$(ui_count "$locked" runtime) match mise.lock"
  else
    fail runtimes "not installed at the version mise.lock pins: $(ui_join "${missing[@]}") -- run: dot apply"
  fi
else
  fail mise 'not installed (run: dot apply)'
fi

npmrc="$HOME/.npmrc"
short=${npmrc/#$HOME/\~}
npmrc_get() { awk -v k="$1" '{ key = $0; sub(/[ \t]*=.*/, "", key); sub(/^[ \t]+/, "", key) } key == k { v = substr($0, index($0, "=") + 1); gsub(/^[ \t]+|[ \t\r]+$/, "", v); found = 1 } END { if (found) print v; exit !found }' "$npmrc" 2>/dev/null; }

while IFS='=' read -r key value; do
  if [[ -z $key || $key == '#'* ]]; then continue; fi
  if [[ -e $npmrc && ! -r $npmrc ]]; then
    warn npmrc "could not read $short -- check: ls -l ~/.npmrc"
    break
  elif ! have=$(npmrc_get "$key"); then
    fail npmrc "$short does not set $key -- run: dot apply"
  elif [[ $have != "$value" ]]; then
    dim "$short sets $key=$have, not $value -- yours, so left as it is"
  else
    ok npmrc "$key=$value"
  fi
done <"${DOT_MODULE_DIR:-$(dirname "$0")}/data/npmrc"

signin="${DOT_MODULE_DIR:-$(dirname "$0")}/data/signin.tsv"
while IFS=$'\t' read -r cmd _ rel pattern login costs order; do
  if [[ -z $cmd || $cmd == '#'* ]]; then continue; fi
  if ! command -v "$cmd" >/dev/null 2>&1; then continue; fi

  # Read from disk, never by asking the tool: `gcloud auth list` creates its
  # config dir. The pattern, not the file: every store outlives a logout.
  if [[ -f $HOME/$rel ]] && grep -qaE -- "$pattern" "$HOME/$rel"; then
    ok "$cmd" 'signed in'
  else
    warn "$cmd" "never signed in on this machine -- run: $login"
    dim "what it costs: $costs"
    dim "no credentials in ~/$rel"
    todo "$order" run "$cmd" "sign in: $costs" "$login"
  fi
done <"$signin"
