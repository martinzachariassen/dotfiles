#!/usr/bin/env bash
set -euo pipefail
source "${DOT_ROOT:?}/lib/dot.sh"

data="${DOT_MODULE_DIR:-$(dirname "$0")}/data/defaults.tsv"
locale="${DOT_MODULE_DIR:-$(dirname "$0")}/data/locale.tsv"
handlers="${DOT_MODULE_DIR:-$(dirname "$0")}/data/handlers.tsv"
duti=${DOT_DUTI_BIN:-duti}
apps_dir=${DOT_APPS_DIR:-/Applications}

# macOS rewrites a float it reads: 0.03333333 comes back as 0.03333333299999999.
same_float() { LC_ALL=C awk -v a="$1" -v b="$2" 'BEGIN { d = a - b; if (d < 0) d = -d; if (b < 0) b = -b; exit !(a ~ /^-?[0-9.]+$/ && d <= b / 10000) }'; }
drift=()
check() {
  local domain=$1 key=$2 want=$4 got
  case "$3:$4" in
    bool:true) want=1 ;;
    bool:false) want=0 ;;
  esac
  got=$(defaults read "$domain" "$key" 2>/dev/null || echo '<unset>')
  if [[ $3 == float ]] && same_float "$got" "$want"; then return 0; fi
  if [[ $got != "$want" ]]; then drift+=("$domain $key is $got, expected $want"); fi
}

for table in "$data" "$locale"; do
  while IFS=$'\t' read -r domain key type value _; do
    if [[ -z $domain || $domain == '#'* ]]; then continue; fi
    check "$domain" "$key" "$type" "$value"
  done <"$table"
done

dock_autohide=false
if module_setting_bool macos-defaults dock_autohide true; then dock_autohide=true; fi
check com.apple.dock autohide bool "$dock_autohide"

tilesize=$(module_setting macos-defaults dock_tilesize 48)
if [[ $tilesize =~ ^[0-9]+$ ]] && ((10#$tilesize > 0)); then
  check com.apple.dock tilesize int "$((10#$tilesize))"
else
  tilesize=''
  warn defaults 'dock_tilesize is not a positive number, so the Dock size was not checked -- fix it with: dot config'
fi

screenshot_dir=$(module_setting macos-defaults screenshot_dir 'Pictures/Screenshots')
if [[ $screenshot_dir == '~' ]]; then screenshot_dir=$HOME; fi
screenshot_dir=${screenshot_dir/#\~\//$HOME/}
[[ $screenshot_dir == /* ]] || screenshot_dir="$HOME/$screenshot_dir"
check com.apple.screencapture location string "$screenshot_dir"

if ((${#drift[@]} == 0)); then
  if [[ -n $tilesize ]]; then ok defaults 'every managed key matches'; fi
else
  for row in "${drift[@]}"; do
    warn defaults "$row"
  done
  dim 'put them back with: dot apply'
fi

moved=0 unread=0
while IFS=$'\t' read -r bundle ext target app _; do
  if [[ -z $bundle || $bundle == '#'* ]]; then continue; fi
  if [[ ! -d $apps_dir/$app.app ]]; then continue; fi
  if ! command -v "$duti" >/dev/null 2>&1; then
    unread=$((unread + 1))
    continue
  fi
  current=$("$duti" -x "${ext#.}" 2>/dev/null | tail -n 1) || current=''
  if [[ ${current,,} == "${bundle,,}" ]]; then
    ok handlers "$ext opens in $app"
  else
    warn handlers "$ext opens in ${current:-nothing}, not $app"
    dim 'put it back with: dot apply'
    moved=$((moved + 1))
  fi
done <"$handlers"
if ((unread)); then
  warn handlers "$(ui_count "$unread" 'file type') cannot be checked -- duti is not installed. Run: dot apply"
fi
if ((moved)); then
  todo 10 wait 'File types' "macOS asked about $(ui_count "$moved" 'file type') -- pick the new app in each dialog"
fi

security=0
if module_setting_bool macos-defaults security_checks true; then security=1; fi

fw=${DOT_SOCKETFILTERFW:-/usr/libexec/ApplicationFirewall/socketfilterfw}

if ((security)); then
  case $(fdesetup status 2>/dev/null) in
    *'FileVault is On'*) ok filevault 'on' ;;
    *'FileVault is Off'*)
      warn filevault 'off -- the disk is readable by anyone holding the machine'
      dim 'System Settings > Privacy & Security > FileVault'
      ;;
    *) warn filevault 'could not be read -- fdesetup did not answer' ;;
  esac

  if [[ -x $fw ]]; then
    case $("$fw" --getglobalstate 2>/dev/null) in
      *'State = 1'* | *'State = 2'*) ok firewall 'on' ;;
      *'State = 0'*)
        warn firewall 'off -- every listening port on this Mac is reachable'
        dim "turn it on: sudo $fw --setglobalstate on"
        todo 70 run Firewall 'turn it on; asks for your Mac password' "sudo $fw --setglobalstate on"
        ;;
      *) warn firewall 'could not be read -- socketfilterfw did not answer' ;;
    esac
  else
    warn firewall "cannot be checked -- $fw is not there"
  fi
fi

su=${DOT_SOFTWAREUPDATE_PREFS:-/Library/Preferences/com.apple.SoftwareUpdate}
commerce=${DOT_COMMERCE_PREFS:-/Library/Preferences/com.apple.commerce}

unset_='<unset>' unreadable='<unreadable>'
# `defaults read` fails both for a key never written (its shipped default) and
# for a domain it cannot read; the plist on disk tells the two apart.
pref() {
  local value
  if value=$(defaults read "$1" "$2" 2>/dev/null); then
    printf '%s\n' "$value"
  elif [[ ! -e $3 ]] || defaults read "$1" >/dev/null 2>&1; then
    printf '%s\n' "$unset_"
  else
    printf '%s\n' "$unreadable"
  fi
}

flag() { pref "$1" "$2" "$1.plist"; }

if ((security)); then
  su_off=() su_unknown=()
  report() {
    case $2 in
      0) su_off+=("$1") ;;
      "$unreadable") su_unknown+=("$1") ;;
      *) ;;
    esac
  }
  report 'checks for updates' "$(flag "$su" AutomaticCheckEnabled)"
  report 'downloads them' "$(flag "$su" AutomaticDownload)"
  report 'installs security responses' "$(flag "$su" CriticalUpdateInstall)"
  report 'installs XProtect and system data' "$(flag "$su" ConfigDataInstall)"
  report 'updates App Store apps' "$(flag "$commerce" AutoUpdate)"

  if ((${#su_off[@]} == 0 && ${#su_unknown[@]} == 0)); then
    ok updates 'checked, downloaded and security-patched automatically'
  else
    for what in "${su_off[@]}"; do
      warn updates "macOS no longer $what"
    done
    for what in "${su_unknown[@]}"; do
      warn updates "could not be read -- whether macOS $what"
    done
    if ((${#su_off[@]})); then
      dim 'System Settings > General > Software Update > the (i) beside Automatic Updates'
    fi
  fi

  macos_auto=$(flag "$su" AutomaticallyInstallMacOSUpdates)
  if [[ $macos_auto == "$unreadable" ]]; then
    warn updates 'could not be read -- whether macOS installs new versions on its own'
  elif module_setting_bool macos-defaults macos_auto_update true; then
    case $macos_auto in
      0)
        warn updates 'macOS updates are not installed automatically, and macos_auto_update asks for that'
        dim "turn it on: sudo defaults write $su AutomaticallyInstallMacOSUpdates -bool true"
        ;;
      *) ok updates 'macOS updates install automatically' ;;
    esac
  elif [[ $macos_auto == 0 ]]; then
    ok updates 'a new macOS version waits for you'
  else
    warn updates 'macOS installs new versions on its own -- including major ones'
    dim "turn it off: sudo defaults write $su AutomaticallyInstallMacOSUpdates -bool false"
    dim 'the five switches above stay on; only the version bump becomes yours'
  fi
fi

safari=com.apple.Safari
want_browser=$(module_setting macos-defaults browser "$safari")
if [[ -n $want_browser ]]; then
  ls_domain=com.apple.LaunchServices/com.apple.launchservices.secure
  handlers=$(pref "$ls_domain" LSHandlers \
    "$HOME/Library/Preferences/$ls_domain.plist")
  if [[ $handlers == "$unreadable" ]]; then
    warn browser 'could not be read -- LaunchServices did not answer'
  else
    if [[ $handlers == "$unset_" ]]; then handlers=''; fi
    # `role` resets at each array element, or an entry without LSHandlerRoleAll
    # inherits the previous entry's handler.
    if ! have_browser=$(printf '%s\n' "$handlers" |
      awk '/^[[:space:]]*\{[[:space:]]*$/{ role = "" }
           /LSHandlerRoleAll = /{ r = $0; sub(/.*= "?/, "", r); sub(/"?;$/, "", r); if (r != "-") role = r }
           /LSHandlerURLScheme = https/{ print role; exit }'); then
      warn browser 'could not be read -- the LaunchServices dump did not parse'
    # LaunchServices stores the bundle id lowercased: com.apple.safari, not com.apple.Safari.
    elif opens=${have_browser:-$safari} && [[ ${opens,,} == "${want_browser,,}" ]]; then
      ok browser "$want_browser opens https links"
    elif [[ -z $have_browser ]]; then
      warn browser "https links still open in Safari, not $want_browser"
      dim "open $want_browser and accept its offer to become the default"
    else
      warn browser "https links open in $have_browser, and browser asks for $want_browser"
      dim 'System Settings > Desktop & Dock > Default web browser'
    fi
  fi
fi
