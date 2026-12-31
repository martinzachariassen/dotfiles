#!/usr/bin/env bats

setup() {
  load helper
  setup_sandbox
}

in_strict_shell() {
  run bash -euo pipefail -c "source \"\$DOT_ROOT/lib/dot.sh\"; $1"
}

fake_github() {
  mkdir -p "$DOT_TMP/github/users"
  cat >"$DOT_TMP/curl" <<EOF
#!/usr/bin/env bash
for url; do :; done
printf '%s\\n' "\$url" >>"$DOT_TMP/curl-calls"
url=\${url%%\?*}
file="$DOT_TMP/github/\${url#https://api.github.com/}.json"
if [[ -f \$file ]]; then cat "\$file"; printf '\\n200'; else printf '{}\\n404'; fi
EOF
  chmod +x "$DOT_TMP/curl"
  export DOT_CURL_BIN="$DOT_TMP/curl"
}

github_user() {
  local login=$1 name=$2 keys=${3:-[]}
  fake_github
  printf '{"login": "%s", "id": 42, "name": %s}\n' "$login" "$name" \
    >"$DOT_TMP/github/users/$login.json"
  mkdir -p "$DOT_TMP/github/users/$login"
  printf '%s\n' "$keys" >"$DOT_TMP/github/users/$login/ssh_signing_keys.json"
}

@test "picker: returns real module names, not words from the description" {
  fzf() { cat; }

  run wizard_pick_modules "$(printf 'git\n')"

  [ "$status" -eq 0 ]
  [ "$output" = "$(modules_all)" ]
}

@test "picker: every returned name is a module that actually exists" {
  fzf() { cat; }
  local name
  while IFS= read -r name; do
    module_exists "$name" || {
      echo "picker returned '$name', which is not a module"
      return 1
    }
  done < <(wizard_pick_modules "$(printf 'git\n')")
}

@test "picker: a module in the preset is marked, and still returns its name" {
  fzf() { grep -F '*' | head -1; }
  run wizard_pick_modules "$(printf 'git\n')"
  [ "$status" -eq 0 ]
  [ "$output" = "git" ]
}

@test "picker: preset rows are pre-toggled, not just starred" {
  fzf() {
    printf '%s\n' "$*" >"$DOT_TMP/fzf_args"
    cat
  }
  wizard_pick_modules "$(printf 'dev-cli\nzsh\n')" >/dev/null

  local i=0 name expected=''
  while IFS= read -r name; do
    i=$((i + 1))
    case $name in dev-cli | zsh) expected+="pos($i)+toggle+" ;; esac
  done < <(modules_all)

  run cat "$DOT_TMP/fzf_args"
  [[ $output == *"--bind load:${expected}first"* ]]
}

@test "picker: cancelling fzf yields nothing instead of killing the run" {
  in_strict_shell '
    fzf() { cat >/dev/null; return 130; }
    out=$(wizard_pick_modules "git")
    [[ -z $out ]] && echo EMPTY
    echo SURVIVED
  '
  [ "$status" -eq 0 ]
  [[ $output == *EMPTY* ]]
  [[ $output == *SURVIVED* ]]
}

@test "enabled: an unknown module sorting last does not abort the caller" {
  config_generate "A" "a@b.c" "$(printf 'git\nzzz-bogus\n')"
  in_strict_shell '
    list=$(modules_enabled)
    echo "list=[$(echo $list)]"
    echo SURVIVED
  '
  [ "$status" -eq 0 ]
  [[ $output == *"list=[git]"* ]]
  [[ $output == *SURVIVED* ]]
}

@test "enabled: a config where nothing is known is not an error" {
  config_generate "A" "a@b.c" "$(printf 'nope\n')"
  in_strict_shell '
    list=$(modules_enabled)
    [[ -z $list ]] && echo EMPTY
    echo SURVIVED
  '
  [ "$status" -eq 0 ]
  [[ $output == *EMPTY* ]]
  [[ $output == *SURVIVED* ]]
}

@test "enabled: an empty module list is not an error" {
  config_generate "A" "a@b.c" ""
  in_strict_shell '
    list=$(modules_enabled)
    [[ -z $list ]] && echo EMPTY
    echo SURVIVED
  '
  [ "$status" -eq 0 ]
  [[ $output == *EMPTY* ]]
  [[ $output == *SURVIVED* ]]
}

@test "validate: a config naming only real modules passes" {
  config_generate "A" "a@b.c" "$(printf 'git\nzsh\n')"
  run modules_require_known
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "validate: an empty module list passes" {
  config_generate "A" "a@b.c" ""
  run modules_require_known
  [ "$status" -eq 0 ]
}

@test "validate: an unknown module stops the run and says what is valid" {
  config_generate "A" "a@b.c" "$(printf 'git\ntypoo\n')"
  run modules_require_known
  [ "$status" -eq 1 ]
  [[ $output == *typoo* ]]
  [[ $output == *"do not exist"* ]]
  [[ $output == *available* ]]
  [[ $output == *git* ]]
}

@test "validate: every unknown name is listed, not just the first" {
  config_generate "A" "a@b.c" "$(printf 'aaa\ngit\nzzz\n')"
  run modules_require_known
  [ "$status" -eq 1 ]
  [[ $output == *aaa* ]]
  [[ $output == *zzz* ]]
}

@test "wizard: offers none, and never offers custom" {
  local hits
  hits=$(grep -vE '^[[:space:]]*#' "$DOT_ROOT/lib/wizard.sh" | grep -c custom || true)
  [ "$hits" -eq 0 ]

  fzf() {
    cat >&2
    printf 'none\n'
  }
  run wizard_run </dev/null
  [[ $output == *none* ]]
  [[ $output == *personal* ]]
  [[ $output != *custom* ]]
}

@test "wizard: the none profile writes an empty list and skips the picker" {
  fzf() { printf 'none\n'; }
  run wizard_run < <(printf '\ny\n')
  [ "$status" -eq 0 ]
  says modules 'none -- you add them to the config yourself'
  [ -f "$DOT_CONFIG" ]
  [ "$(cfg_list 'modules.enabled')" = "" ]
}

@test "review: every module fits the width, and no identity reads as words" {
  __UI_COLS=60
  fzf() {
    if [[ -f $DOT_TMP/picked ]]; then
      cat
    else
      : >"$DOT_TMP/picked"
      printf 'personal\n'
    fi
  }
  run wizard_run < <(printf '\n\ny\n')
  [ "$status" -eq 0 ]
  local line name
  while IFS= read -r line; do
    [[ $line == '    config '* ]] && continue
    [ "${#line}" -le 60 ] || {
      echo "too wide: $line"
      return 1
    }
  done < <(sed -n '/Review/,/^$/p' <<<"$output")
  for name in $(modules_all); do [[ $output == *" $name"* ]]; done
  [[ $output != *'(unset)'* ]]
}

@test "wizard: pick my own opens the picker with nothing marked" {
  fzf() {
    if [[ -f $DOT_TMP/picked ]]; then
      cat >"$DOT_TMP/offered"
      printf 'git\tgit\n'
    else
      grep -x 'pick my own' >"$DOT_TMP/picked"
      cat "$DOT_TMP/picked"
    fi
  }
  run wizard_run < <(printf '\ny\n')
  [ "$status" -eq 0 ]
  [ -s "$DOT_TMP/offered" ]
  [[ $output != *"'pick my own' profile"* ]]
  ! cut -f2 "$DOT_TMP/offered" | grep -q '^\*'
  [ "$(cfg_list 'modules.enabled')" = "git" ]
}

@test "wizard: end-of-input at the confirm prompt cancels and writes nothing" {
  in_strict_shell '
    fzf() { printf "none\n"; }
    wizard_run < <(printf "\\n")
    echo REACHED-THE-END
  '
  [ "$status" -eq 1 ]
  [[ $output == *"Cancelled"* ]]
  [[ $output != *"REACHED-THE-END"* ]]
  [ ! -f "$DOT_CONFIG" ]
}

@test "profile: a hyphenated name resolves -- dasel reads a dash as subtraction" {
  DOT_PROFILES="$DOT_TMP/profiles.toml"
  cat >"$DOT_PROFILES" <<'EOF'
[profiles]
work-laptop = ["git"]
EOF
  fzf() {
    if [[ -f $DOT_TMP/picked ]]; then
      cat >&2
      printf 'git\tgit\n'
    else
      : >"$DOT_TMP/picked"
      printf 'work-laptop\n'
    fi
  }
  run wizard_run < <(printf '\ny\n')
  [ "$status" -eq 0 ]
  [[ $output == *"* git"* ]]
}

@test "identity: a GitHub username yields the name, the noreply email and the signing key" {
  github_user ada '"Ada Lovelace"' '[{"title": "laptop", "key": "ssh-ed25519 AAAAKEY"}]'
  fzf() { printf 'none\n'; }
  run wizard_run < <(printf 'ada\ny\ny\ny\n')
  [ "$status" -eq 0 ]
  [ "$(cfg_get 'user.name')" = "Ada Lovelace" ]
  [ "$(cfg_get 'user.email')" = "42+ada@users.noreply.github.com" ]
  [ "$(cfg_get 'settings["git"].signingkey')" = "ssh-ed25519 AAAAKEY" ]
}

@test "identity: the repo carries no identity of its own" {
  run toml_get "$DOT_PROFILES" 'user' ''
  [ -z "$output" ]
}

@test "identity: a profile with no name falls back to the login" {
  github_user ada null
  fzf() { printf 'none\n'; }
  run wizard_run < <(printf 'ada\ny\ny\n')
  [ "$status" -eq 0 ]
  [ "$(cfg_get 'user.name')" = "ada" ]
}

@test "identity: no signing key on GitHub leaves signing off" {
  github_user ada '"Ada"'
  fzf() { printf 'none\n'; }
  run wizard_run < <(printf 'ada\ny\ny\n')
  [ "$status" -eq 0 ]
  [ -z "$(cfg_get 'settings["git"].signingkey')" ]
  grep -q '# signingkey = "ssh-ed25519 AAAA\.\.\."' "$DOT_CONFIG"
}

@test "identity: several signing keys are picked from, not guessed" {
  github_user ada '"Ada"' \
    '[{"title": "laptop", "key": "ssh-ed25519 AAAAONE"}, {"title": "desk top", "key": "ssh-ed25519 AAAATWO"}]'
  fzf() {
    if [[ $* == *Signing* ]]; then grep '^desk top'; else printf 'none\n'; fi
  }
  run wizard_run < <(printf 'ada\ny\ny\ny\n')
  [ "$status" -eq 0 ]
  [ "$(cfg_get 'settings["git"].signingkey')" = "ssh-ed25519 AAAATWO" ]
}

@test "identity: a blank answer writes no identity and asks GitHub nothing" {
  fake_github
  fzf() { printf 'none\n'; }
  run wizard_run < <(printf '\ny\n')
  [ "$status" -eq 0 ]
  [ -z "$(cfg_get 'user.name')" ]
  [ -z "$(cfg_get 'user.email')" ]
  [ ! -e "$DOT_TMP/curl-calls" ]
}

@test "identity: an unknown user is asked for again" {
  github_user ada '"Ada"'
  fzf() { printf 'none\n'; }
  run wizard_run < <(printf 'nobody\nada\ny\ny\n')
  [ "$status" -eq 0 ]
  [[ $output == *"No GitHub user named 'nobody'"* ]]
  [ "$(cfg_get 'user.name')" = "Ada" ]
}

@test "identity: GitHub out of reach asks again, and a blank answer goes on without one" {
  fzf() { printf 'none\n'; }
  run wizard_run < <(printf 'ada\n\n\ny\n')
  [ "$status" -eq 0 ]
  [[ $output == *"No usable answer from GitHub"* ]]
  [ -z "$(cfg_get 'user.name')" ]
  [ -z "$(cfg_get 'user.email')" ]
  [ -z "$(cfg_get 'settings["git"].signingkey')" ]
}

@test "identity: GitHub out of reach offers the name and email by hand, quoted into the file" {
  fzf() { printf 'none\n'; }
  run wizard_run < <(printf 'ada\ny\n  Ada "The" O\\Brien\r\nada@example.com\ny\n')
  [ "$status" -eq 0 ]
  [ "$(cfg_get 'user.name')" = 'Ada "The" O\Brien' ]
  [ "$(cfg_get 'user.email')" = ada@example.com ]
  [ -z "$(cfg_get 'settings["git"].signingkey')" ]
  [[ $output == *"commits will not be signed"* ]]
}

@test "identity: a hand-typed email with no @ or a blank name is asked for again" {
  fzf() { printf 'none\n'; }
  run wizard_run < <(printf 'ada\ny\n\nAda\nnot-an-email\nada@example.com\ny\n')
  [ "$status" -eq 0 ]
  [ "$(cfg_get 'user.name')" = Ada ]
  [ "$(cfg_get 'user.email')" = ada@example.com ]
}

@test "identity: a hand-typed email with a space inside is refused, not glued together" {
  fzf() { printf 'none\n'; }
  run wizard_run < <(printf 'ada\ny\nAda\nada lovelace@example.com\n ada@example.com \ny\n')
  [ "$status" -eq 0 ]
  [[ $output == *"'ada lovelace@example.com' is not an email address"* ]]
  [ "$(cfg_get 'user.email')" = ada@example.com ]
}

@test "identity: a reply that is not a user record is out of reach, not a user" {
  fake_github
  printf '{"message": "rate limited"}\n' >"$DOT_TMP/github/users/ada.json"
  run wizard_github ada
  [ "$status" -eq 2 ]
  [ -z "$output" ]
}

@test "identity: a username that is not one never reaches the URL" {
  fake_github
  local login
  for login in 'a/b' '..' 'a b' 'ada?x=1' ''; do
    run wizard_github "$login"
    [ "$status" -eq 1 ]
  done
  [ ! -e "$DOT_TMP/curl-calls" ]
}

@test "identity: a name beyond ASCII reaches config.toml as itself" {
  github_user ada '"Åse Ø 😀"'
  fzf() { printf 'none\n'; }
  run wizard_run < <(printf 'ada\ny\ny\n')
  [ "$status" -eq 0 ]
  grep -qxF 'name  = "Åse Ø 😀"' "$DOT_CONFIG"
  [ "$(cfg_get 'user.name')" = "Åse Ø 😀" ]
}

@test "identity: quotes, backslash and # in a name survive the round trip" {
  github_user ada '"A \"Q\" O'"'"'N \\ #1;"'
  fzf() { printf 'none\n'; }
  run wizard_run < <(printf 'ada\ny\ny\n')
  [ "$status" -eq 0 ]
  [ "$(cfg_get 'user.name')" = "A \"Q\" O'N \\ #1;" ]
}

@test "identity: a control character in a name becomes a space and costs nothing else" {
  github_user ada '"Ada\nLove\tlace"' '[{"title": "t", "key": "ssh-ed25519 AAAAKEY"}]'
  fzf() { printf 'none\n'; }
  run wizard_run < <(printf 'ada\ny\ny\ny\n')
  [ "$status" -eq 0 ]
  [ "$(cfg_get 'user.name')" = "Ada Love lace" ]
  [ "$(cfg_get 'user.email')" = "42+ada@users.noreply.github.com" ]
  [ "$(cfg_get 'settings["git"].signingkey')" = "ssh-ed25519 AAAAKEY" ]
}

@test "identity: a name of only spaces falls back to the login" {
  github_user ada '"   "'
  run wizard_github ada
  [ "$status" -eq 0 ]
  [[ $output == $'ada\t'* ]]
}

@test "identity: a newline in a key title keeps each title with its own key" {
  github_user ada '"A"' \
    '[{"title": "a\nb", "key": "ssh-ed25519 AAAAONE"}, {"title": "c", "key": "ssh-ed25519 AAAATWO"}]'
  fzf() { grep '^c '; }
  run wizard_github ada
  [ "$status" -eq 0 ]
  [ "${output##*$'\t'}" = "ssh-ed25519 AAAATWO" ]
}

@test "identity: one signing key needs no picker" {
  github_user ada '"A"' '[{"title": "t", "key": "ssh-ed25519 AAAAKEY"}]'
  fzf() { touch "$DOT_TMP/fzf-called"; }
  run wizard_github ada
  [ "$status" -eq 0 ]
  [ ! -e "$DOT_TMP/fzf-called" ]
}

@test "identity: a key that is not in 1Password is declined, and the identity stays" {
  github_user ada '"Ada"' '[{"title": "t", "key": "ssh-ed25519 AAAAKEY"}]'
  fzf() { printf 'none\n'; }
  run wizard_run < <(printf 'ada\ny\nn\ny\n')
  [ "$status" -eq 0 ]
  [[ $output == *"every commit fails"* ]]
  says signing 'none -- commits will not be signed'
  [ -z "$(cfg_get 'settings["git"].signingkey')" ]
  [ "$(cfg_get 'user.email')" = "42+ada@users.noreply.github.com" ]
}

two_keys() {
  github_user ada '"Ada"' \
    '[{"title": "same", "key": "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAone"}, {"title": "same", "key": "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAtwo"}]'
}

@test "identity: 'none' in the key picker writes no key, and the review says so" {
  two_keys
  fzf() { if [[ $* == *Signing* ]]; then grep '^none'; else printf 'none\n'; fi; }
  run wizard_run < <(printf 'ada\ny\ny\n')
  [ "$status" -eq 0 ]
  says signing 'none -- commits will not be signed'
  [ -z "$(cfg_get 'settings["git"].signingkey')" ]
  [ "$(cfg_get 'user.email')" = "42+ada@users.noreply.github.com" ]
}

@test "identity: Esc or Ctrl-C in the key picker cancels, as in every other picker" {
  two_keys
  fzf() {
    if [[ $* == *Signing* ]]; then return 130; fi
    printf 'none\n'
  }
  run wizard_run < <(printf 'ada\ny\ny\n')
  [ "$status" -eq 1 ]
  [[ $output == *"Cancelled"* ]]
  [ ! -f "$DOT_CONFIG" ]
}

@test "identity: two keys of one type can be told apart, in the picker and the review" {
  two_keys
  fzf() { if [[ $* == *Signing* ]]; then tee "$DOT_TMP/rows" | sed -n 2p; else printf 'none\n'; fi; }
  run wizard_run < <(printf 'ada\ny\ny\ny\n')
  [ "$(cut -f1 "$DOT_TMP/rows" | sort -u | wc -l)" -eq 3 ]
  [[ $output == *"signing "*"two"* ]]
}

@test "identity: a key type git takes for a path is never offered" {
  github_user ada '"Ada"' '[{"title": "a", "key": "ecdsa-sha2-nistp256 AAAA"}, {"title": "b", "key": "ssh-rsa AAAAR"}]'
  fzf() { printf 'none\n'; }
  run wizard_github ada
  [ "${output##*$'\t'}" = 'ssh-rsa AAAAR' ]

  github_user ada '"Ada"' '[{"title": "a", "key": "sk-ssh-ed25519@openssh.com AAAA"}]'
  run wizard_run < <(printf 'ada\ny\ny\n')
  [[ $output == *"commits will not be signed"* ]]
  [ "$(cfg_get 'user.name')" = Ada ]
  [ -z "$(cfg_get 'settings["git"].signingkey')" ]
}

@test "identity: 'not me' asks for the username again and keeps the modules" {
  github_user adaa '"Somebody Else"'
  github_user ada '"Ada"'
  fzf() { if [[ $* == *Modules* ]]; then printf 'git\tgit\n'; else printf 'minimal\n'; fi; }
  run wizard_run < <(printf 'adaa\nn\nada\ny\ny\n')
  [ "$status" -eq 0 ]
  [ "$(cfg_get 'user.name')" = Ada ]
  [ "$(cfg_list modules.enabled)" = git ]
}

@test "identity: an organisation is not a person" {
  github_user acme '"Acme"'
  printf '{"login": "acme", "id": 9, "name": "Acme", "type": "Organization"}\n' >"$DOT_TMP/github/users/acme.json"
  fzf() { printf 'none\n'; }
  run wizard_run < <(printf 'acme\n\ny\n')
  [[ $output == *"is an organisation"* ]]
  [ -z "$(cfg_get 'user.name')" ]
}

@test "identity: the login GitHub returns, not the one typed, goes into the email and the key URL" {
  cat >"$DOT_TMP/curl" <<EOF
#!/usr/bin/env bash
for url; do :; done
printf '%s\n' "\$url" >>"$DOT_TMP/curl-calls"
case \$url in
  */users/ADA) printf '{"login": "ada", "id": 42, "name": "A"}\n200' ;;
  */users/ada/ssh_signing_keys\?*) printf '[]\n200' ;;
  *) printf '{}\n404' ;;
esac
EOF
  chmod +x "$DOT_TMP/curl"
  DOT_CURL_BIN="$DOT_TMP/curl" run wizard_github ADA
  [ "$status" -eq 0 ]
  [[ $output == *$'\t42+ada@users.noreply.github.com\t'* ]]
  grep -qF 'https://api.github.com/users/ada/ssh_signing_keys' "$DOT_TMP/curl-calls"
}

@test "identity: a returned login that is not one is no answer, not a user" {
  github_user ada '"A"'
  printf '{"login": "../x", "id": 42, "name": "A"}\n' >"$DOT_TMP/github/users/ada.json"
  run wizard_github ada
  [ "$status" -eq 2 ]
}

@test "identity: an id that is not a whole number is no answer, not a user" {
  local id
  for id in '"abc"' '42.5' '-5' 'null'; do
    github_user ada '"A"'
    printf '{"login": "ada", "id": %s, "name": "A"}\n' "$id" >"$DOT_TMP/github/users/ada.json"
    run wizard_github ada
    [ "$status" -eq 2 ]
  done
}

@test "identity: a refusal from GitHub is no answer, not an unknown user" {
  local code
  for code in 403 500 301; do
    printf '#!/bin/sh\nprintf "{}\\n%s"\n' "$code" >"$DOT_TMP/curl"
    chmod +x "$DOT_TMP/curl"
    DOT_CURL_BIN="$DOT_TMP/curl" run wizard_github ada
    [ "$status" -eq 2 ]
  done
}

@test "identity: a key list that fails or cannot be read keeps the name, and says signing is off" {
  local body
  fzf() { printf 'none\n'; }
  for body in MISSING '{"message": "x"}' 'not json' ''; do
    rm -f "$DOT_CONFIG"
    github_user ada '"Ada"'
    if [[ $body == MISSING ]]; then
      rm "$DOT_TMP/github/users/ada/ssh_signing_keys.json"
    else
      printf '%s\n' "$body" >"$DOT_TMP/github/users/ada/ssh_signing_keys.json"
    fi
    run wizard_run < <(printf 'ada\ny\ny\n')
    [ "$status" -eq 0 ]
    [[ $output == *"did not list your signing keys"* ]]
    [ "$(cfg_get 'user.name')" = Ada ]
    [ -z "$(cfg_get 'settings["git"].signingkey')" ]
  done
}

@test "identity: the typed answer loses its spaces, carriage return and leading @" {
  github_user ada '"Ada"'
  fzf() { printf 'none\n'; }
  run wizard_run < <(printf '  @ada\r\ny\ny\n')
  [ "$status" -eq 0 ]
  [ "$(cfg_get 'user.name')" = "Ada" ]
}

@test "identity: an answer that cannot be a username is asked again and never sent" {
  github_user ada '"Ada"'
  fzf() { printf 'none\n'; }
  run wizard_run < <(printf 'a/b\nada\ny\ny\n')
  [ "$status" -eq 0 ]
  [[ $output == *"'a/b' is not a GitHub username"* ]]
  ! grep -q 'a/b' "$DOT_TMP/curl-calls"
  [ "$(cfg_get 'user.name')" = "Ada" ]
}

@test "identity: a mistyped answer is echoed back without its control characters" {
  github_user ada '"Ada"'
  fzf() { printf 'none\n'; }
  run wizard_run < <(printf 'a\033[2Jb\nada\ny\ny\n')
  [ "$status" -eq 0 ]
  [[ $output != *$'\033[2J'* ]]
}

@test "profile: a profiles.toml that does not parse stops the wizard instead of offering only none" {
  DOT_PROFILES="$DOT_TMP/profiles.toml"
  printf '[profiles]\nwork = ["git"\n' >"$DOT_PROFILES"
  fzf() { cat >"$DOT_TMP/offered"; printf 'none\n'; }
  run wizard_run < <(printf '\ny\n')
  [ "$status" -ne 0 ]
  [[ $output == *"profiles.toml did not parse"*"array is incomplete"* ]]
  [ ! -f "$DOT_TMP/offered" ]
  [ ! -f "$DOT_CONFIG" ]
}

@test "identity: an unknown user, then a blank answer, writes no identity" {
  fake_github
  fzf() { printf 'none\n'; }
  run wizard_run < <(printf 'nobody\n\ny\n')
  [ "$status" -eq 0 ]
  [[ $output == *"No GitHub user named 'nobody'"* ]]
  [ -z "$(cfg_get 'user.name')" ]
}

@test "identity: end-of-input at the username prompt cancels and writes nothing" {
  in_strict_shell '
    fzf() { printf "none\n"; }
    wizard_run </dev/null
    echo REACHED-THE-END
  '
  [ "$status" -eq 1 ]
  [[ $output == *"Cancelled"* ]]
  [[ $output != *"REACHED-THE-END"* ]]
  [ ! -f "$DOT_CONFIG" ]
}

@test "identity: no signing key leaves a commented example, not an empty value" {
  config_generate 'A' 'a@b.c' '' ''
  run cfg_get 'settings["git"].signingkey'
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  grep -q '# signingkey = "ssh-ed25519 AAAA\.\.\."' "$DOT_CONFIG"
}

@test "round trip: what the picker returns is what apply enables" {
  fzf() { cat; }
  local picked
  picked=$(wizard_pick_modules "$(printf 'git\n')")

  config_generate "Ada Lovelace" "ada@example.com" "$picked"

  [ "$(modules_enabled | sort)" = "$(printf '%s\n' "$picked" | sort)" ]
}

@test "round trip: every name the wizard writes is one apply will accept" {
  fzf() { cat; }
  config_generate "A" "a@b.c" "$(wizard_pick_modules "$(printf 'git\n')")"

  run modules_require_known
  [ "$status" -eq 0 ]
  [ -z "$(modules_unknown)" ]
}

@test "enabled: reading the module list is silent, however often it is read" {
  config_generate "A" "a@b.c" "$(printf 'git\nbogus\n')"
  run bash -c '
    source "$DOT_ROOT/lib/dot.sh"
    while IFS= read -r n; do :; done < <(modules_enabled)
    while IFS= read -r n; do :; done < <(modules_enabled)
    while IFS= read -r n; do :; done < <(modules_enabled_dirs)
  '
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "unknown: each stale name is listed exactly once" {
  config_generate "A" "a@b.c" "$(printf 'git\nbogus\n')"
  run modules_unknown
  [ "$status" -eq 0 ]
  [ "$output" = "bogus" ]
}

@test "enabled: an unknown module is skipped, not applied" {
  config_generate "A" "a@b.c" "$(printf 'git\nbogus\n')"
  run modules_enabled
  [[ $output != *bogus* ]]
  [[ $output == *git* ]]
}

@test "preview: names the packages, the files and the hooks of a module" {
  run wizard_preview containers
  [ "$status" -eq 0 ]
  [[ $output == *"$(module_desc containers)"* ]]
  [[ $output == *packages* ]]
  [[ $output == *".colima"* ]]
  [[ $output == *hooks* ]]
}

@test "preview: a package set has nothing but packages to show" {
  run wizard_preview work-apps
  [ "$status" -eq 0 ]
  [[ $output == *packages* ]]
  [[ $output != *links* ]]
  [[ $output != *hooks* ]]
}

@test "preview: every module previews without failing" {
  local name
  while IFS= read -r name; do
    run wizard_preview "$name"
    [ "$status" -eq 0 ] || {
      echo "wizard_preview $name exited $status"
      return 1
    }
    [ -n "$output" ]
  done < <(modules_all)
}

@test "profile preview: a profile lists each of its modules, described, and no other" {
  run wizard_profile_preview minimal
  [ "$status" -eq 0 ]
  [[ $output == *"$(module_desc git)"* ]]
  [[ $output == *"$(module_desc zsh)"* ]]
  [[ $output != *"$(module_desc ssh)"* ]]
}

@test "profile preview: pick my own and none say what they lead to" {
  run wizard_profile_preview 'pick my own'
  [ "$status" -eq 0 ]
  [[ $output == *"next step"* ]]
  run wizard_profile_preview none
  [ "$status" -eq 0 ]
  [[ $output == *"dot add"* ]]
}

@test "profile picker: the preview survives the quoting fzf runs it through" {
  local arg preview=''
  fzf() {
    cat >/dev/null
    printf '%s\0' "$@" >"$DOT_TMP/args"
  }
  run wizard_run
  mapfile -d '' -t args <"$DOT_TMP/args"
  for arg in "${args[@]}"; do
    if [[ $arg == *wizard_profile_preview* ]]; then preview=$arg; fi
  done
  [ -n "$preview" ]
  run sh -c "${preview/'{}'/"'pick my own'"}"
  [ "$status" -eq 0 ]
  [[ $output == *"next step"* ]]
}

@test "review: the totals count the chosen modules, and only those" {
  local one two
  IFS=$'\t' read -r _ one < <(__wizard_totals "$(printf 'git\n')")
  IFS=$'\t' read -r _ two < <(__wizard_totals "$(printf 'git\nzsh\n')")
  [ "$one" -gt 0 ]
  [ "$two" -gt "$one" ]
}

picker_args() {
  fzf() {
    cat >/dev/null
    printf '%s\0' "$@" >"$DOT_TMP/args"
  }
  wizard_pick_modules git >/dev/null
  unset -f fzf
  mapfile -d '' -t PICKER_ARGS <"$DOT_TMP/args"
}

@test "picker: the real fzf accepts every option the wizard passes it" {
  command -v fzf >/dev/null 2>&1 || skip 'no fzf on this machine'
  local PICKER_ARGS
  picker_args
  run fzf "${PICKER_ARGS[@]}" --filter=containers <<<$'containers\tcontainers  desc'
  [ "$status" -eq 0 ]
}

@test "picker: the preview survives the quoting fzf runs it through, in any allowed path" {
  local arg preview PICKER_ARGS
  ln -s "$DOT_ROOT" "$DOT_TMP/it's here"
  DOT_ROOT="$DOT_TMP/it's here"
  picker_args
  for arg in "${PICKER_ARGS[@]}"; do
    if [[ $arg == *wizard_preview* ]]; then preview=$arg; fi
  done
  run sh -c "${preview/'{1}'/"'containers'"}"
  [ "$status" -eq 0 ]
  [[ $output == *"$(module_desc containers)"* ]]
}

@test "picker: Enter confirms a selection, and refuses an empty one" {
  local arg enter='' PICKER_ARGS
  picker_args
  for arg in "${PICKER_ARGS[@]}"; do
    if [[ $arg == *enter:transform:* ]]; then enter=${arg#*enter:transform:}; fi
  done
  [ "$(FZF_SELECT_COUNT=2 sh -c "$enter")" = accept ]
  [[ $(FZF_SELECT_COUNT=0 sh -c "$enter") == change-header* ]]
  # fzf accepts on a double-click by default, past the refusal above.
  [[ " ${PICKER_ARGS[*]} " == *"double-click:toggle"* ]]
}

@test "picker: the user's own fzf options do not reach it" {
  export FZF_DEFAULT_OPTS=--print-query FZF_DEFAULT_OPTS_FILE=/nonexistent
  fzf() {
    printf '[%s%s]' "$FZF_DEFAULT_OPTS" "$FZF_DEFAULT_OPTS_FILE" >>"$DOT_TMP/seen"
    printf 'minimal\n'
  }
  run wizard_run < <(printf '\ny\n')
  [ "$(cat "$DOT_TMP/seen")" = '[][]' ]
}

@test "picker: fzf failing stops the wizard, and is not called a cancel" {
  in_strict_shell '
    fzf() { echo "unknown option" >&2; return 2; }
    wizard_run
  '
  [ "$status" -eq 1 ]
  [[ $output == *"unknown option"* ]]
  [[ $output == *"fzf failed"* ]]
  [[ $output != *"Cancelled"* ]]
}

@test "picker: an Esc before the list is read is a cancel, not a failure" {
  in_strict_shell '
    fzf() { return 130; }
    wizard_run
  '
  [[ $output == *"Cancelled"* ]]
  [[ $output != *"fzf failed"* ]]
}

@test "require: no terminal stops both verbs that ask, before fzf starts" {
  local verb
  printf '#!/bin/sh\ntouch "%s"\n' "$DOT_TMP/asked" >"$DOT_TMP/fzf"
  chmod +x "$DOT_TMP/fzf"
  export PATH="$DOT_TMP:$PATH"
  for verb in 'config --init' apply; do
    run bash "$DOT_ROOT/bin/dot" $verb </dev/null
    [ "$status" -eq 1 ]
    [[ $output == *"no terminal to ask"* ]]
    [[ $output != *"next"*"dot config --init"* ]]
  done
  [ ! -e "$DOT_TMP/asked" ]
}

@test "require: fzf and dasel are each named when missing" {
  local tool
  for tool in fzf dasel; do
    run bash -c 'source "$DOT_ROOT/lib/dot.sh"
      command() { [[ $* != "-v $0" ]] && builtin command "$@"; }
      wizard_require' "$tool"
    [ "$status" -eq 1 ]
    [[ $output == *"$tool is missing"* ]]
  done
}

@test "review: nothing chosen totals nothing, rather than failing" {
  local packages files
  IFS=$'\t' read -r packages files < <(__wizard_totals '')
  [ "$packages" -eq 0 ]
  [ "$files" -eq 0 ]
}

@test "picker: every row is described before fzf starts, so the preset has rows to toggle" {
  module_desc() {
    : >"$DOT_TMP/desc-$1"
    printf 'described\n'
  }
  fzf() {
    find "$DOT_TMP" -name 'desc-*' | wc -l | tr -d ' ' >"$DOT_TMP/described"
    cat >/dev/null
  }
  wizard_pick_modules "$(printf 'git\n')" >/dev/null

  [ "$(cat "$DOT_TMP/described")" -eq "$(modules_all | wc -l | tr -d ' ')" ]
}

@test "confirm: the question is a line of output, not a read prompt" {
  fzf() { printf 'none\n'; }
  run wizard_run < <(printf '\ny\n')
  [ "$status" -eq 0 ]
  [[ $output == *'Write this config? [Y/n]'* ]]
}

@test "target: a config that cannot be written stops the wizard before its first question" {
  mkdir "$DOT_CONFIG"
  fzf() { touch "$DOT_TMP/asked"; }
  run wizard_run
  [ "$status" -eq 1 ]
  [[ $output == *"is a directory"* ]]
  [ ! -e "$DOT_TMP/asked" ]
}

@test "race: a config that appears during the wizard is refused without a crash line" {
  in_strict_shell '
    fzf() { printf "none\n"; echo mine >"$DOT_CONFIG"; }
    wizard_run < <(printf "\n\n")
  '
  [ "$status" -eq 1 ]
  [[ $output == *"already exists -- move it aside first"* ]]
  [[ $output != *"wizard.sh:"* ]]
  [ "$(cat "$DOT_CONFIG")" = mine ]
}

@test "confirm: anything but yes or no is asked again, and no cancels" {
  fzf() { printf 'none\n'; }
  run wizard_run < <(printf '\nja\nyikes\n YES \n')
  [ "$status" -eq 0 ]
  [ "$(grep -c 'Answer y or n' <<<"$output")" -eq 2 ]
  [ -f "$DOT_CONFIG" ]

  rm "$DOT_CONFIG"
  run wizard_run < <(printf '\nn\n')
  [ "$status" -eq 1 ]
  [ ! -f "$DOT_CONFIG" ]
}

@test "confirm: under apply the question says that it installs" {
  fzf() { printf 'none\n'; }
  run wizard_run apply < <(printf '\ny\n')
  [[ $output == *'Write this config and apply it now? [Y/n]'* ]]
  [[ $output != *'then run: dot apply'* ]]
}

@test "cancel: names a command that can be typed, with or without dot on PATH" {
  local PATH=$PATH
  fzf() { return 130; }
  mkdir "$DOT_TMP/on"
  printf '#!/bin/sh\n' >"$DOT_TMP/on/dot"
  chmod +x "$DOT_TMP/on/dot"
  PATH="$DOT_TMP/on:$PATH" run wizard_run apply
  says next 'dot apply'

  command() { [[ $* != '-v dot' ]] && builtin command "$@"; }
  run wizard_run apply
  says next "$DOT_ROOT/bin/dot apply"
}

pick_claude() {
  fzf() { if [[ $* == *--multi* ]]; then printf 'claude-code\tx\n'; else printf 'minimal\n'; fi; }
}

@test "claude key: a yes writes the setting and a key without a passphrase, and shows the public half" {
  pick_claude
  run wizard_run < <(printf '\ny\ny\n')
  [ "$status" -eq 0 ]
  [ "$(cfg_get 'settings["claude-code"].git_key')" = true ]
  [ -z "$(cfg_parse_problems)" ]
  ssh-keygen -y -P '' -f "$HOME/.ssh/claude_github" >/dev/null
  [ "$(stat -f %Lp "$HOME/.ssh")" = 700 ]
  [[ $output == *"$(<"$HOME/.ssh/claude_github.pub")"* ]]
  [[ $output == *'https://github.com/settings/ssh/new'* ]]
}

@test "claude key: a bare Enter is no, and leaves neither a key nor a setting" {
  pick_claude
  run wizard_run < <(printf '\n\ny\n')
  [ "$status" -eq 0 ]
  [[ $output == *'on this Mac? [y/N]'* ]]
  [ -z "$(cfg_get 'settings["claude-code"].git_key')" ]
  [ ! -e "$HOME/.ssh" ]
}

@test "claude key: not asked about without the claude-code module" {
  fzf() { printf 'none\n'; }
  run wizard_run < <(printf '\ny\n')
  [ "$status" -eq 0 ]
  [[ $output != *'git key'* ]]
}

@test "claude key: declining the review makes no key" {
  pick_claude
  run wizard_run < <(printf '\ny\nn\n')
  [ "$status" -eq 1 ]
  [ ! -e "$HOME/.ssh" ]
  [ ! -e "$DOT_CONFIG" ]
}

@test "claude key: one already there is kept and shown" {
  pick_claude
  mkdir "$HOME/.ssh"
  ssh-keygen -q -t ed25519 -N '' -f "$HOME/.ssh/claude_github"
  local before
  before=$(<"$HOME/.ssh/claude_github")
  run wizard_run < <(printf '\ny\ny\n')
  [ "$status" -eq 0 ]
  [ "$(<"$HOME/.ssh/claude_github")" = "$before" ]
  [[ $output == *"$(<"$HOME/.ssh/claude_github.pub")"* ]]
  [[ $output == *'If GitHub does not have it yet'* ]]
}

@test "claude key: a key that cannot be made is a warning, and the config stands" {
  pick_claude
  echo file >"$HOME/.ssh"
  run wizard_run < <(printf '\ny\ny\n')
  [ "$status" -eq 0 ]
  says wizard 'the key for Claude Code could not be made'
  [ -f "$DOT_CONFIG" ]
}
