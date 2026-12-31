#!/usr/bin/env bats

load helper

setup() {
  setup_sandbox

  BIN="$DOT_TMP/stub"
  TRIPPED="$DOT_TMP/tripped"
  mkdir -p "$BIN"

  local cmd
  for cmd in xcode-select brew git curl sudo sleep; do
    printf '#!/bin/sh\nprintf "%%s\\n" "%s $*" >>"%s"\nexit 1\n' \
      "$cmd" "$TRIPPED" >"$BIN/$cmd"
    chmod +x "$BIN/$cmd"
  done

  printf '#!/bin/sh\ncase ${1:-} in -s) echo "${STUB_OS:-Darwin}";; -m) echo "${STUB_ARCH:-arm64}";; esac\n' \
    >"$BIN/uname"
  printf '#!/bin/sh\necho "${STUB_UID:-501}"\n' >"$BIN/id"
  printf '#!/bin/sh\necho "${STUB_ARM64:-0}"\n' >"$BIN/sysctl"
  chmod +x "$BIN/uname" "$BIN/id" "$BIN/sysctl"
  stub_git_runs
}

# A warm machine with the real git, one remote and one checkout of it.
real_checkout() {
  local tool
  stub_warm_machine
  rm -r "$DOT_TMP/checkout"
  for tool in dirname mkdir rmdir mv; do ln -s "$(command -v "$tool")" "$BIN/$tool"; done
  ln -sf "$(command -v git)" "$BIN/git"

  export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$HOME/.gitconfig"
  git config --global user.name T
  git config --global user.email t@example.invalid
  git config --global init.defaultBranch main
  git init -q "$DOT_TMP/remote"
  mkdir "$DOT_TMP/remote/bin"
  echo one >"$DOT_TMP/remote/bin/dot"
  git -C "$DOT_TMP/remote" add .
  git -C "$DOT_TMP/remote" commit -qm one
  git clone -q "$DOT_TMP/remote" "$DOT_TMP/checkout"
}

remote_moves_on() {
  echo two >"$DOT_TMP/remote/bin/dot"
  git -C "$DOT_TMP/remote" commit -qam two
}

update() {
  bootstrap DOTFILES_BREW_PREFIX="$BREW_PREFIX" DOTFILES_REPO="$DOT_TMP/remote" GIT_CONFIG_NOSYSTEM=1 \
    GIT_ALLOW_PROTOCOL=file "$@"
}

stub_git_runs() {
  printf '#!/bin/sh\n[ "$1" = --version ] && exit 0\nprintf "%%s\\n" "git $*" >>"%s"\nexit 1\n' \
    "$TRIPPED" >"$BIN/git"
}

bootstrap() {
  run env -i PATH="$BIN" HOME="$HOME" \
    DOTFILES_DIR="$DOT_TMP/checkout" \
    "$@" "$BASH" "$DOT_ROOT/install.sh" 3>&-
}

assert_went_no_further() {
  [ "$status" -ne 0 ]
  [ ! -f "$TRIPPED" ] || {
    echo "the guard did not stop the run; install.sh went on to call:"
    cat "$TRIPPED"
    return 1
  }
}

@test "guard: refuses a machine that is not macOS" {
  bootstrap STUB_OS=Linux
  [[ $output == *"macOS only"* ]]
  assert_went_no_further
}

@test "guard: refuses to run as root" {
  bootstrap STUB_UID=0
  [[ $output == *"as root"* ]]
  assert_went_no_further
}

@test "guard: refuses an Intel Mac, and says what it found" {
  bootstrap STUB_ARCH=x86_64
  [[ $output == *"Apple Silicon only"* ]]
  [[ $output == *"x86_64"* ]]
  assert_went_no_further
}

@test "guard: the guards pass on the machine this repo targets" {
  bootstrap
  [ -f "$TRIPPED" ]
  [[ $(cat "$TRIPPED") == xcode-select* ]]
  [[ $output != *"only"* ]]
}

stub_sleep() {
  printf '#!/bin/sh\nexec /bin/sleep "${STUB_SLEEP:-0}"\n' >"$BIN/sleep"
  chmod +x "$BIN/sleep"
}

stub_clt_present() {
  printf '#!/bin/sh\necho "%s"\n' "$BATS_RUN_TMPDIR/stubs/CommandLineTools" >"$BIN/xcode-select"
  chmod +x "$BIN/xcode-select"
}

stub_clt_appears_after() {
  cat >"$BIN/xcode-select" <<EOF
#!/bin/sh
if [ "\${1:-}" = "--install" ]; then
  printf 'xcode-select --install\n' >>"$TRIPPED"
  exit 0
fi
n=0
[ -f "$DOT_TMP/clt" ] && read n <"$DOT_TMP/clt"
n=\$((n + 1))
printf '%s\n' "\$n" >"$DOT_TMP/clt"
[ "\$n" -gt $1 ] && { echo "$BATS_RUN_TMPDIR/stubs/CommandLineTools"; exit 0; }
exit 1
EOF
  chmod +x "$BIN/xcode-select"
}

stub_cold_homebrew() {
  BREW_PREFIX="$DOT_TMP/nobrew"
  KEEPALIVE="$DOT_TMP/keepalive"
  KEEPALIVE_MAX=60
  mkdir -p "$BREW_PREFIX"
  mkfifo "$KEEPALIVE.go"
  # Held open: a fifo nobody has open drops what was written to it, and the
  # keep-alive may signal before the installer listens.
  exec {KEEPALIVE_FD}<>"$KEEPALIVE.go"

  cat >"$BIN/sudo" <<EOF
#!/bin/sh
case "\${1:-}" in
  -v) printf 'sudo -v\n' >>"$TRIPPED"; exit 0 ;;
  -n)
    n=0
    [ -f "$KEEPALIVE" ] && read n <"$KEEPALIVE"
    n=\$((n + 1))
    printf '%s\n' "\$n" >"$KEEPALIVE"
    if [ "\$n" -eq 1 ]; then
      echo "\$PPID" >"$KEEPALIVE.pid"
      echo go 1<>"$KEEPALIVE.go"
    fi
    [ "\$n" -ge $KEEPALIVE_MAX ] && exit 1
    exit 0
    ;;
esac
exit 0
EOF

  cat >"$BIN/curl" <<EOF
#!/bin/sh
printf '%s\\n' \\
  'printf "installer NONINTERACTIVE=%s shell=%s\\n" "\$NONINTERACTIVE" "\$BASH"' \\
  'exec 4<>"$KEEPALIVE.go"; read -t 5 -u 4 _ || :'
EOF
  chmod +x "$BIN/sudo" "$BIN/curl"
}

@test "cold: no Command Line Tools -- it triggers the installer, then waits" {
  stub_clt_appears_after 3
  stub_sleep
  mkdir -p "$DOT_TMP/nobrew"

  bootstrap DOTFILES_BREW_PREFIX="$DOT_TMP/nobrew"
  [[ $(cat "$TRIPPED") == *"xcode-select --install"* ]]
  [[ $output == *"click Install in the dialog"* ]]
  [ "$(cat "$DOT_TMP/clt")" -gt 3 ]
  [[ $output == *"[2/5]"* ]]
}

@test "progress: on a terminal every wait is the same line, and a failure shows its output" {
  stub_clt_appears_after 3
  stub_cold_homebrew
  stub_sleep

  bootstrap DOTFILES_BREW_PREFIX="$BREW_PREFIX" DOT_PROGRESS=1 STUB_SLEEP=0.05
  [[ $output =~ installing\ +the\ Command\ Line\ Tools\ +[-#]{12}\ +0:0 ]]
  [[ $output != *'....'* ]]
  [[ $output == *"installer NONINTERACTIVE=1"* ]]
}

@test "cold: Command Line Tools that never arrive time out, and stop the run" {
  stub_clt_appears_after 100000
  stub_sleep

  bootstrap
  [ "$status" -ne 0 ]
  [[ $output == *"Timed out waiting for Command Line Tools"* ]]
  [[ $output == *"re-run this script"* ]]
  [[ $output != *"[2/5]"* ]]
  [[ $(cat "$TRIPPED") != *"sudo"* ]]
}

@test "cold: no Homebrew -- sudo is primed and the installer gets what it needs" {
  stub_clt_present
  stub_cold_homebrew
  stub_sleep

  bootstrap DOTFILES_BREW_PREFIX="$BREW_PREFIX" STUB_SLEEP=0.05

  [[ $(cat "$TRIPPED") == *"sudo -v"* ]]
  [[ $output == *"installer NONINTERACTIVE=1"* ]]
  [[ $output == *"shell=/bin/bash"* ]]
}

@test "cold: the sudo keep-alive does not outlive the run" {
  stub_clt_present
  stub_cold_homebrew
  stub_sleep

  bootstrap DOTFILES_BREW_PREFIX="$BREW_PREFIX" STUB_SLEEP=0.05

  # The loop does not hold the output of `run`, so one left behind is still
  # counting here. It ends when killed, or at the wall.
  local n pid
  pid=$(cat "$KEEPALIVE.pid" 2>/dev/null || true)
  while [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; do :; done
  n=$(cat "$KEEPALIVE" 2>/dev/null || echo 0)
  [ "$n" -gt 0 ] || {
    echo 'the keep-alive never ran; this test would prove nothing'
    return 1
  }
  [ "$n" -lt "$KEEPALIVE_MAX" ] || {
    echo "the keep-alive ran to the wall ($n calls): install.sh never killed it"
    return 1
  }
}

@test "args: any argument is refused before anything runs" {
  run env -i PATH="$BIN" HOME="$HOME" DOTFILES_DIR="$DOT_TMP/checkout" \
    "$BASH" "$DOT_ROOT/install.sh" --dry-run
  [[ $output == *"takes no arguments"* ]]
  [[ $output == *"--dry-run"* ]]
  assert_went_no_further
}

@test "cold: a Homebrew installer that cannot be downloaded stops the run" {
  stub_clt_present
  stub_cold_homebrew
  stub_sleep
  printf '#!/bin/sh\nexit 22\n' >"$BIN/curl"

  bootstrap DOTFILES_BREW_PREFIX="$BREW_PREFIX"
  [ "$status" -ne 0 ]
  [[ $output == *"Could not download the Homebrew installer"* ]]
  [[ $output != *"[3/5]"* ]]
  [[ $(cat "$TRIPPED") != *"sudo -v"* ]]
}

@test "cold: an installer that leaves no brew behind stops the run" {
  stub_clt_present
  stub_cold_homebrew
  stub_sleep

  bootstrap DOTFILES_BREW_PREFIX="$BREW_PREFIX"
  [ "$status" -ne 0 ]
  [[ $output == *"$BREW_PREFIX/bin/brew is not there"* ]]
  [[ $output != *"[3/5]"* ]]
}

stub_warm_machine() {
  stub_clt_present
  BREW_PREFIX="$DOT_TMP/brew"
  mkdir -p "$BREW_PREFIX/bin" "$DOT_TMP/checkout/.git" "$DOT_TMP/checkout/bin"
  touch "$DOT_TMP/checkout/bin/dot"
  ln -s /usr/bin/sed "$BIN/sed"
  printf '#!/bin/sh\ncase $1 in --prefix) echo "%s" ;; esac\nexit 0\n' "$BREW_PREFIX" \
    >"$BREW_PREFIX/bin/brew"
  printf '#!/bin/sh\nexit 0\n' >"$BIN/git"
  printf '#!/bin/sh\nprintf "HANDOFF %%s\\n" "$*"\n' >"$BREW_PREFIX/bin/bash"
  chmod +x "$BREW_PREFIX/bin/brew" "$BREW_PREFIX/bin/bash" "$BIN/git"
  ln -sf "$BREW_PREFIX/bin/brew" "$BIN/brew"
}

@test "handoff: with no terminal it says what to run, instead of dying on /dev/tty" {
  stub_warm_machine

  run perl -MPOSIX -e 'POSIX::setsid(); exec @ARGV' \
    env -i PATH="$BIN" HOME="$HOME" DOTFILES_DIR="$DOT_TMP/checkout" \
    DOTFILES_BREW_PREFIX="$BREW_PREFIX" "$BASH" "$DOT_ROOT/install.sh" </dev/null
  [ "$status" -eq 1 ]
  [[ $output == *"[5/5]"* ]]
  [[ $output == *"No terminal available"* ]]
  [[ $output != *"Device not configured"* ]]
}

@test "bash 3.2: the script runs end to end under /bin/bash, which curl | bash uses" {
  stub_warm_machine

  run perl -MPOSIX -e 'POSIX::setsid(); exec @ARGV' \
    env -i PATH="$BIN" HOME="$HOME" DOTFILES_DIR="$DOT_TMP/checkout" \
    DOTFILES_BREW_PREFIX="$BREW_PREFIX" /bin/bash "$DOT_ROOT/install.sh" </dev/null
  [[ $output == *"[5/5]"* ]]
  [[ $output != *"syntax error"* ]]
  [[ $output != *"unbound variable"* ]]
}

@test "guard: a Rosetta terminal is told apart from an Intel Mac" {
  bootstrap STUB_ARCH=x86_64 STUB_ARM64=1
  [[ $output == *"runs under Rosetta"* ]]
  [[ $output != *"Apple Silicon only"* ]]
  assert_went_no_further
}

@test "download: install.sh cut short anywhere runs no command" {
  local size n out ran=''
  size=$(wc -c <"$DOT_ROOT/install.sh")
  rm "$BIN/git"
  for ((n = 1; n < size - 12; n += 211)); do
    head -c "$n" "$DOT_ROOT/install.sh" >"$DOT_TMP/cut"
    # Not `run`: a cut word exits 127, and its warning about that needs fd 3.
    out=$(env -i PATH="$BIN" HOME="$HOME" DOTFILES_DIR="$DOT_TMP/checkout" \
      /bin/bash "$DOT_TMP/cut" 2>&1 3>&-) || true
    if [[ $out == *"==>"* || -e $TRIPPED ]]; then ran+=" $n"; fi
  done
  [ -z "$ran" ] || {
    echo "cut at these bytes it still ran:$ran"
    return 1
  }
}

@test "download: a command that reads stdin does not swallow the rest of the script" {
  stub_warm_machine
  printf '#!/bin/sh\ncat >/dev/null\n' >"$BREW_PREFIX/bin/brew"
  ln -s /bin/cat "$BIN/cat"

  run perl -MPOSIX -e 'POSIX::setsid(); exec @ARGV' \
    env -i PATH="$BIN" HOME="$HOME" DOTFILES_DIR="$DOT_TMP/checkout" \
    DOTFILES_BREW_PREFIX="$BREW_PREFIX" /bin/bash <"$DOT_ROOT/install.sh"
  [[ $output == *"[5/5]"* ]]
}

@test "tools: a path whose tools are gone does not count as installed" {
  stub_warm_machine
  stub_sleep
  printf '#!/bin/sh\n[ "$1" = -p ] && echo "%s"\nexit 0\n' "$DOT_TMP/gone" >"$BIN/xcode-select"

  bootstrap DOTFILES_BREW_PREFIX="$BREW_PREFIX"
  [ "$status" -eq 1 ]
  [[ $output == *"Installing Xcode Command Line Tools"* ]]
  [[ $output == *"xcode-select --reset"* ]]
  [[ $output != *"[2/5]"* ]]
}

@test "tools: an installer that cannot start says why, and does not wait" {
  printf '#!/bin/sh\n[ "$1" = -p ] && exit 2\necho "not available from the server" >&2\nexit 1\n' \
    >"$BIN/xcode-select"

  bootstrap
  [ "$status" -eq 1 ]
  [[ $output == *"not available from the server"* ]]
  assert_went_no_further
}

@test "tools: a git that does not run stops the run with its reason" {
  stub_warm_machine
  printf '#!/bin/sh\necho "You have not agreed to the licence" >&2\nexit 69\n' >"$BIN/git"

  bootstrap DOTFILES_BREW_PREFIX="$BREW_PREFIX"
  [ "$status" -eq 1 ]
  [[ $output == *"You have not agreed"* ]]
  [[ $output == *"xcodebuild -license"* ]]
  [[ $output != *"[2/5]"* ]]
}

@test "homebrew: a refused sudo says what is needed, and downloads nothing to run" {
  stub_clt_present
  stub_cold_homebrew
  printf '#!/bin/sh\nexit 1\n' >"$BIN/sudo"

  bootstrap DOTFILES_BREW_PREFIX="$BREW_PREFIX"
  [ "$status" -eq 1 ]
  [[ $output == *"administrator account"* ]]
  [[ $output != *"installer NONINTERACTIVE"* ]]
}

@test "homebrew: an installer that fails is named" {
  stub_clt_present
  stub_cold_homebrew
  stub_sleep
  printf '#!/bin/sh\necho "exit 4"\n' >"$BIN/curl"

  bootstrap DOTFILES_BREW_PREFIX="$BREW_PREFIX"
  [ "$status" -eq 1 ]
  [[ $output == *"Homebrew's installer failed"* ]]
}

@test "homebrew: the keep-alive leaves nothing holding the output open" {
  stub_clt_present
  stub_cold_homebrew
  printf '#!/bin/sh\nexit 0\n' >"$BIN/sudo"
  # The installer waits on the fifo, so the run cannot end before sleep has looked.
  cat >"$BIN/sleep" <<EOF
#!/bin/sh
seen=free
[ -p /dev/stdout ] && seen=held
echo "\$seen" >"$DOT_TMP/stdout-is"
echo go 1<>"$KEEPALIVE.go"
exec /bin/sleep 1
EOF

  bootstrap DOTFILES_BREW_PREFIX="$BREW_PREFIX"
  [ "$(cat "$DOT_TMP/stdout-is")" = free ]
}

@test "homebrew: a brew that does not run stops the run" {
  stub_warm_machine
  printf '#!/bin/sh\necho "brew.sh: Permission denied" >&2\nexit 126\n' >"$BREW_PREFIX/bin/brew"

  bootstrap DOTFILES_BREW_PREFIX="$BREW_PREFIX"
  [ "$status" -eq 1 ]
  [[ $output == *"does not run"* ]]
  [[ $output != *"[3/5]"* ]]
}

@test "bash 5: a failed install says to re-run" {
  stub_warm_machine
  printf '#!/bin/sh\ncase $1 in list | install) exit 1 ;; esac\n' >"$BREW_PREFIX/bin/brew"

  bootstrap DOTFILES_BREW_PREFIX="$BREW_PREFIX"
  [ "$status" -eq 1 ]
  [[ $output == *"could not install bash"* ]]
  [[ $output != *"[4/5]"* ]]
}

@test "bash 5: installed but not linked is told apart from missing" {
  stub_warm_machine
  rm "$BREW_PREFIX/bin/bash"

  bootstrap DOTFILES_BREW_PREFIX="$BREW_PREFIX"
  [ "$status" -eq 1 ]
  [[ $output == *"brew link bash"* ]]
  [[ $output != *"[4/5]"* ]]
}

@test "clone: a failure names the repo and says to re-run" {
  stub_warm_machine
  rm -r "$DOT_TMP/checkout"
  ln -s /usr/bin/dirname /bin/mkdir "$BIN/"
  printf '#!/bin/sh\n[ "$1" = clone ] && exit 128\nexit 0\n' >"$BIN/git"

  bootstrap DOTFILES_BREW_PREFIX="$BREW_PREFIX" DOTFILES_REPO=https://example.invalid/x.git
  [ "$status" -eq 1 ]
  [[ $output == *"Could not clone https://example.invalid/x.git"* ]]
}

@test "path: a character the library refuses is refused before anything runs" {
  local c
  for c in '"' '`' '$' '\' $'\t' $'\n'; do
    bootstrap DOTFILES_DIR="$DOT_TMP/a${c}b"
    [[ $output == *"The repo cannot live at"* ]]
    assert_went_no_further

    run env DOT_ROOT="$DOT_TMP/a${c}b" bash "$DOT_ROOT/lib/dot.sh"
    [[ $output == *"cannot be quoted safely"* ]]
  done
}

@test "path: a relative one with a space is printed so that it can be pasted" {
  stub_warm_machine
  mkdir -p "$DOT_TMP/my dir"
  mv "$DOT_TMP/checkout" "$DOT_TMP/my dir/dot"
  cd "$DOT_TMP"

  run perl -MPOSIX -e 'POSIX::setsid(); exec @ARGV' \
    env -i PATH="$BIN" HOME="$HOME" DOTFILES_DIR="my dir/dot/" \
    DOTFILES_BREW_PREFIX="$BREW_PREFIX" "$BASH" "$DOT_ROOT/install.sh" </dev/null
  [[ $output == *"$(printf '%q' "$PWD/my dir/dot/bin/dot") apply"* ]]
}

@test "checkout: an untracked file does not block the update" {
  real_checkout
  remote_moves_on
  touch "$DOT_TMP/checkout/notes"

  update
  [ "$(cat "$DOT_TMP/checkout/bin/dot")" = two ]
  [[ $output == *"[5/5]"* ]]
}

@test "checkout: an uncommitted change still does" {
  real_checkout
  remote_moves_on
  echo mine >"$DOT_TMP/checkout/bin/dot"

  update
  [ "$status" -eq 1 ]
  [[ $output == *"uncommitted changes"* ]]
  [ "$(cat "$DOT_TMP/checkout/bin/dot")" = mine ]
}

@test "checkout: another repo at the path is refused before it is pulled" {
  real_checkout
  git -C "$DOT_TMP/remote" rm -q bin/dot
  git -C "$DOT_TMP/remote" commit -qm 'not ours'
  git -C "$DOT_TMP/checkout" pull -q
  echo later >"$DOT_TMP/remote/later"
  git -C "$DOT_TMP/remote" add .
  git -C "$DOT_TMP/remote" commit -qm later

  update
  [ "$status" -eq 1 ]
  [[ $output == *"not a complete checkout"* ]]
  [ ! -e "$DOT_TMP/checkout/later" ]
}

@test "checkout: one that follows another remote is named, without its credentials" {
  real_checkout
  update
  [[ $output != *"Note:"* ]]

  git -C "$DOT_TMP/checkout" remote set-url origin https://me:secret@example.invalid/x.git
  update
  [[ $output == *"follows example.invalid/x,"* ]]
}

@test "checkout: the https and ssh forms of one remote are the same repo" {
  real_checkout
  git -C "$DOT_TMP/checkout" remote set-url origin git@example.invalid:me/dot.git
  local url
  for url in https://example.invalid/me/dot.git ssh://git@example.invalid/me/dot https://example.invalid/me/dot/; do
    update DOTFILES_REPO="$url"
    [[ $output == *"[4/5]"* && $output != *"Note:"* ]]
  done
}

@test "checkout: a remote out of reach is not blamed on local commits" {
  real_checkout
  mv "$DOT_TMP/remote" "$DOT_TMP/away"

  update
  [ "$status" -eq 1 ]
  [[ $output == *"its reason is above"* ]]
  [[ $output != *"commits the remote does not"* ]]
  [[ $output != *"switch main"* ]]
}

@test "checkout: local commits are named when there are some" {
  real_checkout
  remote_moves_on
  git -C "$DOT_TMP/checkout" commit -q --allow-empty -m mine

  update
  [ "$status" -eq 1 ]
  [[ $output == *"commits the remote does not"* ]]
}

@test "checkout: off a branch that follows the remote, it says how to get back" {
  real_checkout
  git -C "$DOT_TMP/checkout" switch -q --detach

  update
  [ "$status" -eq 1 ]
  [[ $output == *"switch main"* ]]
}

@test "checkout: one git cannot read is not called clean, dirty or diverged" {
  real_checkout
  : >"$DOT_TMP/checkout/.git/HEAD"

  update
  [ "$status" -eq 1 ]
  [[ $output == *"git cannot read"* ]]
}

@test "checkout: a git worktree is a checkout" {
  real_checkout
  git -C "$DOT_TMP/checkout" worktree add -q -b wt "$DOT_TMP/wt" --track origin/main

  update DOTFILES_DIR="$DOT_TMP/wt"
  [[ $output == *"[5/5]"* ]]
}

@test "clone: an empty directory is used, one with a file in it is refused untouched" {
  real_checkout
  mkdir "$DOT_TMP/empty" "$DOT_TMP/full"
  touch "$DOT_TMP/full/mine"

  update DOTFILES_DIR="$DOT_TMP/empty"
  [ "$(cat "$DOT_TMP/empty/bin/dot")" = one ]
  [ -z "$(find "$DOT_TMP" -maxdepth 1 -name '*.partial.*')" ]

  update DOTFILES_DIR="$DOT_TMP/full"
  [ "$status" -eq 1 ]
  [[ $output == *"not a git checkout"* ]]
  [ -e "$DOT_TMP/full/mine" ]
}

@test "clone: a dangling link at the path is refused in plain words" {
  real_checkout
  ln -s "$DOT_TMP/nowhere" "$DOT_TMP/link"

  update DOTFILES_DIR="$DOT_TMP/link"
  [ "$status" -eq 1 ]
  [[ $output == *"not a git checkout"* ]]
  [ -L "$DOT_TMP/link" ]
}

@test "clone: one killed halfway does not stop the next run" {
  real_checkout
  rm "$BIN/git"
  cat >"$BIN/git" <<EOF
#!/bin/sh
[ "\$1" = clone ] || exit 0
for to; do :; done
/bin/mkdir -p "\$to/.git"
kill -9 \$\$
EOF
  chmod +x "$BIN/git"
  update DOTFILES_DIR="$DOT_TMP/new"
  [ "$status" -eq 1 ]

  ln -sf "$(command -v git)" "$BIN/git"
  update DOTFILES_DIR="$DOT_TMP/new"
  [ "$(cat "$DOT_TMP/new/bin/dot")" = one ]
}
