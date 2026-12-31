#!/usr/bin/env bats

load helper

setup() { setup_sandbox; }
with_signed_in() {
  mkdir -p "$DOT_TMP/bin"
  printf '#!/usr/bin/env bash\nexit 0\n' >"$DOT_TMP/bin/security"
  chmod +x "$DOT_TMP/bin/security"
  PATH="$DOT_TMP/bin:$PATH"
}

run_hook() {
  local dir=$1 hook=$2
  run env DOT_ROOT="$DOT_ROOT" HOME="$HOME" \
    XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state" \
    DOT_CONFIG="$DOT_CONFIG" DOT_STATE="$DOT_STATE" DOT_DRY_RUN=0 \
    DOT_RUN_ID="$DOT_RUN_ID" DOT_MODULE="$(basename "$dir")" DOT_MODULE_DIR="$dir" \
    bash "$dir/$hook"
}

@test "linking twice: the second pass changes nothing" {
  local dir
  dir=$(fixture_module one)
  fixture_file "$dir" '.config/a/one.conf'
  fixture_file "$dir" '.config/b/two.conf'

  fs_link_tree "$dir"
  [ "$DOT_N_LINKED" -eq 2 ]

  local snapshot
  snapshot=$(home_snapshot)
  DOT_N_LINKED=0 DOT_N_RELINKED=0 DOT_N_BACKED_UP=0 DOT_N_UNCHANGED=0

  fs_link_tree "$dir"
  [ "$DOT_N_LINKED" -eq 0 ]
  [ "$DOT_N_RELINKED" -eq 0 ]
  [ "$DOT_N_BACKED_UP" -eq 0 ]
  [ "$DOT_N_UNCHANGED" -eq 2 ]
  [ "$snapshot" = "$(home_snapshot)" ]
}

@test "linking twice: no backup tree is created on the second pass" {
  local dir
  dir=$(fixture_module one)
  fixture_file "$dir" '.config/a/one.conf'

  fs_link_tree "$dir"
  ! fs_backup_used

  DOT_RUN_ID="${DOT_RUN_ID}-again"
  fs_link_tree "$dir"
  ! fs_backup_used
}

@test "after linking, the tree reports no drift and claims its own links" {
  local dir
  dir=$(fixture_module one)
  fixture_file "$dir" '.config/a/one.conf'

  fs_link_tree "$dir"
  run fs_check_tree "$dir"
  [ "$status" -eq 0 ]
  [ "$DOT_WARNINGS" -eq 0 ]
}

@test "git apply.sh writes a byte-identical file on a second run" {
  config_generate 'Ada Lovelace' 'ada@example.com' 'git' >/dev/null

  run_hook "$DOT_ROOT/modules/git" apply.sh
  [ "$status" -eq 0 ]
  local first
  first=$(cat "$HOME/.config/git/config.local")

  run_hook "$DOT_ROOT/modules/git" apply.sh
  [ "$status" -eq 0 ]
  [ "$first" = "$(cat "$HOME/.config/git/config.local")" ]
}

@test "claude-code apply.sh is a no-op on a second run" {
  mkdir -p "$HOME/.claude"
  with_plugins context7@claude-plugins-official
  printf '{}\n' >"$HOME/.claude/settings.json"

  run_hook "$DOT_ROOT/modules/claude-code" apply.sh
  [ "$status" -eq 0 ]
  local first
  first=$(cat "$HOME/.claude/settings.json")

  run_hook "$DOT_ROOT/modules/claude-code" apply.sh
  [ "$status" -eq 0 ]
  [ "$first" = "$(cat "$HOME/.claude/settings.json")" ]
}

@test "claude-code: apply, then doctor, then remove returns the file it found" {
  with_signed_in
  linked_statusline
  with_plugins context7@claude-plugins-official
  printf '%s\n' '{"permissions":{"allow":["Bash(ls*)"]},"theirs":42}' \
    >"$HOME/.claude/settings.json"
  local before
  before=$(jq -S . "$HOME/.claude/settings.json")

  run_hook "$DOT_ROOT/modules/claude-code" apply.sh
  [ "$status" -eq 0 ]

  run_hook "$DOT_ROOT/modules/claude-code" doctor.sh
  [ "$status" -eq 0 ]

  with_plugins
  run_hook "$DOT_ROOT/modules/claude-code" remove.sh
  [ "$status" -eq 0 ]
  [ "$before" = "$(jq -S . "$HOME/.claude/settings.json")" ]
}

linked_statusline() {
  mkdir -p "$HOME/.claude"
  ln -sf "$DOT_ROOT/modules/claude-code/home/.claude/statusline.sh" "$HOME/.claude/statusline.sh"
}

no_jq() {
  mkdir -p "$DOT_TMP/nojq"
  ln -sf /usr/bin/readlink "$DOT_TMP/nojq/readlink"
  run env -i PATH="$DOT_TMP/nojq" HOME="$HOME" DOT_ROOT="$DOT_ROOT" \
    DOT_RUN_ID="$DOT_RUN_ID" DOT_DRY_RUN=0 DOT_MODULE=claude-code \
    DOT_MODULE_DIR="$DOT_ROOT/modules/claude-code" \
    "$BASH" "$DOT_ROOT/modules/claude-code/remove.sh"
}

@test "claude-code: remove.sh needs no jq when there is nothing of ours to remove" {
  [ ! -e "$HOME/.claude/settings.json" ]
  no_jq
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "claude-code: remove.sh without jq leaves settings.json alone and says why" {
  linked_statusline
  printf '{"model":"mine"}\n' >"$HOME/.claude/settings.json"

  no_jq
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"jq is not installed"* ]]
  [ "$(cat "$HOME/.claude/settings.json")" = '{"model":"mine"}' ]
}

@test "claude-code: settings.json that is valid JSON but not an object" {
  linked_statusline
  printf '[]\n' >"$HOME/.claude/settings.json"

  run_hook "$DOT_ROOT/modules/claude-code" apply.sh
  [ "$status" -ne 0 ]
  [[ $output == *"is array, not a JSON object"* ]]
  [ "$(cat "$HOME/.claude/settings.json")" = "[]" ]

  run_hook "$DOT_ROOT/modules/claude-code" remove.sh
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [ "$(cat "$HOME/.claude/settings.json")" = "[]" ]

  [ "$(ls -A "$HOME/.claude")" = "$(printf 'settings.json\nstatusline.sh')" ]
}

@test "claude-code: the mode of the user's settings.json survives both hooks" {
  linked_statusline
  with_plugins context7@claude-plugins-official
  printf '{"theirs":1}\n' >"$HOME/.claude/settings.json"
  chmod 644 "$HOME/.claude/settings.json"

  run_hook "$DOT_ROOT/modules/claude-code" apply.sh
  [ "$status" -eq 0 ]
  [ "$(stat -f '%Lp' "$HOME/.claude/settings.json")" = 644 ]

  with_plugins
  run_hook "$DOT_ROOT/modules/claude-code" remove.sh
  [ "$status" -eq 0 ]
  [ "$(stat -f '%Lp' "$HOME/.claude/settings.json")" = 644 ]
}

@test "claude-code: a symlinked settings.json stays a link, and its target keeps its mode" {
  with_plugins context7@claude-plugins-official
  mkdir -p "$HOME/.claude" "$DOT_TMP/real"
  printf '{"theirs":1}\n' >"$DOT_TMP/real/settings.json"
  chmod 640 "$DOT_TMP/real/settings.json"
  ln -s "$DOT_TMP/real/settings.json" "$HOME/.claude/settings.json"
  linked_statusline

  run_hook "$DOT_ROOT/modules/claude-code" apply.sh
  [ "$status" -eq 0 ]
  [ -L "$HOME/.claude/settings.json" ]
  [ "$(jq -r .theirs "$DOT_TMP/real/settings.json")" = 1 ]
  [ "$(jq -r .outputStyle "$DOT_TMP/real/settings.json")" != null ]
  [ "$(stat -f '%Lp' "$DOT_TMP/real/settings.json")" = 640 ]

  with_plugins
  run_hook "$DOT_ROOT/modules/claude-code" remove.sh
  [ "$status" -eq 0 ]
  [ -L "$HOME/.claude/settings.json" ]
  [ "$(jq -c . "$DOT_TMP/real/settings.json")" = '{"theirs":1}' ]
  [ "$(stat -f '%Lp' "$DOT_TMP/real/settings.json")" = 640 ]
}

@test "claude-code: a dry run on a settings.json that is not an object says what the real run says" {
  linked_statusline
  printf '[]\n' >"$HOME/.claude/settings.json"

  run env DOT_ROOT="$DOT_ROOT" HOME="$HOME" DOT_CONFIG="$DOT_CONFIG" DOT_STATE="$DOT_STATE" \
    DOT_DRY_RUN=1 DOT_RUN_ID="$DOT_RUN_ID" DOT_MODULE=claude-code \
    DOT_MODULE_DIR="$DOT_ROOT/modules/claude-code" \
    bash "$DOT_ROOT/modules/claude-code/apply.sh"
  [ "$status" -ne 0 ]
  [[ $output == *"is array, not a JSON object"* ]]
  [[ $output != *"write"* ]]
}

@test "claude-code: valid JSON of the wrong shape is never called invalid" {
  linked_statusline
  local pair shape kind hook
  for pair in 'null:null' 'false:boolean' '42:number'; do
    shape=${pair%:*} kind=${pair#*:}
    printf '%s\n' "$shape" >"$HOME/.claude/settings.json"

    for hook in apply.sh remove.sh; do
      run_hook "$DOT_ROOT/modules/claude-code" "$hook"
      [ "$status" -ne 0 ]
      [[ $output == *"$kind"* ]] || {
        echo "$hook never said it found a $kind in a settings.json of \`$shape\`:"
        echo "$output"
        return 1
      }
    done

    run_hook "$DOT_ROOT/modules/claude-code" doctor.sh
    [ "$status" -ne 0 ]
    [[ $output != *"valid JSON"* ]]
  done
}

@test "claude-code doctor reports a managed key the user changed" {
  with_signed_in
  mkdir -p "$HOME/.claude"
  printf '{}\n' >"$HOME/.claude/settings.json"
  run_hook "$DOT_ROOT/modules/claude-code" apply.sh

  local tmp="$HOME/.claude/x"
  jq '.outputStyle = "something-else"' "$HOME/.claude/settings.json" >"$tmp"
  mv "$tmp" "$HOME/.claude/settings.json"

  run_hook "$DOT_ROOT/modules/claude-code" doctor.sh
  [ "$status" -ne 0 ]
  [[ $output == *".outputStyle differs"* ]]
}

@test "claude-code manages no key Claude Code writes back itself" {
  with_signed_in
  mkdir -p "$HOME/.claude"
  printf '{}\n' >"$HOME/.claude/settings.json"
  run_hook "$DOT_ROOT/modules/claude-code" apply.sh

  local tmp="$HOME/.claude/x"
  jq '.model = "opus" | .effortLevel = "low"' "$HOME/.claude/settings.json" >"$tmp"
  mv "$tmp" "$HOME/.claude/settings.json"

  run_hook "$DOT_ROOT/modules/claude-code" doctor.sh
  [ "$status" -eq 0 ]

  run_hook "$DOT_ROOT/modules/claude-code" apply.sh
  run jq -r '.model, .effortLevel, .env.ANTHROPIC_MODEL' "$HOME/.claude/settings.json"
  [ "$output" = "opus
low
null" ]
}

@test "claude-code apply refuses a settings.json that is not JSON" {
  mkdir -p "$HOME/.claude"
  printf 'this is not json\n' >"$HOME/.claude/settings.json"

  run_hook "$DOT_ROOT/modules/claude-code" apply.sh
  [ "$status" -ne 0 ]
  [[ $output == *"unparseable text"* ]]
  [ "$(cat "$HOME/.claude/settings.json")" = "this is not json" ]
}

@test "git apply.sh announces a write only when the file would change" {
  config_generate 'Ada Lovelace' 'ada@example.com' 'git' >/dev/null

  run_hook "$DOT_ROOT/modules/git" apply.sh
  says write '~/.config/git/config.local'

  run_hook "$DOT_ROOT/modules/git" apply.sh
  [ "$status" -eq 0 ]
  [[ $output != *write* ]]
}

@test "claude-code apply.sh names only the keys it would change" {
  mkdir -p "$HOME/.claude"
  printf '{}\n' >"$HOME/.claude/settings.json"
  run_hook "$DOT_ROOT/modules/claude-code" apply.sh
  jq '.theme = "something-else"' "$HOME/.claude/settings.json" >"$DOT_TMP/s" &&
    mv "$DOT_TMP/s" "$HOME/.claude/settings.json"

  run_hook "$DOT_ROOT/modules/claude-code" apply.sh
  says write '~/.claude/settings.json (theme)'
}

@test "claude-code apply.sh on a matching file says so and writes nothing" {
  mkdir -p "$HOME/.claude"
  printf '{}\n' >"$HOME/.claude/settings.json"
  run_hook "$DOT_ROOT/modules/claude-code" apply.sh
  local before
  before=$(stat -f '%m %i' "$HOME/.claude/settings.json")

  run_hook "$DOT_ROOT/modules/claude-code" apply.sh
  [[ $output == *"settings.json holds all"* ]]
  [[ $output != *write* ]]
  [ "$(stat -f '%m %i' "$HOME/.claude/settings.json")" = "$before" ]
}

@test "core apply.sh leaves a current shim alone and says so" {
  run_hook "$DOT_ROOT/core" apply.sh
  says write '~/.local/bin/dot'

  run_hook "$DOT_ROOT/core" apply.sh
  says dot 'shim current'
  [[ $output != *write* ]]
}

@test "core apply.sh moves a dot of your own to the backups before writing the shim" {
  mkdir -p "$HOME/.local/bin"
  printf '#!/bin/sh\necho mine\n' >"$HOME/.local/bin/dot"

  run_hook "$DOT_ROOT/core" apply.sh
  [ "$status" -eq 0 ]
  says backup '~/.local/bin/dot (real file in the way)'
  [ "$(cat "$DOT_STATE/backups/$DOT_RUN_ID/.local/bin/dot")" = "$(printf '#!/bin/sh\necho mine')" ]
  grep -qF "DOT_ROOT=\"$DOT_ROOT\"" "$HOME/.local/bin/dot"
}

@test "core apply.sh replaces a symlink at the shim, never writing through it" {
  mkdir -p "$HOME/.local/bin"
  printf 'elsewhere\n' >"$DOT_TMP/elsewhere"
  ln -s "$DOT_TMP/elsewhere" "$HOME/.local/bin/dot"

  run_hook "$DOT_ROOT/core" apply.sh
  [ "$status" -eq 0 ]
  [ "$(cat "$DOT_TMP/elsewhere")" = elsewhere ]
  [ ! -L "$HOME/.local/bin/dot" ]
  grep -qF "DOT_ROOT=\"$DOT_ROOT\"" "$HOME/.local/bin/dot"
}

@test "core apply.sh rewrites a shim it generated for another checkout, with no backup" {
  mkdir -p "$HOME/.local/bin"
  printf '#!/usr/bin/env bash\n# Generated by core/apply.sh. Points at the repo you installed from.\nexport DOT_ROOT="/old/checkout"\nexec "$DOT_ROOT/bin/dot" "$@"\n' \
    >"$HOME/.local/bin/dot"

  run_hook "$DOT_ROOT/core" apply.sh
  [ "$status" -eq 0 ]
  says write '~/.local/bin/dot'
  [ ! -e "$DOT_STATE/backups" ]
  grep -qF "DOT_ROOT=\"$DOT_ROOT\"" "$HOME/.local/bin/dot"
}

@test "claude-code: remove.sh leaves a settings.json it never wrote alone, silently" {
  mkdir -p "$HOME/.claude"
  printf '{"model":"mine","theme":"dark"}\n' >"$HOME/.claude/settings.json"
  local before
  before=$(home_snapshot)

  run_hook "$DOT_ROOT/modules/claude-code" remove.sh
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ "$before" = "$(home_snapshot)" ]
  [ "$(cat "$HOME/.claude/settings.json")" = '{"model":"mine","theme":"dark"}' ]
}

@test "claude-code: remove.sh leaves a settings.json with lists of its own alone, silently" {
  mkdir -p "$HOME/.claude"
  printf '{"permissions":{"allow":["Bash(ls *)"],"ask":[]},"a":[1]}\n' >"$HOME/.claude/settings.json"
  local before
  before=$(home_snapshot)

  run_hook "$DOT_ROOT/modules/claude-code" remove.sh
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ "$before" = "$(home_snapshot)" ]
  [ "$(cat "$HOME/.claude/settings.json")" = '{"permissions":{"allow":["Bash(ls *)"],"ask":[]},"a":[1]}' ]
}

@test "claude-code: remove.sh is silent on a foreign settings.json it cannot read" {
  mkdir -p "$HOME/.claude"
  printf '[]\n' >"$HOME/.claude/settings.json"
  run_hook "$DOT_ROOT/modules/claude-code" remove.sh
  [ "$status" -eq 0 ]
  [ -z "$output" ]

  printf '{"model":"mine"}\n' >"$HOME/.claude/settings.json"
  no_jq
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "claude-code: remove.sh leaves values equal to ours alone where nothing proves it ran" {
  mkdir -p "$HOME/.claude"
  with_plugins context7@claude-plugins-official
  printf '{"theirs":1}\n' >"$HOME/.claude/settings.json"
  run_hook "$DOT_ROOT/modules/claude-code" apply.sh
  [ "$status" -eq 0 ]
  local before
  before=$(cat "$HOME/.claude/settings.json")

  run_hook "$DOT_ROOT/modules/claude-code" remove.sh
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ "$(cat "$HOME/.claude/settings.json")" = "$before" ]
}

@test "claude-code: remove.sh takes back its keys while the module's link proves it ran" {
  linked_statusline
  with_plugins context7@claude-plugins-official
  printf '{"theirs":1}\n' >"$HOME/.claude/settings.json"
  run_hook "$DOT_ROOT/modules/claude-code" apply.sh
  [ "$status" -eq 0 ]

  with_plugins
  run_hook "$DOT_ROOT/modules/claude-code" remove.sh
  [ "$status" -eq 0 ]
  says remove "this module's keys"
  [ "$(jq -c . "$HOME/.claude/settings.json")" = '{"theirs":1}' ]
}

@test "claude-code: permission rules join the user's own, and remove takes back only ours" {
  with_signed_in
  linked_statusline
  with_plugins context7@claude-plugins-official
  printf '%s\n' '{"permissions":{"ask":["Bash(rm *)"],"deny":["Read(~/.secret)"]}}' \
    >"$HOME/.claude/settings.json"

  run_hook "$DOT_ROOT/modules/claude-code" apply.sh
  [ "$status" -eq 0 ]
  run jq -r '.permissions.ask | index("Bash(rm *)"), index("Bash(npm install *)")' "$HOME/.claude/settings.json"
  [ "${lines[0]}" = 0 ]
  [ "${lines[1]}" != null ]
  [ "$(jq -r '.permissions.deny | sort | join(" ")' "$HOME/.claude/settings.json")" = "Read(~/.npmrc) Read(~/.secret)" ]

  run_hook "$DOT_ROOT/modules/claude-code" doctor.sh
  [ "$status" -eq 0 ]

  run_hook "$DOT_ROOT/modules/claude-code" remove.sh
  [ "$(jq -c '.permissions | {ask, deny}' "$HOME/.claude/settings.json")" = '{"ask":["Bash(rm *)"],"deny":["Read(~/.secret)"]}' ]
}

@test "claude-code: a rule of ours added a second time is not added twice" {
  with_signed_in
  mkdir -p "$HOME/.claude"
  printf '{}\n' >"$HOME/.claude/settings.json"
  run_hook "$DOT_ROOT/modules/claude-code" apply.sh
  local first
  first=$(cat "$HOME/.claude/settings.json")

  run_hook "$DOT_ROOT/modules/claude-code" apply.sh
  [ "$first" = "$(cat "$HOME/.claude/settings.json")" ]
  [ "$(jq '.permissions.ask | length' "$HOME/.claude/settings.json")" = "$(jq '.permissions.ask | unique | length' "$HOME/.claude/settings.json")" ]
}

@test "claude-code doctor reports a permission rule of ours the user took out" {
  with_signed_in
  mkdir -p "$HOME/.claude"
  printf '{}\n' >"$HOME/.claude/settings.json"
  run_hook "$DOT_ROOT/modules/claude-code" apply.sh

  local tmp="$HOME/.claude/x"
  jq '.permissions.ask -= ["Bash(brew install *)"] | .permissions.ask += ["Bash(mine *)"]' "$HOME/.claude/settings.json" >"$tmp"
  mv "$tmp" "$HOME/.claude/settings.json"

  run_hook "$DOT_ROOT/modules/claude-code" doctor.sh
  [ "$status" -ne 0 ]
  [[ $output == *".permissions.ask differs"* ]]
}

@test "claude-code: a list of objects is still replaced whole, so a changed hook is not doubled" {
  with_signed_in
  mkdir -p "$HOME/.claude"
  printf '%s\n' '{"hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"old"}]}]}}' \
    >"$HOME/.claude/settings.json"

  run_hook "$DOT_ROOT/modules/claude-code" apply.sh
  [ "$(jq '.hooks.PreToolUse | length' "$HOME/.claude/settings.json")" = 1 ]
  [[ $(jq -r '.hooks.PreToolUse[0].hooks[0].command' "$HOME/.claude/settings.json") == *git-guard.sh ]]
}

retired_group() { jq -c '.[0]' "$DOT_ROOT/modules/claude-code/data/retired.json"; }
MINE='{"hooks":[{"type":"command","command":"mine"}]}'

@test "claude-code: apply takes out the retired hook and its link, and keeps yours beside it" {
  with_signed_in
  mkdir -p "$HOME/.claude/hooks"
  ln -s "$DOT_ROOT/modules/claude-code/home/.claude/hooks/keep-awake.sh" "$HOME/.claude/hooks/keep-awake.sh"
  printf '{"hooks":{"SessionStart":[%s,%s]}}\n' "$(retired_group)" "$MINE" >"$HOME/.claude/settings.json"

  run_hook "$DOT_ROOT/modules/claude-code" apply.sh
  says write '~/.claude/settings.json ('
  [ "$(jq -c .hooks.SessionStart "$HOME/.claude/settings.json")" = "[$MINE]" ]
  [ ! -L "$HOME/.claude/hooks/keep-awake.sh" ]

  printf '{"hooks":{"SessionStart":[%s]}}\n' "$(retired_group)" >"$HOME/.claude/settings.json"
  run_hook "$DOT_ROOT/modules/claude-code" apply.sh
  [ "$(jq '.hooks | has("SessionStart")' "$HOME/.claude/settings.json")" = false ]
}

@test "claude-code: an edited copy of the retired hook is left, and doctor names it" {
  with_signed_in
  mkdir -p "$HOME/.claude"
  printf '{"hooks":{"SessionStart":[%s]}}\n' "$(retired_group | jq -c '.hooks[0].timeout = 99')" >"$HOME/.claude/settings.json"

  run_hook "$DOT_ROOT/modules/claude-code" apply.sh
  [ "$(jq '.hooks.SessionStart[0].hooks[0].timeout' "$HOME/.claude/settings.json")" = 99 ]
  run_hook "$DOT_ROOT/modules/claude-code" doctor.sh
  [ "$status" -eq 1 ]
  [[ $output == *"no longer ships"* ]]
}

@test "claude-code: remove takes out the retired hook on a Mac that never applied since" {
  linked_statusline
  printf '{"theirs":1,"hooks":{"SessionStart":[%s]}}\n' "$(retired_group)" >"$HOME/.claude/settings.json"
  run_hook "$DOT_ROOT/modules/claude-code" remove.sh
  [ "$(jq -c . "$HOME/.claude/settings.json")" = '{"theirs":1}' ]
}

@test "claude-code: a keep-awake.sh link of your own is left alone" {
  mkdir -p "$HOME/.claude/hooks"
  ln -s /elsewhere "$HOME/.claude/hooks/keep-awake.sh"
  run_hook "$DOT_ROOT/modules/claude-code" apply.sh
  [ -L "$HOME/.claude/hooks/keep-awake.sh" ]
}

@test "claude-code: the desktop theme is a mod with real files, at the path settings.json names" {
  local dir
  mkdir -p "$HOME/.claude"
  run_hook "$DOT_ROOT/modules/claude-code" apply.sh
  dir=$(jq -r .env.CLAUDE_CODE_PLUGIN_DIRS "$HOME/.claude/settings.json")
  [ -f "$dir/.claude-plugin/plugin.json" ]
  [ -f "$dir/hooks/$(jq -r '.modules[0]' "$dir/hooks/hooks.json")" ]
  [ -z "$(find "$dir" -type l)" ]
}
