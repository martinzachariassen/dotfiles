#!/usr/bin/env bats

load helper

setup() { setup_sandbox; }
dot() { run "$DOT_ROOT/bin/dot" "$@"; }

@test "cli: no arguments prints the usage" {
  dot
  [ "$status" -eq 0 ]
  [[ $output == *"usage: dot"* ]]
}

@test "cli: an unknown command exits 1 and points at the help" {
  dot frobnicate
  [ "$status" -eq 1 ]
  [[ $output == *"unknown command 'frobnicate'"* ]]
  [[ $output == *"dot --help"* ]]
}

@test "cli: every verb answers --help without acting" {
  local verb
  for verb in apply add remove config doctor; do
    dot "$verb" --help
    [ "$status" -eq 0 ]
    [[ $output == *"dot $verb"* ]]
  done
  [ ! -d "$DOT_STATE/logs" ]
  [ ! -e "$DOT_CONFIG" ]
}

@test "cli: help names a verb's page too" {
  dot help doctor
  [ "$status" -eq 0 ]
  [[ $output == *"read-only"* ]]
}

@test "cli: help for a page that does not exist is an error" {
  dot help aply
  [ "$status" -ne 0 ]
  [[ $output == *"aply"* ]]
}

@test "cli: help for a real page followed by junk is an error" {
  dot help apply junk
  [ "$status" -ne 0 ]
  [[ $output == *"junk"* ]]
}

@test "cli: --help followed by junk is an error" {
  dot --help junk
  [ "$status" -ne 0 ]
  [[ $output == *"junk"* ]]
}

@test "cli: the usage lists the modules and which are enabled" {
  config_generate "A" "a@b.c" "git"
  dot --help
  [ "$status" -eq 0 ]
  [[ $output == *"1 of $(modules_all | grep -c .) enabled"* ]]
  [[ $output == *"$(module_desc git)"* ]]
}

@test "apply: a mistyped --dry-run is refused, not ignored" {
  dot apply --dry
  [ "$status" -ne 0 ]
  [[ $output == *"unknown option '--dry'"* ]]
  [[ $output != *"Core packages"* ]]
}

@test "apply: --dry-run is accepted and changes nothing" {
  config_generate "A" "a@b.c" ""

  dot apply --dry-run
  [ "$status" -eq 0 ]
  [[ $output == *"Dry run: nothing was changed."* ]]
  [ ! -e "$HOME/.local/bin/dot" ]
}

pull_apply() {
  run env PATH="$DOT_TMP/stub:$HOME/.local/bin:$PATH" "$DOT_ROOT/bin/dot" apply "$@"
}

@test "apply --pull: fast-forwards once, then the pulled bin/dot applies" {
  config_generate "A" "a@b.c" ""
  with_git

  pull_apply --pull
  [ "$status" -eq 0 ]
  [[ $output == *"pulling"* ]]
  [[ $output == *"Done"* ]]
  [ "$(grep -c 'pull --ff-only' "$DOT_TMP/git-calls")" -eq 1 ]
}

@test "apply --pull: uncommitted changes refuse before anything is pulled or applied" {
  config_generate "A" "a@b.c" ""
  GIT_DIRTY=' M lib/fs.sh' with_git

  pull_apply --pull
  [ "$status" -ne 0 ]
  [[ $output == *"uncommitted changes"* ]]
  ! grep -q 'pull --ff-only' "$DOT_TMP/git-calls"
  [[ $output != *"Core packages"* ]]
}

@test "apply --pull: the dirty check leaves untracked files out" {
  config_generate "A" "a@b.c" ""
  with_git

  pull_apply --pull
  [ "$status" -eq 0 ]
  grep -q 'status --porcelain --untracked-files=no' "$DOT_TMP/git-calls"
}

@test "apply --pull: a pull that cannot fast-forward applies nothing" {
  config_generate "A" "a@b.c" ""
  GIT_PULL=1 with_git

  pull_apply --pull
  [ "$status" -ne 0 ]
  [[ $output == *"could not fast-forward"* ]]
  [[ $output != *"Core packages"* ]]
}

@test "apply --pull --dry-run: announces the pull and never calls git" {
  config_generate "A" "a@b.c" ""
  with_git

  pull_apply --pull --dry-run
  [ "$status" -eq 0 ]
  says pull 'git pull --ff-only'
  [ ! -e "$DOT_TMP/git-calls" ]
  [[ $output == *"Dry run: nothing was changed."* ]]
}

@test "apply: says which config it read before it changes anything" {
  config_generate "A" "a@b.c" ""

  dot apply --dry-run
  [ "$status" -eq 0 ]
  [[ $output == *"$DOT_CONFIG"* ]]
  [[ $output == *"DRY RUN -- nothing will change"* ]]
}

@test "apply: says what it read and checked before the first write" {
  config_generate "A" "a@b.c" "git"

  dot apply --dry-run
  [ "$status" -eq 0 ]
  [[ $output == *"config parses"*"1 module known"*"hooks parse"* ]]
}

@test "apply: a dry run ends with the changes it would make, counted" {
  config_generate "A" "a@b.c" "git"

  dot apply --dry-run
  [ "$status" -eq 0 ]
  [[ $output == *"Plan"* ]]
  [[ $output =~ [0-9]+\ changes?\ +.*written ]]
  [[ $output == *"To make these changes: "*"dot apply"* ]]
}

@test "apply: a real run leaves a transcript and names it" {
  config_generate "A" "a@b.c" ""
  mkdir -p "$DOT_TMP/stub"
  printf '#!/usr/bin/env bash\nexit 0\n' >"$DOT_TMP/stub/brew"
  chmod +x "$DOT_TMP/stub/brew"

  run env PATH="$DOT_TMP/stub:$HOME/.local/bin:$PATH" "$DOT_ROOT/bin/dot" apply
  [ "$status" -eq 0 ]

  local log="$DOT_STATE/logs/$DOT_RUN_ID-apply.log"
  [ -f "$log" ]
  [[ $(cat "$log") == *"packages"* ]]
  [[ $(cat "$log") == *"Done"* ]]
  [[ $output == *"-apply.log"* ]]
}

@test "apply: a byte that is not UTF-8 does not end the run" {
  config_generate "A" "a@b.c" ""
  mkdir -p "$DOT_TMP/stub"
  printf '#!/usr/bin/env bash\nif [[ $1 == bundle && $2 != check ]]; then printf "bad \\377 byte\\n"; fi\n' >"$DOT_TMP/stub/brew"
  chmod +x "$DOT_TMP/stub/brew"

  run env LC_ALL=en_US.UTF-8 PATH="$DOT_TMP/stub:$HOME/.local/bin:$PATH" "$DOT_ROOT/bin/dot" apply
  [ "$status" -eq 0 ]
  LC_ALL=C grep -q "bad $(printf '\377') byte" "$DOT_STATE/logs/$DOT_RUN_ID-apply.log"
  grep -q Done "$DOT_STATE/logs/$DOT_RUN_ID-apply.log"
}

@test "apply: a die inside a group ends the run instead of hanging it" {
  config_generate "A" "a@b.c" "git"
  local root=$DOT_TMP/root
  mkdir -p "$root"
  cp -R "$DOT_ROOT/bin" "$DOT_ROOT/lib" "$DOT_ROOT/core" "$root/"
  ln -s "$DOT_ROOT/modules" "$root/modules"
  printf '\nmodule_apply() { die "boom in the group"; }\n' >>"$root/lib/modules.sh"

  run perl -e 'alarm 30; exec @ARGV' "$root/bin/dot" apply
  [ "$status" -eq 1 ]
  [[ $output == *"boom in the group"* ]]
}

@test "apply: a dry run writes no log" {
  config_generate "A" "a@b.c" ""

  dot apply --dry-run
  [ "$status" -eq 0 ]
  [ ! -d "$DOT_STATE/logs" ]
}

@test "apply: keeps the twenty most recent logs" {
  config_generate "A" "a@b.c" ""
  mkdir -p "$DOT_TMP/stub" "$DOT_STATE/logs"
  printf '#!/usr/bin/env bash\nexit 0\n' >"$DOT_TMP/stub/brew"
  chmod +x "$DOT_TMP/stub/brew"

  local i
  for i in $(seq -w 1 25); do
    printf 'old\n' >"$DOT_STATE/logs/00000000-0000$i.log"
  done

  run env PATH="$DOT_TMP/stub:$HOME/.local/bin:$PATH" "$DOT_ROOT/bin/dot" apply
  [ "$status" -eq 0 ]

  local kept
  kept=$(find "$DOT_STATE/logs" -name '*.log' | wc -l | tr -d ' ')
  [ "$kept" -eq 20 ]
  [ -f "$DOT_STATE/logs/$DOT_RUN_ID-apply.log" ]
}

@test "doctor: an unlinked module fails the whole run" {
  config_generate "A" "a@b.c" "git"
  pass_core_checks

  run "$DOT_ROOT/bin/dot" doctor

  [ "$status" -eq 1 ]
  [[ $output == *"not linked"* ]]
  [[ $output != *"Everything looks right"* ]]
}

@test "doctor: a check group that stops is shown with what it said, and the run goes on" {
  config_generate "A" "a@b.c" "git"
  pass_core_checks
  local root=$DOT_TMP/root
  mkdir -p "$root"
  cp -R "$DOT_ROOT/bin" "$DOT_ROOT/lib" "$DOT_ROOT/core" "$root/"
  ln -s "$DOT_ROOT/modules" "$root/modules"
  printf '\nmodule_doctor() { echo "boom from the check" >&2; return 3; }\n' >>"$root/lib/modules.sh"

  run env DOT_ROOT="$root" "$root/bin/dot" doctor
  [ "$status" -eq 1 ]
  [[ $output == *"boom from the check"* ]]
  [[ $output == *"git: checks stopped (exit 3)"* ]]
  [[ $output == *"── Result"* ]]
}

@test "doctor: a warning is not drowned out by the summary" {
  config_generate "A" "a@b.c" ""
  pass_core_checks

  mkdir -p "$HOME/.config/git"
  ln -s "$DOT_ROOT/bin/dot" "$HOME/.config/git/leftover"

  run "$DOT_ROOT/bin/dot" doctor

  [[ $output == *"unclaimed"* ]]
  [[ $output != *"Everything looks right"* ]]
  [[ $output == *warning* ]]
  [ "$status" -eq 0 ]
}

@test "doctor: a clean machine still says so" {
  config_generate "A" "a@b.c" ""
  pass_core_checks
  with_git

  run env PATH="$DOT_TMP/stub:$PATH" "$DOT_ROOT/bin/dot" doctor

  [ "$status" -eq 0 ]
  [[ $output == *"Everything looks right"* ]]
}

with_brew() {
  mkdir -p "$DOT_TMP/stub"
  cat >"$DOT_TMP/stub/brew" <<EOF
#!/usr/bin/env bash
case "\$1 \$2" in
  'leaves --installed-on-request') printf '%s\n' $1 ;;
  'list --cask') printf '%s\n' $2 ;;
  *) exit 0 ;;
esac
EOF
  chmod +x "$DOT_TMP/stub/brew"
}

@test "doctor: a package no Brewfile names is reported, and is not a problem" {
  config_generate "A" "a@b.c" ""
  pass_core_checks
  with_git
  with_brew fd curseforge

  run env PATH="$DOT_TMP/stub:$HOME/.local/bin:$PATH" "$DOT_ROOT/bin/dot" doctor

  [ "$status" -eq 0 ]
  says unmanaged '2 packages no Brewfile names'
  [[ $output == *"Formula fd"* ]]
  [[ $output == *"Cask curseforge"* ]]
  [[ $output == *"Everything looks right"* ]]
  [[ $output != *problem* ]]
  [[ $output != *warning* ]]
}

@test "doctor: a machine holding only what the Brewfiles name says so" {
  config_generate "A" "a@b.c" ""
  pass_core_checks
  with_brew bash ''

  run env PATH="$DOT_TMP/stub:$HOME/.local/bin:$PATH" "$DOT_ROOT/bin/dot" doctor

  [ "$status" -eq 0 ]
  says unmanaged 'none'
}

@test "doctor: a Mac without Homebrew is reported, and the run still ends in a verdict" {
  config_generate "A" "a@b.c" "git"
  pass_core_checks
  with_git
  rm -f "$DOT_TMP/stub/brew"
  mkdir -p "$DOT_TMP/tools"
  local t
  for t in dasel taplo jq; do ln -s "$(command -v "$t")" "$DOT_TMP/tools/$t"; done

  run env PATH="$DOT_TMP/stub:$DOT_TMP/tools:$HOME/.local/bin:/usr/bin:/bin:/usr/sbin:/sbin" \
    DOT_BREW_BIN="$DOT_TMP/no-brew" "$DOT_ROOT/bin/dot" doctor
  [ "$status" -eq 1 ]
  [[ $output == *"Homebrew is not installed -- cannot check core"* ]]
  [[ $output == *"Result"* ]]
  [[ $output != *"return 1"* ]]
}

@test "doctor: with Homebrew off PATH the enabled modules are still checked" {
  config_generate "A" "a@b.c" "git"
  pass_core_checks
  with_git
  mkdir -p "$DOT_TMP/prefix"
  local t
  for t in dasel taplo jq; do ln -s "$(command -v "$t")" "$DOT_TMP/prefix/$t"; done
  printf '#!/bin/bash\nif [[ $1 == shellenv ]]; then echo "export PATH=\\"%s:\\$PATH\\""; fi\n' \
    "$DOT_TMP/prefix" >"$DOT_TMP/prefix/brew"
  chmod +x "$DOT_TMP/prefix/brew"
  rm -f "$DOT_TMP/stub/brew"

  run env PATH="$DOT_TMP/stub:$HOME/.local/bin:/usr/bin:/bin:/usr/sbin:/sbin" \
    DOT_BREW_BIN="$DOT_TMP/prefix/brew" "$DOT_ROOT/bin/dot" doctor
  [ "$status" -eq 1 ]
  [[ $output == *"core + 1 module"* ]]
  [[ $output != *"Everything looks right"* ]]
}

@test "doctor: a healthy module is one line, and --verbose is the way back" {
  config_generate "A" "a@b.c" "git"
  pass_core_checks
  fs_link_tree "$DOT_ROOT/modules/git"

  run "$DOT_ROOT/bin/dot" doctor
  [[ $output != *"all linked"* ]]

  run "$DOT_ROOT/bin/dot" doctor --verbose
  [[ $output == *"all linked"* ]]
}

@test "apply: five real modules, then the checks accept what they produced" {
  config_generate "A" "a@b.c" "$(printf 'claude-code\ncmux\ngit\nssh\nzsh\n')"
  with_plugins context7@claude-plugins-official
  mkdir -p "$DOT_TMP/stub"
  printf '#!/usr/bin/env bash\nexit 0\n' >"$DOT_TMP/stub/brew"
  chmod +x "$DOT_TMP/stub/brew"
  unset ZDOTDIR

  run env PATH="$DOT_TMP/stub:$HOME/.local/bin:$PATH" "$DOT_ROOT/bin/dot" apply
  [ "$status" -eq 0 ] || [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output != *problem* ]]

  [ -L "$HOME/.config/git/config" ]
  [ -L "$HOME/.config/zsh/.zshrc" ]
  [ -L "$HOME/.ssh/config" ]
  [ -L "$HOME/.config/cmux/cmux.json" ]
  [ -f "$HOME/.claude/settings.json" ]
  [ -f "$HOME/.config/git/config.local" ]

  local name
  for name in claude-code cmux git ssh zsh; do
    says "$name" "$(module_desc "$name")"
  done
}

@test "apply: a second run of the same five changes nothing and says so" {
  config_generate "A" "a@b.c" "$(printf 'claude-code\ncmux\ngit\nssh\nzsh\n')"
  with_plugins context7@claude-plugins-official
  mkdir -p "$DOT_TMP/stub"
  printf '#!/usr/bin/env bash\nexit 0\n' >"$DOT_TMP/stub/brew"
  chmod +x "$DOT_TMP/stub/brew"
  unset ZDOTDIR

  env PATH="$DOT_TMP/stub:$HOME/.local/bin:$PATH" "$DOT_ROOT/bin/dot" apply >/dev/null 2>&1 || true
  local after_first
  after_first=$(home_snapshot)

  run env PATH="$DOT_TMP/stub:$HOME/.local/bin:$PATH" DOT_RUN_ID=second \
    "$DOT_ROOT/bin/dot" apply
  [[ $output != *problem* ]]
  [[ $output == *"none -- this Mac already matches the repo"* ]]

  local after_second
  after_second=$(home_snapshot)
  [ "$after_first" = "$after_second" ]
}

@test "doctor: an unknown option is refused, like every other verb's" {
  config_generate "A" "a@b.c" ""
  run "$DOT_ROOT/bin/dot" doctor --verbos
  [ "$status" -ne 0 ]
  [[ $output == *"unknown option"* ]]
}

@test "apply: a taplo that crashed does not stop the run" {
  config_generate "A" "a@b.c" ""
  pass_core_checks
  printf '#!/bin/sh\nexit 101\n' >"$DOT_TMP/taplo-crash"
  chmod +x "$DOT_TMP/taplo-crash"

  export DOT_TAPLO_BIN="$DOT_TMP/taplo-crash"

  run "$DOT_ROOT/bin/dot" apply
  [ "$status" -eq 0 ]
  [[ $output != *"not valid TOML"* ]]
}

@test "doctor: a stale module name is a failure, not a shrug" {
  config_generate "A" "a@b.c" "$(printf 'git\ntypoo\n')"
  pass_core_checks

  run "$DOT_ROOT/bin/dot" doctor

  [ "$status" -eq 1 ]
  [[ $output == *"unknown module 'typoo'"* ]]
  [[ $output != *"Everything looks right"* ]]
  says git "$(module_desc git)"
}

@test "config: an unknown option is refused" {
  dot config --initt
  [ "$status" -ne 0 ]
  [[ $output == *"unknown option '--initt'"* ]]
}

@test "config: --init refuses to overwrite a config that already exists" {
  config_generate "A" "a@b.c" ""
  local before
  before=$(cat "$DOT_CONFIG")
  printf '#!/bin/sh
touch "%s"
' "$DOT_TMP/curl-called" >"$DOT_TMP/curl"
  chmod +x "$DOT_TMP/curl"

  DOT_CURL_BIN="$DOT_TMP/curl" dot config --init </dev/null
  [ "$status" -ne 0 ]
  [[ $output == *"already exists"* ]]
  [[ $output != *"GitHub username"* ]]
  [ ! -e "$DOT_TMP/curl-called" ]
  [ "$(cat "$DOT_CONFIG")" = "$before" ]
}

@test "config: with no config yet, points at --init instead of opening an editor" {
  EDITOR=false dot config
  [ "$status" -ne 0 ]
  [[ $output == *"dot config --init"* ]]
}

@test "config: opens \$EDITOR on the config file, and on nothing else" {
  config_generate "A" "a@b.c" ""
  printf '#!/usr/bin/env bash\nprintf "EDITED[%%s]\\n" "$@"\n' >"$DOT_TMP/fake-editor"
  chmod +x "$DOT_TMP/fake-editor"

  EDITOR="$DOT_TMP/fake-editor" dot config
  [ "$status" -eq 0 ]
  [ "$output" = "EDITED[$DOT_CONFIG]" ]
}

@test "cli: a terminal that inherited a hook's variables still gets a run of its own" {
  config_generate "A" "a@b.c" ""

  DOT_UI_RECORDS=1 DOT_UI_INDENT='    ' DOT_MODULE=apps dot apply --dry-run
  [ "$status" -eq 0 ]
  [[ $output != *"$__UI_RS"* ]]
  says config "${DOT_CONFIG/#$HOME/\~}"
}

@test "cli: an inherited run id does not write over that run's log" {
  listing zsh
  pass_core_checks
  staged_git
  mkdir -p "$DOT_STATE/logs"
  printf 'old\n' >"$DOT_STATE/logs/$DOT_RUN_ID-add.log"

  DOT_UI_RECORDS=1 "$DOT_ROOT/bin/dot" add git >/dev/null 2>&1 || true
  [ "$(cat "$DOT_STATE/logs/$DOT_RUN_ID-add.log")" = old ]
  [ "$(find "$DOT_STATE/logs" -name '*-add.log' | wc -l)" -eq 2 ]
}

@test "add and remove: a dry run names the command that makes its changes" {
  listing git
  pass_core_checks
  staged_git

  dot add zsh --dry-run
  [[ $output == *"To make these changes: "*"dot add zsh"* ]]
  dot remove git --dry-run
  [[ $output == *"To make these changes: "*"dot remove git"* ]]
}

@test "config: the editor does not inherit the run's id" {
  config_generate "A" "a@b.c" ""
  printf '#!/bin/sh\necho "id=${DOT_RUN_ID:-none}" >"%s"\n' "$DOT_TMP/editor-saw" >"$DOT_TMP/editor"
  chmod +x "$DOT_TMP/editor"

  EDITOR="$DOT_TMP/editor" run "$DOT_ROOT/bin/dot" config
  [ "$(cat "$DOT_TMP/editor-saw")" = id=none ]
}

@test "config: a config left broken by the editor is reported when it closes" {
  config_generate "A" "a@b.c" ""
  printf '#!/usr/bin/env bash\nprintf "enabled = [\\n" >>"$1"\n' >"$DOT_TMP/breaking-editor"
  chmod +x "$DOT_TMP/breaking-editor"

  EDITOR="$DOT_TMP/breaking-editor" dot config
  [ "$status" -eq 0 ]
  [[ $output == *"config"*"not valid TOML"* ]]
  [[ $output == *"fix it with: dot config"* ]]
}

@test "config: an editor that quits with an error still gets the config checked" {
  config_generate "A" "a@b.c" ""
  printf '#!/usr/bin/env bash\nprintf "enabled = [\\n" >>"$1"\nexit 1\n' >"$DOT_TMP/quitting-editor"
  chmod +x "$DOT_TMP/quitting-editor"

  EDITOR="$DOT_TMP/quitting-editor" dot config
  [[ $output == *"editor"*"exited with status 1"* ]]
  [[ $output == *"config"*"not valid TOML"* ]]
}

@test "apply: a dry run on a fresh machine does not run the wizard" {
  mkdir -p "$DOT_TMP/stub"
  printf '#!/usr/bin/env bash\necho WIZARD-RAN\n' >"$DOT_TMP/stub/fzf"
  chmod +x "$DOT_TMP/stub/fzf"

  printf '#!/bin/sh
touch "%s"
' "$DOT_TMP/curl-called" >"$DOT_TMP/curl"
  chmod +x "$DOT_TMP/curl"

  run env PATH="$DOT_TMP/stub:$PATH" DOT_CURL_BIN="$DOT_TMP/curl" "$DOT_ROOT/bin/dot" apply --dry-run

  [ "$status" -ne 0 ]
  [[ $output != *"WIZARD-RAN"* ]]
  [ ! -e "$DOT_TMP/curl-called" ]
  [[ $output == *"dot config --init"* ]]
  [[ $output != *"brew output above"* ]]
  [ ! -f "$DOT_CONFIG" ]
}

@test "doctor: with no config, says how to make one rather than crashing" {
  run "$DOT_ROOT/bin/dot" doctor
  [ "$status" -ne 0 ]
  [[ $output == *"dot config --init"* ]]
  [[ $output != *dasel* ]]
}

@test "apply: ends by running the doctor checks against what it produced" {
  config_generate "A" "a@b.c" ""
  with_git

  run env PATH="$DOT_TMP/stub:$HOME/.local/bin:$PATH" "$DOT_ROOT/bin/dot" apply
  [ "$status" -eq 0 ]
  [[ $output == *"Checking"* ]]
  [[ $output == *"1 of 1 clean"* ]]
}

@test "apply: a machine the checks reject does not report success" {
  config_generate "A" "a@b.c" ""
  mkdir -p "$DOT_TMP/stub"
  printf '#!/usr/bin/env bash\nexit 0\n' >"$DOT_TMP/stub/brew"
  chmod +x "$DOT_TMP/stub/brew"

  run env PATH="$DOT_TMP/stub:$PATH" DOT_XCODE_SELECT=/usr/bin/false "$DOT_ROOT/bin/dot" apply
  [ "$status" -ne 0 ]
  [[ $output == *problem* ]]
}

@test "apply: a dry run does not run the checks" {
  config_generate "A" "a@b.c" ""

  dot apply --dry-run
  [ "$status" -eq 0 ]
  [[ $output != *"Orphaned links"* ]]
}

@test "doctor: an orphan is attributed, and sent to the module's remove.sh" {
  [ -f "$DOT_ROOT/modules/git/remove.sh" ]

  config_generate "A" "a@b.c" ""
  pass_core_checks

  mkdir -p "$HOME/.config/git"
  ln -s "$DOT_ROOT/modules/git/home/.config/git/config" "$HOME/.config/git/config"

  run "$DOT_ROOT/bin/dot" doctor

  [[ $output == *"git is not enabled"* ]]
  [[ $output == *"dot remove git -- unlinks them and runs its remove.sh"* ]]
  [ "$status" -eq 0 ]
}

@test "doctor: a module with no remove.sh is not sent to one" {
  [ ! -f "$DOT_ROOT/modules/cmux/remove.sh" ]

  config_generate "A" "a@b.c" ""
  pass_core_checks

  mkdir -p "$HOME/.config/cmux"
  ln -s "$DOT_ROOT/modules/cmux/home/.config/cmux/cmux.json" \
    "$HOME/.config/cmux/cmux.json"

  run "$DOT_ROOT/bin/dot" doctor

  [[ $output == *"cmux is not enabled"* ]]
  [[ $output == *"nothing else behind"* ]]
  [[ $output != *"remove.sh"* ]]
}

@test "doctor: an orphan from a disabled module is counted as a warning, and status stays 0" {
  config_generate "A" "a@b.c" ""
  pass_core_checks
  with_git

  mkdir -p "$HOME/.config/git"
  ln -s "$DOT_ROOT/modules/git/home/.config/git/config" "$HOME/.config/git/config"

  run env PATH="$DOT_TMP/stub:$PATH" "$DOT_ROOT/bin/dot" doctor

  [ "$status" -eq 0 ]
  [[ $output == *"1 warning"* ]]
  [[ $output != *"Everything looks right"* ]]
}

@test "doctor: an orphan names the verb that finishes the job" {
  config_generate "A" "a@b.c" ""
  pass_core_checks

  mkdir -p "$HOME/.config/git"
  ln -s "$DOT_ROOT/modules/git/home/.config/git/config" "$HOME/.config/git/config"

  run "$DOT_ROOT/bin/dot" doctor

  [[ $output == *"dot remove git"* ]]
  [[ $output != *"no verb"* ]]
}

@test "config: --init followed by anything else is refused, and no wizard runs" {
  mkdir -p "$DOT_TMP/stub"
  printf '#!/bin/sh\nexit 130\n' >"$DOT_TMP/stub/fzf"
  chmod +x "$DOT_TMP/stub/fzf"

  run env PATH="$DOT_TMP/stub:$PATH" "$DOT_ROOT/bin/dot" config --init --bogus </dev/null
  [ "$status" -ne 0 ]
  [[ $output == *"unknown option '--bogus'"* ]]
  [ ! -e "$DOT_CONFIG" ]
}

@test "add: a module whose hook will not parse is refused before the config is touched" {
  listing zsh
  pass_core_checks
  local before
  before=$(cat "$DOT_CONFIG")

  mkdir -p "$DOT_TMP/repo"
  cp -R "$DOT_ROOT/." "$DOT_TMP/repo/"
  printf 'if then\n' >"$DOT_TMP/repo/modules/git/apply.sh"

  run env DOT_ROOT="$DOT_TMP/repo" "$DOT_TMP/repo/bin/dot" add git
  [ "$status" -ne 0 ]
  [[ $output == *"will not parse"* ]]
  [ "$(cat "$DOT_CONFIG")" = "$before" ]
}

listing() {
  printf 'schema = 1\n\n[user]\nname = "A"\nemail = "a@b.c"\n\n[modules]\nenabled = [\n' \
    >"$DOT_CONFIG"
  local name
  for name in "$@"; do printf '  "%s",\n' "$name" >>"$DOT_CONFIG"; done
  printf ']\n' >>"$DOT_CONFIG"
}

staged_git() {
  mkdir -p "$HOME/.config/git"
  ln -s "$DOT_ROOT/modules/git/home/.config/git/config" "$HOME/.config/git/config"
  printf '# Generated by the git module.\n' >"$HOME/.config/git/config.local"
}

@test "remove: unlinks the module, runs its hook, and drops it from the list" {
  listing git zsh
  pass_core_checks
  staged_git

  run "$DOT_ROOT/bin/dot" remove git
  [ "$status" -eq 0 ]

  [ ! -e "$HOME/.config/git/config" ]
  [ ! -e "$HOME/.config/git/config.local" ]
  run cfg_list 'modules.enabled'
  [ "${#lines[@]}" -eq 1 ]
  [ "${lines[0]}" = "zsh" ]
}

@test "remove: --dry-run changes nothing at all" {
  listing git
  pass_core_checks
  staged_git

  local before after config_before
  before=$(home_snapshot)
  config_before=$(cat "$DOT_CONFIG")

  run "$DOT_ROOT/bin/dot" remove git --dry-run
  [ "$status" -eq 0 ]

  after=$(home_snapshot)
  [ "$before" = "$after" ]
  [ "$config_before" = "$(cat "$DOT_CONFIG")" ]
}

@test "remove: says the packages are staying, every time" {
  listing git
  pass_core_checks
  staged_git

  run "$DOT_ROOT/bin/dot" remove git
  [[ $output == *'Packages stay installed. Removing those is `brew uninstall`'* ]]
}

@test "remove: a module already out of the list is still swept" {
  listing zsh
  pass_core_checks
  staged_git

  run "$DOT_ROOT/bin/dot" remove git
  [ "$status" -eq 0 ]
  [[ $output == *"not in the list"* ]]
  [ ! -e "$HOME/.config/git/config" ]
  [ ! -e "$HOME/.config/git/config.local" ]
}

@test "apply: a directory linked into the checkout is refused, and the repo stays as it was" {
  mkdir -p "$DOT_TMP/repo"
  cp -R "$DOT_ROOT"/bin "$DOT_ROOT"/lib "$DOT_ROOT"/core "$DOT_ROOT"/modules "$DOT_TMP/repo/"
  export DOT_ROOT="$DOT_TMP/repo"
  listing git
  pass_core_checks
  mkdir -p "$HOME/.config"
  ln -s "$DOT_ROOT/modules/git/home/.config/git" "$HOME/.config/git"
  local before
  before=$(cd "$DOT_ROOT" && find . -print0 | sort -z | xargs -0 ls -ld | awk '{print $1, $NF}')

  run "$DOT_ROOT/bin/dot" apply
  [ "$status" -ne 0 ]
  [[ $output == *"inside the repo"* ]]
  [ "$before" = "$(cd "$DOT_ROOT" && find . -print0 | sort -z | xargs -0 ls -ld | awk '{print $1, $NF}')" ]
}

@test "remove: a link the repo did not make is left alone" {
  listing zsh
  pass_core_checks
  mkdir -p "$DOT_TMP/my-other-dotfiles"
  printf 'my zshenv\n' >"$DOT_TMP/my-other-dotfiles/zshenv"
  ln -s "$DOT_TMP/my-other-dotfiles/zshenv" "$HOME/.zshenv"

  run "$DOT_ROOT/bin/dot" remove zsh
  [ "$(readlink "$HOME/.zshenv")" = "$DOT_TMP/my-other-dotfiles/zshenv" ]
}

@test "remove: a link that could not be removed keeps the module listed" {
  listing git zsh
  pass_core_checks
  mkdir -p "$HOME/.config/zsh"
  ln -s "$DOT_ROOT/modules/zsh/home/.zshenv" "$HOME/.zshenv"
  ln -s "$DOT_ROOT/modules/zsh/home/.config/zsh/.zshrc" "$HOME/.config/zsh/.zshrc"
  chflags -h uchg "$HOME/.config/zsh/.zshrc"

  run "$DOT_ROOT/bin/dot" remove zsh
  chflags -h nouchg "$HOME/.config/zsh/.zshrc"

  [ "$status" -ne 0 ]
  [[ $output != *"return 1"* ]]
  [ -L "$HOME/.config/zsh/.zshrc" ]
  [ ! -e "$HOME/.zshenv" ]
  run cfg_list 'modules.enabled'
  [[ $output == *zsh* ]]
}

@test "add: --dry-run neither writes the config nor links anything" {
  listing zsh
  pass_core_checks

  local before
  before=$(cat "$DOT_CONFIG")

  run "$DOT_ROOT/bin/dot" add git --dry-run
  [ "$status" -eq 0 ]
  [ "$before" = "$(cat "$DOT_CONFIG")" ]
  [ ! -e "$HOME/.config/git/config" ]
}

@test "add: puts the module in the list and links its files" {
  listing zsh
  pass_core_checks

  run "$DOT_ROOT/bin/dot" add git
  [ "$status" -eq 0 ]
  grep -q "^bundle .*modules/git/Brewfile" "$DOT_TMP/brew-calls"

  run cfg_list 'modules.enabled'
  [[ $output == *git* ]]
  [ -L "$HOME/.config/git/config" ]
}

@test "add and remove refuse a name that is not a module" {
  listing zsh
  pass_core_checks

  run "$DOT_ROOT/bin/dot" add frobnicate
  [ "$status" -ne 0 ]
  [[ $output == *"no module 'frobnicate'"* ]]
  [[ $output == *available* ]]

  run "$DOT_ROOT/bin/dot" remove frobnicate
  [ "$status" -ne 0 ]
}

@test "add: a name that is part of a module's name suggests that module" {
  listing zsh
  pass_core_checks

  run "$DOT_ROOT/bin/dot" add k8s
  [ "$status" -ne 0 ]
  [[ $output =~ did\ you\ mean\ +cloud-k8s ]]
  run cfg_list 'modules.enabled'
  [[ $output != *cloud-k8s* ]]
}

@test "add and remove refuse an array they cannot edit safely" {
  printf 'schema = 1\n\n[modules]\nenabled = ["git"]\n' >"$DOT_CONFIG"
  pass_core_checks
  staged_git

  run "$DOT_ROOT/bin/dot" remove git
  [ "$status" -ne 0 ]
  [[ $output == *"edit it by hand"* ]]
  [ -L "$HOME/.config/git/config" ]
}

@test "remove: a module not in a hand-written list is removed without touching the list" {
  printf 'schema = 1\n\n[modules]\nenabled = ["zsh"]\n' >"$DOT_CONFIG"
  pass_core_checks
  staged_git
  local before
  before=$(cat "$DOT_CONFIG")

  run "$DOT_ROOT/bin/dot" remove git
  [ "$status" -eq 0 ]
  [[ $output != *"edit it by hand"* ]]
  [ ! -L "$HOME/.config/git/config" ]
  [ "$(cat "$DOT_CONFIG")" = "$before" ]
}

@test "add refuses a hand-written list even for a module it does not list" {
  printf 'schema = 1\n\n[modules]\nenabled = ["zsh"]\n' >"$DOT_CONFIG"
  pass_core_checks

  run "$DOT_ROOT/bin/dot" add git --dry-run
  [ "$status" -ne 0 ]
  [[ $output == *"edit it by hand"* ]]
}

@test "add: a module a hand-written list already holds is applied without touching the list" {
  printf 'schema = 1\n\n[modules]\nenabled = ["zsh"]\n' >"$DOT_CONFIG"
  pass_core_checks

  run "$DOT_ROOT/bin/dot" add zsh --dry-run
  [ "$status" -eq 0 ]
  [[ $output == *"already in the list"* ]]
}

@test "add: one module at a time, and a mistyped flag is fatal" {
  listing zsh
  pass_core_checks

  run "$DOT_ROOT/bin/dot" add git zsh
  [ "$status" -ne 0 ]
  [[ $output == *"one module at a time"* ]]

  run "$DOT_ROOT/bin/dot" remove git --dry
  [ "$status" -ne 0 ]
  [[ $output == *"unknown option '--dry'"* ]]

  run "$DOT_ROOT/bin/dot" add
  [ "$status" -ne 0 ]
  [[ $output == *"which module?"* ]]
}

@test "add and remove refuse a config that does not parse" {
  printf 'schema = 1\n\n[modules]\nenabled = [\n  "git",\n]\n\n[settings\n' \
    >"$DOT_CONFIG"
  pass_core_checks

  run "$DOT_ROOT/bin/dot" add zsh
  [ "$status" -ne 0 ]
  [[ $output == *"did not parse"* ]]

  run "$DOT_ROOT/bin/dot" remove git
  [ "$status" -ne 0 ]
  [[ $output == *"did not parse"* ]]
}

@test "logs: every verb that changes the machine writes one, named for it" {
  listing zsh
  pass_core_checks
  staged_git

  "$DOT_ROOT/bin/dot" add git >/dev/null 2>&1
  "$DOT_ROOT/bin/dot" remove git >/dev/null 2>&1

  [ -f "$DOT_STATE/logs/$DOT_RUN_ID-add.log" ]
  [ -f "$DOT_STATE/logs/$DOT_RUN_ID-remove.log" ]
  [[ $(cat "$DOT_STATE/logs/$DOT_RUN_ID-remove.log") == *"1 module"* ]]
}

@test "logs: the two read-only verbs write none" {
  listing zsh
  pass_core_checks

  run "$DOT_ROOT/bin/dot" doctor
  [ ! -d "$DOT_STATE/logs" ]

  EDITOR=true run "$DOT_ROOT/bin/dot" config
  [ ! -d "$DOT_STATE/logs" ]
}

@test "logs: a dry run of any verb writes none" {
  listing git
  pass_core_checks
  staged_git

  "$DOT_ROOT/bin/dot" add zsh --dry-run >/dev/null 2>&1
  "$DOT_ROOT/bin/dot" remove git --dry-run >/dev/null 2>&1

  [ ! -d "$DOT_STATE/logs" ]
}

@test "logs: the twenty kept are counted across verbs, not per verb" {
  listing zsh
  pass_core_checks
  mkdir -p "$DOT_STATE/logs"
  local i
  for i in $(seq -w 1 25); do
    printf 'old\n' >"$DOT_STATE/logs/00000000-0000$i-apply.log"
  done

  "$DOT_ROOT/bin/dot" add git >/dev/null 2>&1

  local kept
  kept=$(find "$DOT_STATE/logs" -name '*.log' | wc -l | tr -d ' ')
  [ "$kept" -eq 20 ]
  [ -f "$DOT_STATE/logs/$DOT_RUN_ID-add.log" ]
}

doctor_fetch() {
  with_git
  run env PATH="$DOT_TMP/stub:$PATH" "$DOT_ROOT/bin/dot" doctor "$@"
}

@test "doctor: on a terminal it says which group it is checking" {
  config_generate "A" "a@b.c" ""
  DOT_PROGRESS=1 DOT_ASCII=1 dot doctor
  [[ $output =~ checking\ +core\ +[-#]+\ +0:00 ]]
}

@test "doctor --fetch: fetches once, before the checks, and says so" {
  config_generate "A" "a@b.c" ""
  pass_core_checks

  doctor_fetch --fetch
  [ "$(grep -c 'fetch' "$DOT_TMP/git-calls")" -eq 1 ]
  says fetch "git fetch in"
  [[ $output == *"fetch"*"Checking"* ]]
}

@test "doctor --fetch: a remote that cannot be reached warns and the checks still run" {
  config_generate "A" "a@b.c" ""
  pass_core_checks

  GIT_FETCH=1 doctor_fetch --fetch
  says fetch "could not reach the remote"
  [[ $output == *"Checking"* ]]
  [[ $output == *"Result"* ]]
}

@test "doctor: without --fetch git is never asked to fetch" {
  config_generate "A" "a@b.c" ""
  pass_core_checks

  doctor_fetch
  ! grep -q 'fetch' "$DOT_TMP/git-calls"
}

@test "doctor: an option it does not know is fatal and fetches nothing" {
  config_generate "A" "a@b.c" ""
  pass_core_checks

  doctor_fetch --fech
  [ "$status" -ne 0 ]
  [[ $output == *"unknown option '--fech'"* ]]
  [ ! -e "$DOT_TMP/git-calls" ]
}

@test "doctor --help: explains --fetch and acts on nothing" {
  config_generate "A" "a@b.c" ""

  doctor_fetch --fetch --help
  [ "$status" -eq 0 ]
  [[ $output == *"--fetch"* ]]
  [ ! -e "$DOT_TMP/git-calls" ]
}

repo_copy() {
  mkdir -p "$DOT_TMP/repo"
  cp -R "$DOT_ROOT"/bin "$DOT_ROOT"/lib "$DOT_ROOT"/core "$DOT_ROOT"/modules "$DOT_TMP/repo/"
  export DOT_ROOT="$DOT_TMP/repo"
}

@test "remove: a remove.sh that does not parse is refused before anything is unlinked" {
  repo_copy
  listing git
  pass_core_checks
  staged_git
  printf 'if then\n' >"$DOT_ROOT/modules/git/remove.sh"

  run "$DOT_ROOT/bin/dot" remove git
  [ "$status" -ne 0 ]
  [ -L "$HOME/.config/git/config" ]
  run cfg_list 'modules.enabled'
  [[ $output == *git* ]]
}

@test "add and remove refuse a path where a module name belongs" {
  listing zsh
  pass_core_checks
  local before name
  before=$(cat "$DOT_CONFIG")
  for name in git/ ./git ../modules/git; do
    run "$DOT_ROOT/bin/dot" add "$name"
    [ "$status" -ne 0 ]
    [[ $output == *"there is no module '$name'"* ]]
    [ "$before" = "$(cat "$DOT_CONFIG")" ]
    run "$DOT_ROOT/bin/dot" remove "$name"
    [ "$status" -ne 0 ]
  done
  [ ! -e "$HOME/.config/git/config" ]
}

@test "a name listed twice is one module" {
  listing git git
  run modules_enabled
  [ "${#lines[@]}" -eq 1 ]
}

@test "a config path is not a module name" {
  listing git/
  run modules_unknown
  [ "$output" = "git/" ]
}

@test "add: refuses while the config lists a module that does not exist" {
  listing zsh nope
  pass_core_checks
  local before
  before=$(cat "$DOT_CONFIG")

  run "$DOT_ROOT/bin/dot" add git
  [ "$status" -ne 0 ]
  [[ $output == *"do not exist: nope"* ]]
  [ "$before" = "$(cat "$DOT_CONFIG")" ]
}

@test "remove: a dry run that failed says what the real run would, config kept" {
  repo_copy
  listing git
  pass_core_checks
  staged_git
  printf '#!/usr/bin/env bash\nset -euo pipefail\nsource "${DOT_ROOT:?}/lib/dot.sh"\nfail demo broken\n' \
    >"$DOT_ROOT/modules/git/remove.sh"

  run "$DOT_ROOT/bin/dot" remove git --dry-run
  [[ $output == *"left 'git' listed"* ]]
  [[ $output != *"remove       'git'"* ]]
}

@test "add and remove announce the config change in the words a dry run uses" {
  listing zsh
  pass_core_checks

  run "$DOT_ROOT/bin/dot" add git --dry-run
  local dry
  dry=$(grep -o "enable .*'git' in .*" <<<"$output" | tr -s ' ')
  [ -n "$dry" ]
  run "$DOT_ROOT/bin/dot" add git
  [ "$(grep -o "enable .*'git' in .*" <<<"$output" | tr -s ' ')" = "$dry" ]

  run "$DOT_ROOT/bin/dot" remove git --dry-run
  dry=$(grep -o "remove .*'git' from .*" <<<"$output" | tr -s ' ')
  [ -n "$dry" ]
  run "$DOT_ROOT/bin/dot" remove git
  [ "$(grep -o "remove .*'git' from .*" <<<"$output" | tr -s ' ')" = "$dry" ]
}

@test "add and remove count the config edit among the changes" {
  listing zsh
  pass_core_checks

  run "$DOT_ROOT/bin/dot" add git --dry-run
  [[ $output != *"already matches the repo"* ]]
  [[ $output == *"1 enable"* ]]

  run "$DOT_ROOT/bin/dot" add git
  run "$DOT_ROOT/bin/dot" remove git --dry-run
  local group total
  group=$(sed -n -E 's/.*✓ ([0-9]+) changes.*/\1/p' <<<"$output")
  total=$(sed -n -E 's/.*→ ([0-9]+) changes.*/\1/p' <<<"$output")
  [ -n "$group" ]
  [ "$total" -eq $((group + 1)) ]
}

@test "a run that dies after it began leaves no temp files behind" {
  export TMPDIR="$DOT_TMP/tmp"
  mkdir -p "$TMPDIR" "$DOT_TMP/cfg"
  export DOT_CONFIG="$DOT_TMP/cfg/config.toml"
  listing zsh
  pass_core_checks
  chmod a-w "$DOT_TMP/cfg"

  run "$DOT_ROOT/bin/dot" add git
  chmod u+w "$DOT_TMP/cfg"
  [ "$status" -ne 0 ]
  [[ $output == *"could not write the config"* ]]
  [ -z "$(ls -A "$TMPDIR")" ]
}

@test "a refused add or remove writes no transcript" {
  listing zsh
  pass_core_checks
  run "$DOT_ROOT/bin/dot" add nope
  [ "$status" -ne 0 ]
  run "$DOT_ROOT/bin/dot" remove nope
  [ "$status" -ne 0 ]
  [ -z "$(find "$DOT_STATE/logs" -name '*.log' 2>/dev/null)" ]
}

@test "doctor: a config that does not parse leaves the orphan scan unanswered, not full" {
  listing git
  pass_core_checks
  with_git
  fs_link_tree "$DOT_ROOT/modules/git" >/dev/null
  printf 'enabled = [\n' >>"$DOT_CONFIG"

  run env PATH="$DOT_TMP/stub:$HOME/.local/bin:$PATH" "$DOT_ROOT/bin/dot" doctor
  [[ $output == *"could not be checked -- the config does not parse"* ]]
  [[ $output != *".config/git/config"$'\n'* ]]
  [[ $output != *"dot remove git"* ]]
}

@test "cli: runs from the checkout it is in, whatever DOT_ROOT and CDPATH say" {
  local other="$DOT_TMP/other"
  mkdir -p "$other" "$DOT_TMP/trap/bin"
  cp -R "$DOT_ROOT/bin" "$DOT_ROOT/lib" "$DOT_ROOT/core" "$DOT_ROOT/modules" "$other/"
  config_generate "A" "a@b.c" ""
  run env DOT_ROOT="$DOT_TMP/elsewhere" "$other/bin/dot" apply --dry-run
  [ "$status" -eq 0 ]
  [[ $output == *"repo "*"/other"* ]]

  cd "$other"
  run env CDPATH="$DOT_TMP/trap" bin/dot --help
  [ "$status" -eq 0 ]
  [[ $output == *"usage: dot"* ]]
}

@test "apply --pull: a git that cannot read the checkout is not called a missing one" {
  cp -R "$DOT_ROOT/bin" "$DOT_ROOT/lib" "$DOT_ROOT/core" "$DOT_ROOT/modules" "$DOT_TMP/"
  mkdir "$DOT_TMP/.git" "$DOT_TMP/stub"
  printf '#!/bin/sh\necho "fatal: detected dubious ownership" >&2\nexit 128\n' >"$DOT_TMP/stub/git"
  chmod +x "$DOT_TMP/stub/git"
  run env PATH="$DOT_TMP/stub:$PATH" "$DOT_TMP/bin/dot" apply --pull
  [ "$status" -eq 1 ]
  [[ $output == *"dubious ownership"* ]]
  [[ $output == *"git cannot read the repo"* ]]
  [[ $output != *"not a git checkout"* ]]

  rmdir "$DOT_TMP/.git"
  run "$DOT_TMP/bin/dot" apply --pull
  [[ $output == *"not a git checkout"* ]]
}

@test "apply: a log or temporary directory that cannot be written is named, and nothing changes" {
  config_generate "A" "a@b.c" "git"
  mkdir -p "$DOT_STATE/logs"
  chmod 500 "$DOT_STATE/logs"
  dot apply
  chmod 700 "$DOT_STATE/logs"
  [ "$status" -eq 1 ]
  [[ $output == *"The log cannot be written"* ]]
  [[ $output != *"bin/dot:"* ]]

  run env TMPDIR="$DOT_TMP/absent" "$DOT_ROOT/bin/dot" apply
  [ "$status" -eq 1 ]
  [[ $output == *"No temporary file can be made"* ]]
  [ ! -e "$HOME/.config/git" ]
}

@test "apply: next steps are typeable before dot is on PATH, and a first run asks for a new terminal" {
  # The machine running the tests may have its own dot on PATH.
  local PATH="$BATS_RUN_TMPDIR/stubs/brew:${BASH%/*}:/usr/bin:/bin"
  dot apply --dry-run
  says next "$DOT_ROOT/bin/dot config --init"

  config_generate "A" "a@b.c" "zsh"
  dot apply
  [[ $output == *"open a new terminal"* ]]

  run env PATH="$HOME/.local/bin:$PATH" "$DOT_ROOT/bin/dot" apply
  [[ $output != *"open a new terminal"* ]]
}

@test "apply: a second run refuses while one is going, and writes no log" {
  config_generate "A" "a@b.c" ""
  exec {held}<"$HOME"
  /usr/bin/lockf -s -t 0 "$held"

  dot apply
  [ "$status" -eq 1 ]
  [[ $output == *"Another dot run is still working"* ]]
  [ ! -d "$DOT_STATE/logs" ]

  dot apply --dry-run
  [ "$status" -eq 0 ]
  exec {held}<&-
}

lock_is_free() {
  local held status=0
  exec {held}<"$HOME"
  /usr/bin/lockf -s -t 0 "$held" || status=$?
  exec {held}<&-
  return "$status"
}

# A brew that leaves a daemon behind, as installing 1Password's CLI does.
brew_leaves_a_daemon() {
  mkdir -p "$DOT_TMP/stub"
  cat >"$DOT_TMP/stub/brew" <<'STUB'
#!/usr/bin/env bash
if [[ $1 == bundle && $2 == --file && ! -e $DOT_TMP/daemon ]]; then
  sleep 300 </dev/null >/dev/null 2>&1 3>&- 4>&- &
  echo $! >"$DOT_TMP/daemon"
fi
STUB
  chmod +x "$DOT_TMP/stub/brew"
}

@test "apply: a daemon that outlives the run does not hold its lock" {
  local free=0 alive=0
  config_generate "A" "a@b.c" ""
  brew_leaves_a_daemon
  PATH="$DOT_TMP/stub:$PATH" dot apply
  lock_is_free || free=$?
  kill "$(cat "$DOT_TMP/daemon")" || alive=$?
  [ "$alive" -eq 0 ]
  [ "$free" -eq 0 ]
}

@test "apply: a refused run leaves the other run's lock alone" {
  local free=0
  config_generate "A" "a@b.c" ""
  exec {held}<"$HOME"
  /usr/bin/lockf -s -t 0 "$held"
  dot apply
  [ "$status" -eq 1 ]
  lock_is_free || free=$?
  exec {held}<&-
  [ "$free" -eq 75 ]
}

@test "apply: a lock that cannot be tried is said, and the run goes on" {
  config_generate "A" "a@b.c" ""
  pass_core_checks
  DOT_LOCKF_BIN="$DOT_TMP/no-lockf" dot apply
  [[ $output == *"could not be taken"* ]]
  [[ $output == *"Done"* ]]
}

interrupted_apply() {
  mkdir -p "$DOT_TMP/stub"
  cat >"$DOT_TMP/stub/brew" <<'STUB'
#!/usr/bin/env bash
if [[ $1 == bundle && $2 == "$STOP_AT" ]]; then
  if [[ $2 == --file ]]; then
    echo 'Installing jq'
    sleep 300 &
    echo $! >"$DOT_TMP/child"
  fi
  kill -"$STOP_WITH" "$(cat "$DOT_TMP/driver")"
  wait
fi
STUB
  chmod +x "$DOT_TMP/stub/brew"
  export STOP_WITH=$1 STOP_AT=$2
  run env PATH="$DOT_TMP/stub:$PATH" perl -e 'alarm 30; exec @ARGV' \
    bash -c 'echo $$ >"$DOT_TMP/driver"; exec "$DOT_ROOT/bin/dot" apply'
}

child_is_gone() {
  local i
  for ((i = 0; i < 2000; i++)); do
    kill -0 "$(cat "$DOT_TMP/child")" 2>/dev/null || return 0
  done
  return 1
}

@test "apply: an interrupted run says so, stops brew and never calls the group done" {
  local signal
  config_generate "A" "a@b.c" ""
  for signal in INT TERM; do
    interrupted_apply "$signal" --file
    [ "$status" -eq 1 ]
    [ "$(grep -c 'interrupted -- nothing is rolled back' <<<"$output")" -eq 1 ]
    [[ $output == *"1 problem"* ]]
    [[ ! $output =~ (✓|\+)\ done ]]
    child_is_gone
    grep -q 'interrupted --' "$DOT_STATE/logs/$DOT_RUN_ID-apply.log"
  done
}

@test "apply: an interrupt during the checks is said too" {
  config_generate "A" "a@b.c" ""
  interrupted_apply INT check
  [ "$status" -eq 1 ]
  [[ $output == *"Checking"* ]]
  [[ $output == *"interrupted -- nothing is rolled back"* ]]
}

finish_root() {
  ROOT=$DOT_TMP/root
  mkdir -p "$ROOT/modules/demo"
  cp -R "$DOT_ROOT/bin" "$DOT_ROOT/lib" "$DOT_ROOT/core" "$ROOT/"
  printf 'description = "a demo"\n' >"$ROOT/modules/demo/module.toml"
  printf '#!/usr/bin/env bash\nsource "$DOT_ROOT/lib/dot.sh"\necho applied >>"$DOT_TMP/applies"\n' \
    >"$ROOT/modules/demo/apply.sh"
  {
    printf '#!/usr/bin/env bash\nsource "$DOT_ROOT/lib/dot.sh"\n'
    printf 'if [[ ! -f $DOT_TMP/signed-in ]]; then warn login "never signed in"\n%s\nfi\n' "$1"
  } >"$ROOT/modules/demo/doctor.sh"
  config_generate "A" "a@b.c" "demo"
}

finish() { run env DOT_INTERACTIVE=1 "$ROOT/bin/dot" apply < <(printf "$1"); }

@test "finish: a step taken runs, and the checks are asked again" {
  finish_root 'todo 10 run login "sign in" "touch $DOT_TMP/signed-in; echo secret-code"'
  finish 'y\n'
  [ -f "$DOT_TMP/signed-in" ]
  [[ $output == *"Finish setting up"* ]]
  [[ $output == *"Checking again"* ]]
  [[ $output == *"secret-code"* ]]
  [[ ${output##*Checking again} != *"never signed in"* ]]
  [[ $output != *"Left for you"* ]]
  ! grep -q '^ *secret-code' "$DOT_STATE/logs/$DOT_RUN_ID-apply.log" || false
}

@test "finish: a step skipped, or a closed input, runs nothing and stays on the list" {
  finish_root 'todo 10 run login "sign in" "touch $DOT_TMP/signed-in"'
  local answer
  for answer in 'n\n' ''; do
    finish "$answer"
    [ ! -f "$DOT_TMP/signed-in" ]
    [[ $output != *"Checking again"* ]]
    [[ ${output##*Done} == *"Left for you"* ]]
  done
}

@test "finish: ask and apply take Enter for no, and run for yes" {
  local kind
  for kind in ask apply run; do
    rm -rf "$DOT_TMP/root" "$DOT_TMP/signed-in" "$DOT_CONFIG"
    finish_root "todo 10 $kind login 'sign in' 'touch \$DOT_TMP/signed-in'"
    finish '\n'
    if [[ $kind == run ]]; then
      [ -f "$DOT_TMP/signed-in" ]
    else
      [ ! -f "$DOT_TMP/signed-in" ]
    fi
  done
}

@test "finish: an apply step applies its module again" {
  finish_root 'todo 10 apply login "sign in" "touch $DOT_TMP/signed-in"'
  finish 'y\n'
  [ "$(grep -c applied "$DOT_TMP/applies")" -eq 2 ]
}

@test "finish: a command that fails stops its step, and is no failure of the run" {
  finish_root 'todo 10 run login "sign in" "exit 4" "touch $DOT_TMP/second"
todo 20 run next "another" "touch $DOT_TMP/next"'
  finish 'y\ny\n'
  [[ $output == *"stopped (exit 4)"* ]]
  [ ! -f "$DOT_TMP/second" ]
  [ -f "$DOT_TMP/next" ]
  [[ ${output##*Done} != *"stopped"* ]]
}

@test "finish: steps come in their own order, not the modules'" {
  finish_root 'todo 100 run last "z" "true"
todo 20 wait first "a"'
  finish '\n\n'
  [[ $output == *"[1/2]"*first*"[2/2]"*last* ]]
}

@test "finish: a command does not hold the run's lock" {
  finish_root 'todo 10 run login "x" "sleep 300 </dev/null >/dev/null 2>&1 & echo \$! >$DOT_TMP/child"'
  # Without the unlock at exit, so what is tested is that the command never had it.
  printf '#!/bin/sh\n[ "$1" = -k ] || exec /usr/bin/lockf "$@"\n' >"$DOT_TMP/lockf"
  chmod +x "$DOT_TMP/lockf"
  export DOT_LOCKF_BIN="$DOT_TMP/lockf"
  finish 'y\n'
  local free=0
  lock_is_free || free=$?
  kill "$(cat "$DOT_TMP/child")"
  [ "$free" -eq 0 ]
}

@test "finish: without a terminal, on a dry run and in doctor, nothing is offered or run" {
  finish_root 'todo 10 run login "sign in" "touch $DOT_TMP/signed-in"'
  run "$ROOT/bin/dot" apply </dev/null
  [[ $output != *"Finish setting up"* ]]
  [[ $output == *"Left for you"* ]]

  run env DOT_INTERACTIVE=1 "$ROOT/bin/dot" apply --dry-run < <(yes)
  [[ $output != *"Finish setting up"* ]]

  run env DOT_INTERACTIVE=1 "$ROOT/bin/dot" doctor < <(yes)
  [[ $output == *"Left for you"* ]]
  [ ! -f "$DOT_TMP/signed-in" ]
}

licence_missing() {
  mkdir -p "$DOT_TMP/lic"
  printf '#!/bin/sh\n[ -f "%s/accepted" ] && exit 0\necho "You have not agreed to the Xcode license agreements." >&2\nexit 69\n' \
    "$DOT_TMP" >"$DOT_TMP/lic/xcrun"
  printf '#!/bin/sh\necho "$*" >>"%s/sudo-calls"\ntouch "%s/accepted"\n' "$DOT_TMP" "$DOT_TMP" >"$DOT_TMP/lic/sudo"
  chmod +x "$DOT_TMP/lic/xcrun" "$DOT_TMP/lic/sudo"
  export DOT_XCRUN_BIN="$DOT_TMP/lic/xcrun" PATH="$DOT_TMP/lic:$PATH"
}

@test "licence: apply asks before the first brew, and goes on after a yes" {
  config_generate "A" "a@b.c" ""
  licence_missing
  run env DOT_INTERACTIVE=1 "$DOT_ROOT/bin/dot" apply < <(printf 'y\n')
  [ "$(cat "$DOT_TMP/sudo-calls")" = 'xcodebuild -license accept' ]
  says licence accepted
  [[ $output == *"Done"* ]]
}

@test "licence: Enter, a closed input or no terminal stops the run before any brew" {
  config_generate "A" "a@b.c" ""
  licence_missing
  local interactive
  for interactive in 1 0; do
    rm -f "$DOT_TMP/brew-calls"
    run env DOT_INTERACTIVE=$interactive "$DOT_ROOT/bin/dot" apply < <(printf '\n')
    [ "$status" -eq 1 ]
    [[ $output == *"licence is not accepted"*"sudo xcodebuild -license accept"* ]]
    [ ! -e "$DOT_TMP/sudo-calls" ]
    [ ! -e "$HOME/.local/bin/dot" ]
    ! grep -q '^bundle' "$DOT_TMP/brew-calls" 2>/dev/null || false
  done
}

@test "licence: doctor says it once, and calls no module it could not check clean" {
  config_generate "A" "a@b.c" "dotfiles-dev"
  pass_core_checks
  licence_missing
  dot doctor
  [ "$status" -eq 1 ]
  [ "$(grep -c 'licence: the Xcode licence' <<<"$output")" -eq 1 ]
  [[ $output != *"could not be checked -- brew bundle check"* ]]
  [[ $output != *"clean"* ]]
  [[ $output == *"1 problem in 1 of 2 modules"* ]]
  [[ $output == *"1 module not checked in full"* ]]
}
