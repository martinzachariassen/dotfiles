#!/usr/bin/env bats

load helper

setup() { setup_sandbox; }
teardown() { teardown_sandbox; }

@test "a clean script that sources the library exits 0" {
  cat >"$DOT_TMP/clean.sh" <<EOF
#!/usr/bin/env bash
set -euo pipefail
source "$DOT_ROOT/lib/dot.sh"
ok "did the thing"
EOF
  run bash "$DOT_TMP/clean.sh"
  [ "$status" -eq 0 ]
}

@test "a script that calls fail exits 1" {
  cat >"$DOT_TMP/bad.sh" <<EOF
#!/usr/bin/env bash
set -euo pipefail
source "$DOT_ROOT/lib/dot.sh"
fail "something is wrong"
EOF
  run bash "$DOT_TMP/bad.sh"
  [ "$status" -eq 1 ]
}

@test "fail does not stop execution" {
  cat >"$DOT_TMP/two.sh" <<EOF
#!/usr/bin/env bash
set -euo pipefail
source "$DOT_ROOT/lib/dot.sh"
fail "first"
fail "second"
echo "reached the end"
EOF
  run bash "$DOT_TMP/two.sh"
  [ "$status" -eq 1 ]
  [[ $output == *"reached the end"* ]]
}

@test "an explicit non-zero exit is preserved" {
  cat >"$DOT_TMP/code.sh" <<EOF
#!/usr/bin/env bash
set -euo pipefail
source "$DOT_ROOT/lib/dot.sh"
exit 3
EOF
  run bash "$DOT_TMP/code.sh"
  [ "$status" -eq 3 ]
}

@test "the installed shim invokes the CLI from a clean environment" {
  DOT_DRY_RUN=0 bash "$DOT_ROOT/core/apply.sh" >/dev/null

  [ -x "$HOME/.local/bin/dot" ]
  run env -u DOT_ROOT "$HOME/.local/bin/dot" --help
  [ "$status" -eq 0 ]
  [[ $output == *"usage: dot"* ]]
}

@test "the shim records the checkout in the exact form its readers grep for" {
  DOT_DRY_RUN=0 bash "$DOT_ROOT/core/apply.sh" >/dev/null
  run grep -qF "DOT_ROOT=\"$DOT_ROOT\"" "$HOME/.local/bin/dot"
  [ "$status" -eq 0 ]
}

@test "doctor and uninstall recognise the shim core/apply.sh just wrote" {
  DOT_DRY_RUN=0 bash "$DOT_ROOT/core/apply.sh" >/dev/null

  run bash "$DOT_ROOT/core/doctor.sh"
  says dot "installed"
  [[ $output != *"different checkout"* ]]
}

@test "a shim from another checkout is left alone, not claimed" {
  mkdir -p "$HOME/.local/bin"
  printf '#!/usr/bin/env bash\nexport DOT_ROOT="/somewhere/else"\n' \
    >"$HOME/.local/bin/dot"
  chmod +x "$HOME/.local/bin/dot"

  run bash "$DOT_ROOT/core/doctor.sh"
  [[ $output == *"different checkout"* ]]
}

@test "an inherited DOT_ROOT is not overridden" {
  run bash -c "DOT_ROOT='$DOT_ROOT' bash -c 'source \"$DOT_ROOT/lib/dot.sh\"; echo \$DOT_ROOT'"
  [ "$output" = "$DOT_ROOT" ]
}

checkout_at() {
  local dir="$DOT_TMP/$1"
  mkdir -p "$dir"
  ln -s "$DOT_ROOT/lib" "$dir/lib"
  printf '%s\n' "$dir"
}

@test "root: every character that survives quoting is refused" {
  local bad dir
  for bad in 'dot"files' 'dot`id`files' 'dot$(id)files' 'back\slash' $'tab\tbed'; do
    dir=$(checkout_at "$bad")
    run env DOT_ROOT="$dir" bash -c 'source "$DOT_ROOT/lib/dot.sh"'
    [ "$status" -ne 0 ] || {
      echo "accepted a checkout path containing: $bad"
      return 1
    }
    [[ $output == *"cannot be quoted safely"* ]]
    [[ $output == *"$bad"* ]]
  done
}

@test "root: an ordinary path with spaces or non-ASCII is left alone" {
  local dir
  dir=$(checkout_at 'my dotfiles æøå')

  run env DOT_ROOT="$dir" bash -c 'source "$DOT_ROOT/lib/dot.sh"; ok loaded'
  [ "$status" -eq 0 ]
  [[ $output == *loaded* ]]
}

as_hook() {
  local script="$DOT_TMP/hook.sh"
  {
    echo '#!/usr/bin/env bash'
    echo 'set -euo pipefail'
    echo "source \"$DOT_ROOT/lib/dot.sh\""
    echo "$1"
  } >"$script"
  run bash "$script"
}

@test "err: a crash names the file, the command and the status" {
  as_hook 'cp /nonexistent/theme.conf "$HOME/theme.conf"'
  [ "$status" -ne 0 ]
  [[ $output == *"hook.sh"* ]]
  [[ $output == *"cp /nonexistent/theme.conf"* ]]
  [[ $output == *"exit 1"* ]]
}

@test "err: a failure inside a function names the failing line" {
  as_hook 'inner() { cp /nonexistent/x "$HOME/x"; }; inner'
  [ "$status" -ne 0 ]
  [[ $output == *"cp /nonexistent/x"* ]]
  [[ $output == *"hook.sh:4:"* ]]
}

@test "err: a failure handled inside \$() is not reported" {
  as_hook "val=\$(toml_get '$DOT_ROOT/modules/git/module.toml' nosuchkey FALLBACK)
           echo \"val=\$val\""
  [ "$status" -eq 0 ]
  [[ $output == *"val=FALLBACK"* ]]
  [[ $output != *"exit 1"* ]]
}

@test "err: reported once, not once per stack frame" {
  as_hook 'a() { false; }; b() { a; }; c() { b; }; c'
  [ "$status" -ne 0 ]
  [ "$(grep -c 'exit 1' <<<"$output")" -eq 1 ]
}

@test "bash: the suite itself runs under bash 5" {
  [ "${BASH_VERSINFO[0]}" -ge 5 ]
}

@test "bash: the library refuses to load under an old bash" {
  [ -x /bin/bash ] || skip 'no /bin/bash on this machine'
  /bin/bash -c '((BASH_VERSINFO[0] < 5))' || skip '/bin/bash is already bash 5'

  run /bin/bash -c "source '$DOT_ROOT/lib/dot.sh'"
  [ "$status" -ne 0 ]
  [[ $output == *"bash 5"* ]]
  [[ $output == *"brew install bash"* ]]
}

@test "a crash with no script file is still reported, not replaced by the trap's own error" {
  run bash -c "set -euo pipefail; source '$DOT_ROOT/lib/dot.sh'; false"
  [ "$status" -ne 0 ]
  [[ $output != *"unbound variable"* ]]
  [[ $output == *"false (exit 1)"* ]]
}

@test "two runs in the same second get different run ids" {
  local a b
  a=$(env -u DOT_RUN_ID bash -c "source '$DOT_ROOT/lib/dot.sh'; printf '%s' \"\$DOT_RUN_ID\"")
  b=$(env -u DOT_RUN_ID bash -c "source '$DOT_ROOT/lib/dot.sh'; printf '%s' \"\$DOT_RUN_ID\"")
  [ -n "$a" ]
  [ "$a" != "$b" ]
}
