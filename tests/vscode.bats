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
  [[ -e $HOME/.vscode ]] || with_all
  mkdir -p "${DB%/*}"
  sqlite3 "$DB" 'create table ItemTable (key text unique on conflict replace, value blob)'
  sqlite3 "$DB" "insert into ItemTable values ('sync.enable.prompts', 'true')"
  if [[ -n ${1:-} ]]; then sqlite3 "$DB" "insert into ItemTable values ('sync.enable', '$1')"; fi
}

# extension ID [PACK-MEMBER...]: on disk as VS Code leaves it.
with_extension() {
  local id=$1 folder="$HOME/.vscode/extensions"
  shift
  mkdir -p "$folder/$id-1.0.0"
  jq -n --arg id "$id" '$ARGS.positional as $needs | $id | split(".")
    | {publisher: .[0], name: .[1], extensionPack: $needs}' --args "$@" >"$folder/$id-1.0.0/package.json"
  [[ -e $folder/extensions.json ]] || printf '[]\n' >"$folder/extensions.json"
  jq --arg id "$id" '. + [{identifier: {id: $id}}]' "$folder/extensions.json" >"$DOT_TMP/list"
  mv "$DOT_TMP/list" "$folder/extensions.json"
}

wanted() { grep -vE '^(#|$)' "$MODULE/data/vscode-extensions"; }

with_all() {
  local id
  while IFS= read -r id; do with_extension "$id"; done < <(wanted)
}

linked() {
  mkdir -p "$USER_DIR"
  ln -s "$MODULE/home/Library/Application Support/Code/User/settings.json" "$USER_DIR/settings.json"
}

@test "apply: installs only the extensions VS Code does not have, on a Mac that never ran it" {
  hook apply
  [ "$status" -eq 0 ]
  [ "$(wanted | sed 's/^/code --install-extension /')" = "$(cat "$CALLS")" ]

  : >"$CALLS"
  with_all
  hook apply
  [ "$status" -eq 0 ]
  [ ! -s "$CALLS" ]
  says extensions "$(wanted | wc -l | tr -d ' ') VS Code extensions installed"
}

@test "apply: an extension id is matched without regard to case" {
  with_all
  sed -i '' 's/hashicorp/HashiCorp/' "$HOME/.vscode/extensions/extensions.json"
  hook apply
  [ ! -s "$CALLS" ]
}

@test "apply: an installed extension is one line, also one a pack brought along" {
  cat >"$BIN/code" <<'EOF'
#!/usr/bin/env bash
echo 'Installing extensions...'
echo "Extension '$2' v1.0.0 is already installed. Use '--force' option to update to latest version."
EOF
  hook apply
  [ "$status" -eq 0 ]
  [[ $output != *'already installed'* ]]
  [ "$(grep -c 'installed  *extension' <<<"$output")" -eq "$(wanted | wc -l)" ]
}

@test "apply: one extension that fails is a failure, and the rest are still installed" {
  cat >"$BIN/code" <<EOF
#!/usr/bin/env bash
echo "code \$*" >>"$CALLS"
if [[ \$2 == golang.go ]]; then echo "Extension 'golang.go' not found."; exit 1; fi
EOF
  hook apply
  [ "$status" -eq 1 ]
  [[ $output == *"Extension 'golang.go' not found."* ]]
  says extension 'golang.go did not install'
  [ "$(wc -l <"$CALLS")" -eq "$(wanted | wc -l)" ]
}

@test "apply: without the code CLI every extension waits, and that is a failure" {
  export DOT_CODE_BIN="$DOT_TMP/no-code"
  hook apply
  [ "$status" -eq 1 ]
  [[ $output == *'golang.go waits for the code CLI'* ]]
}

@test "apply: a dry run names the extensions and never calls code" {
  hook apply 1
  [ "$status" -eq 0 ]
  says extension golang.go
  [ ! -s "$CALLS" ]
  [ ! -e "$HOME/.vscode" ]
}

@test "doctor extensions: all there is green, one missing fails by name" {
  with_all
  hook doctor
  [ "$status" -eq 0 ]
  says extensions "$(wanted | wc -l | tr -d ' ') VS Code extensions installed"
  [[ $output != *unlisted* ]]

  jq 'map(select(.identifier.id != "golang.go"))' "$HOME/.vscode/extensions/extensions.json" >"$DOT_TMP/list"
  mv "$DOT_TMP/list" "$HOME/.vscode/extensions/extensions.json"
  hook doctor
  [ "$status" -eq 1 ]
  says extensions 'not in VS Code: golang.go -- run: dot apply'
}

@test "doctor extensions: one no module lists is named, and is not a warning" {
  with_all
  with_extension Someone.Else
  hook doctor
  [ "$status" -eq 0 ]
  says unlisted '1 extension no module lists'
  [[ $output == *someone.else* ]]
}

@test "doctor extensions: another module's, a pack's members and their dependencies are expected" {
  with_all
  local id
  id=$(grep -vE '^(#|$)' "$DOT_ROOT/modules/ios/data/vscode-extensions" | head -1)
  with_extension "$id" some.Member
  with_extension some.member deep.dependency
  with_extension deep.dependency some.member
  hook doctor
  [ "$status" -eq 0 ]
  [[ $output != *unlisted* ]]
}

@test "doctor extensions: a list it cannot read is a warning, never green" {
  mkdir -p "$HOME/.vscode/extensions"
  printf '[{"identifier":' >"$HOME/.vscode/extensions/extensions.json"
  hook doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *'extensions.json could not be read'* ]]
  [[ $output != *'extensions installed'* ]]
}

@test "doctor extensions: a broken package.json leaves unlisted unasked, not empty" {
  with_all
  with_extension someone.else
  printf '{' >"$HOME/.vscode/extensions/someone.else-1.0.0/package.json"
  hook doctor
  [ "$status" -eq 0 ]
  [[ $output == *'not looked for'* ]]
}

@test "remove: silent on a Mac whose settings are not linked here" {
  with_all
  hook remove
  [ "$status" -eq 0 ]
  [ -z "$output" ]

  mkdir -p "$USER_DIR"
  ln -s "$DOT_TMP/theirs.json" "$USER_DIR/settings.json"
  hook remove
  [ -z "$output" ]
}

@test "remove: names what is left and uninstalls nothing, and --purge leaves nothing to name" {
  linked
  with_extension golang.go
  with_extension someone.else
  local before
  before=$(home_snapshot)
  hook remove
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  says 'left alone' '1 VS Code extension'
  [[ $output == *golang.go* && $output != *someone.else* ]]
  [ ! -s "$CALLS" ]
  [ "$before" = "$(home_snapshot)" ]

  DOT_PURGE=1 hook remove
  [ "$status" -eq 0 ]
  [ -z "$output" ]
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
  with_all
  hook doctor
  [ "$status" -eq 0 ]
  [[ $output == *'checked once VS Code has been opened'* ]]
  [[ $output != *'only source'* ]]
  [ ! -e "$USER_DIR" ]
}

@test "doctor sync: an answer it cannot read is a warning, never green" {
  with_all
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

# save FILE: what Run on Save does with FILE, and a ktlint that only says it ran.
save() {
  local cmd
  printf '#!/bin/sh\necho "ktlint $*" >>"%s"\n' "$CALLS" >"$BIN/ktlint"
  chmod +x "$BIN/ktlint"
  cmd=$(jsonc_to_json "$MODULE/home/Library/Application Support/Code/User/settings.json" |
    jq -r '."emeraldwalk.runonsave".commands[0].cmd')
  [[ $cmd == *'${file}'*/opt/homebrew/bin/ktlint* ]]
  cmd=${cmd//'${file}'/"$1"}
  /bin/sh -c "${cmd//\/opt\/homebrew\/bin\/ktlint/"'$BIN/ktlint'"}"
}

@test "settings: a saved Kotlin file is formatted only below an .editorconfig" {
  mkdir -p "$DOT_TMP/a project/src"
  save "$DOT_TMP/a project/src/A.kt"
  [ ! -s "$CALLS" ]
  touch "$DOT_TMP/a project/.editorconfig"
  save "$DOT_TMP/a project/src/A.kt"
  [ "$(cat "$CALLS")" = "ktlint --log-level=error -F $DOT_TMP/a project/src/A.kt" ]
}

@test "settings: a Kotlin file's name is never run as a command" {
  mkdir -p "$DOT_TMP/p"
  touch "$DOT_TMP/p/.editorconfig"
  save "$DOT_TMP/p/\$(touch $DOT_TMP/ran)\`touch $DOT_TMP/ran\`;touch $DOT_TMP/ran;.kt"
  [ ! -e "$DOT_TMP/ran" ]
  grep -q '^ktlint' "$CALLS"
}

@test "settings: ty is Python's only language server while it is in the list" {
  wanted | grep -qx astral-sh.ty
  run jq -r '."python.languageServer"' \
    <(jsonc_to_json "$MODULE/home/Library/Application Support/Code/User/settings.json")
  [ "$status" -eq 0 ]
  [ "$output" = None ]
}

@test "settings: nothing overrides what a project's .editorconfig decides" {
  run jq -r '[., (to_entries[] | select(.key | startswith("[")).value)][]
    | keys[] | select(test("^files\\.(trimTrailingWhitespace|insertFinalNewline|trimFinalNewlines|eol|encoding)$"))' \
    <(jsonc_to_json "$MODULE/home/Library/Application Support/Code/User/settings.json")
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "settings: every shortcut is bound once for each place it works" {
  run jq -r 'group_by([.key, .when])[] | select(length > 1)[0].key' \
    <(jsonc_to_json "$MODULE/home/Library/Application Support/Code/User/keybindings.json")
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "link: the settings land where VS Code reads them, and yours go to the backups" {
  mkdir -p "$USER_DIR"
  printf '{"mine": true}\n' >"$USER_DIR/settings.json"
  fs_link_tree "$MODULE"
  [ "$(readlink "$USER_DIR/settings.json")" = "$MODULE/home/Library/Application Support/Code/User/settings.json" ]
  [ -L "$USER_DIR/keybindings.json" ]
  [ "$(cat "$DOT_STATE/backups/$DOT_RUN_ID/Library/Application Support/Code/User/settings.json")" = '{"mine": true}' ]
}
