#!/usr/bin/env bats

load helper

setup() {
  setup_sandbox
  PLUGINS="$HOME/.docker/cli-plugins"
  mkdir -p "$PLUGINS"
}

remove() {
  run env ${1:+PATH="$1"} ${DOT_BREW_BIN:+DOT_BREW_BIN="$DOT_BREW_BIN"} \
    DOT_ROOT="$DOT_ROOT" HOME="$HOME" \
    DOT_CONFIG="$DOT_CONFIG" DOT_STATE="$DOT_STATE" DOT_DRY_RUN=0 \
    DOT_MODULE=containers DOT_MODULE_DIR="$DOT_ROOT/modules/containers" \
    "$BASH" "$DOT_ROOT/modules/containers/remove.sh"
}

no_brew() {
  mkdir -p "$DOT_TMP/nobrew"
  ln -sf /usr/bin/readlink /usr/bin/dirname "$DOT_TMP/nobrew/"
  DOT_BREW_BIN="$DOT_TMP/no-such-brew" remove "$DOT_TMP/nobrew"
}

apply() {
  run env PATH="$DOT_TMP/bin:$PATH" DOT_ROOT="$DOT_ROOT" HOME="$HOME" \
    DOT_CONFIG="$DOT_CONFIG" DOT_STATE="$DOT_STATE" DOT_DRY_RUN="${1:-0}" \
    DOT_MODULE=containers DOT_MODULE_DIR="$DOT_ROOT/modules/containers" \
    "$BASH" "$DOT_ROOT/modules/containers/apply.sh"
}

with_prefix() {
  mkdir -p "$DOT_TMP/bin"
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "%s"\n' "$DOT_TMP/brew" >"$DOT_TMP/bin/brew"
  chmod +x "$DOT_TMP/bin/brew"
  mkdir -p "$DOT_TMP/brew/lib/docker/cli-plugins"
}

@test "apply: both plugins are linked, and the run says where" {
  with_prefix
  local dir="$DOT_TMP/brew/lib/docker/cli-plugins"
  printf '#!/bin/sh\n' >"$dir/docker-compose"
  printf '#!/bin/sh\n' >"$dir/docker-buildx"
  chmod +x "$dir/docker-compose" "$dir/docker-buildx"

  apply
  [ "$status" -eq 0 ]
  [ -L "$PLUGINS/docker-compose" ]
  [ -L "$PLUGINS/docker-buildx" ]
  says link '~/.docker/cli-plugins/docker-compose'
}

@test "apply: a plugin Homebrew never installed is named, not skipped quietly" {
  with_prefix
  local dir="$DOT_TMP/brew/lib/docker/cli-plugins"
  printf '#!/bin/sh\n' >"$dir/docker-compose"
  chmod +x "$dir/docker-compose"

  apply
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  says plugins 'docker-buildx is not installed -- brew bundle should have. Run: dot apply'
  [ -L "$PLUGINS/docker-compose" ]
  [ ! -e "$PLUGINS/docker-buildx" ]
}

@test "apply: a dry run names the links and makes none" {
  with_prefix
  local dir="$DOT_TMP/brew/lib/docker/cli-plugins"
  printf '#!/bin/sh\n' >"$dir/docker-compose"
  printf '#!/bin/sh\n' >"$dir/docker-buildx"
  chmod +x "$dir/docker-compose" "$dir/docker-buildx"
  local before
  before=$(home_snapshot)

  apply 1
  [ "$status" -eq 0 ]
  says link '~/.docker/cli-plugins/docker-compose'
  [ "$(home_snapshot)" = "$before" ]
}

@test "apply: no Homebrew at all stops before it guesses a path" {
  mkdir -p "$DOT_TMP/empty"
  run env PATH="$DOT_TMP/empty" DOT_BREW_BIN="$DOT_TMP/no-such-brew" \
    DOT_ROOT="$DOT_ROOT" HOME="$HOME" \
    DOT_CONFIG="$DOT_CONFIG" DOT_STATE="$DOT_STATE" DOT_DRY_RUN=0 \
    DOT_MODULE=containers DOT_MODULE_DIR="$DOT_ROOT/modules/containers" \
    "$BASH" "$DOT_ROOT/modules/containers/apply.sh"
  [ "$status" -ne 0 ]
  [[ $output == *"Homebrew is not on PATH"* ]]
  [ ! -e "$PLUGINS/docker-compose" ]
}

with_template_link() {
  mkdir -p "$HOME/.colima/_templates"
  ln -s "$DOT_ROOT/modules/containers/home/.colima/_templates/default.yaml" \
    "$HOME/.colima/_templates/default.yaml"
}

@test "remove: a link into Homebrew's prefix is taken back" {
  command -v brew >/dev/null 2>&1 || skip 'no Homebrew on this machine'
  local dir
  dir="$(brew --prefix)/lib/docker/cli-plugins"
  ln -s "$dir/docker-compose" "$PLUGINS/docker-compose"
  with_template_link

  remove
  [ ! -L "$PLUGINS/docker-compose" ]
}

@test "remove: without the template link, a plugin link into Homebrew's prefix is left alone" {
  command -v brew >/dev/null 2>&1 || skip 'no Homebrew on this machine'
  local dir
  dir="$(brew --prefix)/lib/docker/cli-plugins"
  ln -s "$dir/docker-compose" "$PLUGINS/docker-compose"
  mkdir -p "$HOME/.colima/_templates"
  printf 'theirs\n' >"$HOME/.colima/_templates/default.yaml"

  remove
  [ -L "$PLUGINS/docker-compose" ]
  [ -z "$output" ]
}

@test "remove: a link Docker Desktop put there is left alone, silently" {
  command -v brew >/dev/null 2>&1 || skip 'no Homebrew on this machine'
  ln -s /Applications/Docker.app/Contents/Resources/cli-plugins/docker-buildx \
    "$PLUGINS/docker-buildx"
  with_template_link

  remove
  [ -L "$PLUGINS/docker-buildx" ]
  [ -z "$output" ]
}

@test "remove: a real file where a plugin link would be is never touched" {
  printf 'mine\n' >"$PLUGINS/docker-compose"
  remove
  [ "$(cat "$PLUGINS/docker-compose")" = "mine" ]
}

@test "remove: with no Homebrew to prove ownership, the links are named" {
  ln -s /somewhere/docker-compose "$PLUGINS/docker-compose"
  with_template_link

  no_brew
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"docker-compose"* ]]
  [ -L "$PLUGINS/docker-compose" ]
}

@test "remove: with no Homebrew and no links, nothing is claimed" {
  no_brew
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

doctor() {
  mkdir -p "$DOT_TMP/bin"
  printf '#!/usr/bin/env bash\nexit 1\n' >"$DOT_TMP/bin/colima"
  chmod +x "$DOT_TMP/bin/colima"

  run env "$@" HOME="$HOME" DOT_ROOT="$DOT_ROOT" PATH="$DOT_TMP/bin:$PATH" \
    "$BASH" "$DOT_ROOT/modules/containers/doctor.sh"
}

@test "the DOCKER_HOST doctor.sh wants is the one .zshenv exports" {
  local from_zshenv from_doctor
  from_zshenv=$(sed -n 's/^ *export DOCKER_HOST="\(.*\)"$/\1/p' \
    "$DOT_ROOT/modules/zsh/home/.zshenv")
  from_doctor=$(sed -n 's/^ *want_host="\(.*\)"$/\1/p' \
    "$DOT_ROOT/modules/containers/doctor.sh")

  [ -n "$from_zshenv" ] || {
    echo 'no DOCKER_HOST export in modules/zsh/home/.zshenv'
    return 1
  }
  [ -n "$from_doctor" ] || {
    echo 'no want_host assignment in modules/containers/doctor.sh'
    return 1
  }
  [ "$from_zshenv" = "$from_doctor" ] || {
    echo "zshenv: $from_zshenv"
    echo "doctor: $from_doctor"
    return 1
  }
}

@test "the socket override doctor.sh wants is the one .zshenv exports" {
  local from_zshenv from_doctor
  from_zshenv=$(sed -n 's/^ *export TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE=\(.*\)$/\1/p' \
    "$DOT_ROOT/modules/zsh/home/.zshenv")
  from_doctor=$(sed -n "s/^ *want_override='\\(.*\\)'\$/\\1/p" \
    "$DOT_ROOT/modules/containers/doctor.sh")

  [ -n "$from_zshenv" ] || {
    echo 'no TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE export in modules/zsh/home/.zshenv'
    return 1
  }
  [ -n "$from_doctor" ] || {
    echo 'no want_override assignment in modules/containers/doctor.sh'
    return 1
  }
  [ "$from_zshenv" = "$from_doctor" ] || {
    echo "zshenv: $from_zshenv"
    echo "doctor: $from_doctor"
    return 1
  }
}

@test "doctor: no VM yet says nothing about DOCKER_HOST" {
  doctor -u DOCKER_HOST -u TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE
  [[ $output != *"DOCKER_HOST"* ]]
}

@test "doctor: the right env passes once a VM exists" {
  mkdir -p "$HOME/.colima/default"
  doctor -u DOCKER_HOST -u TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE \
    DOCKER_HOST="unix://$HOME/.colima/default/docker.sock" \
    TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE=/var/run/docker.sock
  [[ $output == *"DOCKER_HOST"*"set for Testcontainers"* ]]
}

@test "doctor: missing env fails without a next shell to blame" {
  mkdir -p "$HOME/.colima/default"
  doctor -u DOCKER_HOST -u TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"not set"* ]]
}

@test "doctor: missing env is excused once .zshenv is linked" {
  mkdir -p "$HOME/.colima/default"
  mkdir -p "$(dirname "$HOME/.zshenv")"
  ln -s "$DOT_ROOT/modules/zsh/home/.zshenv" "$HOME/.zshenv"

  doctor -u DOCKER_HOST -u TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE
  [[ $output == *"next shell"* ]]
  [[ $output != *"not set"* ]]
}

with_colima() {
  mkdir -p "$DOT_TMP/bin"
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >>"%s"\nexit 0\n' "$DOT_TMP/colima-calls" >"$DOT_TMP/bin/colima"
  chmod +x "$DOT_TMP/bin/colima"
}

remove_vm() {
  run env PATH="$DOT_TMP/bin:$PATH" DOT_ROOT="$DOT_ROOT" HOME="$HOME" \
    DOT_CONFIG="$DOT_CONFIG" DOT_STATE="$DOT_STATE" DOT_DRY_RUN="${1:-0}" \
    DOT_MODULE=containers DOT_MODULE_DIR="$DOT_ROOT/modules/containers" \
    "$BASH" "$DOT_ROOT/modules/containers/remove.sh"
}

@test "remove: a dry run and a real run name the colima stop alike" {
  with_colima
  with_template_link
  mkdir -p "$HOME/.colima/default"

  remove_vm 1
  local dry=$output
  ! grep -q '^stop' "$DOT_TMP/colima-calls"

  remove_vm
  [ "$dry" = "$output" ]
  [[ $output == *'colima stop'* ]]
  grep -q '^stop' "$DOT_TMP/colima-calls"
}

@test "remove: a VM on a Mac that never ran this module is not stopped, and not mentioned" {
  with_colima
  mkdir -p "$HOME/.colima/default"

  remove_vm
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  ! grep -q '^stop' "$DOT_TMP/colima-calls" 2>/dev/null
}

@test "remove: colima is never asked before a VM exists" {
  with_colima
  with_template_link

  remove_vm
  [ ! -e "$DOT_TMP/colima-calls" ]
}

@test "doctor: colima is never asked before a VM exists" {
  with_colima
  run env -u DOCKER_HOST HOME="$HOME" DOT_ROOT="$DOT_ROOT" PATH="$DOT_TMP/bin:$PATH" \
    "$BASH" "$DOT_ROOT/modules/containers/doctor.sh"
  [[ $output == *"no VM yet"* ]]
  [ ! -e "$DOT_TMP/colima-calls" ]
}

@test "doctor: a DOCKER_HOST pointing elsewhere is named, not excused by a next shell" {
  mkdir -p "$HOME/.colima/default"
  ln -s "$DOT_ROOT/modules/zsh/home/.zshenv" "$HOME/.zshenv"

  doctor -u DOCKER_HOST -u TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE \
    DOCKER_HOST=tcp://elsewhere:2375 TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE=/var/run/docker.sock
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"tcp://elsewhere:2375"* ]]
  [[ $output != *"next shell"* ]]
}

@test "doctor: a wrong socket override is named, not excused by a next shell" {
  mkdir -p "$HOME/.colima/default"
  ln -s "$DOT_ROOT/modules/zsh/home/.zshenv" "$HOME/.zshenv"

  doctor -u DOCKER_HOST -u TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE \
    DOCKER_HOST="unix://$HOME/.colima/default/docker.sock" TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE=/tmp/x.sock
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"/tmp/x.sock"* ]]
  [[ $output != *"next shell"* ]]
}

@test "doctor: a .zshenv linked somewhere else does not excuse a missing DOCKER_HOST" {
  mkdir -p "$HOME/.colima/default"
  printf 'true\n' >"$DOT_TMP/other-zshenv"
  ln -s "$DOT_TMP/other-zshenv" "$HOME/.zshenv"

  doctor -u DOCKER_HOST -u TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"not set"* ]]
}

@test "template: the keys colima would zero to something other than its own default are stated" {
  local t="$DOT_ROOT/modules/containers/home/.colima/_templates/default.yaml"
  grep -qE '^cpuType: host' "$t"
  grep -qE '^  dnsHosts:' "$t"
  grep -qE '^    host\.docker\.internal: host\.lima\.internal' "$t"
}

@test "doctor: a missing VM is a step that starts one" {
  with_colima
  run env -u DOCKER_HOST DOT_UI_RECORDS=1 HOME="$HOME" DOT_ROOT="$DOT_ROOT" PATH="$DOT_TMP/bin:$PATH" \
    "$BASH" "$DOT_ROOT/modules/containers/doctor.sh"
  [ "$(todos | cut -d'|' -f2,3,5)" = 'run|colima|colima start' ]
  [ ! -e "$DOT_TMP/colima-calls" ]
}
