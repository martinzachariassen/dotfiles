#!/usr/bin/env bats

load helper

setup() {
  setup_sandbox
  SCRIPT="$DOT_ROOT/modules/claude-code/home/.claude/hooks/keep-awake.sh"
  BIN="$DOT_TMP/bin"
  CALLS="$DOT_TMP/calls"
  GO="$DOT_TMP/go"
  GONE="$DOT_TMP/gone"
  mkdir -p "$BIN"
  mkfifo "$CALLS" "$GO"
  exec 7<>"$CALLS" 8<>"$GO"
  screen No
  stub ioreg "cat '$DOT_TMP/screen'"
  # Opened both ways: once the test has closed its end, a one-way open would block for ever.
  stub sleep "echo tick 1<>'$CALLS'; [ -e '$GONE' ] || read -r -t 10 _ <>'$GO'"
  stub caffeinate "tail -f /dev/null &
trap \"kill \$!; echo 'released \$*' 1<>'$CALLS'; exit\" TERM
echo \"\$*\" 1<>'$CALLS'
wait"
  stub pgrep 'exit 1'
  ancestor /opt/homebrew/bin/claude
}

teardown() {
  touch "$GONE"
  echo go >&8
  if [ -n "${WATCHER:-}" ]; then wait "$WATCHER" || true; fi
}

stub() {
  printf '#!/usr/bin/env bash\n%s\n' "$2" >"$BIN/$1"
  chmod +x "$BIN/$1"
}

ancestor() {
  stub ps "case \"\$*\" in
  '-p 4242') [ ! -e '$GONE' ] ;;
  '-o comm= -p 4242') echo '$1' ;;
  '-o ppid= -p 4242') echo 1 ;;
  '-o comm= '*) echo /bin/sh ;;
  '-o ppid= '*) echo ' 4242' ;;
esac"
}

screen() { echo "  \"IOConsoleLocked\" = $1" >"$DOT_TMP/screen"; }

keep_awake() { run env PATH="$BIN:$PATH" "$BASH" "$SCRIPT" 3>&- 7>&- 8>&-; }

watch_claude() {
  env PATH="$BIN:$PATH" "$BASH" "$SCRIPT" --watch 4242 3>&- 7>&- 8>&- &
  WATCHER=$!
}

# The processes report in any order, so one round is compared as a set.
expect_calls() {
  local line got='' want
  want=$(printf '%s\n' "$@" | sort)
  for _ in "$@"; do
    read -r -t 5 line <&7
    got+=$line$'\n'
  done
  got=$(printf '%s' "$got" | sort)
  [ "$got" = "$want" ]
}

# The marker is written after the hook returned, so a call it made in the foreground comes first.
no_call() {
  echo none >&7
  expect_calls none
}

@test "keep-awake: the hook returns and leaves a watcher on the claude above it" {
  keep_awake
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  expect_calls '-i -w 4242' '-d -w 4242' tick
}

@test "keep-awake: locking releases the display only, and unlocking holds it again" {
  watch_claude
  expect_calls '-i -w 4242' '-d -w 4242' tick
  screen Yes
  echo go >&8
  expect_calls 'released -d -w 4242' tick
  echo go >&8
  expect_calls tick
  screen No
  echo go >&8
  expect_calls '-d -w 4242' tick
  echo go >&8
  expect_calls tick
}

@test "keep-awake: a session started behind a locked screen leaves the display alone" {
  screen Yes
  watch_claude
  expect_calls '-i -w 4242' tick
}

@test "keep-awake: a lock state that cannot be read counts as unlocked" {
  stub ioreg 'exit 1'
  watch_claude
  expect_calls '-i -w 4242' '-d -w 4242' tick
}

@test "keep-awake: the watcher ends with claude and releases everything" {
  watch_claude
  expect_calls '-i -w 4242' '-d -w 4242' tick
  touch "$GONE"
  echo go >&8
  expect_calls 'released -i -w 4242' 'released -d -w 4242'
}

@test "keep-awake: a stopped watcher releases everything" {
  watch_claude
  expect_calls '-i -w 4242' '-d -w 4242' tick
  kill "$WATCHER"
  echo go >&8
  expect_calls 'released -i -w 4242' 'released -d -w 4242'
}

@test "keep-awake: a session already watched gets no second watcher" {
  stub pgrep "[[ \$2 == 'keep-awake\\.sh --watch 4242\$' ]]"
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
