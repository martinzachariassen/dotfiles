#!/usr/bin/env bats

load helper

setup() {
  setup_sandbox
  with_plugins context7@claude-plugins-official

  DOT_DRY_RUN=0 env DOT_ROOT="$DOT_ROOT" HOME="$HOME" \
    DOT_CONFIG="$DOT_CONFIG" DOT_STATE="$DOT_STATE" DOT_DRY_RUN=0 \
    DOT_MODULE=claude-code DOT_MODULE_DIR="$DOT_ROOT/modules/claude-code" \
    "$BASH" "$DOT_ROOT/modules/claude-code/apply.sh" >/dev/null 2>&1

  BIN="$DOT_TMP/bin"
  CALLS="$DOT_TMP/calls"
  CLAUDE="$BIN/claude"
  mkdir -p "$BIN"
  : >"$CALLS"
  printf '#!/usr/bin/env bash\necho "claude $*" >>"%s"\n' "$CALLS" >"$CLAUDE"
  chmod +x "$CLAUDE"
}

teardown() { teardown_sandbox; }

doctor() {
  run env PATH="$BIN:$PATH" DOT_ROOT="$DOT_ROOT" HOME="$HOME" \
    DOT_CONFIG="$DOT_CONFIG" DOT_STATE="$DOT_STATE" \
    ANTHROPIC_API_KEY="${API_KEY:-}" \
    ANTHROPIC_AUTH_TOKEN="${AUTH_TOKEN:-}" \
    CLAUDE_CODE_USE_BEDROCK="${USE_BEDROCK:-}" \
    CLAUDE_CODE_USE_VERTEX="${USE_VERTEX:-}" \
    DOT_CLAUDE_KEYCHAIN="${KEYCHAIN:-}" \
    DOT_MODULE=claude-code DOT_MODULE_DIR="$DOT_ROOT/modules/claude-code" \
    "$BASH" "$DOT_ROOT/modules/claude-code/doctor.sh"
}

hook() {
  local name=$1 dry=${2:-0}
  run env PATH="$BIN:$PATH" DOT_ROOT="$DOT_ROOT" HOME="$HOME" \
    DOT_CONFIG="$DOT_CONFIG" DOT_STATE="$DOT_STATE" DOT_DRY_RUN="$dry" \
    DOT_CLAUDE_BIN="$CLAUDE" DOT_CLAUDE_KEYCHAIN="${KEYCHAIN:-}" DOT_COLUMNS=400 \
    DOT_MODULE=claude-code DOT_MODULE_DIR="$DOT_ROOT/modules/claude-code" \
    "$BASH" "$DOT_ROOT/modules/claude-code/$name.sh"
}

linked_statusline() {
  mkdir -p "$HOME/.claude"
  ln -sf "$DOT_ROOT/modules/claude-code/home/.claude/statusline.sh" "$HOME/.claude/statusline.sh"
}

with_settings() {
  printf 'schema = 1\n\n[modules]\nenabled = ["claude-code"]\n\n[settings.claude-code]\n%s\n' \
    "$1" >"$DOT_CONFIG"
}

with_keychain() {
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >>"%s"\nexit %s\n' \
    "$DOT_TMP/security-calls" "$1" >"$BIN/security"
  chmod +x "$BIN/security"
}

@test "auth: a keychain item is a machine that is signed in" {
  with_keychain 0
  doctor
  [ "$status" -eq 0 ]
  says auth 'signed in'
}

@test "auth: no keychain item names the command that creates one" {
  with_keychain 44
  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"claude auth login"* ]]
}

@test "auth: the keychain item it looked for is named, being the fragile half" {
  with_keychain 44
  doctor
  [[ $output == *"Claude Code-credentials"* ]]
}

@test "auth: the item name is an input, so a machine can follow it when it moves" {
  with_keychain 44
  KEYCHAIN='Claude Code-credentials-v2'
  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *'Claude Code-credentials-v2'* ]]
  [[ $(cat "$DOT_TMP/security-calls") == *'Claude Code-credentials-v2'* ]]
}

@test "auth: an API key in the environment is a signed-in machine too" {
  with_keychain 44
  API_KEY=sk-ant-not-a-real-key
  doctor
  [ "$status" -eq 0 ]
  says auth 'ANTHROPIC_API_KEY is set'
}

@test "auth: a bearer token is a signed-in machine too" {
  with_keychain 44
  AUTH_TOKEN=not-a-real-token
  doctor
  [ "$status" -eq 0 ]
  says auth 'ANTHROPIC_AUTH_TOKEN is set'
}

@test "auth: a machine pointed at Bedrock is not a machine that owes a login" {
  with_keychain 44
  USE_BEDROCK=1
  doctor
  [ "$status" -eq 0 ]
  says auth 'pointed at Bedrock, which brings its own credentials'
}

@test "auth: the same for Vertex" {
  with_keychain 44
  USE_VERTEX=1
  doctor
  [ "$status" -eq 0 ]
  says auth 'pointed at Vertex AI, which brings its own credentials'
}

@test "auth: a variable set to 0 is not a cloud provider" {
  with_keychain 44
  USE_BEDROCK=0
  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"claude auth login"* ]]
}

@test "auth: auth_check = false is the way out when the item is renamed" {
  with_settings 'auth_check = false'
  with_keychain 44
  doctor
  [ "$status" -eq 0 ]
  [[ $output != *auth* ]]
}

@test "auth: the check speaks by default, with no settings table at all" {
  with_keychain 44
  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
}

@test "auth: the secret itself is never read" {
  with_keychain 0
  doctor
  [ "$status" -eq 0 ]
  local calls
  calls=$(cat "$DOT_TMP/security-calls")
  [[ $calls == *"find-generic-password"* ]]
  [[ $calls != *" -w"* ]]
}

@test "auth: the check writes nothing, keychain or not" {
  with_keychain 44
  local before
  before=$(home_snapshot)
  doctor
  [ "$(home_snapshot)" = "$before" ]
}

@test "plugins: apply installs Context7 at user scope, only when it is missing" {
  with_plugins

  hook apply
  [ "$status" -eq 0 ]
  grep -qx 'claude plugin install context7@claude-plugins-official --scope user' "$CALLS"
  [[ $output =~ installed\ +plugin\ context7@claude-plugins-official ]]

  : >"$CALLS"
  with_plugins context7@claude-plugins-official
  hook apply
  [ "$status" -eq 0 ]
  [ ! -s "$CALLS" ]
  says plugins '1 Claude Code plugin installed'
}

@test "plugins: one installed only for a project is installed for the user" {
  mkdir -p "$HOME/.claude/plugins"
  printf '{"version":2,"plugins":{"context7@claude-plugins-official":[{"scope":"project"}]}}\n' \
    >"$HOME/.claude/plugins/installed_plugins.json"

  hook apply
  grep -qx 'claude plugin install context7@claude-plugins-official --scope user' "$CALLS"
}

@test "plugins: a failed install keeps what claude said, and is a failure" {
  with_plugins
  printf '#!/usr/bin/env bash\necho "Failed to install plugin: marketplace not found"\nexit 1\n' >"$CLAUDE"

  hook apply
  [ "$status" -ne 0 ]
  [[ $output == *'marketplace not found'* ]]
  says plugin 'context7@claude-plugins-official did not install'
}

@test "plugins: without the claude CLI apply fails, and a dry run only announces" {
  with_plugins
  CLAUDE="$DOT_TMP/no-claude"

  hook apply 1
  [ "$status" -eq 0 ]
  says plugin context7@claude-plugins-official

  hook apply
  [ "$status" -ne 0 ]
  says plugin 'context7@claude-plugins-official waits for the claude CLI'
}

@test "plugins: doctor is green once Context7 is installed" {
  with_keychain 0
  hook doctor
  [ "$status" -eq 0 ]
  says plugins 'context7 installed in Claude Code'
}

@test "plugins: doctor fails on a missing plugin when claude is there to install it" {
  with_keychain 0
  with_plugins

  hook doctor
  [ "$status" -ne 0 ]
  says plugins 'not in Claude Code: context7@claude-plugins-official -- run: dot apply'
}

@test "plugins: without the claude CLI doctor does not check, and does not call it green" {
  with_keychain 0
  with_plugins
  CLAUDE="$DOT_TMP/no-claude"

  hook doctor
  [ "$status" -eq 0 ]
  ! says plugins 'context7 installed in Claude Code'
}

@test "plugins: doctor never invokes claude" {
  with_keychain 0
  with_plugins
  hook doctor
  [ ! -s "$CALLS" ]
}

@test "plugins: remove names the plugin it leaves, and uninstalls nothing" {
  linked_statusline

  hook remove
  says 'left alone' 'Claude Code plugins: context7@claude-plugins-official'
  [[ $output == *'claude plugin uninstall context7@claude-plugins-official'* ]]
  [ ! -s "$CALLS" ]
}

@test "plugins: remove is silent about them on a Mac that never enabled claude-code" {
  hook remove
  [[ $output != *'Claude Code plugins'* ]]
}

@test "settings: every hook command names a script this module links, and it runs" {
  local cmd path n=0
  while IFS= read -r cmd; do
    path=${cmd//\"\$HOME\"/}
    path="$DOT_ROOT/modules/claude-code/home$path"
    [ -x "$path" ] || {
      echo "a hook in data/settings.json points at nothing this module ships: $cmd"
      return 1
    }
    n=$((n + 1))
  done < <(jq -r '.hooks[][].hooks[].command' "$DOT_ROOT/modules/claude-code/data/settings.json")
  [ "$n" -gt 0 ]
}

@test "doctor: without jq it fails and names what depends on it" {
  mkdir -p "$DOT_TMP/nojq"
  run env -i PATH="$DOT_TMP/nojq" HOME="$HOME" DOT_ROOT="$DOT_ROOT" DOT_RUN_ID="$DOT_RUN_ID" \
    DOT_MODULE=claude-code DOT_MODULE_DIR="$DOT_ROOT/modules/claude-code" \
    "$BASH" "$DOT_ROOT/modules/claude-code/doctor.sh"
  [ "$status" -eq 1 ]
  says jq 'not installed'
}

@test "doctor: a missing settings.json fails and says how to make it" {
  with_keychain 0
  rm "$HOME/.claude/settings.json"
  doctor
  [ "$status" -eq 1 ]
  says settings '~/.claude/settings.json does not exist -- run: dot apply'
}
