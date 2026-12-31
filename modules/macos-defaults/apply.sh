#!/usr/bin/env bash
set -euo pipefail
source "${DOT_ROOT:?}/lib/dot.sh"

data="${DOT_MODULE_DIR:-$(dirname "$0")}/data/defaults.tsv"
locale="${DOT_MODULE_DIR:-$(dirname "$0")}/data/locale.tsv"
handlers="${DOT_MODULE_DIR:-$(dirname "$0")}/data/handlers.tsv"
duti=${DOT_DUTI_BIN:-duti}
apps_dir=${DOT_APPS_DIR:-/Applications}

relogin='log out and back in for keyboard and text-substitution changes to fully apply'

# macOS rewrites a float it reads: 0.03333333 comes back as 0.03333333299999999.
same_float() { LC_ALL=C awk -v a="$1" -v b="$2" 'BEGIN { d = a - b; if (d < 0) d = -d; if (b < 0) b = -b; exit !(a ~ /^-?[0-9.]+$/ && d <= b / 10000) }'; }
pending=()
total=0
want() {
  local domain=$1 key=$2 type=$3 value=$4 expect=$4 got
  case "$type:$value" in
    bool:true) expect=1 ;;
    bool:false) expect=0 ;;
  esac
  total=$((total + 1))
  got=$(defaults read "$domain" "$key" 2>/dev/null) || got=''
  if [[ $type == float ]] && same_float "$got" "$expect"; then return 0; fi
  if [[ $got != "$expect" ]]; then pending+=("$domain"$'\t'"$key"$'\t'"$type"$'\t'"$value"); fi
}

for table in "$data" "$locale"; do
  while IFS=$'\t' read -r domain key type value _; do
    if [[ -z $domain || $domain == '#'* ]]; then continue; fi
    want "$domain" "$key" "$type" "$value"
  done <"$table"
done

dock_autohide=false
if module_setting_bool macos-defaults dock_autohide true; then dock_autohide=true; fi
want com.apple.dock autohide bool "$dock_autohide"

tilesize=$(module_setting macos-defaults dock_tilesize 48)
# `defaults -int` stores non-numeric as 0, and tilesize 0 is a Dock with no icons.
if [[ $tilesize =~ ^[0-9]+$ ]] && ((10#$tilesize > 0)); then
  # defaults reads back 10 for "010", so the unnormalised value never matches.
  want com.apple.dock tilesize int "$((10#$tilesize))"
else
  fail defaults "dock_tilesize '$tilesize' is not a positive number -- left as it was"
fi

screenshot_dir=$(module_setting macos-defaults screenshot_dir 'Pictures/Screenshots')
if [[ $screenshot_dir == '~' ]]; then screenshot_dir=$HOME; fi
screenshot_dir=${screenshot_dir/#\~\//$HOME/}
[[ $screenshot_dir == /* ]] || screenshot_dir="$HOME/$screenshot_dir"
want com.apple.screencapture location string "$screenshot_dir"
if [[ ! -d $screenshot_dir ]]; then
  info mkdir "${screenshot_dir/#$HOME/\~}"
  if [[ $DOT_DRY_RUN != 1 ]]; then mkdir -p "$screenshot_dir"; fi
fi

handler_of() { "$duti" -x "${1#.}" 2>/dev/null | tail -n 1 | tr '[:upper:]' '[:lower:]'; }

asking=0
while IFS=$'\t' read -r bundle ext target app _; do
  if [[ -z $bundle || $bundle == '#'* ]]; then continue; fi
  if [[ ! -d $apps_dir/$app.app ]]; then continue; fi
  current=$(handler_of "$ext") || current=''
  if [[ $current == "${bundle,,}" ]]; then continue; fi
  info handler "$ext opens in $app"
  if [[ $DOT_DRY_RUN == 1 ]]; then continue; fi
  ui_busy setting "the app for $ext"
  status=0
  "$duti" -s "$bundle" "$target" all 2>/dev/null || status=$?
  # The type decides, not duti: it refuses one the app came to hold by being
  # installed, and says yes to one macOS has only asked about.
  current=$(handler_of "$ext") || current=''
  if [[ $current == "${bundle,,}" ]]; then continue; fi
  if ((status)); then
    fail handler "$ext did not move to $app -- is duti installed? Run: dot apply"
  else
    asking=$((asking + 1))
  fi
done <"$handlers"
if ((asking)); then
  dim handler "macOS asks about $(ui_count "$asking" 'file type') -- answer each dialog with the new app"
fi

if ((${#pending[@]} == 0)); then
  if ((DOT_FAILURES == 0)); then ok defaults "$(ui_count "$total" key) already set"; fi
  exit 0
fi

declare -A restart=() domains=()
keys=() global=0
for row in "${pending[@]}"; do
  IFS=$'\t' read -r domain key _ _ <<<"$row"
  keys+=("$key")
  domains[$domain]=1
  case $domain in
    com.apple.dock) restart[Dock]=1 ;;
    com.apple.finder) restart[Finder]=1 ;;
    com.apple.screencapture) restart[SystemUIServer]=1 ;;
    com.apple.WindowManager) restart[WindowManager]=1 ;;
    NSGlobalDomain | com.apple.Accessibility) global=1 ;;
  esac
done

if ((${#keys[@]} <= 3)); then
  info defaults "write $(printf '%s, ' "${keys[@]}" | sed 's/, $//')"
else
  info defaults "write $(ui_count "${#keys[@]}" key) across $(ui_count "${#domains[@]}" domain)"
fi
if ((${#restart[@]})); then
  info restart "$(printf '%s\n' "${!restart[@]}" | sort | paste -sd ' ' -)"
fi

if [[ $DOT_DRY_RUN != 1 ]]; then
  for row in "${pending[@]}"; do
    IFS=$'\t' read -r domain key type value <<<"$row"
    defaults write "$domain" "$key" "-$type" "$value" ||
      fail defaults "$domain $key could not be written"
  done
  for app in "${!restart[@]}"; do
    killall "$app" >/dev/null 2>&1 || true
  done
  if ((DOT_FAILURES == 0)); then ok defaults 'written'; fi
fi

if ((global)); then dim "$relogin"; fi
