# shellcheck shell=bash

[[ -n ${__DOT_SH:-} ]] && return 0
__DOT_SH=1

if ((BASH_VERSINFO[0] < 5)); then
  printf 'dotfiles needs bash 5 or newer; this is %s. Run: brew install bash\n' \
    "$BASH_VERSION" >&2
  exit 1
fi

if [[ -z ${DOT_ROOT:-} ]]; then
  DOT_ROOT=$(CDPATH='' cd -P "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
fi
export DOT_ROOT

# core/apply.sh and uninstall.sh bake this path into generated scripts; refusing
# once here beats escaping in each of them.
if [[ $DOT_ROOT != "${DOT_ROOT//[\"\`\$\\]/}" || $DOT_ROOT == *[$'\n\t']* ]]; then
  printf 'dotfiles: the repo path contains a character that cannot be quoted safely:\n  %s\nMove the checkout somewhere with no " ` $ \\ tab or newline in its path.\n' \
    "$DOT_ROOT" >&2
  exit 1
fi

DOT_CONFIG_HOME=${XDG_CONFIG_HOME:-$HOME/.config}
DOT_STATE_HOME=${XDG_STATE_HOME:-$HOME/.local/state}
DOT_CONFIG=${DOT_CONFIG:-$DOT_CONFIG_HOME/dotfiles/config.toml}
DOT_STATE=${DOT_STATE:-$DOT_STATE_HOME/dotfiles}
export DOT_CONFIG DOT_STATE

DOT_DRY_RUN=${DOT_DRY_RUN:-0}
export DOT_DRY_RUN

DOT_RUN_ID=${DOT_RUN_ID:-$(date +%Y%m%d-%H%M%S)-$$}
export DOT_RUN_ID

source "$DOT_ROOT/lib/ui.sh"
source "$DOT_ROOT/lib/config.sh"
source "$DOT_ROOT/lib/fs.sh"
source "$DOT_ROOT/lib/brew.sh"
source "$DOT_ROOT/lib/modules.sh"
source "$DOT_ROOT/lib/wizard.sh"

# On a first run the shim is not on the calling shell's PATH yet.
dot_cmd() {
  if command -v dot >/dev/null 2>&1; then
    printf 'dot\n'
  else
    printf '%q\n' "$DOT_ROOT/bin/dot"
  fi
}

__DOT_REPORTED=0
__dot_on_err() {
  # Captured first: the guards below overwrite BASH_COMMAND.
  local status=$? cmd=$BASH_COMMAND src=${BASH_SOURCE[1]:-$0} line=${BASH_LINENO[0]}
  ((BASH_SUBSHELL == 0)) || return 0
  ((__DOT_REPORTED)) && return 0
  __DOT_REPORTED=1
  __ui_render fail '' "${src#"$DOT_ROOT"/}:$line: $cmd (exit $status)" >&2
  return 0
}

# bats installs its own ERR trap; replacing it hides the failing assertion.
if [[ -z $(trap -p ERR) ]]; then
  set -o errtrace
  trap __dot_on_err ERR
fi

__dot_on_exit() {
  local status=$?

  __brew_stop
  ui_unwatch

  # Drained here so `die` is covered too, or the transcript loses its last lines.
  if [[ -n ${__DOT_TEE_PID:-} ]]; then
    exec 1>&3 2>&4
    # A die inside an apply group: bash still holds the stdout it saved for the
    # group's redirect, and sed would wait for that copy forever.
    if [[ -n ${__DOT_GROUP_FIFO:-} ]]; then
      local fd
      for fd in {10..19}; do eval "exec $fd>&-"; done
    fi
    wait "$__DOT_TEE_PID" 2>/dev/null || true
  fi

  # A normal finish removes each of these itself; a die or a crash ends here.
  local tmp
  for tmp in "${__UI_TALLY:-}" "${__DOT_GROUP_FIFO:-}" "${__DOT_GROUP_SETTLE:-}" "${__checks_sink:-}" "${__BREW_EXPECT:-}"; do
    if [[ -n $tmp ]]; then rm -f "$tmp"; fi
  done

  if [[ ${DOT_FAILURES:-0} -gt 0 ]]; then
    exit 1
  fi
  # A crash can carry the warning's status (jq exits 3 on a bad program), and
  # the driver would count it as a warning.
  if ((status == DOT_STATUS_WARN && __DOT_REPORTED)); then
    exit 1
  fi
  if ((status == 0 && ${DOT_WARNINGS:-0} > 0 && ${__DOT_EXIT_WARN:-1})); then
    exit "$DOT_STATUS_WARN"
  fi
  exit "$status"
}

if [[ -z $(trap -p EXIT) ]]; then
  trap __dot_on_exit EXIT
fi
