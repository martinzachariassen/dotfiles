#!/usr/bin/env bats

load helper

setup() {
  setup_sandbox
  SCRIPT="$DOT_ROOT/modules/claude-code/home/.claude/hooks/keep-awake.sh"
  BIN="$DOT_TMP/bin"
  CALLS="$DOT_TMP/calls"
  mkdir -p "$BIN"
  mkfifo "$CALLS"
  exec 7<>"$CALLS"
  stub caffeinate "echo \"\$*\" >\"$CALLS\""
  stub pgrep 'exit 1'
  ancestor /opt/homebrew/bin/claude
}

stub() {
  printf '#!/usr/bin/env bash\n%s\n' "$2" >"$BIN/$1"
  chmod +x "$BIN/$1"
}

ancestor() {
  stub ps "case \"\$2 \$4\" in
  'comm= 4242') echo '$1' ;;
  'ppid= 4242') echo 1 ;;
  comm=*) echo /bin/sh ;;
  ppid=*) echo ' 4242' ;;
esac"
}

keep_awake() { run env PATH="$BIN:$PATH" "$BASH" "$SCRIPT" 7>&-; }

# The marker is written after the hook returned, so a call it made in the foreground comes first.
no_call() {
  local line
  echo none >&7
  read -r -t 5 line <&7
  [ "$line" = none ]
}

@test "keep-awake: the display and the system stay awake until the claude above the hook exits" {
  local line
  keep_awake
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  read -r -t 5 line <&7
  [ "$line" = '-di -w 4242' ]
}

@test "keep-awake: a session already held awake gets no second caffeinate" {
  stub pgrep "[[ \$2 == '^caffeinate -di -w 4242\$' ]]"
  keep_awake
  [ "$status" -eq 0 ]
  no_call
}

@test "keep-awake: without a claude above it, it does nothing" {
  ancestor /sbin/launchd
  keep_awake
  [ "$status" -eq 0 ]
  no_call
}
