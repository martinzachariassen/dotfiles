#!/usr/bin/env bats

load helper

setup() {
  setup_sandbox
  cat >"$DOT_CONFIG" <<'EOF'
schema = 1

[user]
name  = "Martin Zachariassen"
email = "m@example.com"

[modules]
enabled = ["git", "zsh"]

[settings.git]
signingkey = "ssh-ed25519 AAAA"

[settings.macos-defaults]
dock_autohide = false
dock_tilesize = 64
EOF
}
@test "get: reads a scalar without quotes" {
  run cfg_get 'user.name'
  [ "$output" = "Martin Zachariassen" ]
}

@test "get: falls back to the default for a missing key" {
  run cfg_get 'user.nickname' 'none'
  [ "$output" = "none" ]
}

@test "get: an absent config file yields the default, not an error" {
  rm "$DOT_CONFIG"
  run cfg_get 'user.name' 'fallback'
  [ "$status" -eq 0 ]
  [ "$output" = "fallback" ]
}

@test "get: a value containing a colon survives the round trip" {
  printf 'note = "time: 10:30"\n' >"$DOT_CONFIG"
  run cfg_get 'note'
  [ "$output" = "time: 10:30" ]
}

@test "get: an empty string reads back as empty, not as two quote marks" {
  printf 'note = ""\n' >"$DOT_CONFIG"
  run cfg_get 'note' 'fallback'
  [ "$output" = "" ]
}

@test "get: a character beyond the BMP reads back as itself, not as an escape" {
  printf 'note = "Ada \xf0\x9f\x98\x80"\n' >"$DOT_CONFIG"
  run cfg_get 'note'
  [ "$output" = $'Ada \xf0\x9f\x98\x80' ]
}

@test "get: a literal backslash-t stays two characters" {
  printf 'note = '"'"'C:\\temp\\new'"'"'\n' >"$DOT_CONFIG"
  run cfg_get 'note'
  [ "$output" = 'C:\temp\new' ]
}

@test "get: escapes in a TOML string read back as the characters they stand for" {
  printf 'note = "a\\tb\\u00e5\\"c\\\\"\n' >"$DOT_CONFIG"
  run cfg_get 'note'
  [ "$output" = $'a\tb\xc3\xa5"c\\' ]
}

@test "get: numbers and booleans read back bare" {
  printf 'n = 3\nb = true\n' >"$DOT_CONFIG"
  [ "$(cfg_get n)" = 3 ]
  [ "$(cfg_get b)" = true ]
}

@test "list: an element with a quote, a comma or an emoji is one element" {
  printf 'x = ["a\\"b", "c, d", "e \xf0\x9f\x98\x80"]\n' >"$DOT_CONFIG"
  run cfg_list 'x'
  [ "${#lines[@]}" -eq 3 ]
  [ "${lines[0]}" = 'a"b' ]
  [ "${lines[1]}" = 'c, d' ]
  [ "${lines[2]}" = $'e \xf0\x9f\x98\x80' ]
}

@test "list: reads an array one element per line" {
  run cfg_list 'modules.enabled'
  [ "${lines[0]}" = "git" ]
  [ "${lines[1]}" = "zsh" ]
  [ "${#lines[@]}" -eq 2 ]
}

@test "list: an empty array yields nothing" {
  printf 'x = []\n' >"$DOT_CONFIG"
  run cfg_list 'x'
  [ -z "$output" ]
}

@test "setting: reads a dashed module name via bracket syntax" {
  run module_setting macos-defaults dock_tilesize
  [ "$output" = "64" ]
}

@test "setting: bool is true only for the literal true" {
  run module_setting_bool macos-defaults dock_autohide true
  [ "$status" -eq 1 ]
  run module_setting_bool macos-defaults nothing_here true
  [ "$status" -eq 0 ]
}

@test "setting: undefined module setting returns the default" {
  run module_setting git nonexistent 'fallback'
  [ "$output" = "fallback" ]
}

without_taplo() { export DOT_TAPLO_BIN="$DOT_TMP/no-such-taplo"; }

# Older dasel read up to the first bad line, kept that and exited 0; this
# stands in for it with the first $1 lines of the document.
truncating_dasel() {
  mkdir -p "$DOT_TMP/old-dasel"
  printf '#!/usr/bin/env bash\nhead -n %s | %q "$@"\n' "$1" "$(command -v dasel)" >"$DOT_TMP/old-dasel/dasel"
  chmod +x "$DOT_TMP/old-dasel/dasel"
  export PATH="$DOT_TMP/old-dasel:$PATH"
}

# dasel 3.12 refuses the whole document instead, naming the line.
strict_dasel() {
  mkdir -p "$DOT_TMP/strict-dasel"
  printf '#!/usr/bin/env bash\necho "dasel: error: error reading input: line 3, column 19: expected %s or %s after array value" >&2\nexit 1\n' "','" "']'" >"$DOT_TMP/strict-dasel/dasel"
  chmod +x "$DOT_TMP/strict-dasel/dasel"
  export PATH="$DOT_TMP/strict-dasel:$PATH"
}

@test "parse: without taplo, dasel's own error is reported once, with its line" {
  printf 'schema = 1\n[modules]\nenabled = [ "git" "zsh" ]\n\n[settings.git]\nk = "v"\n' >"$DOT_CONFIG"
  without_taplo
  strict_dasel
  run cfg_parse_problems
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 1 ]
  [[ $output == "is not valid TOML -- line 3"* ]]
}

# Every tool beside dasel stays reachable: bash, git and taplo share its directory.
without_dasel() {
  local real dir=$DOT_TMP/no-dasel f
  real=$(dirname "$(command -v dasel)")
  mkdir -p "$dir"
  for f in "$real"/*; do
    if [[ ${f##*/} != dasel ]]; then ln -s "$f" "$dir/"; fi
  done
  export PATH=${PATH//$real/$dir}
  ! command -v dasel >/dev/null
}

@test "parse: without dasel a valid config has no problems, and is unreadable" {
  without_dasel
  run cfg_parse_problems
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  run cfg_readable
  [ "$status" -ne 0 ]
}

@test "parse: without dasel taplo still catches invalid TOML" {
  printf 'schema = 1\n[modules]\nenabled = [ "git" "zsh" ]\n' >"$DOT_CONFIG"
  without_dasel
  run cfg_parse_problems
  [[ $output == "is not valid TOML"* ]]
}

@test "parse: a dry run on a Mac without dasel stops after phase 1, not on a parse error" {
  without_dasel
  run "$DOT_ROOT/bin/dot" apply --dry-run
  [ "$status" -eq 0 ]
  [[ $output == *"the plan stops here"* ]]
  [[ $output != *"did not parse"* ]]
}

@test "parse: a real apply without dasel after phase 1 refuses" {
  without_dasel
  run "$DOT_ROOT/bin/dot" apply
  [ "$status" -ne 0 ]
  [[ $output == *"dasel is missing -- phase 1 did not complete"* ]]
}

@test "parse: add without dasel refuses rather than calling the config broken" {
  without_dasel
  run "$DOT_ROOT/bin/dot" add git --dry-run
  [ "$status" -ne 0 ]
  [[ $output == *"add: dasel is missing"* ]]
  [[ $output != *"did not parse"* ]]
}

@test "parse: doctor without dasel warns that it could not read the config" {
  without_dasel
  run bash "$DOT_ROOT/core/doctor.sh"
  [[ $output == *"could not be read -- dasel is not installed"* ]]
  [[ $output != *"no \`schema\` key"* ]]
}

@test "parse: a clean config reports no problems" {
  run cfg_parse_problems
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "parse: a missing comma in enabled is caught, not waved through" {
  printf 'schema = 1\n[modules]\nenabled = [ "git" "zsh" ]\n\n[settings.git]\nsigningkey = "k"\n' \
    >"$DOT_CONFIG"

  without_taplo
  truncating_dasel 2

  run modules_require_known
  [ "$status" -eq 0 ]
  run cfg_list 'modules.enabled'
  [ -z "$output" ]

  run cfg_parse_problems
  [ -n "$output" ]
  [[ $output == *settings* ]]
}

@test "parse: an empty enabled list is valid, not a parse failure" {
  rm "$DOT_CONFIG"
  config_generate "A" "a@b.c" ""

  run cfg_parse_problems
  [ -z "$output" ]
}

@test "parse: a [modules] table whose enabled key was eaten is caught" {
  printf 'schema = 1\n[modules]\nenabled = [ "git"\n' >"$DOT_CONFIG"
  without_taplo
  truncating_dasel 2
  run cfg_parse_problems
  [ "$status" -eq 0 ]
  [[ $output == *"no readable"* ]]
}

@test "parse: a dropped table is reported once, by name, with the cause" {
  printf 'schema = 1\n[modules]\nenabled = ["git"]\nstray line\n\n[settings.git]\nk = "v"\n' \
    >"$DOT_CONFIG"
  without_taplo
  truncating_dasel 3
  run cfg_parse_problems
  [ "${#lines[@]}" -eq 1 ]
  [[ $output == *"[settings]"* ]]
}

@test "parse: apply refuses a truncated config instead of doing nothing quietly" {
  printf 'schema = 1\n[modules]\nenabled = [ "git" "zsh" ]\n\n[settings.git]\nk = "v"\n' \
    >"$DOT_CONFIG"

  run "$DOT_ROOT/bin/dot" apply --dry-run
  [ "$status" -ne 0 ]
  [[ $output == *"did not parse"* ]]
  [[ $output != *"None enabled"* ]]
}

@test "parse: doctor reports it and does not tell you to delete your dotfiles" {
  printf 'schema = 1\n[modules]\nenabled = [ "git" "zsh" ]\n\n[settings.git]\nk = "v"\n' \
    >"$DOT_CONFIG"

  without_taplo
  strict_dasel
  run bash "$DOT_ROOT/core/doctor.sh"
  [ "$status" -ne 0 ]
  [[ $output == *"not valid TOML -- line 3"* ]]
}

@test "parse: taplo catches the typo the heuristics structurally cannot" {
  printf 'schema = 1\n[modules]\nenabled = ["git"]\n\n[settings.git]\nsigningkey = "ssh-ed25519 AAAA\nextra = "x"\n' \
    >"$DOT_CONFIG"

  without_taplo
  truncating_dasel 5
  run cfg_parse_problems
  [ -z "$output" ]
  run module_setting git signingkey ''
  [ -z "$output" ]

  unset DOT_TAPLO_BIN
  run cfg_parse_problems
  [[ $output == *"not valid TOML"* ]]

  run "$DOT_ROOT/bin/dot" apply --dry-run
  [ "$status" -ne 0 ]
  [[ $output == *"did not parse"* ]]
}

@test "schema: the generator writes the version this checkout speaks" {
  rm -f "$DOT_CONFIG"
  config_generate 'A' 'a@b.c' 'git' >/dev/null

  run cfg_get 'schema'
  [ "$output" = "$DOT_CONFIG_SCHEMA" ]
  [ -z "$(cfg_parse_problems)" ]
}

@test "schema: a config from an older checkout is reported, not read anyway" {
  printf 'schema = %s\n\n[modules]\nenabled = ["git"]\n' \
    "$((DOT_CONFIG_SCHEMA - 1))" >"$DOT_CONFIG"

  run cfg_parse_problems
  [[ $output == *"schema $((DOT_CONFIG_SCHEMA - 1))"* ]]
  [[ $output == *"schema $DOT_CONFIG_SCHEMA"* ]]
}

@test "schema: a config from a NEWER checkout is caught the same way" {
  printf 'schema = %s\n\n[modules]\nenabled = ["git"]\n' \
    "$((DOT_CONFIG_SCHEMA + 1))" >"$DOT_CONFIG"

  run cfg_parse_problems
  [ -n "$output" ]
  [[ $output == *"pull the repo"* ]]
}

@test "schema: a config with no marker at all says how to get one" {
  printf '[modules]\nenabled = ["git"]\n' >"$DOT_CONFIG"

  run cfg_parse_problems
  [[ $output == *"no \`schema\` key"* ]]
  [[ $output == *"dot config --init"* ]]
}

@test "schema: a mismatch stops apply, it is not merely printed" {
  printf 'schema = %s\n\n[modules]\nenabled = ["git"]\n' \
    "$((DOT_CONFIG_SCHEMA + 1))" >"$DOT_CONFIG"

  run "$DOT_ROOT/bin/dot" apply --dry-run
  [ "$status" -ne 0 ]
  [[ $output == *"did not parse"* ]]
}

@test "generate: refuses to overwrite an existing config" {
  run config_generate "A" "a@b.c" "git"
  [ "$status" -ne 0 ]
  [[ $output == *"already exists -- move it aside first to regenerate"* ]]
  run cfg_get 'user.name'
  [ "$output" = "Martin Zachariassen" ]
}

@test "generate: writes a file that reads back correctly" {
  rm "$DOT_CONFIG"
  config_generate "Ada Lovelace" "ada@example.com" "$(printf 'git\nzsh\n')"

  run cfg_get 'user.name'
  [ "$output" = "Ada Lovelace" ]
  run cfg_get 'user.email'
  [ "$output" = "ada@example.com" ]
  run cfg_list 'modules.enabled'
  [ "${#lines[@]}" -eq 2 ]
}

@test "generate: the result keeps its comments" {
  rm "$DOT_CONFIG"
  config_generate "A" "a@b.c" "git"
  run grep -c '^#' "$DOT_CONFIG"
  [ "$output" -gt 3 ]
}

@test "generate: a quote in the git identity does not truncate the config" {
  rm "$DOT_CONFIG"
  config_generate 'Martin "Zach" Z' 'a@b.c' "$(printf 'git\n')"

  run cfg_get 'user.name'
  [ "$output" = 'Martin "Zach" Z' ]
  run cfg_list 'modules.enabled'
  [ "$output" = "git" ]
  run cfg_parse_problems
  [ -z "$output" ]
}

@test "generate: a backslash survives too, and does not eat the next character" {
  rm "$DOT_CONFIG"
  config_generate 'back\slash and "quote"' 'a@b.c' ""

  run cfg_get 'user.name'
  [ "$output" = 'back\slash and "quote"' ]
  run cfg_parse_problems
  [ -z "$output" ]
}

@test "generate: dry run writes nothing" {
  rm "$DOT_CONFIG"
  export DOT_DRY_RUN=1
  config_generate "A" "a@b.c" "git"
  [ ! -f "$DOT_CONFIG" ]
}

generated_config() {
  cat >"$DOT_CONFIG" <<'EOF'
# A comment above everything. It must survive.
schema = 1

[user]
name  = "Martin Zachariassen"
email = "m@example.com"

[modules]
# Add or remove names, then run `dot apply`.
enabled = [
  "git",
  # a note the user left between entries
  "zsh",
]

[settings.git]
signingkey = "ssh-ed25519 AAAA"
EOF
}

@test "enabled: adding a module keeps every other byte of the file" {
  generated_config
  local before after
  before=$(grep -v '^  "' "$DOT_CONFIG")

  cfg_module_add cmux
  after=$(grep -v '^  "' "$DOT_CONFIG")

  [ "$before" = "$after" ]
  [[ $(cat "$DOT_CONFIG") == *'# a note the user left between entries'* ]]
}

@test "enabled: a module is added in alphabetical order" {
  generated_config
  cfg_module_add cmux

  run cfg_list 'modules.enabled'
  [ "${lines[0]}" = "cmux" ]
  [ "${lines[1]}" = "git" ]
  [ "${lines[2]}" = "zsh" ]
}

@test "enabled: a name sorting last goes before the bracket, not after it" {
  generated_config
  cfg_module_add zzz

  run cfg_list 'modules.enabled'
  [ "${lines[2]}" = "zzz" ]
  [ -z "$(cfg_parse_problems)" ]
}

@test "enabled: removing a module drops its line and nothing else" {
  generated_config
  cfg_module_remove git

  run cfg_list 'modules.enabled'
  [ "${#lines[@]}" -eq 1 ]
  [ "${lines[0]}" = "zsh" ]
  [[ $(cat "$DOT_CONFIG") == *'# a note the user left between entries'* ]]
  [[ $(cat "$DOT_CONFIG") == *'signingkey'* ]]
}

decoyed_config() {
  cat >"$DOT_CONFIG" <<'EOF'
schema = 1

[before]
list = [
  "git",
]

[modules]
enabled = [
  "git",
  "zsh",
]

[after]
list = [
  "git",
]
EOF
}

@test "enabled: remove drops the entry in the array, not its twin elsewhere" {
  decoyed_config
  cfg_module_remove git

  run cfg_list 'modules.enabled'
  [ "${#lines[@]}" -eq 1 ]
  [ "${lines[0]}" = "zsh" ]

  [ "$(grep -c '^  "git",$' "$DOT_CONFIG")" -eq 2 ]
  [ "$(cfg_list 'before.list')" = "git" ]
  [ "$(cfg_list 'after.list')" = "git" ]
}

@test "enabled: add ignores a look-alike entry outside the array it may edit" {
  decoyed_config
  cfg_module_add cmux

  run cfg_list 'modules.enabled'
  [ "${#lines[@]}" -eq 3 ]
  [ "${lines[0]}" = "cmux" ]
  [ "${lines[1]}" = "git" ]
  [ "${lines[2]}" = "zsh" ]

  [ "$(cfg_list 'before.list')" = "git" ]
  [ "$(cfg_list 'after.list')" = "git" ]
  [ -z "$(cfg_parse_problems)" ]
}

@test "enabled: a hand-formatted array is refused, not reformatted" {
  local before
  before=$(cat "$DOT_CONFIG")

  run cfg_enabled_editable
  [ "$status" -ne 0 ]

  run cfg_module_add cmux
  [ "$status" -ne 0 ]
  [ "$(cat "$DOT_CONFIG")" = "$before" ]
}

@test "enabled: an entry without its trailing comma is not the shape we wrote" {
  printf 'schema = 1\n\n[modules]\nenabled = [\n  "git",\n  "zsh"\n]\n' >"$DOT_CONFIG"

  run cfg_enabled_editable
  [ "$status" -ne 0 ]
}

@test "enabled: the file keeps its mode, not mktemp's 0600" {
  generated_config
  chmod 644 "$DOT_CONFIG"

  cfg_module_add cmux

  [ "$(stat -f '%Lp' "$DOT_CONFIG")" = "644" ]
}

@test "taplo: exit 1 means the file is invalid, and says so" {
  generated_config
  printf '#!/bin/sh\nexit 1\n' >"$DOT_TMP/taplo-invalid"
  chmod +x "$DOT_TMP/taplo-invalid"
  export DOT_TAPLO_BIN="$DOT_TMP/taplo-invalid"

  run cfg_parse_problems
  [ "$status" -eq 0 ]
  [[ $output == *"not valid TOML"* ]]
}

@test "taplo: a crash is a third answer, not a verdict about the file" {
  generated_config
  printf '#!/bin/sh\necho "panicked at ..." >&2\nexit 101\n' >"$DOT_TMP/taplo-crash"
  chmod +x "$DOT_TMP/taplo-crash"
  export DOT_TAPLO_BIN="$DOT_TMP/taplo-crash"

  run cfg_parse_problems
  [ "$status" -eq 0 ]
  [[ $output != *"not valid TOML"* ]]
  [ -z "$output" ]
}

@test "taplo: the crash is still reported, not swallowed" {
  generated_config
  printf '#!/bin/sh\nexit 101\n' >"$DOT_TMP/taplo-crash"
  chmod +x "$DOT_TMP/taplo-crash"
  export DOT_TAPLO_BIN="$DOT_TMP/taplo-crash"

  cfg_parse_problems >/dev/null
  run cfg_unchecked
  [ "$status" -eq 0 ]
}

@test "taplo: a clean answer leaves nothing to report" {
  generated_config
  printf '#!/bin/sh\nexit 0\n' >"$DOT_TMP/taplo-ok"
  chmod +x "$DOT_TMP/taplo-ok"
  export DOT_TAPLO_BIN="$DOT_TMP/taplo-ok"

  run cfg_parse_problems
  [ -z "$output" ]
  cfg_parse_problems >/dev/null
  run cfg_unchecked
  [ "$status" -ne 0 ]
}

@test "taplo: not installed yet is not a crash either" {
  generated_config
  export DOT_TAPLO_BIN="$DOT_TMP/no-such-taplo"

  cfg_parse_problems >/dev/null
  run cfg_unchecked
  [ "$status" -ne 0 ]
}

@test "enabled: an edit that would not parse never replaces the file" {
  generated_config
  local before
  before=$(cat "$DOT_CONFIG")

  printf '#!/bin/sh\nexit 1\n' >"$DOT_TMP/taplo-no"
  chmod +x "$DOT_TMP/taplo-no"
  export DOT_TAPLO_BIN="$DOT_TMP/taplo-no"

  run cfg_module_add cmux
  [ "$status" -ne 0 ]
  [ "$(cat "$DOT_CONFIG")" = "$before" ]
  [ -z "$(find "$(dirname "$DOT_CONFIG")" -name 'config.toml.*' -print -quit)" ]
}

@test "generate: a real run announces the write in the words a dry run uses" {
  rm "$DOT_CONFIG"
  run env DOT_DRY_RUN=1 bash -c "source '$DOT_ROOT/lib/dot.sh'; config_generate A a@b.c git"
  local dry=$output
  run config_generate A a@b.c git
  [ "$output" = "$dry" ]
}

decoy_config() {
  cat >"$DOT_CONFIG" <<'T'
schema = 1

[settings.claude-code]
enabled = [
  "x",
]

[modules]
enabled = [
  "git",
]
T
}

@test "add: splices the [modules] list, not an enabled list in another table" {
  decoy_config
  cfg_module_add ssh
  run cfg_list 'modules.enabled'
  [[ $output == *ssh* ]]
  run cfg_list 'settings["claude-code"].enabled'
  [ "$output" = "x" ]
}

@test "remove: a name only in another table's enabled list is left there" {
  decoy_config
  cfg_module_remove x
  run cfg_list 'settings["claude-code"].enabled'
  [ "$output" = "x" ]
}

@test "validate: a .taplo.toml in the working directory cannot pass a broken config" {
  unset DOT_TAPLO_BIN
  mkdir -p "$DOT_TMP/project"
  printf 'include = ["Cargo.toml"]\n' >"$DOT_TMP/project/.taplo.toml"
  printf 'schema = 1\n[modules\nenabled = []\n' >"$DOT_CONFIG"
  cd "$DOT_TMP/project"
  run __cfg_taplo
  cd "$BATS_TEST_DIRNAME"
  [ "$status" -eq 1 ]
}

@test "add: a symlinked config stays a link, and its file keeps its mode" {
  mv "$DOT_CONFIG" "$DOT_TMP/real.toml"
  sed -i '' 's/enabled = \["git", "zsh"\]/enabled = [\n  "git",\n]/' "$DOT_TMP/real.toml"
  chmod 600 "$DOT_TMP/real.toml"
  ln -s "$DOT_TMP/real.toml" "$DOT_CONFIG"

  cfg_module_add ssh
  [ -L "$DOT_CONFIG" ]
  grep -q '"ssh"' "$DOT_TMP/real.toml"
  [ "$(stat -f '%Lp' "$DOT_TMP/real.toml")" = "600" ]
}

@test "parse: a bracket at the start of a line inside a multi-line string is not a table" {
  unset DOT_TAPLO_BIN
  printf 'schema = 1\nnote = """\n[bar]\n"""\n\n[modules]\nenabled = [\n  "git",\n]\n' >"$DOT_CONFIG"
  run cfg_parse_problems
  [ -z "$output" ]
}

@test "decode: an escaped control byte is not taken for an escaped backslash" {
  local u=\\u
  run __cfg_json_str "\"a${u}0001b\""
  [ "$output" = $'a\x01b' ]
  run __cfg_json_str "\"a\\${u}0041b\""
  [ "$output" = "a${u}0041b" ]
  run __cfg_json_str "\"a${u}0041b\""
  [ "$output" = "aAb" ]
}

@test "generate: a control byte in a name is escaped, and reads back as itself" {
  unset DOT_TAPLO_BIN
  rm "$DOT_CONFIG"
  config_generate $'Ada\x7fL\x01' 'a@b.c' git >/dev/null
  run cfg_parse_problems
  [ -z "$output" ]
  [ "$(cfg_get user.name)" = $'Ada\x7fL\x01' ]
}

@test "write: an edit whose result does not say what was asked replaces nothing" {
  local before
  before=$(cat "$DOT_CONFIG")
  run __cfg_write_lines +ssh "schema = 1" "[modules]" 'enabled = ["git"]'
  [ "$status" -ne 0 ]
  run __cfg_write_lines -git "schema = 1" "[modules]" 'enabled = ["git"]'
  [ "$status" -ne 0 ]
  [ "$before" = "$(cat "$DOT_CONFIG")" ]
  [ -z "$(find "$DOT_TMP" -name 'config.toml.*')" ]
}

@test "generate: a write that fails leaves no config and no temp file" {
  rm "$DOT_CONFIG"
  mv() { return 1; }
  run config_generate "A" "a@b.c" "git"
  [ "$status" -ne 0 ]
  [[ $output == *"could not be written -- nothing was saved"* ]]
  [ -z "$(find "$DOT_TMP" -name 'config.toml*')" ]
}

@test "generate: the config is whole before it is in place" {
  rm "$DOT_CONFIG"
  local moved=0
  mv() {
    moved=1
    [[ ! -e $DOT_CONFIG && $(tail -1 "$1") == 'signingkey = "ssh-ed25519 K"' ]] || return 1
    command mv "$@"
  }
  config_generate "A" "a@b.c" "git" "ssh-ed25519 K"
  [ "$moved" = 1 ]
  [ -f "$DOT_CONFIG" ]
}

@test "generate: the mode is the umask's, not mktemp's 0600" {
  rm "$DOT_CONFIG"
  umask 027
  config_generate "A" "a@b.c" "git"
  [ "$(stat -f %Lp "$DOT_CONFIG")" = 640 ]
}

@test "generate: a link to a file not there yet is written through, relative or not" {
  local to
  for to in "$DOT_TMP/other/c.toml" other/c.toml; do
    rm -rf "$DOT_CONFIG" "$DOT_TMP/other"
    ln -s "$to" "$DOT_CONFIG"
    config_generate "A" "a@b.c" "git"
    [ -L "$DOT_CONFIG" ]
    [ "$(cfg_get user.name)" = A ]
    [ -f "$DOT_TMP/other/c.toml" ]
  done
}

@test "parse: an empty config is called empty, with advice that works" {
  : >"$DOT_CONFIG"
  run cfg_parse_problems
  [ "$output" = 'is empty -- move it aside, then: dot config --init' ]

  run bash "$DOT_ROOT/bin/dot" config --init
  [ "$status" -eq 1 ]
  [[ $output == *"move it aside, then: dot config --init"* ]]
}

@test "target: each way a config cannot be written is named, and a good one is silent" {
  rm "$DOT_CONFIG"
  [ -z "$(cfg_target_problem)" ]
  DOT_CONFIG="$DOT_TMP/new/deep/config.toml"
  [ -z "$(cfg_target_problem)" ]

  mkdir "$DOT_TMP/dir" "$DOT_TMP/ro"
  touch "$DOT_TMP/file"
  chmod 500 "$DOT_TMP/ro"
  DOT_CONFIG="$DOT_TMP/dir"
  [[ $(cfg_target_problem) == *"is a directory"* ]]
  DOT_CONFIG="$DOT_TMP/file/config.toml"
  [[ $(cfg_target_problem) == *"not a directory"* ]]
  DOT_CONFIG="$DOT_TMP/ro/config.toml"
  [[ $(cfg_target_problem) == *"not writable"* ]]
  ln -s "$DOT_TMP/ro/config.toml" "$DOT_TMP/link"
  DOT_CONFIG="$DOT_TMP/link"
  [[ $(cfg_target_problem) == *"not writable"* ]]
}
