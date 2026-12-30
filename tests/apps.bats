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

@test "apply writes nothing to \$HOME itself" {
  local app before after
  IFS=$'\t' read -r app _ < <(first_row)
  installed "$app"

  before=$(home_snapshot)
  apply
  after=$(home_snapshot)
  [ "$before" = "$after" ]
}
