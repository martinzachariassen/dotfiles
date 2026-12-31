# shellcheck shell=bash

# Written once per run: macOS charges a first exec of each new script.
__sandbox_stubs() {
  local dir=$BATS_RUN_TMPDIR/stubs
  [[ -x $dir/brew/brew ]] && return 0
  local tmp=$dir.$$
  mkdir -p "$tmp/brew" "$tmp/CommandLineTools/usr/bin"
  printf '#!/bin/sh\n' >"$tmp/CommandLineTools/usr/bin/git"
  printf '#!/bin/sh\necho %q\n' "$dir/CommandLineTools" >"$tmp/xcode-select"
  cat >"$tmp/brew/brew" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"${DOT_TMP:?}/brew-calls"
case $1 in
  --prefix) printf '%s\n' "$DOT_TMP/homebrew" ;;
  shellenv) printf 'export PATH="%s:$PATH"\n' "${BASH_SOURCE[0]%/*}" ;;
esac
exit 0
STUB
  printf '#!/bin/sh\nexit 7\n' >"$tmp/curl"
  printf '#!/bin/sh\nexit 1\n' >"$tmp/pgrep"
  printf '#!/bin/sh\necho "1 sshd"\n' >"$tmp/ps"
  chmod +x "$tmp/CommandLineTools/usr/bin/git" "$tmp/xcode-select" "$tmp/brew/brew" "$tmp/curl" "$tmp/ps" "$tmp/pgrep"
  mv "$tmp" "$dir" 2>/dev/null || rm -rf "$tmp"
}

setup_sandbox() {
  export DOT_TMP=$BATS_TEST_TMPDIR

  export HOME="$DOT_TMP/home"
  export DOT_STATE="$DOT_TMP/state"
  export DOT_CONFIG="$DOT_TMP/config.toml"
  export DOT_DRY_RUN=0
  mkdir "$HOME"
  # Claude Code points git at its own key this way, and a test must not inherit it.
  unset GIT_CONFIG_COUNT
  # Nor find the real VM or runtimes through one of these.
  unset MISE_DATA_DIR XDG_DATA_HOME COLIMA_HOME

  export XDG_CONFIG_HOME="$HOME/.config"
  export XDG_STATE_HOME="$HOME/.local/state"

  __sandbox_stubs
  local stubs=$BATS_RUN_TMPDIR/stubs
  export DOT_XCODE_SELECT="$stubs/xcode-select"
  export DOT_CORESIM_ROOT="$DOT_TMP/no-coresimulator"
  export DOT_CLAUDE_BIN="$DOT_TMP/no-claude"
  export DOT_BREW_BIN="$stubs/brew/brew"
  export DOT_CURL_BIN="$stubs/curl"
  export DOT_PGREP_BIN="$stubs/pgrep"
  export DOT_PS_BIN="$stubs/ps"
  export DOT_XCRUN_BIN=/usr/bin/true

  local kept=("$stubs/brew") dir dirs
  IFS=: read -ra dirs <<<"$PATH"
  for dir in "${dirs[@]}"; do
    if [[ $dir != */mise/shims ]]; then kept+=("$dir"); fi
  done
  printf -v PATH '%s:' "${kept[@]}"
  export PATH=${PATH%:}

  export DOT_ROOT=${BATS_TEST_DIRNAME%/tests}
  export DOT_RUN_ID="test-$BATS_TEST_NUMBER"
  # shellcheck source=../lib/dot.sh
  DOT_COLUMNS=${DOT_COLUMNS:-80} source "$DOT_ROOT/lib/dot.sh"

  DOT_N_LINKED=0 DOT_N_RELINKED=0 DOT_N_BACKED_UP=0 DOT_N_UNCHANGED=0
  DOT_FAILURES=0 DOT_WARNINGS=0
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

# The steps a hook declared, one a line, fields split by |. Needs DOT_UI_RECORDS=1.
todos() { sed -n "s/^${__UI_RS}todo${__UI_FS}//p" <<<"$output" | tr "$__UI_FS" '|'; }

home_snapshot() {
  local p h f
  local -a paths=() files=()
  local -A sum=()
  while IFS= read -r -d '' p; do
    paths+=("$p")
    if [[ -f $p && ! -L $p ]]; then files+=("$p"); fi
  done < <({
    find "$HOME" -path "$HOME/Library" -prune -o -print0
    # The one folder there a module links into.
    find "$HOME/Library/Application Support/Code" -print0 2>/dev/null
  } | sort -z)
  if ((${#files[@]})); then
    while read -r h f; do sum[$f]=$h; done < <(shasum -a 256 -- "${files[@]}" 2>/dev/null)
  fi
  for p in "${paths[@]}"; do
    if [[ -L $p ]]; then
      printf 'link %s -> %s\n' "$p" "$(readlink "$p")"
    elif [[ -f $p ]]; then
      printf 'file %s %s\n' "$p" "${sum[$p]:-}"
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
  jsonc_to_json "$1" | jq -e . >/dev/null 2>&1
}

jsonc_to_json() {
  perl -0pe 's{("(?:[^"\\]|\\.)*")|//[^\n]*|/\*.*?\*/}{$1 // ""}gse;
    s{("(?:[^"\\]|\\.)*")|,(?=\s*[\}\]])}{$1 // ""}gse' "$1"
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
  *"status --porcelain"*) [[ -n "${GIT_STATUS_FAILS:-}" ]] && exit 128; printf '%s' "${GIT_DIRTY:-}" ;;
  *"pull --ff-only"*) echo "pulling"; exit ${GIT_PULL:-0} ;;
  *"fetch"*) exit ${GIT_FETCH:-0} ;;
  *"--abbrev-ref"*) [[ -n "${GIT_NO_UPSTREAM:-}" ]] && exit 1; echo origin/main ;;
  *"rev-list"*) [[ -n "${GIT_REVLIST_FAILS:-}" ]] && exit 1; printf '%s\\n' "${GIT_COUNTS:-0	0}" ;;
esac
STUB
  printf '#!/usr/bin/env bash\nexit 0\n' >"$DOT_TMP/stub/brew"
  chmod +x "$DOT_TMP/stub/git" "$DOT_TMP/stub/brew"
}
