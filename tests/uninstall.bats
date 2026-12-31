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
  '--prefix ') echo "$DOT_TMP/hb" ;;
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
  'list --cask')
    if [ -e "$DOT_TMP/casks-failed" ]; then cat "$DOT_TMP/casks-failed"; exit \${STUB_RELIST_EXIT:-0}; fi
    printf '%s\n' \${STUB_CASKS:-} ;;
  'list --formula') printf '%s\n' bash ncurses ;;
  'leaves --installed-on-request') printf '%s\n' \${STUB_LEAVES:-bash} ;;
  '--caskroom ') echo "$DOT_TMP/Caskroom" ;;
  '--prefix ') echo "$DOT_TMP/homebrew" ;;
  'info --json=v2') cat "$DOT_TMP/casks.json" 2>/dev/null ;;
  'uninstall --cask') if [ -n "\${STUB_UNINSTALL_FAILS:-}" ]; then touch "$DOT_TMP/casks-failed"; exit 1; fi
    for last in "\$@"; do :; done
    if [ "\$last" = "\${STUB_BAD_CASK:-}" ]; then echo "\$last" >"$DOT_TMP/casks-failed"; exit 1; fi ;;
esac
exit 0
STUB
  printf '#!/bin/bash\nprintf "sudo %%s\\n" "$*" >>"%s"\nexit ${STUB_SUDO_EXIT:-0}\n' "$CALLS" >"$STUBS/sudo"
  # Shadowed too, so a --purge under test can reach neither the keychain nor Xcode.
  printf '#!/bin/bash\nprintf "gh %%s\\n" "$*" >>"%s"\nif [ "$2" = status ]; then echo "github.com me"; exit 0; fi\nexit ${STUB_GH_EXIT:-0}\n' "$CALLS" >"$STUBS/gh"
  printf '#!/bin/bash\nprintf "xcrun %%s\\n" "$*" >>"%s"\nexit ${STUB_XCRUN_EXIT:-0}\n' "$CALLS" >"$STUBS/xcrun"
  local tool
  for tool in colima mise; do
    printf '#!/bin/bash\nprintf "%s %%s\\n" "$*" >>"%s"\nexit ${STUB_PURGE_EXIT:-0}\n' "$tool" "$CALLS" >"$STUBS/$tool"
  done
  cat >"$STUBS/curl" <<STUB
#!/bin/bash
printf 'curl %s\n' "\$*" >>"$CALLS"
[ "\${STUB_CURL_FAILS:-}" = 1 ] && exit 22
out=/dev/stdout
while [ \$# -gt 0 ]; do
  if [ "\$1" = -o ]; then out=\$2; fi
  shift
done
printf '%s\n' "printf 'uninstaller ran %s\n' \"\\\$*\" >>'$CALLS'" "exit \${STUB_UNINSTALLER_EXIT:-0}" >"\$out"
STUB
  chmod +x "$STUBS"/*
}

real_uninstall() {
  command -v python3 >/dev/null || skip 'no python3 to give the run a terminal'
  run env ANSWER="${UNINSTALL_ANSWER:-remove}" bash -c 'printf "%s\n" "$ANSWER" |
    python3 -c "import pty,sys; sys.exit(pty.spawn(sys.argv[1:]) >> 8)" "$@"' _ \
    env -i PATH="$STUBS:/usr/bin:/bin:/usr/sbin:/sbin" HOME="$HOME" DOT_STATE="$DOT_STATE" DOT_CONFIG="$DOT_CONFIG" TERM=dumb \
    DOT_CURL_BIN="$STUBS/curl" DOT_BREW_BIN="$STUBS/brew" DOT_PS_BIN="$DOT_PS_BIN" \
    DOT_JQ_BIN="$(command -v jq)" DOT_APPS_DIR="$DOT_TMP/apps" DOT_DEVELOPER_DIR="$DOT_TMP/developer" \
    DOT_HOMEBREW_DIR="$DOT_TMP/homebrew" DOT_XCRUN_BIN="$STUBS/xcrun" "$@" \
    "$BASH" "$CHECKOUT/uninstall.sh" ${UNINSTALL_OPTS:-}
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
  says unpushed '1 commit on no remote, on any branch -- they go with it'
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

# A dry run of the throwaway checkout, or of the real script up to its first question.
preview_uninstall() {
  run env -i PATH="$STUBS:/usr/bin:/bin:/usr/sbin" HOME="$HOME" DOT_STATE="$DOT_STATE" DOT_CONFIG="$DOT_CONFIG" TERM=dumb \
    DOT_CURL_BIN="$STUBS/curl" DOT_BREW_BIN="$STUBS/brew" DOT_PS_BIN="$DOT_PS_BIN" \
    DOT_APPS_DIR="$DOT_TMP/apps" DOT_DEVELOPER_DIR="$DOT_TMP/developer" DOT_HOMEBREW_DIR="$DOT_TMP/homebrew" \
    DOT_XCRUN_BIN="$STUBS/xcrun" DOT_JQ_BIN="$(command -v jq)" DOT_COLUMNS=200 STUB_CASKS="${STUB_CASKS:-}" STUB_LEAVES="${STUB_LEAVES:-}" \
    "$BASH" "$CHECKOUT/uninstall.sh" "$@" </dev/null
}

@test "uninstall: only what you installed yourself is called foreign, by name" {
  throwaway_checkout
  printf 'brew "bash"\ncask "firefox"\n' >"$CHECKOUT/core/Brewfile"

  STUB_CASKS='firefox slack' STUB_LEAVES='bash wget' preview_uninstall --dry-run
  [ "$status" -eq 0 ]
  [[ $output == *"all 2 formulae"* ]]
  [[ $output == *"1 formula is named by no Brewfile here -- it goes too"* ]]
  says formula wget
  [[ $output == *"1 cask is named by no Brewfile here -- it goes too"* ]]
  says cask slack
  [[ $output != *"ncurses"* ]]
}

fake_terminal() {
  export DOT_PS_BIN="$DOT_TMP/ps"
  printf '#!/bin/sh\necho "%s"\n' "$1" >"$DOT_PS_BIN"
  chmod +x "$DOT_PS_BIN"
  mkdir -p "$DOT_TMP/Caskroom/term/1.0"
  ln -s "/Applications/My Term.app" "$DOT_TMP/Caskroom/term/1.0/My Term.app"
}

@test "uninstall: refuses to run in a terminal app it would remove" {
  throwaway_checkout
  fake_terminal '1 /Applications/My Term.app/Contents/Helper.app/Contents/MacOS/x'

  preview_uninstall
  [ "$status" -eq 1 ]
  [[ $output == *"This runs in term, which it would remove; nothing was changed"* ]]

  preview_uninstall --dry-run
  [ "$status" -eq 0 ]
  says terminal 'this runs in term'
}

@test "uninstall: a terminal no cask owns is fine, and one it cannot name is said" {
  throwaway_checkout
  fake_terminal '1 /System/Applications/Utilities/Terminal.app/Contents/MacOS/Terminal'
  preview_uninstall --dry-run
  ! says terminal ''

  printf '#!/bin/sh\necho "1 tmux"\n' >"$DOT_PS_BIN"
  preview_uninstall --dry-run
  says terminal 'could not tell'
}

@test "uninstall: refuses when this Mac was set up from another checkout" {
  throwaway_checkout
  mkdir -p "$HOME/.local/bin" "$DOT_TMP/other"
  : >"$DOT_TMP/other/uninstall.sh"
  printf 'export DOT_ROOT="%s"\n' "$DOT_TMP/other" >"$HOME/.local/bin/dot"

  preview_uninstall
  [ "$status" -eq 1 ]
  [[ $output == *"another checkout; nothing was changed"* ]]
  [[ $output == *"cd $DOT_TMP/other"* ]]

  rm "$DOT_TMP/other/uninstall.sh"
  preview_uninstall
  [ "$status" -eq 1 ]
  [[ $output == *"still say $DOT_TMP/other; nothing was changed"* ]]
  [[ $output == *"bin/dot apply"* ]]

  rmdir "$DOT_TMP/other"
  ln -s "$CHECKOUT" "$DOT_TMP/other"
  preview_uninstall
  [ "$status" -eq 1 ]
  [[ $output == *"bin/dot apply"* ]]
}

@test "uninstall: a state directory that is a link is left alone, and does not stop the run" {
  throwaway_checkout
  mkdir -p "$DOT_TMP/synced"
  rm -rf "$DOT_STATE"
  ln -s "$DOT_TMP/synced" "$DOT_STATE"
  real_uninstall
  [[ $output == *"Done."* ]]
  [[ $output == *"a link somewhere else"* ]]
  [ -d "$DOT_TMP/synced" ]
}

@test "uninstall: Homebrew's uninstaller is pointed at the Homebrew that was emptied" {
  throwaway_checkout
  real_uninstall
  grep -qx "uninstaller ran --path=$DOT_TMP/homebrew" "$CALLS"
}

@test "uninstall: refuses while another run holds the lock" {
  throwaway_checkout
  printf '#!/bin/sh\nexit 75\n' >"$STUBS/lockf"
  chmod +x "$STUBS/lockf"
  # real_uninstall wants proof that curl is stubbed; this run ends before it.
  printf 'curl not reached\n' >"$CALLS"

  real_uninstall DOT_LOCKF_BIN="$STUBS/lockf"
  [ "$status" -ne 0 ]
  [[ $output == *"Another dot run"* ]]
  [ -d "$CHECKOUT" ]
}

failing_hook() {
  throwaway_checkout
  CHECKOUT=$(cd "$CHECKOUT" && pwd -P)
  mkdir -p "$CHECKOUT/modules/demo/home"
  : >"$CHECKOUT/modules/demo/home/.declared"
  printf 'description = "demo"\n' >"$CHECKOUT/modules/demo/module.toml"
  printf '#!/usr/bin/env bash\ncat >/dev/null\nif %s[ ! -e "$HOME/ok" ]; then exit 1; fi\n' "${1:-}" >"$CHECKOUT/modules/demo/remove.sh"
  ln -s "$CHECKOUT/lib" "$HOME/.marker"
}

@test "uninstall: a hook that fails in the preview hides nothing, and the real run does not start" {
  failing_hook

  preview_uninstall --dry-run
  [ "$status" -eq 1 ]
  says unlink '~/.marker'
  says remove "$CHECKOUT"
  [[ $output == *"the real run will not start"* ]]

  # real_uninstall wants proof that curl is stubbed; this run ends before it.
  printf 'curl not reached\n' >"$CALLS"
  real_uninstall
  [ "$status" -ne 0 ]
  [[ $output == *"The preview failed; nothing was changed."* ]]
  [ -L "$HOME/.marker" ]
  [ -d "$CHECKOUT" ]
}

@test "uninstall: a hook that fails in the real run stops before the links, and the next run finishes" {
  failing_hook '[ "$DOT_DRY_RUN" != 1 ] && '

  real_uninstall
  [ "$status" -ne 0 ]
  [[ $output == *"stopping before the links"* ]]
  [ -L "$HOME/.marker" ]
  [ -d "$CHECKOUT" ]

  : >"$HOME/ok"
  real_uninstall
  [[ $output == *"Done."* ]]
  [ ! -e "$CHECKOUT" ]
}

@test "uninstall: a hook cannot swallow the modules after it" {
  throwaway_checkout
  local m
  for m in one two; do
    mkdir -p "$CHECKOUT/modules/$m"
    printf 'description = "%s"\n' "$m" >"$CHECKOUT/modules/$m/module.toml"
    printf '#!/usr/bin/env bash\ncat >/dev/null\necho "ran %s"\n' "$m" >"$CHECKOUT/modules/$m/remove.sh"
  done
  preview_uninstall --dry-run
  [[ $output == *"ran one"* ]]
  [[ $output == *"ran two"* ]]
}

@test "uninstall: casks brew failed on and cannot list keep Homebrew" {
  throwaway_checkout
  real_uninstall STUB_CASKS=firefox STUB_UNINSTALL_FAILS=1 STUB_RELIST_EXIT=1
  [ "$status" -ne 0 ]
  [[ $output == *"could not say what is left"* ]]
  ! grep -q 'uninstaller ran' "$CALLS"
  [ -d "$CHECKOUT" ]
}

@test "uninstall: other branches, stashes and worktrees are named before they go" {
  throwaway_checkout
  local -a g=(git -C "$CHECKOUT" -c user.name=t -c user.email=t@t -c commit.gpgsign=false)
  "${g[@]}" init -q
  "${g[@]}" add .
  "${g[@]}" commit -qm one
  "${g[@]}" remote add origin "$DOT_TMP/none"
  "${g[@]}" update-ref refs/remotes/origin/main HEAD
  "${g[@]}" worktree add -q -b side "$CHECKOUT/inner"
  "${g[@]}" -C "$CHECKOUT/inner" commit -q --allow-empty -m two
  printf 'x\n' >"$CHECKOUT/inner/new.txt"
  printf '.env\n' >>"$CHECKOUT/.git/info/exclude"
  printf 'x\n' >"$CHECKOUT/.env"
  printf '# x\n' >>"$CHECKOUT/lib/fs.sh"
  "${g[@]}" stash -q

  preview_uninstall --dry-run
  [ "$status" -eq 0 ]
  says unpushed '1 commit on no remote, on any branch'
  says ignored 'by git, so on no remote'
  says files '.env'
  says stashed '1 change set aside'
  says worktrees '1 other folder'
  says uncommitted '1 file changed in inner'
}

with_data() {
  mkdir -p "$HOME/.colima/default" "$HOME/.local/share/mise/installs/node/20" "$HOME/Library/Fire Fox"
  printf '%s\n' '{"casks":[{"token":"firefox","artifacts":[{"app":["Firefox.app"]},{"zap":[{"trash":["~/Library/Fire*","~/.gone"],"delete":"~/.colima"}]}]}]}' >"$DOT_TMP/casks.json"
}

@test "uninstall: without --purge, no data is touched, and the end says what is left" {
  throwaway_checkout
  with_data
  real_uninstall STUB_CASKS=firefox
  [[ $output == *"Done."* ]]
  grep -qx 'brew uninstall --cask --force firefox' "$CALLS"
  ! grep -qE '^(colima|mise) |--zap' "$CALLS"
  [[ $output == *"the colima VM, with its images and volumes: $HOME/.colima"* ]]
  [[ $output == *"language runtimes: $HOME/.local/share/mise"* ]]
}

@test "uninstall: --purge takes the data before the tools, as its preview said" {
  throwaway_checkout
  with_data
  UNINSTALL_OPTS=--purge real_uninstall STUB_CASKS=firefox
  [[ $output == *"Done."* ]]
  grep -qx 'colima delete --data --force' "$CALLS"
  grep -qx 'mise uninstall --all --yes' "$CALLS"
  grep -qx 'brew uninstall --cask --zap --force firefox' "$CALLS"
  [ "$(grep -n '^mise ' "$CALLS" | cut -d: -f1)" -lt "$(grep -n '^brew uninstall' "$CALLS" | cut -d: -f1)" ]

  local preview real
  preview=$(sed '/-- Dry run/,$d' <<<"$output" | sed -n '/-- Modules/,$p' | tr -d '\r')
  real=$(sed '1,/-- Confirm/d' <<<"$output" | sed -n '/-- Modules/,$p' | sed '/==>/,$d' | tr -d '\r')
  [[ $preview == *'~/Library/Fire Fox'* ]]
  [[ $preview != *'.gone'* ]]
  [ "$preview" = "$real" ]
}

@test "uninstall: data --purge could not delete stops the run while the tool is there" {
  throwaway_checkout
  with_data
  UNINSTALL_OPTS=--purge real_uninstall STUB_CASKS=firefox STUB_PURGE_EXIT=1
  [ "$status" -ne 0 ]
  [[ $output == *"could not delete the VM"* ]]
  ! grep -q '^brew uninstall' "$CALLS"
  [ -d "$CHECKOUT" ]
}

@test "uninstall: zap data brew cannot list is said, not left out" {
  throwaway_checkout
  STUB_CASKS=firefox preview_uninstall --dry-run --purge
  says data 'brew could not list it'
}

@test "uninstall: no administrator access changes nothing" {
  throwaway_checkout
  ln -s "$CHECKOUT/lib" "$HOME/.marker"
  real_uninstall STUB_SUDO_EXIT=1
  [ "$status" -ne 0 ]
  [[ $output == *"No administrator access; nothing was changed."* ]]
  [ -L "$HOME/.marker" ]
  [[ $output != *"Done."* ]]
  ! grep -q 'uninstaller ran' "$CALLS"
  [ -d "$CHECKOUT" ]
}

@test "uninstall: a checkout it could not delete is not called done" {
  throwaway_checkout
  printf '#!/bin/sh\ncase "$*" in *checkout*) exit 1 ;; esac\nexec /bin/rm "$@"\n' >"$STUBS/rm"
  chmod +x "$STUBS/rm"
  real_uninstall
  [ "$status" -ne 0 ]
  [[ $output == *"Could not remove all of"* ]]
  [[ $output != *"Done."* ]]
}

@test "uninstall: a wrong answer changes nothing, nor is anything fetched" {
  throwaway_checkout
  # real_uninstall wants proof that curl is stubbed; this run ends before it.
  printf 'curl not reached\n' >"$CALLS"
  UNINSTALL_ANSWER=yes real_uninstall
  [ "$status" -ne 0 ]
  [[ $output == *"Nothing was changed."* ]]
  [ "$(grep -c '^curl ' "$CALLS")" -eq 1 ]
  [ -d "$CHECKOUT" ]
}

@test "uninstall: casks brew cannot list stop the run before Homebrew" {
  throwaway_checkout
  printf '#!/bin/bash\n[[ $1 == list && $2 == --cask ]] && exit 1\n[[ $1 == --prefix ]] && echo /none\nexit 0\n' >"$STUBS/brew"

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

@test "uninstall: --purge without Full Disk Access does not start, and the preview says why" {
  throwaway_checkout
  local dir="$HOME/Library/Application Support/com.apple.sharedfilelist"
  mkdir -p "$dir" "$DOT_TMP/Caskroom/firefox"
  chmod 000 "$dir"

  preview_uninstall --purge
  [ "$status" -eq 1 ]
  [[ $output == *"no Full Disk Access"*"nothing was changed"* ]]
  preview_uninstall --purge --dry-run
  [ "$status" -eq 0 ]
  says 'disk access' 'this terminal may not read'
  preview_uninstall --dry-run
  ! says 'disk access' ''
  chmod 700 "$dir"
}

@test "uninstall: one cask that fails is the only one blamed, and the next run finishes" {
  throwaway_checkout
  mkdir -p "$HOME/.local/bin"
  printf 'export DOT_ROOT="%s"\n' "$(cd "$CHECKOUT" && pwd -P)" >"$HOME/.local/bin/dot"
  : >"$DOT_CONFIG"

  real_uninstall STUB_CASKS='firefox slack zed' STUB_BAD_CASK=slack
  [ "$status" -ne 0 ]
  grep -qx 'brew uninstall --cask --force zed' "$CALLS"
  says casks 'could not remove slack'
  [[ $output != *"could not remove firefox"* ]]
  [[ $output == *"fix what is marked, then: cd "* ]]
  [ -f "$HOME/.local/bin/dot" ]
  [ -f "$DOT_CONFIG" ]
  ! grep -q 'uninstaller ran' "$CALLS"

  rm "$DOT_TMP/casks-failed"
  real_uninstall STUB_CASKS=slack
  [[ $output == *"Done."* ]]
  [ ! -e "$HOME/.local/bin/dot" ]
}

@test "uninstall: a hook that fails under --purge stops before any data goes" {
  failing_hook '[ "$DOT_DRY_RUN" != 1 ] && '
  with_data
  UNINSTALL_OPTS=--purge real_uninstall
  [ "$status" -ne 0 ]
  [[ $output == *"stopping before the links"* ]]
  ! grep -qE '^(colima|mise) ' "$CALLS"
}

@test "uninstall: --purge takes what the tools left, and only that" {
  throwaway_checkout
  mkdir -p "$HOME/.claude/projects" "$HOME/.config/gh" "$HOME/.ssh" "$HOME/go/pkg/mod/x" "$HOME/go/src/mine" "$DOT_TMP/synced"
  : >"$HOME/.config/gh/hosts.yml"
  : >"$HOME/.ssh/claude_github"
  : >"$HOME/.ssh/known_hosts"
  : >"$HOME/.zsh_history"
  : >"$DOT_TMP/synced/kept"
  ln -s "$DOT_TMP/synced" "$HOME/.docker"
  : >"$HOME/go/pkg/mod/x/file"
  chmod 500 "$HOME/go/pkg/mod/x"

  UNINSTALL_OPTS=--purge real_uninstall
  [[ $output == *"Done."* ]]
  [ ! -e "$HOME/.claude" ]
  [ ! -e "$HOME/.config" ]
  [ ! -e "$HOME/.ssh/claude_github" ]
  [ ! -e "$HOME/go/pkg" ]
  [ -d "$HOME/go/src/mine" ]
  [ -f "$HOME/.ssh/known_hosts" ]
  [ -f "$HOME/.zsh_history" ]
  [ -L "$HOME/.docker" ]
  [ -f "$DOT_TMP/synced/kept" ]
  grep -qx 'gh auth logout --hostname github.com --user me' "$CALLS"
  [[ $output == *"Claude's public key on GitHub"* ]]
}

@test "uninstall: without --purge none of it is touched" {
  throwaway_checkout
  mkdir -p "$HOME/.claude/projects" "$HOME/.config/gh" "$DOT_TMP/apps/Xcode.app" "$DOT_TMP/developer/CommandLineTools"
  : >"$HOME/.config/gh/hosts.yml"
  real_uninstall
  [[ $output == *"Done."* ]]
  [ -d "$HOME/.claude/projects" ]
  [ -f "$HOME/.config/gh/hosts.yml" ]
  ! grep -qE '^(gh|xcrun|sudo rm) ' "$CALLS"
}

@test "uninstall: a GitHub sign-in that cannot be ended keeps its folder and Homebrew" {
  throwaway_checkout
  mkdir -p "$HOME/.config/gh"
  : >"$HOME/.config/gh/hosts.yml"
  UNINSTALL_OPTS=--purge real_uninstall STUB_GH_EXIT=1
  [ "$status" -ne 0 ]
  says 'GitHub CLI' 'could not sign me out of github.com'
  [ -f "$HOME/.config/gh/hosts.yml" ]
  ! grep -q 'uninstaller ran' "$CALLS"
}

@test "uninstall: a VM of another colima profile keeps ~/.colima" {
  throwaway_checkout
  mkdir -p "$HOME/.colima/work"
  : >"$HOME/.colima/work/colima.yaml"
  UNINSTALL_OPTS=--purge real_uninstall
  says 'left alone' '~/.colima -- it holds a VM'
  [ -f "$HOME/.colima/work/colima.yaml" ]
}

@test "uninstall: --purge asks for Xcode, its simulators and the command line tools to go, last" {
  throwaway_checkout
  mkdir -p "$DOT_TMP/apps/Xcode.app" "$DOT_TMP/developer/CommandLineTools" "$HOME/Library/Developer"
  UNINSTALL_OPTS=--purge real_uninstall
  grep -qx 'xcrun simctl runtime delete all' "$CALLS"
  grep -qx "sudo rm -rf $DOT_TMP/apps/Xcode.app" "$CALLS"
  grep -qx "sudo rm -rf $DOT_TMP/developer/CommandLineTools" "$CALLS"
  grep -qx "sudo rm -rf $HOME/Library/Developer" "$CALLS"
  [ "$(grep -n '^uninstaller ran' "$CALLS" | cut -d: -f1)" -lt "$(grep -n '^xcrun ' "$CALLS" | head -1 | cut -d: -f1)" ]
  # The sudo stub removes nothing, so the end has to say so.
  [[ $output == *"could not be removed: $DOT_TMP/apps/Xcode.app"* ]]
}

@test "uninstall: --purge puts the oldest copy of a moved file back, and keeps the backups" {
  throwaway_checkout
  mkdir -p "$DOT_STATE/backups/20240101-000000-1" "$DOT_STATE/backups/20250101-000000-1"
  printf 'first\n' >"$DOT_STATE/backups/20240101-000000-1/.zshenv"
  printf 'later\n' >"$DOT_STATE/backups/20250101-000000-1/.zshenv"
  printf 'old\n' >"$DOT_STATE/backups/20240101-000000-1/.mine"
  local spaced="Library/Application Support/Code/User/settings.json"
  mkdir -p "$DOT_STATE/backups/20240101-000000-1/${spaced%/*}"
  printf 'theirs\n' >"$DOT_STATE/backups/20240101-000000-1/$spaced"
  printf 'mine\n' >"$HOME/.mine"
  UNINSTALL_OPTS=--purge real_uninstall
  [ "$(cat "$HOME/.zshenv")" = first ]
  [ "$(cat "$HOME/.mine")" = mine ]
  [ -f "$DOT_STATE/backups/20240101-000000-1/.zshenv" ]
  [ "$(cat "$HOME/$spaced")" = theirs ]
}

@test "uninstall: Xcode stays when it cannot say whether the simulators are gone" {
  throwaway_checkout
  mkdir -p "$DOT_TMP/apps/Xcode.app" "$DOT_TMP/developer/CommandLineTools"
  UNINSTALL_OPTS=--purge real_uninstall STUB_XCRUN_EXIT=1
  [[ $output == *"Xcode was kept to delete them with"* ]]
  ! grep -qx "sudo rm -rf $DOT_TMP/apps/Xcode.app" "$CALLS"
  grep -qx "sudo rm -rf $DOT_TMP/developer/CommandLineTools" "$CALLS"
}

# As Homebrew's own script does: the access it was given ends with it.
revoking_sudo() {
  cat >"$STUBS/sudo" <<STUB
#!/bin/bash
printf 'sudo %s\n' "\$*" >>"$CALLS"
if grep -q '^uninstaller ran' "$CALLS" && [ ! -e "$DOT_TMP/admin" ]; then
  if [ "\$1" = -v ] && [ -z "\${STUB_SECOND_NO:-}" ]; then touch "$DOT_TMP/admin"; exit 0; fi
  exit 1
fi
if [ "\$1" = rm ]; then shift; exec /bin/rm "\$@"; fi
exit 0
STUB
}

@test "uninstall: --purge says why it asks for the password again, and ends in Done" {
  throwaway_checkout
  revoking_sudo
  mkdir -p "$DOT_TMP/homebrew/etc" "$DOT_TMP/developer/CommandLineTools"
  UNINSTALL_OPTS=--purge real_uninstall
  [ "$status" -eq 0 ]
  [[ $output == *"your password is needed once more"* ]]
  [ ! -e "$DOT_TMP/homebrew" ]
  [ ! -e "$DOT_TMP/developer/CommandLineTools" ]
  [ ! -e "$CHECKOUT" ]
  [[ $(tail -n 2 <<<"$output") == *"Done. The uninstall is complete."* ]]
}

@test "uninstall: without the second password it finishes the rest, and does not say Done" {
  throwaway_checkout
  revoking_sudo
  mkdir -p "$DOT_TMP/homebrew/etc" "$DOT_TMP/apps/Xcode.app" "$DOT_TMP/developer/CommandLineTools"
  UNINSTALL_OPTS=--purge real_uninstall STUB_SECOND_NO=1
  [ "$status" -eq 1 ]
  [ "$(sed '1,/^uninstaller ran/d' "$CALLS" | grep -c '^sudo ')" -eq 2 ]
  ! grep -q '^xcrun ' "$CALLS"
  [ ! -e "$CHECKOUT" ]
  [[ $output == *"could not be removed: $DOT_TMP/developer/CommandLineTools"* ]]
  [[ $output == *"not everything could be removed"* ]]
  [[ $output != *"Done."* ]]
}
