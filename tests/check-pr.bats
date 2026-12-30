#!/usr/bin/env bats

setup() {
  load helper
  setup_sandbox

  export REPO="$DOT_TMP/repo" CALLS="$DOT_TMP/gh-calls" STUBS="$DOT_TMP/stubs"
  mkdir -p "$REPO/tests" "$STUBS"
  cp "$DOT_ROOT/Makefile" "$REPO/Makefile"
  touch "$REPO/tests/one.bats"
  git -C "$REPO" init -q
  git -C "$REPO" add .
  git -C "$REPO" -c user.name=t -c user.email=t@example.invalid commit -qm one
  PR_HEAD=$(git -C "$REPO" rev-parse HEAD)
  export PR_HEAD

  local tool
  for tool in shellcheck shfmt bats; do stub "$tool" 'exit 0'; done
  stub gh 'printf "%s\n" "$*" >>"$CALLS"
if [ "$1" = pr ]; then [ -n "$PR_HEAD" ] && echo "$PR_HEAD"; fi'
}

stub() {
  printf '#!/bin/sh\n%s\n' "$2" >"$STUBS/$1"
  chmod +x "$STUBS/$1"
}

check_pr() {
  run env -u MAKEFLAGS -u MFLAGS -u MAKELEVEL PATH="$STUBS:$PATH" \
    make -C "$REPO" "$@" check-pr
}

posted() { grep -qF "statuses/$PR_HEAD -f context=check -f state=$1" "$CALLS"; }

refused() {
  [ "$status" -ne 0 ]
  [[ $output == *"$1"* ]]
  ! grep -q statuses "$CALLS" 2>/dev/null
}

@test "a green check is posted as success on the pull request's head" {
  check_pr
  [ "$status" -eq 0 ]
  posted success
}

@test "a red check is posted as failure, and fails" {
  stub shfmt 'exit 1'
  check_pr
  [ "$status" -ne 0 ]
  posted failure
}

@test "an untracked file is refused" {
  touch "$REPO/new"
  check_pr
  refused "uncommitted changes"
}

@test "a HEAD that is not the pull request's is refused" {
  PR_HEAD=0000000000000000000000000000000000000000
  check_pr
  refused "not the pull request's head"
}

@test "a branch without a pull request is refused" {
  PR_HEAD=''
  check_pr
  refused "no pull request found"
}

@test "a checkout that changes during the run gets no status" {
  stub shfmt 'touch edited-meanwhile'
  check_pr
  refused "changed during the run"
}

@test "a git that cannot answer is not a clean checkout" {
  stub git 'exit 128'
  check_pr
  refused ""
}

@test "make -n posts nothing" {
  check_pr -n
  [ "$status" -eq 0 ]
  [ ! -e "$CALLS" ]
}
