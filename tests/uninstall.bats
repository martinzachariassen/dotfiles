#!/usr/bin/env bats

setup() {
  load helper
  setup_sandbox

  REPO="$DOT_TMP/repo"
  MODULE="$REPO/modules/demo"
  mkdir -p "$MODULE/home/.config/demo"
  printf 'description = "demo"\n' >"$MODULE/module.toml"
  printf 'content\n' >"$MODULE/home/.config/demo/kept.conf"
  DOT_ROOT="$REPO"
}

link_one() {
  modules_enabled_dirs() { printf '%s\n' "$MODULE"; }
  fs_link_tree "$MODULE"
}

@test "unlink: removes a symlink, and says so" {
  link_one
  run fs_unlink "$HOME/.config/demo/kept.conf"
  [ ! -e "$HOME/.config/demo/kept.conf" ]
  says unlink "~/.config/demo/kept.conf"
}

@test "unlink: leaves a real file alone, and does not claim otherwise" {
  mkdir -p "$HOME/.config/demo"
  printf 'mine\n' >"$HOME/.config/demo/kept.conf"
  run fs_unlink "$HOME/.config/demo/kept.conf"
  [ -f "$HOME/.config/demo/kept.conf" ]
  [ -z "$output" ]
}

@test "unlink: a dry run announces and changes nothing" {
  link_one
  DOT_DRY_RUN=1
  run fs_unlink "$HOME/.config/demo/kept.conf"
  [[ $output == *unlink* ]]
  [ -L "$HOME/.config/demo/kept.conf" ]
}

@test "discard: removes a generated file" {
  printf 'generated\n' >"$HOME/generated.conf"
  fs_discard "$HOME/generated.conf"
  [ ! -e "$HOME/generated.conf" ]
}

@test "discard: a missing file is success, not failure" {
  run fs_discard "$HOME/never-existed"
  [ "$status" -eq 0 ]
}

@test "discard: a dry run changes nothing" {
  printf 'generated\n' >"$HOME/generated.conf"
  DOT_DRY_RUN=1
  fs_discard "$HOME/generated.conf"
  [ -f "$HOME/generated.conf" ]
}

@test "repo links: finds a link into the repo" {
  link_one
  run fs_repo_links
  [[ $output == *kept.conf* ]]
}

@test "repo links: finds links from a DISABLED module too" {
  link_one
  modules_enabled_dirs() { :; }
  run fs_repo_links
  [[ $output == *kept.conf* ]]
}

@test "repo links: ignores a link pointing outside the repo" {
  link_one
  printf 'x\n' >"$DOT_TMP/elsewhere.txt"
  ln -s "$DOT_TMP/elsewhere.txt" "$HOME/.config/demo/foreign.conf"

  run fs_repo_links
  [[ $output != *foreign.conf* ]]
}

@test "repo links: ignores real files" {
  link_one
  printf 'x\n' >"$HOME/.config/demo/notes.txt"
  run fs_repo_links
  [[ $output != *notes.txt* ]]
}

@test "uninstall: --dry-run exits clean and changes nothing" {
  DOT_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  fs_link_tree "$DOT_ROOT/modules/git"
  [ -L "$HOME/.config/git/config" ]

  local before after
  before=$(home_snapshot)

  run env DOT_ROOT="$DOT_ROOT" bash "$DOT_ROOT/uninstall.sh" --dry-run
  [ "$status" -eq 0 ]
  [[ $output == *"Nothing was changed"* ]]
  [ -L "$HOME/.config/git/config" ]
  [ -e "$DOT_ROOT/.git" ]

  after=$(home_snapshot)
  [ "$before" = "$after" ] || {
    echo "the dry run wrote to \$HOME:"
    diff <(printf '%s\n' "$before") <(printf '%s\n' "$after") || true
    return 1
  }
}

@test "uninstall: applications are dealt with before Homebrew is" {
  DOT_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"

  run env DOT_ROOT="$DOT_ROOT" bash "$DOT_ROOT/uninstall.sh" --dry-run
  [ "$status" -eq 0 ]

  apps=$(printf '%s\n' "$output" | grep -n ' Applications ' | cut -d: -f1)
  brew=$(printf '%s\n' "$output" | grep -n ' Homebrew and the repo ' | cut -d: -f1)
  [ -n "$apps" ]
  [ -n "$brew" ]
  [ "$apps" -lt "$brew" ]
}

@test "uninstall: finds Homebrew even when the invoking shell cannot" {
  mkdir -p "$DOT_TMP/hb/bin"
  cat >"$DOT_TMP/hb/bin/brew" <<EOF
#!/usr/bin/env bash
case "\$1 \${2:-}" in
  'shellenv ') printf 'export PATH="%s:\$PATH"\n' "$DOT_TMP/hb/bin" ;;
  'list --cask') printf '%s\n' firefox 1password ;;
  'list --formula') printf '%s\n' bash ;;
esac
exit 0
EOF
  chmod +x "$DOT_TMP/hb/bin/brew"

  DOT_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"

  run env -u HOMEBREW_PREFIX PATH=/usr/bin:/bin:/usr/sbin:/sbin \
    DOT_BREW_BIN="$DOT_TMP/hb/bin/brew" \
    DOT_ROOT="$DOT_ROOT" HOME="$HOME" DOT_STATE="$DOT_STATE" \
    DOT_CONFIG="$DOT_CONFIG" "$BASH" "$DOT_ROOT/uninstall.sh" --dry-run

  [ "$status" -eq 0 ]
  says uninstall firefox
  says uninstall 1password
  [[ $output == *"formulae it manages"* ]]
}

@test "uninstall: refuses an unknown option" {
  DOT_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  run env DOT_ROOT="$DOT_ROOT" bash "$DOT_ROOT/uninstall.sh" --dry
  [ "$status" -ne 0 ]
  [[ $output == *"unknown option"* ]]
}

@test "uninstall: refuses to run unattended without --dry-run" {
  DOT_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  run env DOT_ROOT="$DOT_ROOT" bash "$DOT_ROOT/uninstall.sh" </dev/null
  [ "$status" -ne 0 ]
  [[ $output == *"Refusing to run unattended"* ]]
}

@test "uninstall: a state directory holding foreign files is left alone" {
  DOT_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  mkdir -p "$DOT_STATE"
  printf 'from an older tool\n' >"$DOT_STATE/brew-bundle.log"

  run env DOT_ROOT="$DOT_ROOT" bash "$DOT_ROOT/uninstall.sh" --dry-run
  [ "$status" -eq 0 ]
  [[ $output == *"left alone"* ]]
  ! says remove "~/.local/state"
  [ -f "$DOT_STATE/brew-bundle.log" ]
}

@test "uninstall: removing the state directory is announced in the preview" {
  DOT_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  mkdir -p "$DOT_STATE/backups"

  run env DOT_ROOT="$DOT_ROOT" bash "$DOT_ROOT/uninstall.sh" --dry-run
  [ "$status" -eq 0 ]
  says remove "${DOT_STATE/#$HOME/\~}"
  [[ $output != *"left alone"* ]]
  [ -d "$DOT_STATE/backups" ]
}

@test "uninstall: transcripts are removed, and the state directory still goes" {
  DOT_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  mkdir -p "$DOT_STATE/logs" "$DOT_STATE/backups"
  printf 'a past run\n' >"$DOT_STATE/logs/20240101-000000.log"

  run env DOT_ROOT="$DOT_ROOT" bash "$DOT_ROOT/uninstall.sh" --dry-run
  [ "$status" -eq 0 ]
  says remove "${DOT_STATE/#$HOME/\~}/logs/20240101-000000.log"
  [[ $output != *"left alone"* ]]
  says remove "${DOT_STATE/#$HOME/\~}"
  [ -f "$DOT_STATE/logs/20240101-000000.log" ]
}

@test "uninstall: no state directory at all says nothing beyond None to keep" {
  DOT_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  [ ! -d "$DOT_STATE" ]

  run env DOT_ROOT="$DOT_ROOT" bash "$DOT_ROOT/uninstall.sh" --dry-run
  [ "$status" -eq 0 ]
  says backups 'none to keep'
  [[ $output != *"left alone"* ]]
  ! says remove "~/.local/state"
}

@test "uninstall: the backup tree survives a dry run and is reported" {
  DOT_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  mkdir -p "$DOT_STATE/backups/20240101-000000"
  printf 'precious\n' >"$DOT_STATE/backups/20240101-000000/.zshrc"

  run env DOT_ROOT="$DOT_ROOT" bash "$DOT_ROOT/uninstall.sh" --dry-run
  [ "$status" -eq 0 ]
  [[ $output == *"kept"* ]]
  [ -f "$DOT_STATE/backups/20240101-000000/.zshrc" ]
}

# The real run deletes DOT_ROOT and hands off to Homebrew's uninstaller, so it
# only ever runs on a copy, with curl and brew stubbed on PATH and as inputs.
throwaway_checkout() {
  CHECKOUT="$DOT_TMP/checkout"
  mkdir -p "$CHECKOUT/modules" "$CHECKOUT/core"
  cp -R "$BATS_TEST_DIRNAME/../lib" "$BATS_TEST_DIRNAME/../uninstall.sh" "$CHECKOUT/"
  : >"$CHECKOUT/core/Brewfile"

  STUBS="$DOT_TMP/stubs"
  CALLS="$DOT_TMP/calls"
  mkdir -p "$STUBS"
  cat >"$STUBS/brew" <<STUB
#!/bin/bash
printf 'brew %s\n' "\$*" >>"$CALLS"
case "\$1 \${2:-}" in
  'shellenv ') printf 'export PATH="%s:\$PATH"\n' "$STUBS" ;;
  'list --cask') printf '%s\n' \${STUB_CASKS:-} ;;
  'list --formula') printf '%s\n' bash ;;
esac
exit 0
STUB
  cat >"$STUBS/curl" <<STUB
#!/bin/bash
printf 'curl %s\n' "\$*" >>"$CALLS"
[ "\${STUB_CURL_FAILS:-}" = 1 ] && exit 22
out=/dev/stdout
while [ \$# -gt 0 ]; do
  if [ "\$1" = -o ]; then out=\$2; fi
  shift
done
printf '%s\n' "printf 'uninstaller ran\n' >>'$CALLS'" "exit \${STUB_UNINSTALLER_EXIT:-0}" >"\$out"
STUB
  chmod +x "$STUBS/brew" "$STUBS/curl"
}

real_uninstall() {
  command -v python3 >/dev/null || skip 'no python3 to give the run a terminal'
  run bash -c 'printf "remove\n" |
    python3 -c "import pty,sys; sys.exit(pty.spawn(sys.argv[1:]) >> 8)" "$@"' _ \
    env -i PATH="$STUBS:/usr/bin:/bin:/usr/sbin:/sbin" HOME="$HOME" DOT_STATE="$DOT_STATE" DOT_CONFIG="$DOT_CONFIG" TERM=dumb \
    DOT_CURL_BIN="$STUBS/curl" DOT_BREW_BIN="$STUBS/brew" "$@" \
    "$BASH" "$CHECKOUT/uninstall.sh"
  grep -q '^curl ' "$CALLS" || {
    echo 'the curl stub was never called: this run may have reached the network'
    return 1
  }
}

@test "uninstall: a Homebrew uninstaller that cannot be downloaded changes nothing" {
  throwaway_checkout
  ln -s "$CHECKOUT/lib" "$HOME/.marker"
  mkdir -p "$DOT_STATE/logs"
  printf 'a past run\n' >"$DOT_STATE/logs/20240101-000000.log"

  real_uninstall STUB_CURL_FAILS=1
  [ "$status" -ne 0 ]
  [ -L "$HOME/.marker" ]
  [[ $output == *"Could not download Homebrew's uninstaller"* ]]
  [[ $output != *"Done."* ]]
  [ -d "$CHECKOUT" ]
  [ -f "$DOT_STATE/logs/20240101-000000.log" ]
  ! grep -q 'uninstaller ran' "$CALLS"
}

@test "uninstall: a failed Homebrew uninstaller keeps the checkout" {
  throwaway_checkout

  real_uninstall STUB_UNINSTALLER_EXIT=1
  grep -q 'uninstaller ran' "$CALLS"
  [[ $output == *"was kept"* ]]
  [[ $output != *"Done."* ]]
  [ -d "$CHECKOUT" ]
}

@test "uninstall: a real run says what its dry run said, line for line" {
  throwaway_checkout
  mkdir -p "$DOT_STATE/logs"
  printf 'a past run\n' >"$DOT_STATE/logs/20240101-000000.log"

  real_uninstall STUB_CASKS='firefox slack'
  grep -q 'uninstaller ran' "$CALLS"
  [[ $output == *"Done."* ]]
  [ ! -e "$CHECKOUT" ]
  [ ! -e "$DOT_STATE" ]

  local preview real
  preview=$(sed '/-- Dry run/,$d' <<<"$output" | sed -n '/-- Modules/,$p' | tr -d '\r')
  real=$(sed '1,/-- Confirm/d' <<<"$output" | sed -n '/-- Modules/,$p' | sed '/==>/,$d' | tr -d '\r')
  [ -n "$preview" ]
  [ "$preview" = "$real" ] || {
    diff <(printf '%s\n' "$preview") <(printf '%s\n' "$real") || :
    return 1
  }
  [[ $real == *"uninstall"*"slack"* ]]
  [[ $real == *"services"* ]]
}

@test "uninstall: uncommitted files and unpushed commits are named before they go" {
  throwaway_checkout
  git -C "$CHECKOUT" init -q
  git -C "$CHECKOUT" -c user.name=t -c user.email=t@t add lib
  git -C "$CHECKOUT" -c user.name=t -c user.email=t@t -c commit.gpgsign=false commit -qm one
  printf 'work\n' >"$CHECKOUT/notes.txt"

  run env -i PATH="$STUBS:/usr/bin:/bin" HOME="$HOME" DOT_STATE="$DOT_STATE" DOT_CONFIG="$DOT_CONFIG" TERM=dumb \
    DOT_CURL_BIN="$STUBS/curl" DOT_BREW_BIN="$STUBS/brew" \
    "$BASH" "$CHECKOUT/uninstall.sh" --dry-run
  [ "$status" -eq 0 ]
  says uncommitted '3 files changed in the checkout -- they go with it'
  says unpushed '1 commit on no remote -- they go with it'
}

@test "uninstall: a foreign file in logs/ keeps the state directory, and says so" {
  DOT_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  mkdir -p "$DOT_STATE/logs/old"
  printf 'x\n' >"$DOT_STATE/logs/old/notes.log"

  run env DOT_ROOT="$DOT_ROOT" bash "$DOT_ROOT/uninstall.sh" --dry-run
  [ "$status" -eq 0 ]
  says logs 'none found'
  [[ $output == *"left alone"* ]]
  ! says remove "${DOT_STATE/#$HOME/\~}"
}

@test "uninstall: one formula no Brewfile names is counted in the singular" {
  throwaway_checkout

  run env -i PATH="$STUBS:/usr/bin:/bin" HOME="$HOME" DOT_STATE="$DOT_STATE" DOT_CONFIG="$DOT_CONFIG" TERM=dumb \
    DOT_CURL_BIN="$STUBS/curl" DOT_BREW_BIN="$STUBS/brew" \
    "$BASH" "$CHECKOUT/uninstall.sh" --dry-run
  [ "$status" -eq 0 ]
  [[ $output == *"1 of those is named by no Brewfile here -- it goes too"* ]]
}

@test "uninstall: casks brew cannot list stop the run before Homebrew" {
  throwaway_checkout
  printf '#!/bin/bash\n[[ $1 == list && $2 == --cask ]] && exit 1\nexit 0\n' >"$STUBS/brew"

  run env -i PATH="$STUBS:/usr/bin:/bin" HOME="$HOME" DOT_STATE="$DOT_STATE" DOT_CONFIG="$DOT_CONFIG" TERM=dumb \
    DOT_CURL_BIN="$STUBS/curl" DOT_BREW_BIN="$STUBS/brew" \
    "$BASH" "$CHECKOUT/uninstall.sh" --dry-run
  [ "$status" -eq 1 ]
  [[ $output == *"brew could not list them"* ]]
  [[ $output != *"none installed"* ]]
  [[ $output == *"stopping before Homebrew"* ]]
}

@test "uninstall: removes the checkout it is in, whatever DOT_ROOT says" {
  throwaway_checkout
  mkdir -p "$DOT_TMP/other"

  run env -i PATH="$STUBS:/usr/bin:/bin" HOME="$HOME" DOT_STATE="$DOT_STATE" DOT_CONFIG="$DOT_CONFIG" TERM=dumb \
    DOT_CURL_BIN="$STUBS/curl" DOT_BREW_BIN="$STUBS/brew" DOT_ROOT="$DOT_TMP/other" \
    "$BASH" "$CHECKOUT/uninstall.sh" --dry-run
  [ "$status" -eq 0 ]
  [[ $output == *"$CHECKOUT"* ]]
  [[ $output != *"$DOT_TMP/other"* ]]
}
