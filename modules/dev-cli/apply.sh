#!/usr/bin/env bash
set -euo pipefail
source "${DOT_ROOT:?}/lib/dot.sh"

if [[ $DOT_DRY_RUN != 1 ]] && ! command -v mise >/dev/null 2>&1; then
  fail mise 'not installed -- its Brewfile line did not apply. Run: dot apply'
  exit 1
fi

npmrc="$HOME/.npmrc"
short=${npmrc/#$HOME/\~}
npmrc_get() { awk -v k="$1" '{ key = $0; sub(/[ \t]*=.*/, "", key); sub(/^[ \t]+/, "", key) } key == k { v = substr($0, index($0, "=") + 1); gsub(/^[ \t]+|[ \t\r]+$/, "", v); found = 1 } END { if (found) print v; exit !found }' "$npmrc" 2>/dev/null; }

wanted=0 add=()
while IFS='=' read -r key value; do
  if [[ -z $key || $key == '#'* ]]; then continue; fi
  wanted=$((wanted + 1))
  if ! have=$(npmrc_get "$key"); then
    add+=("$key=$value")
  elif [[ $have != "$value" ]]; then
    dim "$short sets $key=$have, not $value -- yours, so left as it is"
  fi
done <"${DOT_MODULE_DIR:-$(dirname "$0")}/data/npmrc"

if [[ -e $npmrc && ! -f $npmrc ]]; then
  fail npmrc "$short is not a file -- it was left as it was"
elif ((${#add[@]} == 0)); then
  ok npmrc "$short holds $(ui_count "$wanted" setting)"
else
  keys=$(printf '%s\n' "${add[@]%%=*}" | paste -sd, - | sed 's/,/, /g')
  info write "$short ($keys)"
  if [[ $DOT_DRY_RUN != 1 ]]; then
    # ~/.npmrc is the user's own file and may hold registry tokens: never a link, and edited a line at a time.
    # A link the user made is written through, so mv lands on the file it points to.
    file=$npmrc tmp=''
    if ! {
      if [[ -L $npmrc ]]; then file=$(readlink -f "$npmrc"); fi &&
        tmp=$(mktemp "$file.XXXXXX") &&
        if [[ -f $file ]]; then
          chmod "$(stat -f '%Lp' "$file")" "$tmp" && cat "$file" >"$tmp" &&
            if [[ -s $file && -n $(tail -c1 "$file") ]]; then printf '\n' >>"$tmp"; fi
        fi &&
        printf '%s\n' "${add[@]}" >>"$tmp" && mv "$tmp" "$file"
    } 2>/dev/null; then
      if [[ -n $tmp ]]; then rm -f "$tmp"; fi
      fail npmrc "could not write $short -- it was left as it was"
    fi
  fi
fi

lock="${DOT_MODULE_DIR:-$(dirname "$0")}/home/.config/mise/mise.lock"
mise_data=${MISE_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mise}
mise_state=${MISE_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/mise}

# Read from disk, as doctor.sh does: `mise ls` creates directories.
locked=0 missing=()
while read -r tool version; do
  locked=$((locked + 1))
  # mise marks an install until it is whole, so one cut short is not a match.
  [[ -d $mise_data/installs/$tool/$version && ! -e $mise_state/incomplete-installs/$tool/$version ]] || missing+=("$tool $version")
done < <(awk -f "${DOT_MODULE_DIR:-$(dirname "$0")}/data/mise-lock.awk" "$lock" 2>/dev/null)

if ((locked > 0 && ${#missing[@]} == 0)); then
  ok mise "$(ui_count "$locked" runtime) match mise.lock"
  exit 0
fi

if ((locked == 0)); then
  info mise 'install the runtimes locked in ~/.config/mise/mise.lock'
else
  for row in "${missing[@]}"; do info runtime "$row"; done
fi
if [[ $DOT_DRY_RUN == 1 ]]; then exit 0; fi

# mise prints a count every few seconds, then a line for each runtime under way.
mise_progress() {
  local of='^mise [^0-9a-z]*([0-9]+)/([0-9]+) ' one='^ +([^ ]+)@([^ ]+) +[a-z]+ +[0-9]' whole='^mise [^ ]+ ([^ @]+)@([^ ]+) +[0-9]'
  if [[ $1 =~ $of ]]; then
    mise_at=${BASH_REMATCH[1]} mise_of=${BASH_REMATCH[2]} mise_named=''
    ui_at "$mise_at" "$mise_of" count
  elif [[ $1 =~ $one ]]; then
    if [[ -z ${mise_named:-} ]]; then ui_at "${mise_at:-0}" "${mise_of:-0}" count "${BASH_REMATCH[1]} ${BASH_REMATCH[2]}"; fi
    mise_named=1
  elif [[ $1 =~ $whole ]]; then
    dim runtime "${BASH_REMATCH[1]} ${BASH_REMATCH[2]} installed"
  else
    [[ $1 == *'already installed'* || $1 == 'mise by @'* || $1 =~ ^\ +[0-9]+\ queued$ || $1 =~ ^mise\ [a-z][^\ @]*@[^\ ]+\  ]]
  fi
}

# From $HOME, or a project's own mise.toml in the caller's directory joins in.
ui_busy installing runtimes
mise -C "$HOME" install --locked --yes 2>&1 | ui_quote mise_progress
ok mise 'runtimes installed'
