# shellcheck shell=bash

setup_sandbox() {
  DOT_TMP=$(mktemp -d)
  export DOT_TMP

  export HOME="$DOT_TMP/home"
  export DOT_STATE="$DOT_TMP/state"
  export DOT_CONFIG="$DOT_TMP/config.toml"
  export DOT_DRY_RUN=0
  mkdir -p "$HOME"

  export XDG_CONFIG_HOME="$HOME/.config"
  export XDG_STATE_HOME="$HOME/.local/state"
  mkdir -p "$DOT_TMP/CommandLineTools/usr/bin"
  printf '#!/bin/sh\n' >"$DOT_TMP/CommandLineTools/usr/bin/git"
  printf '#!/bin/sh\necho %q\n' "$DOT_TMP/CommandLineTools" >"$DOT_TMP/sandbox-xcode-select"
  chmod +x "$DOT_TMP/CommandLineTools/usr/bin/git" "$DOT_TMP/sandbox-xcode-select"
  export DOT_XCODE_SELECT="$DOT_TMP/sandbox-xcode-select"
  export DOT_CORESIM_ROOT="$DOT_TMP/no-coresimulator"
  export DOT_CLAUDE_BIN="$DOT_TMP/no-claude"

  mkdir -p "$DOT_TMP/sandbox-brew"
  cat >"$DOT_TMP/sandbox-brew/brew" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >>"$DOT_TMP/brew-calls"
case \$1 in
  --prefix) printf '%s\n' "$DOT_TMP/homebrew" ;;
  shellenv) printf 'export PATH="%s:\$PATH"\n' "$DOT_TMP/sandbox-brew" ;;
esac
exit 0
EOF
  chmod +x "$DOT_TMP/sandbox-brew/brew"
  export DOT_BREW_BIN="$DOT_TMP/sandbox-brew/brew"

  printf '#!/bin/sh\nexit 7\n' >"$DOT_TMP/sandbox-curl"
  chmod +x "$DOT_TMP/sandbox-curl"
  export DOT_CURL_BIN="$DOT_TMP/sandbox-curl"

  local kept=("$DOT_TMP/sandbox-brew") dir
  while IFS= read -r dir; do
    if [[ $dir != */mise/shims ]]; then kept+=("$dir"); fi
  done < <(tr ':' '\n' <<<"$PATH")
  PATH=$(
    IFS=:
    printf '%s' "${kept[*]}"
  )
  export PATH

  DOT_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  export DOT_ROOT
  # shellcheck source=../lib/dot.sh
  source "$DOT_ROOT/lib/dot.sh"

  DOT_N_LINKED=0 DOT_N_RELINKED=0 DOT_N_BACKED_UP=0 DOT_N_UNCHANGED=0
  DOT_FAILURES=0 DOT_WARNINGS=0

  export DOT_RUN_ID="test-$BATS_TEST_NUMBER"
}

teardown_sandbox() {
  [[ -n ${DOT_TMP:-} && -d $DOT_TMP ]] && rm -rf "$DOT_TMP"
  return 0
}

with_plugins() {
  mkdir -p "$HOME/.claude/plugins"
  local id json='{"version": 2, "plugins": {}}'
  for id in "$@"; do
    json=$(jq --arg id "$id" '.plugins[$id] = [{scope: "user", version: "1.0.0"}]' <<<"$json")
  done
  printf '%s\n' "$json" >"$HOME/.claude/plugins/installed_plugins.json"
}

says() {
  local squeezed
  squeezed=$(tr -s ' ' <<<"$output")
  [[ $squeezed == *"$1 $2"* ]]
}

home_snapshot() {
  local p
  find "$HOME" -path "$HOME/Library" -prune -o -print0 | sort -z |
    while IFS= read -r -d '' p; do
      if [[ -L $p ]]; then
        printf 'link %s -> %s\n' "$p" "$(readlink "$p")"
      elif [[ -f $p ]]; then
        printf 'file %s %s\n' "$p" "$(shasum -a 256 <"$p" | cut -d' ' -f1)"
      else
        printf 'node %s\n' "$p"
      fi
    done
}

fixture_module() {
  local dir="$DOT_TMP/modules/$1"
  mkdir -p "$dir/home"
  printf '%s\n' "$dir"
}

fixture_file() {
  local dir=$1 rel=$2 content=${3:-content}
  mkdir -p "$(dirname "$dir/home/$rel")"
  printf '%s\n' "$content" >"$dir/home/$rel"
}

json_parses() {
  jq -e . "$1" >/dev/null 2>&1 && return 0
  sed 's|^[[:space:]]*//.*$||' "$1" |
    perl -0pe 's/,(\s*[}\]])/$1/g' |
    jq -e . >/dev/null 2>&1
}

pass_core_checks() {
  DOT_DRY_RUN=0 bash "$DOT_ROOT/core/apply.sh" >/dev/null
  export PATH="$HOME/.local/bin:$PATH"
}

with_git() {
  mkdir -p "$DOT_TMP/stub"
  cat >"$DOT_TMP/stub/git" <<STUB
#!/usr/bin/env bash
printf '%s\\n' "\$*" >>"$DOT_TMP/git-calls"
case "\$*" in
  *"rev-parse --git-dir"*) [[ -n "${GIT_NOT_A_REPO:-}" ]] && exit 128; echo .git ;;
  *"status --porcelain"*) printf '%s' "${GIT_DIRTY:-}" ;;
  *"pull --ff-only"*) echo "pulling"; exit ${GIT_PULL:-0} ;;
  *"fetch"*) exit ${GIT_FETCH:-0} ;;
  *"--abbrev-ref"*) [[ -n "${GIT_NO_UPSTREAM:-}" ]] && exit 1; echo origin/main ;;
  *"rev-list"*) [[ -n "${GIT_REVLIST_FAILS:-}" ]] && exit 1; printf '%s\\n' "${GIT_COUNTS:-0	0}" ;;
esac
STUB
  printf '#!/usr/bin/env bash\nexit 0\n' >"$DOT_TMP/stub/brew"
  chmod +x "$DOT_TMP/stub/git" "$DOT_TMP/stub/brew"
}
