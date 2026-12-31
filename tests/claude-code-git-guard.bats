#!/usr/bin/env bats

load helper

setup() {
  setup_sandbox
  SCRIPT="$DOT_ROOT/modules/claude-code/home/.claude/hooks/git-guard.sh"
  FEATURE="$DOT_TMP/feature"
  MAIN="$DOT_TMP/main"
  git init -q -b feat/x "$FEATURE"
  git init -q -b main "$MAIN"
}

decide() {
  run "$BASH" -c 'jq -nc --arg c "$1" --arg d "$2" "{tool_input: {command: \$c}, cwd: \$d}" | "$3"' \
    _ "$1" "${2:-$FEATURE}" "$SCRIPT"
  [ "$status" -eq 0 ]
  decision=$(jq -r '.hookSpecificOutput.permissionDecision // empty' <<<"$output")
}

denied() {
  decide "$@"
  [ "$decision" = deny ] || {
    echo "not denied: $1"
    return 1
  }
  [[ $output == *git-guard:* ]]
}

allowed() {
  decide "$@"
  [ -z "$output" ] || {
    echo "denied: $1 -- $output"
    return 1
  }
}

@test "git-guard: every spelling of a force-push is denied" {
  denied 'git push --force'
  denied 'git push -f origin feat/x'
  denied 'git push -fu origin feat/x'
  denied 'git push origin +feat/x'
  denied 'git -C . push --force'
  denied 'FOO=1 git push -f'
}

@test "git-guard: a guarded command later in a chain is still found" {
  denied 'cd sub && git push -f'
  denied 'make check; git push --force'
  denied '(git push -f)'
}

@test "git-guard: --force-with-lease and an ordinary push pass" {
  allowed 'git push --force-with-lease'
  allowed 'git push -u origin feat/x'
  allowed 'git push'
}

@test "git-guard: a push to main or master is denied, a tag push is not" {
  denied 'git push origin HEAD:main'
  denied 'git push origin refs/heads/master'
  denied 'git push origin main v1.0.0'
  allowed 'git push origin v1.0.0'
}

@test "git-guard: a bare push from main is denied, --tags from main is not" {
  denied 'git push' "$MAIN"
  denied 'git push -u origin HEAD' "$MAIN"
  allowed 'git push --tags' "$MAIN"
}

@test "git-guard: --no-verify is denied on commit and push" {
  denied 'git commit --no-verify -m wip'
  denied 'git commit -n -m wip'
  denied 'git push --no-verify'
}

@test "git-guard: reset --hard and clean -f are denied, their safe forms pass" {
  denied 'git reset --hard'
  denied 'git reset --hard origin/main'
  denied 'git clean -fd'
  denied 'git clean --force'
  allowed 'git reset --soft HEAD~1'
  allowed 'git clean -n'
  allowed 'git clean -fdn'
}

@test "git-guard: quoted text and heredoc bodies are data, not commands" {
  allowed "git commit -m 'never use --no-verify'"
  allowed 'git commit -m "explain git push --force"'
  allowed "$(printf '%s\n' "git commit -F - <<'EOF'" 'fix: x' '' 'git push --force is banned' 'EOF')"
  allowed 'echo git push -f'
}

@test "git-guard: a call that is not a command, or not git, passes silently" {
  run "$BASH" -c 'printf "{}" | "$1"' _ "$SCRIPT"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  allowed 'rm -rf build'
  allowed 'gitk --all'
}

@test "git-guard: quoting and a leading backslash do not hide git or its flags" {
  denied '"git" push --force'
  denied "git push '--force'"
  denied 'git push "--force"'
  denied '\git push --force'
  denied 'g""it push -f'
}

@test "git-guard: an abbreviated long option is the option it abbreviates" {
  denied 'git commit --no-verif -m wip'
  denied 'git push --forc'
  denied 'git reset --har'
  denied 'git clean --forc'
  allowed 'git push --force-with-lease=feat/x'
  allowed 'git clean --forc --dry'
}

@test "git-guard: a short flag inside a cluster still counts" {
  denied 'git commit -nm wip'
  denied 'git commit -anm wip'
  allowed 'git commit -mn'
  allowed 'git commit -m -n'
}

@test "git-guard: wrappers that take options do not hide the git behind them" {
  denied 'env -i git push --force'
  denied 'env -u HOME git push -f'
  denied 'sudo -u me git push --force'
  denied 'command -p git push --force'
  denied 'nice -n 5 git push -f'
  denied 'bash -c "git push --force"'
  denied "sh -lc 'git reset --hard'"
  denied 'eval git push -f'
}

@test "git-guard: a continuation, a subshell or a substitution is still read" {
  denied "$(printf 'git push \\\n  --force')"
  denied 'echo "$(git push -f)"'
  denied 'x=`git reset --hard`'
}

@test "git-guard: every other way a push reaches main is denied" {
  denied 'git push origin @' "$MAIN"
  denied 'git push origin :main'
  denied 'git push --mirror'
  denied 'git push --all origin'
  denied 'git push -o ci.skip origin' "$MAIN"
  denied 'git push --push-option ci.skip origin' "$MAIN"
  allowed 'git push -o ci.skip origin feat/x'
}

@test "git-guard: a here-document or here-string a shell reads is code" {
  denied "$(printf '%s\n' 'bash <<EOF' 'git push --force' 'EOF')"
  denied "$(printf '%s\n' 'sh <<-EOF' '	git reset --hard' '	EOF')"
  denied "bash <<<'git push -f'"
  allowed "$(printf '%s\n' 'cat <<EOF' 'git push --force' 'EOF')"
}

@test "git-guard: core.hooksPath pointed away is the same as --no-verify" {
  denied 'git -c core.hooksPath=/dev/null commit -m wip'
  denied 'git --config-env=core.hooksPath=NOHOOKS commit -m wip'
  denied 'git --config-env Core.HooksPath=NOHOOKS commit -m wip'
  denied 'git --config-env user.name=ME push --force'
  denied 'git --config-env=user.name=ME push --force'
  allowed 'git --config-env=user.name=ME commit -m wip'
  allowed 'git -c user.name=x commit -m wip'
}

@test "git-guard: common commands that only look dangerous pass" {
  allowed 'git commit -m "-n is not a flag here"'
  allowed 'git log --format=%H -n 5'
  allowed 'git push -u origin feat/x 2>&1 | tail -1'
  allowed 'git status && git diff --stat'
  allowed 'git fetch --all'
  allowed 'git commit -F - <<EOF
fix: the guard
git push --force is refused
EOF'
  allowed 'printf "%s\n" "git push --force" > notes.txt'
  allowed 'git clean -n -e build'
  allowed 'git reset --soft HEAD~1'
}

@test "under macOS's own bash the guard still denies" {
  [[ $(/bin/bash -c 'echo $BASH_VERSINFO') -lt 5 ]] || skip '/bin/bash is already 5'
  run env DOT_BASH_BIN="$BASH" /bin/bash "$DOT_ROOT/modules/claude-code/home/.claude/hooks/git-guard.sh" \
    <<<'{"tool_input":{"command":"git push --force origin main"},"cwd":"/"}'
  [ "$status" -eq 0 ]
  [[ $output == *'"deny"'* ]]
}

@test "git-guard: without jq a git command it would check is denied, and the rest pass" {
  local bin="$DOT_TMP/nojq" cmd
  mkdir -p "$bin"
  ln -s /bin/cat "$bin/cat"
  guard() {
    run env PATH="$bin" "$BASH" "$SCRIPT" \
      <<<"{\"cwd\":\"/x/git/push\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"$1\"}}"
    [ "$status" -eq 0 ]
  }

  for cmd in 'git push --force' 'git commit --no-verify' 'git reset --hard' 'git clean -fd'; do
    guard "$cmd"
    [ "$(jq -r .hookSpecificOutput.permissionDecision <<<"$output")" = deny ]
  done
  for cmd in 'brew install jq' 'git status' 'ls'; do
    guard "$cmd"
    [ -z "$output" ]
  done
}
