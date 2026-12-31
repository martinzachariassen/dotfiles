#!/usr/bin/env bats

load helper

setup() {
  setup_sandbox
  MODULE="$DOT_ROOT/modules/vscode"
  BIN="$DOT_TMP/bin"
  CALLS="$DOT_TMP/calls"
  USER_DIR="$HOME/Library/Application Support/Code/User"
  DB="$USER_DIR/globalStorage/state.vscdb"
  mkdir -p "$BIN"
  : >"$CALLS"
  printf '#!/usr/bin/env bash\necho "code $*" >>"%s"\n' "$CALLS" >"$BIN/code"
  chmod +x "$BIN/code"
  export DOT_CODE_BIN="$BIN/code"
}

hook() {
  local name=$1 dry=${2:-0}
  run env PATH="$BIN:$PATH" DOT_DRY_RUN="$dry" DOT_COLUMNS=400 \
    DOT_MODULE=vscode DOT_MODULE_DIR="$MODULE" "$BASH" "$MODULE/$name.sh"
}

with_sync() {
  mkdir -p "${DB%/*}"
  sqlite3 "$DB" 'create table ItemTable (key text unique on conflict replace, value blob)'
  sqlite3 "$DB" "insert into ItemTable values ('sync.enable.prompts', 'true')"
  if [[ -n ${1:-} ]]; then sqlite3 "$DB" "insert into ItemTable values ('sync.enable', '$1')"; fi
}

@test "doctor sync: on is a warning, with one step that says how to turn it off" {
  with_sync true
  DOT_UI_RECORDS=1 hook doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *'writes through the link into this repo'* ]]
  [ "$(todos | wc -l)" -eq 1 ]
  [[ $(todos) == "30|wait|VS Code|"*"Turn Off"* ]]
}

@test "doctor sync: off, and never chosen, are both green" {
  with_sync false
  hook doctor
  [ "$status" -eq 0 ]
  says 'Settings Sync' 'off, so this repo is the only source'

  rm "$DB"
  with_sync
  hook doctor
  [ "$status" -eq 0 ]
  says 'Settings Sync' 'off, so this repo is the only source'
}

@test "doctor sync: a VS Code that was never opened is not called green" {
  hook doctor
  [ "$status" -eq 0 ]
  [[ $output == *'checked once VS Code has been opened'* ]]
  [[ $output != *'only source'* ]]
  [ ! -e "$USER_DIR" ]
}

@test "doctor sync: an answer it cannot read is a warning, never green" {
  mkdir -p "${DB%/*}"
  printf 'not a database, and long enough to be refused as one by sqlite\n' >"$DB"
  hook doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *'could not tell whether it is on'* ]]

  rm "$DB"
  with_sync '{"new":"shape"}'
  hook doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]

  DOT_SQLITE_BIN="$DOT_TMP/no-sqlite" hook doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
}

@test "doctor sync: sync_check = false silences it" {
  with_sync true
  printf '[settings.vscode]\nsync_check = false\n' >"$DOT_CONFIG"
  hook doctor
  [ "$status" -eq 0 ]
  [[ $output != *'Settings Sync'* ]]
}

@test "doctor: leaves VS Code's folder as it was, and never runs code" {
  with_sync true
  local before
  before=$(home_snapshot)
  hook doctor
  [ "$before" = "$(home_snapshot)" ]
  [ ! -s "$CALLS" ]
}

@test "link: the settings land where VS Code reads them, and yours go to the backups" {
  mkdir -p "$USER_DIR"
  printf '{"mine": true}\n' >"$USER_DIR/settings.json"
  fs_link_tree "$MODULE"
  [ "$(readlink "$USER_DIR/settings.json")" = "$MODULE/home/Library/Application Support/Code/User/settings.json" ]
  [ "$(cat "$DOT_STATE/backups/$DOT_RUN_ID/Library/Application Support/Code/User/settings.json")" = '{"mine": true}' ]
}
