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

@test "plugins: claude is not given the terminal install.sh hands over" {
  with_plugins
  printf '#!/usr/bin/env bash\ncat >"%s"\n' "$DOT_TMP/claude-stdin" >"$CLAUDE"

  hook apply <<<typed
  [ "$status" -eq 0 ]
  [ -e "$DOT_TMP/claude-stdin" ]
  [ ! -s "$DOT_TMP/claude-stdin" ]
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

claude_key() {
  with_settings 'git_key = true'
  mkdir -p "$HOME/.ssh"
  ssh-keygen -q -t ed25519 -N "${1:-}" -C claude-code -f "$HOME/.ssh/claude_github"
}

claude_env() {
  jq -r '.env | to_entries[] | "\(.key)=\(.value)"' "$HOME/.claude/settings.json"
}

in_session() {
  local vars
  mapfile -t vars < <(claude_env)
  env "${vars[@]}" SSH_AUTH_SOCK= "$@"
}

@test "git key: without one nothing is written, and git in a session is unchanged" {
  hook apply
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.config/git/config.claude" ]
  run in_session git config --get user.signingkey
  [ "$status" -eq 1 ]
  [ -z "$output" ]
}

@test "git key: a session signs with it past the user's own signer, and the git module verifies it" {
  claude_key
  ssh-keygen -q -t ed25519 -N '' -f "$DOT_TMP/own"
  printf '#!/bin/sh\nexit 1\n' >"$BIN/op-ssh-sign"
  chmod +x "$BIN/op-ssh-sign"
  cat >"$DOT_CONFIG" <<TOML
schema = 1
[user]
name = "A"
email = "a@example.com"
[modules]
enabled = ["claude-code", "git"]
[settings.git]
signingkey = "$(cut -d' ' -f1,2 "$DOT_TMP/own.pub")"
[settings.claude-code]
git_key = true
TOML
  hook apply
  env DOT_OP_SSH_SIGN="$BIN/op-ssh-sign" DOT_MODULE=git DOT_MODULE_DIR="$DOT_ROOT/modules/git" \
    "$BASH" "$DOT_ROOT/modules/git/apply.sh"
  cp "$DOT_ROOT/modules/git/home/.config/git/config" "$HOME/.config/git/config"

  git init -q "$DOT_TMP/repo"
  cd "$DOT_TMP/repo"
  run git commit -q --allow-empty -m terminal
  [ "$status" -ne 0 ]
  in_session git commit -q --allow-empty -m session
  git -c gpg.ssh.program=ssh-keygen verify-commit HEAD
}

@test "git key: a session reaches GitHub over ssh with that key only" {
  claude_key
  hook apply
  git init -q "$DOT_TMP/repo"
  cd "$DOT_TMP/repo"
  git remote add origin https://github.com/a/b.git
  [ "$(in_session git remote get-url origin)" = git@github.com:a/b.git ]
  [ "$(git remote get-url origin)" = https://github.com/a/b.git ]

  printf '#!/bin/sh\nprintf "%%s\\n" "$@" >"%s"\nexit 1\n' "$DOT_TMP/ssh-args" >"$BIN/ssh"
  chmod +x "$BIN/ssh"
  PATH="$BIN:$PATH" in_session git ls-remote origin || true
  grep -qxF "$HOME/.ssh/claude_github" "$DOT_TMP/ssh-args"
  grep -qxF IdentityAgent=none "$DOT_TMP/ssh-args"
  grep -qxF StrictHostKeyChecking=accept-new "$DOT_TMP/ssh-args"
  grep -qxF git@github.com "$DOT_TMP/ssh-args"
}

@test "git key: one with a passphrase is refused, so commits keep working" {
  claude_key secret
  hook apply
  says git '~/.ssh/claude_github has a passphrase or cannot be read'
  [ ! -e "$HOME/.config/git/config.claude" ]
  with_keychain 0
  doctor
  says git '~/.ssh/claude_github has a passphrase or cannot be read'
}

@test "git key: a dry run announces the config and writes nothing" {
  claude_key
  hook apply 1
  says write '~/.config/git/config.claude'
  [ ! -e "$HOME/.config/git/config.claude" ]
}

@test "git key: doctor sees a missing config, a healthy one, and a key that is gone" {
  with_keychain 0
  claude_key
  doctor
  says git '~/.config/git/config.claude is missing or differs'
  hook apply
  doctor
  says git 'Claude Code signs and pushes with ~/.ssh/claude_github'
  rm "$HOME/.ssh/claude_github"
  doctor
  says git '~/.config/git/config.claude names a key that is gone'
  hook apply
  [ ! -e "$HOME/.config/git/config.claude" ]
}

@test "git key: a config this repo did not write is neither overwritten nor removed" {
  claude_key
  mkdir -p "$HOME/.config/git"
  echo mine >"$HOME/.config/git/config.claude"
  hook apply
  says keep '~/.config/git/config.claude -- not generated by this repo'
  hook remove
  [ "$(<"$HOME/.config/git/config.claude")" = mine ]
}

@test "git key: doctor does not send a config of your own to an apply that keeps it" {
  with_keychain 0
  claude_key
  mkdir -p "$HOME/.config/git"
  echo mine >"$HOME/.config/git/config.claude"

  doctor
  says git "~/.config/git/config.claude is not this repo's, so git_key does nothing"
  [[ $output != *'differs from data/gitconfig'* ]]
}

@test "remove: the real run announces the settings edit in the words its dry run uses" {
  linked_statusline
  hook remove 1
  local planned
  planned=$(grep 'settings.json' <<<"$output")
  [ -n "$planned" ]
  hook remove 0
  [[ $output == *"$planned"* ]]
}

@test "git key: remove takes the config back and leaves the key, saying so" {
  claude_key
  linked_statusline
  hook apply
  hook remove
  says 'left alone' '~/.ssh/claude_github'
  [ ! -e "$HOME/.config/git/config.claude" ]
  [ -f "$HOME/.ssh/claude_github" ]
  run jq -e 'has("env")' "$HOME/.claude/settings.json"
  [ "$output" = false ]
}

github_lists() {
  local kind
  for kind in keys ssh_signing_keys; do echo '[]' >"$DOT_TMP/$kind.json"; done
  for kind in "$@"; do
    printf '[{"key": "%s"}]\n' "$(cut -d' ' -f1,2 "$HOME/.ssh/claude_github.pub")" >"$DOT_TMP/$kind.json"
  done
  printf '#!/usr/bin/env bash\nfor url; do :; done\nurl=${url%%%%\\?*}\n[[ $url == */users/ada/* ]] || exit 7\ncat "%s/${url##*/}.json"; printf "\\n200"\n' \
    "$DOT_TMP" >"$DOT_TMP/curl"
  chmod +x "$DOT_TMP/curl"
  export DOT_CURL_BIN="$DOT_TMP/curl"
}

registered_key() {
  with_keychain 0
  claude_key
  printf '\n[user]\nemail = "42+ada@users.noreply.github.com"\n' >>"$DOT_CONFIG"
  hook apply
}

@test "git key: with git_key off a key is left unused, and a config from before is taken back" {
  with_keychain 0
  claude_key
  hook apply
  [ -f "$HOME/.config/git/config.claude" ]
  with_settings 'git_key = false'
  doctor
  says git 'git_key is off, but ~/.config/git/config.claude is still there'
  hook apply
  [ ! -e "$HOME/.config/git/config.claude" ]
  [ -f "$HOME/.ssh/claude_github" ]
  doctor
  [[ $output != *git_key* && $output != *claude_github* ]]
}

@test "git key: git_key without a key is a warning with the command, and apply makes none" {
  with_keychain 0
  with_settings 'git_key = true'
  hook apply
  says git 'git_key is on, but there is no ~/.ssh/claude_github'
  [ ! -e "$HOME/.ssh/claude_github" ]
  doctor
  says git 'git_key is on, but there is no ~/.ssh/claude_github'
  [[ $output == *"ssh-keygen -t ed25519 -N '' -C claude-code -f ~/.ssh/claude_github"* ]]
}

@test "git key: doctor names each kind GitHub does not have the key as" {
  registered_key
  github_lists keys ssh_signing_keys
  doctor
  says git 'GitHub has the key for both pushing and signing'
  github_lists keys
  doctor
  says git 'GitHub does not have ~/.ssh/claude_github.pub as: Signing Key'
  github_lists
  doctor
  says git 'GitHub does not have ~/.ssh/claude_github.pub as: Authentication Key, Signing Key'
}

@test "git key: a .pub file with no key in it is never found on GitHub" {
  registered_key
  github_lists
  printf 'ssh-ed25519\n' >"$HOME/.ssh/claude_github.pub"
  doctor
  [[ $output != *'GitHub has the key'* ]]
}

@test "git key: an empty .pub file is a finding, not a crash of the check" {
  registered_key
  github_lists
  : >"$HOME/.ssh/claude_github.pub"
  doctor
  [[ $output != *'doctor.sh:'* ]]
  [[ $output == *'auth'* ]]
}

@test "git key: no answer from GitHub, or no username to ask for, is not called green" {
  registered_key
  doctor
  says git 'not checked on GitHub -- no usable answer'
  [[ $output != *'GitHub has the key'* ]]
  sed -i '' "s/^email = .*/email = \"ada@example.com\"/" "$DOT_CONFIG"
  github_lists keys ssh_signing_keys
  doctor
  says git 'not checked on GitHub -- needs the .pub file, and a noreply address'
}

@test "git key: the step adds only the kinds GitHub lacks, and needs gh" {
  export DOT_UI_RECORDS=1
  registered_key
  github_lists keys
  printf '#!/bin/sh\n' >"$BIN/gh"
  chmod +x "$BIN/gh"
  doctor
  [[ $(todos | grep 'Claude key') == *'gh auth refresh'*'--type signing'* ]]
  [[ $(todos | grep 'Claude key') != *'--type authentication'* ]]

  github_lists keys ssh_signing_keys
  doctor
  [[ $(todos) != *'Claude key'* ]]
}

@test "auth: a missing sign-in is a step" {
  export DOT_UI_RECORDS=1
  with_keychain 44
  doctor
  [[ $(todos) == *'run|Claude|'*'|claude auth login' ]]
}
