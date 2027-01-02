#!/usr/bin/env bats

load helper

setup() {
  setup_sandbox
  DOCTOR="$DOT_ROOT/modules/apps/doctor.sh"
  APPLY="$DOT_ROOT/modules/apps/apply.sh"
  OPEN="$DOT_TMP/open"
  stub_open 0
  TSV="$DOT_ROOT/modules/apps/data/launch.tsv"
  APPS="$DOT_TMP/Applications"
  mkdir -p "$APPS" "$HOME/Library/Preferences"
  DESKTOP="$HOME/Library/Application Support/Claude/claude_desktop_config.json"
  REMOTE="${DESKTOP%/*}/remote-control-state.json"
  WANT="$DOT_ROOT/modules/apps/data/claude-desktop.json"
}

doctor() {
  run env HOME="$HOME" DOT_ROOT="$DOT_ROOT" DOT_APPS_DIR="$APPS" \
    "$BASH" "$DOCTOR"
}

apply() {
  run env HOME="$HOME" DOT_ROOT="$DOT_ROOT" DOT_APPS_DIR="$APPS" DOT_OPEN_BIN="$OPEN" \
    DOT_OPEN_WAIT="${DOT_OPEN_WAIT:-10}" DOT_DRY_RUN="${DOT_DRY_RUN:-0}" "$BASH" "$APPLY"
}

stub_open() {
  cat >"$OPEN" <<STUB
#!/bin/sh
printf '%s\n' "\$*" >>"$DOT_TMP/open-calls"
exit $1
STUB
  chmod +x "$OPEN"
}

rows() { grep -v '^[[:space:]]*\(#\|$\)' "$TSV"; }

installed() { mkdir -p "$APPS/$1.app/Contents"; }

opened() { : >"$HOME/Library/Preferences/$1.plist"; }

first_row() { rows | head -1; }

@test "an app that was never opened is a warning naming what it costs" {
  local app domain
  IFS=$'\t' read -r app _ domain _ < <(first_row)
  installed "$app"

  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"never opened"* ]]
  [[ $output == *"open -a $app"* ]]
}

@test "an app that was opened once is green, and stays green" {
  local app domain
  IFS=$'\t' read -r app _ domain _ < <(first_row)
  installed "$app"
  opened "$domain"

  doctor
  [ "$status" -eq 0 ]
  says "$app" 'opened at least once'
}

@test "an app that is not installed says nothing at all" {
  doctor
  [ "$status" -eq 0 ]
  [[ $output != *"never opened"* ]]
}

@test "every listed app is reported, not a sample" {
  local app
  while IFS=$'\t' read -r app _; do installed "$app"; done < <(rows)

  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]

  while IFS=$'\t' read -r app _; do
    [[ $output == *"$app"* ]] || {
      echo "$app is in the table and not in the output"
      return 1
    }
  done < <(rows)
}

@test "the hook writes nothing" {
  local app before after
  IFS=$'\t' read -r app _ < <(first_row)
  installed "$app"

  before=$(home_snapshot)
  doctor
  after=$(home_snapshot)
  [ "$before" = "$after" ]
}

@test "column 4 finishes the sentence doctor.sh starts" {
  local app lost
  while IFS=$'\t' read -r app _ _ lost; do
    [[ $lost != the\ * && $lost != a\ * && $lost != an\ * ]] || {
      echo "$app: column 4 starts with an article, and \"no $lost\" is the result"
      return 1
    }
  done < <(rows)
}

@test "the table has four columns on every row" {
  local line
  while IFS= read -r line; do
    [ "$(awk -F'\t' '{print NF}' <<<"$line")" -eq 4 ] || {
      echo "not four columns: $line"
      return 1
    }
  done < <(rows)
}

@test "apply opens an app that was never opened, and names the switch it cannot flip" {
  local app
  IFS=$'\t' read -r app _ < <(first_row)
  installed "$app"

  apply
  [ "$status" -eq 0 ]
  [ "$(cat "$DOT_TMP/open-calls")" = "-a $APPS/$app.app" ]
  [[ $output == *"$app"*"launch at login"* ]]
}

@test "apply leaves an app that was opened once alone, in one line" {
  local app domain
  IFS=$'\t' read -r app _ domain _ < <(first_row)
  installed "$app"
  opened "$domain"

  apply
  [ "$status" -eq 0 ]
  [ ! -e "$DOT_TMP/open-calls" ]
  says opened '1 app opened once'
}

@test "apply says nothing and opens nothing when no listed app is installed" {
  apply
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ ! -e "$DOT_TMP/open-calls" ]
}

@test "a dry run of apply announces the open and opens nothing" {
  local app
  IFS=$'\t' read -r app _ < <(first_row)
  installed "$app"

  DOT_DRY_RUN=1 apply
  [ "$status" -eq 0 ]
  [[ $output == *"$app"* ]]
  [ ! -e "$DOT_TMP/open-calls" ]
}

@test "an app that will not open is a warning, and the next app is still tried" {
  local app
  stub_open 1
  while IFS=$'\t' read -r app _; do installed "$app"; done < <(rows)

  apply
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"did not open"* ]]
  [ "$(wc -l <"$DOT_TMP/open-calls")" -eq "$(rows | wc -l)" ]
}

@test "an open that waits for its dialog holds nothing up, and the next app is still tried" {
  local app pid
  printf '#!/bin/sh\necho $$ >>"%s"\nexec tail -f /dev/null\n' "$DOT_TMP/open-pids" >"$OPEN"
  while IFS=$'\t' read -r app _; do installed "$app"; done < <(rows)

  DOT_OPEN_WAIT=1 apply
  while read -r pid; do kill "$pid"; done <"$DOT_TMP/open-pids"
  [ "$status" -eq 0 ]
  [ "$(grep -c 'has not opened it yet' <<<"$output")" -eq "$(rows | wc -l)" ]
  [ "$(wc -l <"$DOT_TMP/open-pids")" -eq "$(rows | wc -l)" ]
}

@test "an app apply opens inherits none of the run's own variables" {
  local app
  IFS=$'\t' read -r app _ < <(first_row)
  installed "$app"
  printf '#!/bin/sh\nenv >"%s"\n' "$DOT_TMP/open-env" >"$OPEN"

  DOT_UI_RECORDS=1 DOT_MODULE=apps apply
  [ -s "$DOT_TMP/open-env" ]
  ! grep -E '^DOT_(ROOT|RUN_ID|DRY_RUN|MODULE|MODULE_DIR|UI_RECORDS|UI_INDENT)=' "$DOT_TMP/open-env"
}

@test "apply writes nothing to \$HOME itself" {
  local app before after
  IFS=$'\t' read -r app _ < <(first_row)
  installed "$app"

  before=$(home_snapshot)
  apply
  after=$(home_snapshot)
  [ "$before" = "$after" ]
}

remove() {
  run env DOT_MODULE_DIR="$DOT_ROOT/modules/apps" DOT_APPS_DIR="$APPS" "$BASH" "$DOT_ROOT/modules/apps/remove.sh"
}

with_claude() {
  installed Claude
  mkdir -p "${DESKTOP%/*}"
  printf '%s\n' "$1" >"$DESKTOP"
  remote_control on
}

remote_control() {
  mkdir -p "${REMOTE%/*}"
  printf '{"version":1,"telemetrySalt":"s3cret","identities":{"org/me":{"serve":"%s"}}}\n' "$1" >"$REMOTE"
}

pgrep_exits() {
  printf '#!/bin/sh\nprintf "%%s\\n" "$*" >"%s"\nexit %s\n' "$DOT_TMP/pgrep-args" "$1" >"$DOT_TMP/pgrep"
  chmod +x "$DOT_TMP/pgrep"
  export DOT_PGREP_BIN="$DOT_TMP/pgrep"
}

enable_apps() { config_generate A a@b.c apps; }

THEIRS='{"mcpServers":{"x":{"env":{"TOKEN":"s3cret"}}},"preferences":{"mine":false}}'

@test "Claude settings: apply joins the file, keeps what is there and prints no value" {
  with_claude "$THEIRS"
  chmod 600 "$DESKTOP"

  apply
  [ "$status" -eq 0 ]
  says write '~/Library/Application Support/Claude/claude_desktop_config.json (keepAwakeEnabled'
  [[ $output != *s3cret* ]]
  [ "$(jq -S . "$DESKTOP")" = "$(jq -S --argjson t "$THEIRS" '$t * .' "$WANT")" ]
  [ "$(stat -f '%Lp' "$DESKTOP")" = 600 ]

  local before
  before=$(stat -f '%m %i' "$DESKTOP")
  apply
  says Claude 'app settings in place'
  [ "$(stat -f '%m %i' "$DESKTOP")" = "$before" ]
  doctor
  [ "$status" -eq 0 ]
}

@test "Claude settings: a missing file is created private" {
  installed Claude
  doctor
  [ "$status" -eq 1 ]
  apply
  [ "$status" -eq 0 ]
  [ "$(jq -S . "$DESKTOP")" = "$(jq -S . "$WANT")" ]
  [ "$(stat -f '%Lp' "$DESKTOP")" = 600 ]
}

@test "Claude settings: nothing is written while the app runs, or when nobody can tell" {
  local code
  with_claude "$THEIRS"
  for code in 0 3; do
    pgrep_exits "$code"
    apply
    [ "$status" -eq "$DOT_STATUS_WARN" ]
    [[ $output == *"settings were not written"* ]]
    [ "$(cat "$DESKTOP")" = "$THEIRS" ]
  done
  # Without -a, pgrep hides the caller's own ancestors, and Claude may be one.
  grep -qx -- '-a -x Claude' "$DOT_TMP/pgrep-args"
}

@test "Claude settings: a running app is not a warning once they are in place" {
  with_claude "$THEIRS"
  apply
  pgrep_exits 0
  apply
  [ "$status" -eq 0 ]
}

@test "Claude settings: a dry run says the same words and writes nothing" {
  local dry
  with_claude "$THEIRS"
  DOT_DRY_RUN=1 apply
  dry=$output
  [ "$(cat "$DESKTOP")" = "$THEIRS" ]
  apply
  [ "$output" = "$dry" ]
}

@test "Claude settings: a file that is no object is refused, and the apps still open" {
  local bad app
  IFS=$'\t' read -r app _ < <(first_row)
  installed "$app"
  for bad in '[]' '{"preferences":[]}' '{"s3cret"' ''; do
    with_claude "$bad"
    apply
    [ "$status" -eq 1 ]
    [[ $output != *s3cret* ]]
    [ "$(cat "$DESKTOP")" = "$bad" ]
    doctor
    [ "$status" -eq 1 ]
  done
  [ -s "$DOT_TMP/open-calls" ]
}

@test "Claude settings: a symlinked file stays a link" {
  with_claude "$THEIRS"
  mv "$DESKTOP" "$DOT_TMP/real.json"
  ln -s "$DOT_TMP/real.json" "$DESKTOP"
  apply
  [ -L "$DESKTOP" ]
  [ "$(jq .preferences.keepAwakeEnabled "$DOT_TMP/real.json")" = true ]
}

@test "Claude settings: remove takes back only what is still ours" {
  enable_apps
  with_claude "$THEIRS"
  apply
  remove
  [ "$status" -eq 0 ]
  [ "$(jq -cS . "$DESKTOP")" = "$(jq -cS . <<<"$THEIRS")" ]

  apply
  jq '.preferences.notificationLevels.idle = "off"' "$DESKTOP" >"$DOT_TMP/x"
  mv "$DOT_TMP/x" "$DESKTOP"
  doctor
  [ "$status" -eq 1 ]
  [[ $output == *"(notificationLevels.idle)"* ]]
  remove
  [ "$(jq -cS .preferences "$DESKTOP")" = '{"mine":false,"notificationLevels":{"idle":"off"}}' ]
}

@test "Claude settings: remove fails while the app runs, so apps stays listed" {
  enable_apps
  with_claude "$THEIRS"
  apply
  local before
  before=$(cat "$DESKTOP")
  pgrep_exits 0
  remove
  [ "$status" -eq 1 ]
  [ "$(cat "$DESKTOP")" = "$before" ]
}

@test "Claude settings: remove is silent where apps was never enabled" {
  with_claude "$(cat "$WANT")"
  config_generate A a@b.c git
  remove
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ "$(cat "$DESKTOP")" = "$(cat "$WANT")" ]
}

@test "Remote Control: never set up is a warning and a step, whatever shape never takes" {
  local state
  export DOT_UI_RECORDS=1
  with_claude "$(cat "$WANT")"
  for state in none '{"version":1,"identities":{}}' '{"identities":{"a":{"serve":"unprompted"}}}'; do
    rm -f "$REMOTE"
    if [[ $state != none ]]; then printf '%s\n' "$state" >"$REMOTE"; fi
    doctor
    [ "$status" -eq "$DOT_STATUS_WARN" ]
    [[ $output == *'by hand, once per Mac'* ]]
    [ "$(todos | grep -c 'wait|Claude app|')" -eq "$(todos | wc -l)" ]
    # Only the first opens the app; every switch is named in a step of its own.
    [ "$(todos | grep -n 'open -a Claude' | cut -d: -f1)" = 1 ]
    [[ $(todos) == *'add each repo, not ~/Developer'*'no folder'*'start at login'*'trusted devices'* ]]
  done
}

@test "Remote Control: on is green, and off is the user's choice" {
  local serve
  export DOT_UI_RECORDS=1
  with_claude "$(cat "$WANT")"
  for serve in on off; do
    remote_control "$serve"
    doctor
    [ "$status" -eq 0 ]
    [ -z "$(todos)" ]
    [[ $output == *"Remote Control is $serve"* ]]
    [[ $output != *s3cret* ]]
  done
}

@test "Remote Control: a state file nobody understands is not called green" {
  local bad
  with_claude "$(cat "$WANT")"
  for bad in '' '{' '[]' '{"identities":{"a":{"serve":"renamed"}}}'; do
    printf '%s\n' "$bad" >"$REMOTE"
    doctor
    [ "$status" -eq "$DOT_STATUS_WARN" ]
    [[ $output == *'could not tell whether Remote Control is on'* ]]
  done
}

@test "Remote Control: nothing is said without the app" {
  remote_control unprompted
  doctor
  [ "$status" -eq 0 ]
  [[ $output != *'Remote Control'* ]]
}
