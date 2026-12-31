#!/usr/bin/env bats

setup() {
  load helper
  setup_sandbox
}

@test "bundle: a module with no Brewfile is success, not failure" {
  run brew_bundle "$DOT_TMP/nope/Brewfile" demo
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "bundle: the missing-file check comes before the Homebrew check" {
  brew_load() { return 1; }

  run brew_bundle "$DOT_TMP/nope/Brewfile" demo
  [ "$status" -eq 0 ]
  [[ $output != *Homebrew* ]]
}

@test "bundle: a real Brewfile with no Homebrew fails and says which module" {
  printf 'brew "jq"\n' >"$DOT_TMP/Brewfile"
  brew_load() { return 1; }

  run brew_bundle "$DOT_TMP/Brewfile" demo
  [ "$status" -eq 1 ]
  [[ $output == *"Homebrew is not installed"* ]]
  [[ $output == *demo* ]]
}

@test "bundle: a dry run names each package it would install, and installs none" {
  printf 'brew "jq"\ncask "widget"\n' >"$DOT_TMP/Brewfile"
  brew_load() { return 0; }
  brew() {
    printf '%s\n' "$*" >>"$DOT_TMP/brew-calls"
    printf 'Formula jq needs to be installed.\nCask widget needs to be installed.\n'
    return 1
  }
  export DOT_DRY_RUN=1

  run brew_bundle "$DOT_TMP/Brewfile" demo
  [ "$status" -eq 0 ]
  says install 'formula jq'
  says install 'cask widget'
  [ "$(grep -vcE '^(bundle check .*|--caskroom)$' "$DOT_TMP/brew-calls")" -eq 0 ]
}

@test "bundle: a dry run with everything installed is one good line" {
  printf 'brew "jq"\ncask "widget"\n' >"$DOT_TMP/Brewfile"
  brew_load() { return 0; }
  brew() { return 0; }
  export DOT_DRY_RUN=1

  run brew_bundle "$DOT_TMP/Brewfile" demo
  [ "$status" -eq 0 ]
  says packages '2 packages'
}

@test "bundle: a dry run brew cannot answer names the file instead of guessing" {
  printf 'brew "jq"\n' >"$DOT_TMP/Brewfile"
  brew_load() { return 0; }
  brew() { return 1; }
  export DOT_DRY_RUN=1

  run brew_bundle "$DOT_TMP/Brewfile" demo
  [ "$status" -eq 0 ]
  [[ $output == *"brew bundle --file"* ]]
}

@test "bundle: the label defaults to the module directory name" {
  mkdir -p "$DOT_TMP/modules/widgets"
  printf 'brew "jq"\n' >"$DOT_TMP/modules/widgets/Brewfile"
  brew_load() { return 1; }

  run brew_bundle "$DOT_TMP/modules/widgets/Brewfile"
  [ "$status" -eq 1 ]
  [[ $output == *widgets* ]]
}

@test "bundle: a failing brew bundle is reported against the module" {
  printf 'brew "jq"\n' >"$DOT_TMP/Brewfile"
  brew_load() { return 0; }
  brew() { return 1; }

  run brew_bundle "$DOT_TMP/Brewfile" demo
  [ "$status" -eq 1 ]
  [[ $output == *"brew bundle failed for demo"* ]]
}

@test "bundle: brew's own output is kept, indented and out of the way" {
  printf 'brew "jq"\n' >"$DOT_TMP/Brewfile"
  brew_load() { return 0; }
  brew() {
    printf 'Using jq\na second line\n'
    return 1
  }
  brew_missing() { return 2; }

  run brew_bundle "$DOT_TMP/Brewfile" demo
  [ "$status" -eq 1 ]
  [[ $output == *"a second line"* ]]
  [[ $(grep 'a second line' <<<"$output") =~ ^[[:space:]]{4,} ]]
}

@test "bundle: a package already installed is counted, not listed" {
  printf 'brew "jq"\nbrew "fd"\n' >"$DOT_TMP/Brewfile"
  brew_load() { return 0; }
  brew() { printf 'Using jq\nUsing fd\n`brew bundle` complete! 2 Brewfile dependencies now installed.\n'; }

  run brew_bundle "$DOT_TMP/Brewfile" demo
  [ "$status" -eq 0 ]
  says packages '2 packages'
  [[ $output != *"Using"* ]]
  [[ $output != *"complete!"* ]]
}

@test "bundle: each install is announced, then closed" {
  printf 'cask "widget"\nbrew "jq"\n' >"$DOT_TMP/Brewfile"
  brew_load() { return 0; }
  brew() { printf 'Installing widget\nInstalling jq\n'; }

  run brew_bundle "$DOT_TMP/Brewfile" demo
  [ "$status" -eq 0 ]
  says install 'cask widget'
  says install 'formula jq'
  says installed 'cask widget'
  says installed 'formula jq'
  [[ $output != *"2 packages"* ]]
}

@test "bundle: a package installed alone is closed with its time" {
  printf 'brew "jq"\n' >"$DOT_TMP/Brewfile"
  brew_load() { return 0; }
  brew() { printf 'Installing jq\n'; }

  run brew_bundle "$DOT_TMP/Brewfile" demo
  [ "$status" -eq 0 ]
  [[ $output =~ installed\ +formula\ jq\ +[0-9]+\.[0-9]s ]]
}

@test "bundle: a batch with one failure closes only what brew says is there" {
  printf 'brew "jq"\ncask "slack"\ncask "widget"\n' >"$DOT_TMP/Brewfile"
  brew_load() { return 0; }
  brew() {
    printf 'Installing jq\nReinstalling slack\nInstalling widget\n'
    printf 'Reinstalling slack failed.\nInstalling widget failed.\n'
    return 1
  }
  brew_missing() { printf 'Cask slack\nCask widget\n'; return 1; }

  run brew_bundle "$DOT_TMP/Brewfile" demo
  [ "$status" -eq 1 ]
  says packages 'cask slack did not install'
  says packages 'cask widget did not install'
  [ "$(grep -cE 'install +cask' <<<"$output")" -eq 2 ]
  [ "$(grep -cE 'installed +' <<<"$output")" -eq 1 ]
  says installed 'formula jq'
}

@test "bundle: a batch that died is not called installed when brew cannot say" {
  printf 'brew "jq"\nbrew "fd"\n' >"$DOT_TMP/Brewfile"
  brew_load() { return 0; }
  brew() { printf 'Installing jq\nInstalling fd\n'; return 1; }
  brew_missing() { return 2; }

  run brew_bundle "$DOT_TMP/Brewfile" demo
  [ "$status" -eq 1 ]
  [[ ! $output =~ installed\ + ]]
}

@test "bundle: Homebrew 7's closing line is not shown as output" {
  printf 'brew "jq"\n' >"$DOT_TMP/Brewfile"
  brew_load() { return 0; }
  brew() { printf 'Using jq\n`brew bundle` complete. 1 Brewfile dependency now installed.\n'; }

  run brew_bundle "$DOT_TMP/Brewfile" demo
  [ "$status" -eq 0 ]
  says packages '1 package'
  [[ $output != *"complete"* ]]
}

@test "bundle: an install brew reports as failed is a failure, by name" {
  printf 'brew "jq"\n' >"$DOT_TMP/Brewfile"
  brew_load() { return 0; }
  brew() { printf 'Installing jq\nInstalling jq has failed!\n'; return 1; }
  brew_missing() { return 2; }

  run brew_bundle "$DOT_TMP/Brewfile" demo
  [ "$status" -eq 1 ]
  says packages 'formula jq did not install'
  [[ $output != *"installed "*"formula jq"* ]]
}

@test "bundle: a package brew failed to install is never closed as installed" {
  printf 'brew "acme/tap/tool"\nbrew "jq"\n' >"$DOT_TMP/Brewfile"
  brew_load() { return 0; }
  brew() {
    printf 'Installing acme/tap/tool\nFailed to install acme/tap/tool: untrusted tap acme/tap\n'
    printf 'Installing jq\n'
    return 1
  }
  brew_missing() { printf 'Formula acme/tap/tool\n'; return 1; }

  run brew_bundle "$DOT_TMP/Brewfile" demo
  [ "$status" -eq 1 ]
  says packages 'formula acme/tap/tool did not install'
  [[ $output == *'untrusted tap acme/tap'* ]]
  [[ ! $output =~ installed\ +formula\ acme/tap/tool ]]
  [[ $output =~ installed\ +formula\ jq ]]
}

@test "bundle: a failure naming the package by its tap name still closes it" {
  printf 'brew "acme/tap/tool"\n' >"$DOT_TMP/Brewfile"
  brew_load() { return 0; }
  brew() { printf 'Installing tool\nFailed to install acme/tap/tool: untrusted tap\n'; return 1; }
  brew_missing() { return 2; }

  run brew_bundle "$DOT_TMP/Brewfile" demo
  [ "$status" -eq 1 ]
  says packages 'formula acme/tap/tool did not install'
  [[ ! $output =~ installed\ +formula\ tool ]]
}

@test "bundle: a failure brew reports first is said once, never then installed" {
  printf 'brew "acme/tap/tool"\n' >"$DOT_TMP/Brewfile"
  brew_load() { return 0; }
  brew() { printf 'Failed to install acme/tap/tool: untrusted tap\nInstalling acme/tap/tool\n'; return 1; }
  brew_missing() { return 2; }

  run brew_bundle "$DOT_TMP/Brewfile" demo
  [ "$status" -eq 1 ]
  [ "$(grep -c 'acme/tap/tool did not install' <<<"$output")" -eq 1 ]
  [[ ! $output =~ install(ed)?\ +formula\ acme/tap/tool ]]
}

@test "bundle: with no terminal, a silent install never draws a frame" {
  printf 'cask "widget"\n' >"$DOT_TMP/Brewfile"
  brew_load() { return 0; }
  brew() { printf 'Installing widget\n'; }
  export DOT_UI_RECORDS=1

  run brew_bundle "$DOT_TMP/Brewfile" demo
  [[ $output != *$'\033[28m'* ]]
}

@test "size: read from the server's Content-Length, after redirects" {
  printf '#!/usr/bin/env bash\necho "$*" >>"%s"\nprintf "HTTP/2 302\\r\\ncontent-length: 0\\r\\n\\r\\nHTTP/2 200\\r\\nContent-Length: 1234\\r\\n\\r\\n"\n' "$DOT_TMP/asked" >"$DOT_TMP/curl"
  chmod +x "$DOT_TMP/curl"

  DOT_CURL_BIN="$DOT_TMP/curl" run __brew_url_size https://example.invalid/widget.dmg
  [ "$output" = 1234 ]
  ! grep -q Authorization "$DOT_TMP/asked" || false

  DOT_CURL_BIN="$DOT_TMP/curl" run __brew_url_size https://ghcr.io/v2/homebrew/core/jq/blobs/x
  grep -q Authorization "$DOT_TMP/asked"
}

@test "size: a URL brew will not give is 0, and no request is made" {
  printf '#!/usr/bin/env bash\ntouch "%s"\n' "$DOT_TMP/curl-called" >"$DOT_TMP/curl"
  chmod +x "$DOT_TMP/curl"

  DOT_CURL_BIN="$DOT_TMP/curl" run __brew_url_size -
  [ "$output" = 0 ]
  [ ! -e "$DOT_TMP/curl-called" ]
}

@test "expect: a row for every package and each dependency not there yet, with its size" {
  printf 'brew "acme/tap/tool"\ncask "widget"\n' >"$DOT_TMP/Brewfile"
  mkdir -p "$DOT_TMP/Cellar/have"
  brew() {
    case "$*" in
      --cellar) echo "$DOT_TMP/Cellar" ;;
      deps*) printf 'have\nlib\n' ;;
      '--cache --formula acme/tap/tool lib') printf '/c/aa--tool--1.arm64_x.bottle.tar.gz\n/c/bb--lib--1.arm64_x.bottle.tar.gz\n' ;;
      '--cache --cask widget') echo '/c/cc--Widget.dmg' ;;
      info*--formula*) echo '{"formulae":[{"bottle":{"stable":{"files":{"other":{"url":"u0"},"arm64_x":{"url":"u11"}}}}},{"bottle":{"stable":{"files":{"all":{"url":"u222"}}}}}]}' ;;
      info*--cask*) echo '{"casks":[{"url":"u3333"}]}' ;;
    esac
  }
  __brew_url_size() { echo "${#1}"; }

  __brew_expect "$DOT_TMP/rows" "$DOT_TMP/Brewfile" acme/tap/tool widget
  [ "$(sort "$DOT_TMP/rows")" = "$(printf '%s\n' $'/c/aa--tool--1.arm64_x.bottle.tar.gz\t3\ttool' $'/c/bb--lib--1.arm64_x.bottle.tar.gz\t4\tlib' $'/c/cc--Widget.dmg\t5\twidget')" ]
}

@test "fetched: whole files, half files and a cask with only its hash add up" {
  mkdir -p "$DOT_TMP/dl"
  head -c 100 /dev/zero >"$DOT_TMP/dl/aa--jq.tar.gz"
  head -c 30 /dev/zero >"$DOT_TMP/dl/bb--fd.tar.gz.incomplete"
  head -c 7 /dev/zero >"$DOT_TMP/dl/cc.incomplete"
  head -c 999 /dev/zero >"$DOT_TMP/dl/zz--other.incomplete"
  printf '%s\t%s\t%s\n' "$DOT_TMP/dl/aa--jq.tar.gz" 100 jq "$DOT_TMP/dl/bb--fd.tar.gz" 60 fd \
    "$DOT_TMP/dl/cc--Widget.dmg" 40 widget "$DOT_TMP/dl/dd--not-begun.dmg" 50 later >"$DOT_TMP/rows"
  run __brew_fetched "$DOT_TMP/rows"
  [ "$output" = '137 250 3 fd (1/4)' ]
}

@test "fetched: one size nobody knows leaves the whole total unknown" {
  printf '%s\t%s\t%s\n' "$DOT_TMP/a--x" 100 x "$DOT_TMP/b--y" 0 y >"$DOT_TMP/rows"
  run __brew_fetched "$DOT_TMP/rows"
  [ "$output" = '0 0 2 x (0/2)' ]
}

@test "bundle: it says what it checks, downloads and installs, in that order" {
  printf 'brew "jq"\ncask "widget"\n' >"$DOT_TMP/Brewfile"
  mkdir -p "$DOT_TMP/Cellar"
  export DOT_UI_RECORDS=1
  __UI_LIVE=1
  brew_load() { return 0; }
  brew() {
    case $1 in
      --prefix) echo "$DOT_TMP" ;;
      bundle)
        printf 'Installing jq\nInstalling widget\n'
        read -r _ <"$DOT_TMP/go"
        ;;
    esac
  }
  mkfifo "$DOT_TMP/go"
  __brew_expect() { printf '%s\t10\tjq\n' "$DOT_TMP/aa--jq" >"$1"; }
  watched() {
    brew_bundle "$DOT_TMP/Brewfile" demo | while IFS= read -r line; do
      printf '%s\n' "$line"
      case $line in
        *busy*downloading*) printf 0123456789 >"$DOT_TMP/aa--jq" ;;
        *busy*installing*) mkdir "$DOT_TMP/Cellar/jq" ;;
        *at*1*2*count*) echo go 1<>"$DOT_TMP/go" ;;
      esac
    done
  }
  run watched
  [[ $output == *checking*packages*downloading*jq*installing*'2 packages'*installed* ]]
}

@test "bundle: a package still missing after a failure is named" {
  printf 'brew "jq"\n' >"$DOT_TMP/Brewfile"
  brew_load() { return 0; }
  brew() { return 1; }
  brew_missing() {
    printf 'Formula jq\n'
    return 1
  }

  run brew_bundle "$DOT_TMP/Brewfile" demo
  [ "$status" -eq 1 ]
  says 'still missing' 'Formula jq'
}

@test "bundle: --no-upgrade is passed, so apply never bumps a version" {
  printf 'brew "jq"\n' >"$DOT_TMP/Brewfile"
  brew_load() { return 0; }
  brew() { printf '%s\n' "$*"; }

  run brew_bundle "$DOT_TMP/Brewfile" demo
  [ "$status" -eq 0 ]
  [[ $output == *"--no-upgrade"* ]]
}

@test "missing: a module with no Brewfile is satisfied without asking brew" {
  brew() { printf 'BREW-WAS-CALLED\n'; }

  run brew_missing "$DOT_TMP/nope/Brewfile"
  [ "$status" -eq 0 ]
  [[ $output != *BREW-WAS-CALLED* ]]
}

@test "missing: no Homebrew is 2 -- could not run, not 'nothing missing'" {
  printf 'brew "jq"\n' >"$DOT_TMP/Brewfile"

  local status=0
  (
    PATH=
    brew_missing "$DOT_TMP/Brewfile"
  ) || status=$?
  [ "$status" -eq 2 ]
}

@test "missing: everything installed is 0, and says nothing" {
  printf 'brew "jq"\n' >"$DOT_TMP/Brewfile"
  brew() { return 0; }

  run brew_missing "$DOT_TMP/Brewfile"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "missing: every absent package is named, formula and cask alike" {
  printf 'brew "jq"\n' >"$DOT_TMP/Brewfile"
  brew() {
    printf "brew bundle can't satisfy your Brewfile's dependencies.\n"
    printf '\xe2\x86\x92 Cask docker needs to be installed.\n'
    printf '\xe2\x86\x92 Formula jq needs to be installed.\n'
    printf 'Satisfy missing dependencies with `brew bundle install`.\n'
    return 1
  }

  run brew_missing "$DOT_TMP/Brewfile"
  [ "$status" -eq 1 ]
  [ "${#lines[@]}" -eq 2 ]
  [ "${lines[0]}" = "Cask docker" ]
  [ "${lines[1]}" = "Formula jq" ]
}

@test "missing: a package brew would install or update is named" {
  printf 'brew "jq"\n' >"$DOT_TMP/Brewfile"
  brew() { printf 'Formula jq needs to be installed or updated.\n'; return 1; }

  run brew_missing "$DOT_TMP/Brewfile"
  [ "$status" -eq 1 ]
  [ "$output" = "Formula jq" ]
}

@test "missing: a formula brew would link or unlink is named, with what it needs" {
  printf 'brew "jq"\nbrew "fd"\n' >"$DOT_TMP/Brewfile"
  brew() { printf 'Formula jq needs to be linked.\nFormula fd needs to be unlinked.\n'; return 1; }

  run brew_missing "$DOT_TMP/Brewfile"
  [ "$status" -eq 1 ]
  [ "${lines[0]}" = "Formula jq linked" ]
  [ "${lines[1]}" = "Formula fd unlinked" ]
}

@test "missing: a failure it cannot parse is 2, never a silent 0" {
  printf 'brew "jq"\n' >"$DOT_TMP/Brewfile"
  brew() {
    printf 'Error: the Brewfile could not be read.\n'
    return 1
  }

  run brew_missing "$DOT_TMP/Brewfile"
  [ "$status" -eq 2 ]
  [ -z "$output" ]
}

@test "missing: the check never mutates the machine" {
  printf 'brew "jq"\n' >"$DOT_TMP/Brewfile"
  brew() {
    printf 'auto-update=%s args=%s\n' \
      "${HOMEBREW_NO_AUTO_UPDATE:-unset}" "$*" >"$DOT_TMP/brew-call"
    return 0
  }

  run brew_missing "$DOT_TMP/Brewfile"
  [ "$status" -eq 0 ]

  local call
  call=$(cat "$DOT_TMP/brew-call")
  [[ $call == *"auto-update=1"* ]]
  [[ $call == *"bundle check"* ]]
  [[ $call == *"--no-upgrade"* ]]
}

@test "bundle: a failed run names the packages that are still absent" {
  printf 'brew "jq"\n' >"$DOT_TMP/Brewfile"
  brew_load() { return 0; }
  brew() { return 1; }
  brew_missing() {
    printf 'Formula jq\n'
    return 1
  }

  run brew_bundle "$DOT_TMP/Brewfile" demo
  [ "$status" -eq 1 ]
  says 'still missing' 'Formula jq'
}

@test "bundle: a bundle that dies mid-install never closes the package it was on" {
  printf 'brew "foo"\ncask "bar"\n' >"$DOT_TMP/Brewfile"
  brew_load() { return 0; }
  brew() { printf 'Installing foo\nInstalling bar\n'; return 1; }
  brew_missing() { printf 'Cask bar\n'; return 1; }

  run brew_bundle "$DOT_TMP/Brewfile" demo
  [ "$status" -eq 1 ]
  [[ $output =~ installed\ +formula\ foo ]]
  says install 'cask bar'
  [[ ! $output =~ installed\ +cask\ bar ]]
}

@test "bundle: a dry run names a formula brew would link or unlink" {
  printf 'brew "jq"\nbrew "fd"\n' >"$DOT_TMP/Brewfile"
  brew_load() { return 0; }
  brew() { printf 'Formula jq needs to be linked.\nFormula fd needs to be unlinked.\n'; return 1; }
  export DOT_DRY_RUN=1

  run brew_bundle "$DOT_TMP/Brewfile" demo
  [ "$status" -eq 0 ]
  says link 'formula jq'
  says unlink 'formula fd'
}

@test "bundle: a failed run says which formula is still not linked" {
  printf 'brew "jq"\nbrew "fd"\n' >"$DOT_TMP/Brewfile"
  brew_load() { return 0; }
  brew() { return 1; }
  brew_missing() {
    printf 'Formula jq linked\nFormula fd unlinked\n'
    return 1
  }

  run brew_bundle "$DOT_TMP/Brewfile" demo
  [ "$status" -eq 1 ]
  says 'still unlinked' 'Formula jq'
  says 'still linked' 'Formula fd'
}

@test "bundle: a failed run leaves the caller's variables alone" {
  printf 'brew "jq"\n' >"$DOT_TMP/Brewfile"
  brew_load() { return 0; }
  brew() { return 1; }
  brew_missing() {
    printf 'Formula jq\n'
    return 1
  }
  line=mine

  brew_bundle "$DOT_TMP/Brewfile" demo >/dev/null 2>&1 || [ "$?" -eq 1 ]
  [ "$line" = mine ]
}

@test "bundle: a missing cask says what to do about an app that is in the way" {
  printf 'cask "docker"\n' >"$DOT_TMP/Brewfile"
  brew_load() { return 0; }
  brew() { return 1; }
  brew_missing() {
    printf 'Cask docker\n'
    return 1
  }

  run brew_bundle "$DOT_TMP/Brewfile" demo
  [ "$status" -eq 1 ]
  [[ $output == *"already in /Applications"* ]]
}

@test "bundle: a formula-only failure does not offer the cask advice" {
  printf 'brew "jq"\n' >"$DOT_TMP/Brewfile"
  brew_load() { return 0; }
  brew() { return 1; }
  brew_missing() {
    printf 'Formula jq\n'
    return 1
  }

  run brew_bundle "$DOT_TMP/Brewfile" demo
  [[ $output != *"already in /Applications"* ]]
}

@test "bundle: brew that cannot say what is missing says so, not nothing" {
  printf 'brew "jq"\n' >"$DOT_TMP/Brewfile"
  brew_load() { return 0; }
  brew() { return 1; }
  brew_missing() { return 2; }

  run brew_bundle "$DOT_TMP/Brewfile" demo
  [ "$status" -eq 1 ]
  [[ $output == *"could not say what is missing"* ]]
}

@test "check: a module with no Brewfile is silent, and not a failure" {
  run brew_check "$DOT_TMP/nope/Brewfile" demo
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "check: no Homebrew is a failure that names the module" {
  printf 'brew "jq"\n' >"$DOT_TMP/Brewfile"
  brew_load() { return 1; }

  run brew_check "$DOT_TMP/Brewfile" demo
  [ "$status" -eq 0 ]
  [[ $output == *"Homebrew is not installed"* ]]
  [[ $output == *demo* ]]

  brew_check "$DOT_TMP/Brewfile" demo >/dev/null 2>&1
  [ "$DOT_FAILURES" -eq 1 ]
}

@test "check: the label defaults to the module directory name" {
  mkdir -p "$DOT_TMP/modules/widgets"
  printf 'brew "jq"\n' >"$DOT_TMP/modules/widgets/Brewfile"
  brew_load() { return 1; }

  run brew_check "$DOT_TMP/modules/widgets/Brewfile"
  [[ $output == *widgets* ]]
}

@test "check: everything installed reports green and fails nothing" {
  printf 'brew "jq"\n' >"$DOT_TMP/Brewfile"
  brew_load() { return 0; }
  brew_missing() { return 0; }

  brew_check "$DOT_TMP/Brewfile" demo
  [ "$DOT_FAILURES" -eq 0 ]
  [ "$DOT_WARNINGS" -eq 0 ]
}

@test "check: each absent package is its own failure, with the fix" {
  printf 'brew "jq"\n' >"$DOT_TMP/Brewfile"
  brew_load() { return 0; }
  brew_missing() {
    printf 'Formula jq\nCask docker\n'
    return 1
  }

  run brew_check "$DOT_TMP/Brewfile" demo
  [[ $output == *"Formula jq is not installed"* ]]
  [[ $output == *"Cask docker is not installed"* ]]
  [[ $output == *"dot apply"* ]]

  brew_check "$DOT_TMP/Brewfile" demo >/dev/null 2>&1
  [ "$DOT_FAILURES" -eq 2 ]
}

@test "check: a formula that needs linking says so, not that it is missing" {
  printf 'brew "jq"\n' >"$DOT_TMP/Brewfile"
  brew_load() { return 0; }
  brew_missing() {
    printf 'Formula jq linked\n'
    return 1
  }

  run brew_check "$DOT_TMP/Brewfile" demo
  says packages 'Formula jq needs to be linked -- run: dot apply'
  [[ $output != *"not installed"* ]]
}

@test "check: leaves the caller's variables alone" {
  printf 'brew "jq"\n' >"$DOT_TMP/Brewfile"
  brew_load() { return 0; }
  brew_missing() {
    printf 'Formula jq\n'
    return 1
  }
  line=mine

  brew_check "$DOT_TMP/Brewfile" demo >/dev/null 2>&1
  [ "$line" = mine ]
}

fixture_repo() {
  DOT_ROOT="$DOT_TMP/repo"
  mkdir -p "$DOT_ROOT/core" "$DOT_ROOT/modules/one" "$DOT_ROOT/modules/two"
  printf 'brew "bash"\n' >"$DOT_ROOT/core/Brewfile"
  : >"$DOT_ROOT/modules/one/Brewfile"
  : >"$DOT_ROOT/modules/two/Brewfile"
}

installed() {
  MACHINE_FORMULAE=$1
  MACHINE_CASKS=$2
  brew() {
    case $1 in
      # shellcheck disable=SC2086
      leaves) printf '%s\n' $MACHINE_FORMULAE ;;
      # shellcheck disable=SC2086
      list)
        if [[ " $* " == *' --full-name '* ]]; then
          printf '%s\n' $MACHINE_CASKS
        else
          printf '%s\n' $MACHINE_CASKS | sed 's|.*/||'
        fi
        ;;
      *) return 1 ;;
    esac
  }
}

@test "unmanaged: no Homebrew is 2 -- could not run, not 'all accounted for'" {
  fixture_repo
  local status=0
  (
    PATH=
    brew_unmanaged
  ) || status=$?
  [ "$status" -eq 2 ]
}

@test "unmanaged: a checkout whose Brewfiles cannot be read is 2, not a finding" {
  DOT_ROOT="$DOT_TMP/empty"
  mkdir -p "$DOT_ROOT"
  installed jq ''

  run brew_unmanaged
  [ "$status" -eq 2 ]
  [ -z "$output" ]
}

@test "unmanaged: brew that cannot answer is 2, never a silent 0" {
  fixture_repo
  brew() { return 1; }

  run brew_unmanaged
  [ "$status" -eq 2 ]
  [ -z "$output" ]
}

@test "unmanaged: a machine holding only what the repo names says nothing" {
  fixture_repo
  printf 'brew "jq"\ncask "raycast"\n' >"$DOT_ROOT/modules/one/Brewfile"
  installed 'bash jq' raycast

  run brew_unmanaged
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "unmanaged: a formula and a cask nothing names are both reported" {
  fixture_repo
  printf 'brew "jq"\n' >"$DOT_TMP/repo/modules/one/Brewfile"
  installed 'bash fd jq' curseforge

  run brew_unmanaged
  [ "$status" -eq 1 ]
  [ "${#lines[@]}" -eq 2 ]
  [ "${lines[0]}" = "Formula fd" ]
  [ "${lines[1]}" = "Cask curseforge" ]
}

@test "unmanaged: a tap formula a Brewfile names is not reported, one it does not is, in full" {
  fixture_repo
  printf 'brew "acme/tap/tool"\n' >"$DOT_TMP/repo/modules/one/Brewfile"
  installed 'acme/tap/tool other/tap/stray' ''

  run brew_unmanaged
  [ "$status" -eq 1 ]
  [ "$output" = "Formula other/tap/stray" ]
}

@test "unmanaged: a core formula a Brewfile names does not vouch for a tap one of the same name" {
  fixture_repo
  printf 'brew "jq"\n' >"$DOT_TMP/repo/modules/one/Brewfile"
  installed 'jq someone/tap/jq' ''

  run brew_unmanaged
  [ "$status" -eq 1 ]
  [ "$output" = "Formula someone/tap/jq" ]
}

@test "unmanaged: a tap formula a Brewfile names does not vouch for a core one of the same name" {
  fixture_repo
  printf 'brew "acme/tap/tool"\n' >"$DOT_ROOT/modules/one/Brewfile"
  installed 'bash tool' ''

  run brew_unmanaged
  [ "$status" -eq 1 ]
  [ "$output" = "Formula tool" ]
}

@test "unmanaged: a homebrew/core-qualified Brewfile line matches the bare install" {
  fixture_repo
  printf 'brew "homebrew/core/jq"\n' >"$DOT_ROOT/modules/one/Brewfile"
  installed 'bash jq' ''

  run brew_unmanaged
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "unmanaged: a tap cask a Brewfile names is matched in full, and does not vouch for a core one" {
  fixture_repo
  printf 'cask "acme/tap/widget"\n' >"$DOT_ROOT/modules/one/Brewfile"
  installed bash 'acme/tap/widget gadget'

  run brew_unmanaged
  [ "$status" -eq 1 ]
  [ "$output" = "Cask gadget" ]

  printf 'cask "acme/tap/gadget"\n' >>"$DOT_ROOT/modules/one/Brewfile"
  installed bash 'acme/tap/widget gadget'
  run brew_unmanaged
  [ "$status" -eq 1 ]
  [ "$output" = "Cask gadget" ]
}

@test "unmanaged: a DISABLED module's Brewfile still counts as named" {
  fixture_repo
  printf 'cask "teams"\n' >"$DOT_ROOT/modules/two/Brewfile"
  modules_enabled() { :; }
  installed bash teams

  run brew_unmanaged
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "unmanaged: a tap-qualified Brewfile line matches the bare install" {
  fixture_repo
  printf 'cask "homebrew/cask/docker"\n' >"$DOT_ROOT/modules/one/Brewfile"
  installed bash docker

  run brew_unmanaged
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "unmanaged: a cask does not vouch for a formula of the same name" {
  fixture_repo
  printf 'cask "docker"\n' >"$DOT_ROOT/modules/one/Brewfile"
  installed 'bash docker' docker

  run brew_unmanaged
  [ "$status" -eq 1 ]
  [ "${#lines[@]}" -eq 1 ]
  [ "${lines[0]}" = "Formula docker" ]
}

@test "unmanaged: and a formula does not vouch for a cask either" {
  fixture_repo
  printf 'brew "docker"\n' >"$DOT_ROOT/modules/one/Brewfile"
  installed 'bash docker' docker

  run brew_unmanaged
  [ "$status" -eq 1 ]
  [ "${#lines[@]}" -eq 1 ]
  [ "${lines[0]}" = "Cask docker" ]
}

@test "unmanaged: a repo naming no casks at all is not a machine full of them" {
  fixture_repo
  installed bash 'raycast slack'

  run brew_unmanaged
  [ "$status" -eq 1 ]
  [ "${#lines[@]}" -eq 2 ]
  [ "${lines[0]}" = "Cask raycast" ]
  [ "${lines[1]}" = "Cask slack" ]
}

@test "unmanaged: a trailing comment does not become part of the name" {
  fixture_repo
  printf 'brew "mise" # brew owns CLIs, mise owns runtimes\n' \
    >"$DOT_ROOT/modules/one/Brewfile"
  installed 'bash mise' ''

  run brew_unmanaged
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "unmanaged: the check never mutates the machine" {
  fixture_repo
  brew() {
    printf 'auto-update=%s args=%s\n' "${HOMEBREW_NO_AUTO_UPDATE:-unset}" "$*" \
      >>"$DOT_TMP/brew-calls"
    case $1 in
      leaves) printf 'bash\n' ;;
      list) : ;;
    esac
  }

  run brew_unmanaged
  [ "$status" -eq 0 ]

  local calls
  calls=$(cat "$DOT_TMP/brew-calls")
  [[ $calls == *"leaves --installed-on-request"* ]]
  [[ $calls == *"list --cask"* ]]
  [[ $calls != *"auto-update=unset"* ]]

  local asked
  asked=$(sed -n 's/^.*args=\([a-z-]*\).*$/\1/p' "$DOT_TMP/brew-calls" | sort -u | tr '\n' ' ')
  [ "$asked" = "leaves list " ]
}

@test "check: a check that could not answer warns, and never passes" {
  printf 'brew "jq"\n' >"$DOT_TMP/Brewfile"
  brew_load() { return 0; }
  brew_missing() { return 2; }

  run brew_check "$DOT_TMP/Brewfile" demo
  [[ $output == *"could not be checked"* ]]

  brew_check "$DOT_TMP/Brewfile" demo >/dev/null 2>&1
  [ "$DOT_FAILURES" -eq 0 ]
  [ "$DOT_WARNINGS" -eq 1 ]
}

flaky_brew() {
  local fails=$1 text=$2
  printf 'cask "widget"\n' >"$DOT_TMP/Brewfile"
  printf '%s\n' "$text" >"$DOT_TMP/brew-error"
  : >"$DOT_TMP/bundles"
  export FLAKY=$fails
  brew_load() { return 0; }
  brew() {
    if [[ $1 == --caskroom ]]; then return 0; fi
    if [[ $2 == check ]]; then
      (($(wc -l <"$DOT_TMP/bundles") > FLAKY)) && return 0
      printf 'Cask widget needs to be installed.\n'
      return 1
    fi
    printf '%s\n' "${HOMEBREW_CURLRC:-}" >>"$DOT_TMP/bundles"
    printf 'Installing widget\n'
    (($(wc -l <"$DOT_TMP/bundles") > FLAKY)) && return 0
    cat "$DOT_TMP/brew-error"
    printf 'Installing widget has failed!\n'
    return 1
  }
  mkdir -p "$DOT_TMP/net"
  printf '#!/bin/sh\necho slept >>"%s/slept"\n' "$DOT_TMP" >"$DOT_TMP/net/sleep"
  printf '#!/bin/sh\necho probe >>"%s/probes"\n[ "$(grep -c . "%s/probes")" -gt "${PROBES_DOWN:-0}" ]\n' \
    "$DOT_TMP" "$DOT_TMP" >"$DOT_TMP/net/curl"
  chmod +x "$DOT_TMP/net/sleep" "$DOT_TMP/net/curl"
  export DOT_CURL_BIN="$DOT_TMP/net/curl" PATH="$DOT_TMP/net:$PATH"
}

bundles() { grep -c '' "$DOT_TMP/bundles"; }

@test "network: a download that failed once is tried again, and nothing counts as failed" {
  flaky_brew 1 'Error: widget: Download failed for widget.'

  brew_bundle "$DOT_TMP/Brewfile" demo >"$DOT_TMP/out" 2>&1
  output=$(cat "$DOT_TMP/out")
  [ "$DOT_FAILURES" -eq 0 ]
  [ "$(bundles)" -eq 2 ]
  says installed 'cask widget'
  [[ $output != *"did not install"* ]]
}

@test "network: a run waits for the connection before it tries again" {
  export PROBES_DOWN=3
  flaky_brew 1 'curl: (6) Could not resolve host: example.com'

  run brew_bundle "$DOT_TMP/Brewfile" demo
  [ "$status" -eq 0 ]
  [ "$(grep -c . "$DOT_TMP/slept")" -eq 3 ]
  [[ $output == *"waiting about 10 minutes"* ]]
  [[ $output == *"connected again"* ]]
}

@test "network: a connection that never returns ends the wait, and the failure is said once" {
  export PROBES_DOWN=9999
  flaky_brew 9 'curl: (28) Operation too slow'

  run brew_bundle "$DOT_TMP/Brewfile" demo
  [ "$status" -eq 1 ]
  [ "$(bundles)" -eq 1 ]
  [ "$(grep -c 'did not install' <<<"$output")" -eq 1 ]
  [[ $output == *"gave up waiting"* ]]
  [[ $output != *"already in /Applications"* ]]
}

@test "network: three tries are the most, and the failure is counted once" {
  flaky_brew 9 'curl: (56) Recv failure'

  run brew_bundle "$DOT_TMP/Brewfile" demo
  [ "$status" -eq 1 ]
  [ "$(bundles)" -eq 3 ]
  [ "$(grep -c 'did not install' <<<"$output")" -eq 1 ]
}

@test "network: a failure that is not the network's is not tried again" {
  local text
  for text in 'Error: widget: Download failed: https://x
curl: (22) The requested URL returned error: 404' \
    'Error: widget: Download failed: SHA-256 mismatch' \
    'Error: It seems there is already an App at /Applications/Widget.app.'; do
    flaky_brew 9 "$text"
    run brew_bundle "$DOT_TMP/Brewfile" demo
    [ "$status" -eq 1 ]
    [ "$(bundles)" -eq 1 ]
  done
}

@test "network: another brew's lock is named, and not tried again" {
  flaky_brew 9 'Error: A `brew install` process has already locked x.incomplete.
Error: widget: Download failed for widget.'

  run brew_bundle "$DOT_TMP/Brewfile" demo
  [ "$status" -eq 1 ]
  [ "$(bundles)" -eq 1 ]
  [[ $output == *"another brew holds the download"* ]]
  [[ $output != *"already in /Applications"* ]]
}

@test "network: brew gets a stall limit, unless the user has a curlrc of their own" {
  unset HOMEBREW_CURLRC
  flaky_brew 0 ''
  run brew_bundle "$DOT_TMP/Brewfile" demo
  [ "$(cat "$DOT_TMP/bundles")" = "$DOT_ROOT/core/data/curlrc" ]
  grep -q '^speed-time' "$DOT_ROOT/core/data/curlrc"

  flaky_brew 0 ''
  HOMEBREW_CURLRC=/mine run brew_bundle "$DOT_TMP/Brewfile" demo
  [ "$(cat "$DOT_TMP/bundles")" = /mine ]
}

# with_cask APP: a Brewfile naming one tapped cask, on brew's list with that app.
with_cask() {
  export DOT_APPS_DIR="$DOT_TMP/apps"
  printf 'cask "acme/tap/widget"\n' >"$DOT_TMP/Brewfile"
  mkdir -p "$DOT_APPS_DIR" "$DOT_TMP/Caskroom/widget/.metadata" "$DOT_TMP/Caskroom/widget/1.0"
  printf '{"uninstall_artifacts":[{"%s":["%s"]}]}\n' "${2:-app}" "$1" >"$DOT_TMP/Caskroom/widget/.metadata/INSTALL_RECEIPT.json"
  brew_load() { return 0; }
  brew() {
    case $1 in
      --caskroom) printf '%s\n' "$DOT_TMP/Caskroom" ;;
      reinstall)
        printf '%s\n' "$*" >>"$DOT_TMP/reinstalled"
        if [[ -z ${REINSTALL_FAILS:-} ]]; then mkdir "$DOT_APPS_DIR/Widget.app"; fi
        ;;
    esac
  }
}

@test "missing: a cask on brew's list whose app is gone is named, linked or left in the Caskroom" {
  with_cask Widget.app
  ln -s "$DOT_APPS_DIR/Widget.app" "$DOT_TMP/Caskroom/widget/1.0/Widget.app"
  run brew_missing "$DOT_TMP/Brewfile"
  [ "$status" -eq 1 ]
  [ "$output" = 'Cask acme/tap/widget gone' ]

  rm "$DOT_TMP/Caskroom/widget/1.0/Widget.app"
  mkdir "$DOT_TMP/Caskroom/widget/1.0/Widget.app"
  run brew_missing "$DOT_TMP/Brewfile"
  [ "$status" -eq 1 ]
}

@test "missing: a cask whose app is there, or that has none, is satisfied" {
  with_cask Widget.app
  mkdir "$DOT_APPS_DIR/Widget.app"
  run brew_missing "$DOT_TMP/Brewfile"
  [ "$status" -eq 0 ]
  [ -z "$output" ]

  rmdir "$DOT_APPS_DIR/Widget.app"
  with_cask widget binary
  run brew_missing "$DOT_TMP/Brewfile"
  [ "$status" -eq 0 ]
}

@test "bundle: an app that is gone is reinstalled, once, and a dry run only says so" {
  with_cask Widget.app
  DOT_DRY_RUN=1 run brew_bundle "$DOT_TMP/Brewfile" demo
  says reinstall 'cask acme/tap/widget -- its app is gone'
  [ ! -e "$DOT_TMP/reinstalled" ]

  run brew_bundle "$DOT_TMP/Brewfile" demo
  [ "$status" -eq 0 ]
  says reinstall 'cask acme/tap/widget -- its app is gone'
  run brew_bundle "$DOT_TMP/Brewfile" demo
  [ "$status" -eq 0 ]
  [ "$(cat "$DOT_TMP/reinstalled")" = 'reinstall --cask acme/tap/widget' ]
}

@test "bundle: an app that would not come back is a failure" {
  with_cask Widget.app
  REINSTALL_FAILS=1 run brew_bundle "$DOT_TMP/Brewfile" demo
  [ "$status" -eq 1 ]
  says packages 'cask acme/tap/widget has no app'
}

@test "check: an app that is gone fails, though brew has it on its list" {
  with_cask Widget.app
  run brew_check "$DOT_TMP/Brewfile" demo
  [[ $output == *"its app is gone -- run: dot apply"* ]]
}
