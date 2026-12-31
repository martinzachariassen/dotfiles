#!/usr/bin/env bats

load helper

setup() {
  setup_sandbox

  BIN="$DOT_TMP/bin"
  CALLS="$DOT_TMP/defaults-calls"
  TSV="$DOT_ROOT/modules/macos-defaults/data/defaults.tsv"
  LOCALE="$DOT_ROOT/modules/macos-defaults/data/locale.tsv"
  mkdir -p "$BIN"
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >>"%s"\n' "$CALLS" >"$BIN/defaults"
  printf '#!/usr/bin/env bash\nexit 0\n' >"$BIN/killall"
  chmod +x "$BIN/defaults" "$BIN/killall"

  FW="$DOT_TMP/socketfilterfw"
  APPS="$DOT_TMP/Applications"
  DUTI_STATE="$DOT_TMP/duti-state"
  mkdir -p "$APPS"
  printf '#!/usr/bin/env bash\nif [[ $1 == -x ]]; then cat "%s" 2>/dev/null || exit 1\nelse printf "%%s\\n" "$*" >>"%s"; fi\n' "$DUTI_STATE" "$DOT_TMP/duti-calls" >"$BIN/duti"
  chmod +x "$BIN/duti"

  SU_DOMAIN="$DOT_TMP/SoftwareUpdate"
  COMMERCE_DOMAIN="$DOT_TMP/commerce"
  with_filevault 'FileVault is On.'
  with_firewall 'Firewall is enabled. (State = 1)'
}

with_filevault() {
  printf '%s\n' "$1" >"$DOT_TMP/filevault-answer"
  printf '#!/usr/bin/env bash\ncat "%s"\n' "$DOT_TMP/filevault-answer" >"$BIN/fdesetup"
  chmod +x "$BIN/fdesetup"
}

with_firewall() {
  printf '%s\n' "$1" >"$DOT_TMP/firewall-answer"
  printf '#!/usr/bin/env bash\ncat "%s"\n' "$DOT_TMP/firewall-answer" >"$FW"
  chmod +x "$FW"
}

with_settings() {
  printf 'schema = 1\n\n[modules]\nenabled = ["macos-defaults"]\n\n[settings.macos-defaults]\n%s\n' \
    "$1" >"$DOT_CONFIG"
}

apply() {
  run env PATH="$BIN:$PATH" DOT_ROOT="$DOT_ROOT" HOME="$HOME" \
    DOT_CONFIG="$DOT_CONFIG" DOT_STATE="$DOT_STATE" DOT_DRY_RUN="${1:-0}" \
    DOT_APPS_DIR="$APPS" "$BASH" "$DOT_ROOT/modules/macos-defaults/apply.sh"
}

doctor() {
  run env PATH="$BIN:$PATH" DOT_ROOT="$DOT_ROOT" HOME="$HOME" \
    DOT_CONFIG="$DOT_CONFIG" DOT_STATE="$DOT_STATE" DOT_DRY_RUN=0 \
    DOT_SOCKETFILTERFW="$FW" DOT_APPS_DIR="$APPS" \
    DOT_SOFTWAREUPDATE_PREFS="$SU_DOMAIN" DOT_COMMERCE_PREFS="$COMMERCE_DOMAIN" \
    "$BASH" "$DOT_ROOT/modules/macos-defaults/doctor.sh"
}

remove() {
  run env PATH="$BIN:$PATH" DOT_ROOT="$DOT_ROOT" HOME="$HOME" \
    DOT_CONFIG="$DOT_CONFIG" DOT_STATE="$DOT_STATE" DOT_DRY_RUN="${1:-0}" \
    "$BASH" "$DOT_ROOT/modules/macos-defaults/remove.sh"
}

rows() { grep -hv '^[[:space:]]*\(#\|$\)' "$TSV" "$LOCALE"; }

# Prints each row of a table that does not split into exactly five tab-separated fields.
misshapen() { awk -F'\t' '!/^[[:space:]]*(#|$)/ && NF != 5 { print FILENAME ":" FNR ": " $0 }' "$@"; }

with_store() {
  export DEFAULTS_STORE="$DOT_TMP/defaults-store"
  export DEFAULTS_DIR="$DOT_TMP/defaults-answers"
  : >"$DEFAULTS_STORE"
  mkdir -p "$DEFAULTS_DIR"
  # Not env bash: env costs about 3 ms a call, and a test makes about 140.
  cat >"$BIN/defaults" <<'STUB'
#!/bin/bash
key_file() {
  local k="$1 $2"
  printf -v f '%s/%s' "$DEFAULTS_DIR" "${k//[^[:alnum:]]/_}"
}
lookup() {
  local k v found=1
  while IFS=$'\t' read -r k v; do
    if [[ $1 == domain && $k == "$2 "* ]] || [[ $1 == key && $k == "$2" && -n $v ]]; then
      found=0 last=$v
    fi
  done <"$DEFAULTS_STORE"
  return $found
}
case $1 in
  write)
    value=$5
    case "$4:$5" in
      -bool:true) value=1 ;;
      -bool:false) value=0 ;;
    esac
    printf '%s %s\t%s\n' "$2" "$3" "$value" >>"$DEFAULTS_STORE"
    ;;
  read)
    key_file "$2" "$3"
    if [[ -f $f ]]; then cat "$f"; exit 0; fi
    # A read with no key is a read of the whole DOMAIN, which doctor.sh makes
    # to tell "this key was never written" from "this domain did not answer".
    # It succeeds when the store knows the domain at all, in either shape.
    if [[ -z $3 ]]; then
      p=${2//[^[:alnum:]]/_}
      compgen -G "$DEFAULTS_DIR/${p}_*" >/dev/null && exit 0
      lookup domain "$2"
      exit
    fi
    lookup key "$2 $3" || exit 1
    printf '%s\n' "$last"
    ;;
esac
STUB
  chmod +x "$BIN/defaults"

  with_updates AutomaticCheckEnabled 1
  with_updates AutomaticDownload 1
  with_updates CriticalUpdateInstall 1
  with_updates ConfigDataInstall 1
  with_updates_domain "$COMMERCE_DOMAIN" AutoUpdate 1
  with_updates AutomaticallyInstallMacOSUpdates 1
}

with_updates() {
  with_updates_domain "$SU_DOMAIN" "$1" "$2"
}

with_updates_domain() {
  printf '%s %s\t%s\n' "$1" "$2" "$3" >>"$DEFAULTS_STORE"
}

without_updates() {
  grep -v "^$SU_DOMAIN $1	" \
    "$DEFAULTS_STORE" >"$DEFAULTS_STORE.new" || true
  mv "$DEFAULTS_STORE.new" "$DEFAULTS_STORE"
}

unreadable_domain() {
  grep -v "^$1 " "$DEFAULTS_STORE" >"$DEFAULTS_STORE.new" || true
  mv "$DEFAULTS_STORE.new" "$DEFAULTS_STORE"
  : >"$1.plist"
}

with_browser() {
  local f
  f="$DEFAULTS_DIR/$(printf '%s %s' com.apple.LaunchServices/com.apple.launchservices.secure LSHandlers | tr -c '[:alnum:]' '_')"
  cat >"$f" <<EOF
(
        {
        LSHandlerPreferredVersions =         {
            LSHandlerRoleAll = "-";
        };
        LSHandlerRoleAll = "$1";
        LSHandlerURLScheme = https;
    }
)
EOF
}

with_browser_after() {
  local f
  f="$DEFAULTS_DIR/$(printf '%s %s' com.apple.LaunchServices/com.apple.launchservices.secure LSHandlers | tr -c '[:alnum:]' '_')"
  cat >"$f" <<EOF
(
        {
        LSHandlerContentType = "public.html";
        LSHandlerRoleAll = "$1";
    },
        {
        LSHandlerRoleViewer = "com.apple.Safari";
        LSHandlerURLScheme = https;
    }
)
EOF
}

with_no_browser() {
  rm -f "$DEFAULTS_DIR/$(printf '%s %s' com.apple.LaunchServices/com.apple.launchservices.secure LSHandlers | tr -c '[:alnum:]' '_')"
}

wrote() { grep -qF "$1" "$CALLS"; }

@test "tilesize: a number is passed through" {
  with_settings 'dock_tilesize = 64'
  apply
  [ "$status" -eq 0 ]
  wrote 'com.apple.dock tilesize -int 64'
}

@test "tilesize: garbage is refused instead of silently becoming 0" {
  with_settings 'dock_tilesize = "big"'
  apply
  [ "$status" -ne 0 ]
  [[ $output == *"dock_tilesize"* ]]
  run grep -c 'tilesize' "$CALLS"
  [ "$output" = "0" ]
}

@test "tilesize: a refused field is not followed by a claim that all was written" {
  with_settings 'dock_tilesize = "big"'
  apply
  [ "$status" -ne 0 ]
  [[ $output != *written* ]]
}

@test "tilesize: a leading zero is written as the number defaults reads back" {
  with_settings 'dock_tilesize = "010"'
  apply
  [ "$status" -eq 0 ]
  wrote 'com.apple.dock tilesize -int 10'
  ! wrote 'tilesize -int 010'
}

@test "tilesize: a leading zero with an 8 or 9 in it is decimal, not a bash error" {
  with_settings 'dock_tilesize = "048"'
  apply
  [ "$status" -eq 0 ]
  [[ $output != *"value too great"* ]]
  wrote 'com.apple.dock tilesize -int 48'
}

@test "tilesize: 00 is still 0, and refused" {
  with_settings 'dock_tilesize = "00"'
  apply
  [ "$status" -eq 1 ]
  ! wrote 'tilesize'
}

@test "tilesize: 0 is refused as well" {
  with_settings 'dock_tilesize = 0'
  apply
  [ "$status" -ne 0 ]
  [[ $output == *"dock_tilesize"* ]]
}

@test "tilesize: one bad field does not cost you the rest of the module" {
  with_settings 'dock_tilesize = "big"'
  apply
  [ "$status" -ne 0 ]
  wrote 'com.apple.finder ShowPathbar -bool true'
  wrote 'NSGlobalDomain KeyRepeat -int 2'
}

@test "screenshots: a relative path is taken from \$HOME" {
  with_settings 'screenshot_dir = "Pictures/Shots"'
  apply
  [ "$status" -eq 0 ]
  wrote "com.apple.screencapture location -string $HOME/Pictures/Shots"
  [ -d "$HOME/Pictures/Shots" ]
}

@test "screenshots: an absolute path is used as given, not nested under \$HOME" {
  with_settings "screenshot_dir = \"$DOT_TMP/shots\""
  apply
  [ "$status" -eq 0 ]
  wrote "com.apple.screencapture location -string $DOT_TMP/shots"
  [ ! -d "$HOME$DOT_TMP" ]
}

@test "screenshots: a leading ~ is expanded, not taken literally" {
  with_settings 'screenshot_dir = "~/Shots"'
  apply
  [ "$status" -eq 0 ]
  wrote "com.apple.screencapture location -string $HOME/Shots"
  [ ! -e "$HOME/~" ]
}

@test "screenshots: a bare ~ is home, not a folder named ~" {
  with_settings 'screenshot_dir = "~"'
  apply
  [ "$status" -eq 0 ]
  wrote "com.apple.screencapture location -string $HOME"
  [ ! -e "$HOME/~" ]
}

@test "screenshots: a missing folder is announced, made, and a dry run only announces" {
  with_settings 'screenshot_dir = "Pictures/Shots"'
  apply 1
  [ "$status" -eq 0 ]
  says mkdir '~/Pictures/Shots'
  [ ! -e "$HOME/Pictures/Shots" ]

  apply
  says mkdir '~/Pictures/Shots'
  [ -d "$HOME/Pictures/Shots" ]
}

@test "screenshots: a folder that is already there is not announced" {
  with_settings 'screenshot_dir = "Pictures/Shots"'
  mkdir -p "$HOME/Pictures/Shots"
  apply
  [ "$status" -eq 0 ]
  [[ $output != *mkdir* ]]
}

@test "screenshots: the default lands in Pictures/Screenshots" {
  with_settings '# nothing set'
  apply
  [ "$status" -eq 0 ]
  wrote "com.apple.screencapture location -string $HOME/Pictures/Screenshots"
}

@test "apply: the logout note is a note, and both runs close on it" {
  with_settings '# nothing set'
  apply 1
  [ "$status" -eq 0 ]
  [[ $output == *"log out and back in"* ]]

  apply
  [ "$status" -eq 0 ]
  [[ $output == *"log out and back in"* ]]
  [ "$(grep -c 'log out and back in' "$DOT_ROOT/modules/macos-defaults/apply.sh")" -eq 1 ]
}

@test "apply: a real run says what it did, in the same column as everything else" {
  with_settings 'dock_tilesize = 64'

  apply
  [ "$status" -eq 0 ]
  says defaults 'written'
  [ -f "$CALLS" ]
}

@test "dry run: describes the writes and makes none" {
  with_settings 'dock_tilesize = 64'
  local before
  before=$(home_snapshot)

  apply 1
  [ "$status" -eq 0 ]
  [[ $output =~ write\ [0-9]+\ keys\ across ]]
  says restart 'Dock Finder SystemUIServer WindowManager'
  ! grep -q '^write' "$CALLS"
  [ "$(home_snapshot)" = "$before" ]
}

@test "table: every row reaches defaults write, with its own type" {
  with_settings '# nothing set'
  apply
  [ "$status" -eq 0 ]

  local domain key type value
  while IFS=$'\t' read -r domain key type value _; do
    wrote "$domain $key -$type $value" || {
      echo "not written: $domain $key -$type $value"
      return 1
    }
  done < <(rows)
}

@test "table: every row of every table has five tab-separated columns" {
  local bad
  bad=$(misshapen "$TSV" "$LOCALE" "$DOT_ROOT/modules/macos-defaults/data/handlers.tsv")
  [ -z "$bad" ] || {
    echo "$bad"
    return 1
  }
}

@test "table: the column check catches a row typed with spaces" {
  printf 'com.microsoft.VSCode .md net.daringfireball.markdown Visual Studio Code why\n' >"$DOT_TMP/spaced.tsv"
  [ -n "$(misshapen "$DOT_TMP/spaced.tsv")" ]
}

@test "table: the locale rows are only in locale.tsv, so remove.sh can tell them apart" {
  local key
  while IFS=$'\t' read -r _ key _ _ _; do
    ! grep -qF "	$key	" "$TSV" || {
      echo "$key is in both tables"
      return 1
    }
  done < <(grep -v '^[[:space:]]*\(#\|$\)' "$LOCALE")
  [ -n "$(grep -c . "$LOCALE")" ]
}

@test "table: the type column is one defaults understands" {
  local type bad=()
  while IFS=$'\t' read -r _ _ type _ _; do
    case $type in
      bool | int | float | string) ;;
      *) bad+=("$type") ;;
    esac
  done < <(rows)
  [ ${#bad[@]} -eq 0 ] || {
    printf 'unknown defaults type: %s\n' "${bad[@]}"
    return 1
  }
}

@test "table: a float has no more digits than defaults reads back" {
  local key type value digits bad=()
  while IFS=$'\t' read -r _ key type value _; do
    if [[ $type != float ]]; then continue; fi
    digits=${value//[^0-9]/}
    digits=${digits#"${digits%%[!0]*}"}
    if ((${#digits} > 7)); then bad+=("$key $value"); fi
  done < <(rows)
  [ ${#bad[@]} -eq 0 ] || {
    printf 'never compares equal: %s\n' "${bad[@]}"
    return 1
  }
}

@test "apply: a key repeat change alone still closes on the logout note" {
  with_store
  with_settings '# nothing set'
  apply
  printf 'com.apple.Accessibility KeyRepeatDelay\t0.5\n' >>"$DEFAULTS_STORE"

  apply
  [ "$status" -eq 0 ]
  [[ $output == *"KeyRepeatDelay"* ]]
  [[ $output == *"log out and back in"* ]]
}

@test "doctor: a machine apply.sh just wrote to has no drift" {
  with_store
  with_settings 'dock_tilesize = 64'
  apply
  doctor
  [ "$status" -eq 0 ]
  [[ $output == *"every managed key matches"* ]]
}

@test "doctor: a Dock size or screenshot folder that changed is named" {
  with_store
  with_settings $'dock_tilesize = "064"\nscreenshot_dir = "~/Shots"'
  apply
  doctor
  [[ $output == *"every managed key matches"* ]]

  printf 'com.apple.dock tilesize\t30\n' >>"$DEFAULTS_STORE"
  printf 'com.apple.screencapture location\t/elsewhere\n' >>"$DEFAULTS_STORE"
  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"com.apple.dock tilesize is 30, expected 64"* ]]
  [[ $output == *"com.apple.screencapture location is /elsewhere, expected $HOME/Shots"* ]]
}

@test "doctor: a Dock size that is no number is named, and nothing is called a match" {
  with_store
  with_settings 'dock_tilesize = "big"'
  apply
  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"dock_tilesize is not a positive number"* ]]
  [[ $output != *"every managed key matches"* ]]
}

@test "doctor: a reverted key is named, including one no sample would cover" {
  with_store
  with_settings '# nothing set'
  apply
  printf 'NSGlobalDomain KeyRepeat\t99\n' >>"$DEFAULTS_STORE"

  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"NSGlobalDomain KeyRepeat is 99, expected 2"* ]]
}

@test "doctor: a key nothing ever wrote reads as unset, not as a match" {
  with_store
  with_settings '# nothing set'
  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"<unset>"* ]]
}

@test "doctor: dock_autohide is compared as the setting asks, not as written" {
  with_store
  with_settings 'dock_autohide = false'
  apply
  doctor
  [ "$status" -eq 0 ]
}

@test "doctor: writes nothing, not even a preferences file" {
  with_store
  with_settings '# nothing set'
  local before
  before=$(home_snapshot)
  doctor
  [ "$(home_snapshot)" = "$before" ]
}

@test "remove: warns about exactly the domains the table names" {
  with_store
  with_settings '# nothing set'
  apply
  remove
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  local want listed
  want=$(rows | cut -f1 | sort -u | wc -l | tr -d ' ')
  listed=$(grep -cE '^[[:space:]]+[^[:space:]]+$' <<<"$output" || true)
  [ "$listed" -eq "$want" ]

  local domain
  while IFS= read -r domain; do
    [[ $output == *"$domain"* ]] || {
      echo "remove.sh never named $domain"
      return 1
    }
  done < <(rows | cut -f1 | sort -u)
}

@test "remove: says nothing on a machine that never ran this module" {
  with_store
  with_settings '# nothing set'
  remove
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "remove: says nothing on a Mac whose owner only turned on tap to click" {
  with_store
  with_settings '# nothing set'
  with_updates_domain com.apple.AppleMultitouchTrackpad Clicking 1
  remove
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "remove: says nothing on a Mac whose region already wrote the units" {
  with_store
  with_settings '# nothing set'
  with_updates_domain NSGlobalDomain AppleMetricUnits 1
  with_updates_domain NSGlobalDomain AppleMeasurementUnits Centimeters
  with_updates_domain NSGlobalDomain AppleTemperatureUnit Celsius
  with_updates_domain NSGlobalDomain AppleICUForce24HourTime 1
  remove
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "remove: still names the locale domain once the module has run" {
  with_store
  with_settings '# nothing set'
  apply
  remove
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *NSGlobalDomain* ]]
}

@test "remove: changes nothing under a dry run" {
  local before
  before=$(home_snapshot)
  remove 1
  [ "$(home_snapshot)" = "$before" ]
}

@test "remove: an unreadable table is refused, never warned about emptily" {
  mkdir -p "$DOT_TMP/nodata"
  cp "$DOT_ROOT/modules/macos-defaults/remove.sh" "$DOT_TMP/nodata/"

  run env PATH="$BIN:$PATH" DOT_ROOT="$DOT_ROOT" HOME="$HOME" \
    DOT_CONFIG="$DOT_CONFIG" DOT_STATE="$DOT_STATE" DOT_DRY_RUN=0 \
    DOT_MODULE=macos-defaults DOT_MODULE_DIR="$DOT_TMP/nodata" \
    "$BASH" "$DOT_TMP/nodata/remove.sh"

  [ "$status" -ne 0 ]
  [ "$status" -ne "$DOT_STATUS_WARN" ]
  [[ $output == *"cannot read"* ]]
  [[ $output != *"cannot be put back"* ]]
}

@test "system: FileVault on is one green line" {
  with_settings '# nothing set'
  with_store
  apply
  doctor
  [ "$status" -eq 0 ]
  says filevault 'on'
}

@test "system: FileVault off is a warning that says what is at stake" {
  with_settings '# nothing set'
  with_store
  apply
  with_filevault 'FileVault is Off.'
  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"FileVault"* ]] || [[ $output == *"filevault"* ]]
  [[ $output == *"Privacy & Security"* ]]
}

@test "system: an fdesetup that answers nothing is never read as healthy" {
  with_settings '# nothing set'
  with_store
  apply
  with_filevault ''
  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"could not be read"* ]]
}

@test "system: the firewall blocking everything still counts as on" {
  with_settings '# nothing set'
  with_store
  apply
  with_firewall 'Firewall is enabled. (State = 2)'
  doctor
  [ "$status" -eq 0 ]
  says firewall 'on'
}

@test "system: the firewall off names the command that turns it on" {
  with_settings '# nothing set'
  with_store
  apply
  with_firewall 'Firewall is disabled. (State = 0)'
  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"--setglobalstate on"* ]]
}

@test "system: security_checks = false says nothing of FileVault, the firewall or updates" {
  with_settings 'security_checks = false'
  with_store
  apply
  with_filevault 'FileVault is Off.'
  with_firewall 'Firewall is disabled. (State = 0)'
  without_updates AutomaticCheckEnabled
  with_updates AutomaticCheckEnabled 0
  with_updates AutomaticallyInstallMacOSUpdates 1
  doctor
  [ "$status" -eq 0 ]
  [[ $output != *filevault* ]]
  [[ $output != *firewall* ]]
  [[ $output != *updates* ]]
}

@test "system: with security_checks unset, FileVault is still checked" {
  with_settings '# nothing set'
  with_store
  apply
  with_filevault 'FileVault is Off.'
  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *filevault* ]]
}

@test "system: no socketfilterfw at all says so, rather than nothing" {
  with_settings '# nothing set'
  with_store
  apply
  rm -f "$FW"
  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"cannot be checked"* ]]
}

@test "system: none of the two is in the table apply.sh writes" {
  ! grep -qiE 'filevault|socketfilterfw|com\.apple\.alf' "$TSV"
}

@test "updates: every switch on is one green line" {
  with_settings '# nothing set'
  with_store
  apply
  doctor
  [ "$status" -eq 0 ]
  says updates 'checked, downloaded and security-patched automatically'
}

@test "updates: a switch turned off is named, one line each" {
  with_settings '# nothing set'
  with_store
  with_updates CriticalUpdateInstall 0
  apply
  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"security responses"* ]]
  [[ $output == *"Software Update"* ]]
}

@test "updates: a key macOS never wrote is not read as off" {
  with_settings '# nothing set'
  with_store
  : >"$DEFAULTS_STORE"
  with_updates AutomaticallyInstallMacOSUpdates 1
  apply
  doctor
  [ "$status" -eq 0 ]
  says updates 'checked, downloaded and security-patched automatically'
}

@test "updates: an unwritten version-bump key is the fresh Mac, not a quiet one" {
  with_settings 'macos_auto_update = false'
  with_store
  without_updates AutomaticallyInstallMacOSUpdates
  apply
  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"including major ones"* ]]
  says updates 'checked, downloaded and security-patched automatically'
}

@test "updates: by default, a Mac that never wrote the version-bump key is green" {
  with_settings '# nothing set'
  with_store
  without_updates AutomaticallyInstallMacOSUpdates
  apply
  doctor
  [ "$status" -eq 0 ]
  says updates 'macOS updates install automatically'
}

@test "updates: macOS installing its own versions is a warning with macos_auto_update = false" {
  with_settings 'macos_auto_update = false'
  with_store
  with_updates AutomaticallyInstallMacOSUpdates 1
  apply
  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"including major ones"* ]]
  [[ $output == *"AutomaticallyInstallMacOSUpdates -bool false"* ]]
}

@test "updates: turning the version bump off leaves the other five alone" {
  with_settings 'macos_auto_update = false'
  with_store
  with_updates AutomaticallyInstallMacOSUpdates 1
  apply
  doctor
  says updates 'checked, downloaded and security-patched automatically'
}

@test "updates: by default, a version bump that waits for you is a warning naming the fix" {
  with_settings '# nothing set'
  with_store
  with_updates AutomaticallyInstallMacOSUpdates 0
  apply
  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"macos_auto_update"* ]]
  [[ $output == *"AutomaticallyInstallMacOSUpdates -bool true"* ]]
}

@test "updates: macos_auto_update = false is green when the version bump waits" {
  with_settings 'macos_auto_update = false'
  with_store
  with_updates AutomaticallyInstallMacOSUpdates 0
  apply
  doctor
  [ "$status" -eq 0 ]
  says updates 'a new macOS version waits for you'
}

@test "updates: a domain that does not answer warns instead of passing" {
  with_settings '# nothing set'
  with_store
  unreadable_domain "$SU_DOMAIN"
  apply
  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"could not be read"* ]]
  [[ $output != *"security-patched automatically"* ]]
}

@test "updates: one unreadable domain does not speak for the other" {
  with_settings '# nothing set'
  with_store
  unreadable_domain "$COMMERCE_DOMAIN"
  apply
  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"could not be read"* ]]
  [[ $output == *"App Store apps"* ]]
}

@test "updates: an unreadable version-bump key is not read as on, or as off" {
  with_settings '# nothing set'
  with_store
  unreadable_domain "$SU_DOMAIN"
  apply
  doctor
  [[ $output == *"could not be read -- whether macOS installs new versions"* ]]
  [[ $output != *"including major ones"* ]]
  [[ $output != *"waits for you"* ]]
}

@test "updates: a domain that answers with no key at all is still the default" {
  with_settings '# nothing set'
  with_store
  without_updates AutomaticCheckEnabled
  apply
  doctor
  [ "$status" -eq 0 ]
  says updates 'checked, downloaded and security-patched automatically'
}

@test "updates: macos_auto_update = true is green when macOS does install them" {
  with_settings 'macos_auto_update = true'
  with_store
  with_updates AutomaticallyInstallMacOSUpdates 1
  apply
  doctor
  [ "$status" -eq 0 ]
  says updates 'macOS updates install automatically'
}

@test "browser: by default, a fresh Mac with no handler list is Safari, and green" {
  with_settings '# nothing set'
  with_store
  with_no_browser
  apply
  doctor
  [ "$status" -eq 0 ]
  says browser 'com.apple.Safari opens https links'
}

@test "browser: Safari as LaunchServices spells it, lowercased, passes" {
  with_settings '# nothing set'
  with_store
  with_browser com.apple.safari
  apply
  doctor
  [ "$status" -eq 0 ]
  says browser 'com.apple.Safari opens https links'
}

@test "browser: by default, Chrome holding https links is named, with where to change it" {
  with_settings '# nothing set'
  with_store
  with_browser com.google.chrome
  apply
  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"com.google.chrome"* ]]
  [[ $output == *"com.apple.Safari"* ]]
  [[ $output == *"Default web browser"* ]]
}

@test "browser: the browser the setting names passes" {
  with_settings 'browser = "com.google.chrome"'
  with_store
  with_browser com.google.chrome
  apply
  doctor
  [ "$status" -eq 0 ]
  says browser 'com.google.chrome opens https links'
}

@test "browser: a Mac nobody answered the sheet on still opens Safari" {
  with_settings 'browser = "com.google.chrome"'
  with_store
  with_no_browser
  apply
  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"still open in Safari"* ]]
}

@test "browser: a different browser is named, not just called wrong" {
  with_settings 'browser = "com.google.chrome"'
  with_store
  with_browser com.brave.browser
  apply
  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"com.brave.browser"* ]]
  [[ $output == *"com.google.chrome"* ]]
}

@test "browser: the placeholder inside LSHandlerPreferredVersions is skipped" {
  with_settings '# nothing set'
  with_store
  with_browser com.brave.browser
  apply
  doctor
  [[ $output != *'"-"'* ]]
  [[ $output != *'browser - '* ]]
  [[ $output == *"com.brave.browser"* ]]
}

@test "browser: a role from an earlier entry is not the https answer" {
  with_settings 'browser = "com.google.chrome"'
  with_store
  with_browser_after com.google.chrome
  apply
  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"still open in Safari"* ]]
}

@test "browser: a LaunchServices database that does not answer says so" {
  with_settings '# nothing set'
  with_store
  with_no_browser
  mkdir -p "$HOME/Library/Preferences/com.apple.LaunchServices"
  : >"$HOME/Library/Preferences/com.apple.LaunchServices/com.apple.launchservices.secure.plist"
  apply
  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"could not be read"* ]]
  [[ $output != *"opens https links"* ]]
}

@test "browser: a Mac with no handler list at all is the fresh one, not a mute one" {
  with_settings 'browser = "com.google.chrome"'
  with_store
  with_no_browser
  apply
  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"still open in Safari"* ]]
  [[ $output != *"could not be read"* ]]
}

@test "browser: an empty setting says nothing at all" {
  with_settings 'browser = ""'
  with_store
  with_no_browser
  apply
  doctor
  [ "$status" -eq 0 ]
  [[ $output != *"browser"* ]]
}

@test "apply: a Mac that already matches writes nothing and restarts nothing" {
  with_store
  with_settings '# nothing set'
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >>"%s"\n' "$DOT_TMP/killed" >"$BIN/killall"
  chmod +x "$BIN/killall"
  apply
  [ "$status" -eq 0 ]
  local writes
  writes=$(wc -l <"$DEFAULTS_STORE")
  rm -f "$DOT_TMP/killed"

  apply
  [ "$status" -eq 0 ]
  [[ $output =~ [0-9]+\ keys\ already\ set ]]
  [ "$(wc -l <"$DEFAULTS_STORE")" -eq "$writes" ]
  [ ! -e "$DOT_TMP/killed" ]
  [[ $output != *"log out"* ]]
}

@test "apply: one drifted Dock key restarts the Dock and nothing else" {
  with_store
  with_settings '# nothing set'
  apply
  printf 'com.apple.dock show-recents\t1\n' >>"$DEFAULTS_STORE"
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >>"%s"\n' "$DOT_TMP/killed" >"$BIN/killall"
  chmod +x "$BIN/killall"

  apply
  [ "$status" -eq 0 ]
  says defaults 'write show-recents'
  [ "$(cat "$DOT_TMP/killed")" = "Dock" ]
}

with_vscode() { mkdir -p "$APPS/Visual Studio Code.app"; }
md_opens_in() { printf 'Some App\n/Applications/Some.app\n%s\n' "$1" >"$DUTI_STATE"; }

@test "handlers: markdown moves to VS Code when it is installed and something else holds it" {
  with_store
  with_settings '# nothing set'
  with_vscode
  md_opens_in com.apple.TextEdit
  apply
  [ "$status" -eq 0 ]
  says handler '.md opens in Visual Studio Code'
  grep -qxF -- '-s com.microsoft.VSCode net.daringfireball.markdown all' "$DOT_TMP/duti-calls"
}

@test "handlers: nothing is written when VS Code already holds markdown" {
  with_store
  with_settings '# nothing set'
  with_vscode
  md_opens_in com.microsoft.VSCode
  apply
  [ "$status" -eq 0 ]
  [ ! -e "$DOT_TMP/duti-calls" ]
}

@test "handlers: a machine without VS Code is left alone" {
  with_store
  with_settings '# nothing set'
  md_opens_in com.apple.TextEdit
  apply
  [ "$status" -eq 0 ]
  [ ! -e "$DOT_TMP/duti-calls" ]
}

@test "handlers: a dry run announces the move and makes none" {
  with_store
  with_settings '# nothing set'
  with_vscode
  md_opens_in com.apple.TextEdit
  apply 1
  [ "$status" -eq 0 ]
  says handler '.md opens in Visual Studio Code'
  [ ! -e "$DOT_TMP/duti-calls" ]
}

@test "handlers: a duti that refuses is a failure, not a claim of success" {
  with_store
  with_settings '# nothing set'
  with_vscode
  printf '#!/usr/bin/env bash\nexit 1\n' >"$BIN/duti"
  apply
  [ "$status" -ne 0 ]
  [[ $output == *"did not move"* ]]
}

@test "handlers: a type macOS only asked about is said to wait, and is no failure" {
  with_store
  mkdir -p "$APPS/Visual Studio Code.app"
  printf 'Xcode.app\n/Applications/Xcode.app\ncom.apple.dt.Xcode\n' >"$DUTI_STATE"

  apply
  [ "$status" -eq 0 ]
  [[ $output == *"macOS asks about 16 file types"* ]]
}

@test "handlers: a type the app already holds when duti refuses it is no failure" {
  with_store
  mkdir -p "$APPS/Visual Studio Code.app"
  # Held only from the first write on, as when macOS notices a new app.
  printf '#!/bin/bash\nif [[ $1 == -s ]]; then touch "%s"; exit 2; fi\n[[ -e "%s" ]] && echo com.microsoft.VSCode\n' \
    "$DOT_TMP/noticed" "$DOT_TMP/noticed" >"$BIN/duti"

  apply
  [ "$status" -eq 0 ]
  [[ $output != *"did not move"* ]]
  [[ $output != *"macOS asks"* ]]
}

@test "handlers: no row names Xcode" {
  run grep -i 'xcode' "$DOT_ROOT/modules/macos-defaults/data/handlers.tsv"
  [ "$status" -ne 0 ]
}

@test "doctor handlers: markdown in VS Code is green" {
  with_store
  with_vscode
  md_opens_in com.microsoft.VSCode
  doctor
  says handlers '.md opens in Visual Studio Code'
}

@test "doctor handlers: another app holding markdown is named" {
  with_store
  with_vscode
  md_opens_in com.apple.dt.Xcode
  doctor
  [[ $output == *"com.apple.dt.Xcode, not Visual Studio Code"* ]]
}

@test "doctor handlers: a missing duti is a warning, never green" {
  with_store
  with_vscode
  export DOT_DUTI_BIN="$DOT_TMP/no-duti"
  doctor
  [ "$(grep -c 'cannot be checked' <<<"$output")" -eq 1 ]
  [[ $output == *"$(grep -c 'Visual Studio Code' "$DOT_ROOT/modules/macos-defaults/data/handlers.tsv") file types cannot be checked"* ]]
}

@test "apply: a key macOS refuses is a failure, and the rest are still written" {
  with_store
  mv "$BIN/defaults" "$BIN/defaults-real"
  printf '#!/bin/bash\nif [[ $1 == write && $2 == com.apple.Accessibility ]]; then exit 1; fi\nexec "%s" "$@"\n' \
    "$BIN/defaults-real" >"$BIN/defaults"
  chmod +x "$BIN/defaults"
  printf '#!/bin/bash\nprintf "%%s\\n" "$1" >>"%s"\n' "$DOT_TMP/killed" >"$BIN/killall"

  apply
  [ "$status" -eq 1 ]
  [[ $output == *"com.apple.Accessibility "*" could not be written"* ]]
  grep -q '^com.apple.dock tilesize' "$DEFAULTS_STORE"
  grep -qx Dock "$DOT_TMP/killed"
  [[ $output != *"defaults written"* ]]
}

@test "a float macOS rewrote in its last digits is no drift, and a changed one is" {
  with_store
  with_settings '# nothing set'
  apply
  printf 'com.apple.Accessibility KeyRepeatInterval\t0.03333333299999999\n' >>"$DEFAULTS_STORE"
  doctor
  [[ $output != *"KeyRepeatInterval"* ]]
  apply
  [[ $output != *"KeyRepeatInterval"* ]]

  printf 'com.apple.Accessibility KeyRepeatInterval\t0.034\n' >>"$DEFAULTS_STORE"
  doctor
  [[ $output == *"KeyRepeatInterval is 0.034"* ]]
}

@test "steps: the firewall is one to run, and file types are one wait however many moved" {
  export DOT_UI_RECORDS=1
  with_settings '# nothing set'
  with_store
  with_vscode
  md_opens_in com.apple.dt.Xcode
  with_firewall 'Firewall is disabled. (State = 0)'
  doctor
  [[ $(todos) == *"run|Firewall|"*"|sudo $FW --setglobalstate on"* ]]
  [ "$(todos | grep -c 'wait|File types')" -eq 1 ]
}
