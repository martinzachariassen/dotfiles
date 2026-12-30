#!/usr/bin/env bats

load helper

setup() {
  # The sandbox shadows brew with a stub that says yes to every name.
  AUDIT_BREW=$(command -v brew) || AUDIT_BREW=''
  AUDIT_CURL=/usr/bin/curl
  AUDIT_HOME=$HOME
  setup_sandbox
}

brewfiles() {
  printf '%s\n' "$DOT_ROOT/core/Brewfile"
  find "$DOT_ROOT/modules" -name Brewfile -type f | sort
}

packages() {
  local f
  while IFS= read -r f; do
    sed -n -E 's/^brew "([^"]+)".*/formula \1/p; s/^cask "([^"]+)".*/cask \1/p' "$f"
  done < <(brewfiles) | sort -u
}

@test "every Brewfile line is brew, cask, tap, a comment or blank" {
  local f line bad=()
  while IFS= read -r f; do
    while IFS= read -r line; do
      case $line in
        '' | '#'*) ;;
        'brew "'*'"'* | 'cask "'*'"'* | 'tap "'*'"'*) ;;
        *) bad+=("${f#"$DOT_ROOT"/}: $line") ;;
      esac
    done <"$f"
  done < <(brewfiles)

  [ ${#bad[@]} -eq 0 ] || {
    printf 'unrecognised Brewfile line:\n'
    printf '  %s\n' "${bad[@]}"
    return 1
  }
}

# Prints what is wrong with one package, or nothing. No answer is never nothing.
audit() {
  local kind=$1 name=$2 json status=0
  if [[ $name == */*/* ]]; then
    audit_tap "$kind" "$name"
    return 0
  fi

  json=$(env -u XDG_CONFIG_HOME -u XDG_STATE_HOME HOME="$AUDIT_HOME" \
    "$AUDIT_BREW" info --json=v2 "--$kind" "$name" 2>"$DOT_TMP/audit-err") || status=$?
  if ((status)); then
    if grep -qE "No available (formula|cask)|is unavailable: No Cask" "$DOT_TMP/audit-err"; then
      printf 'GONE, Homebrew does not know this name\n'
    else
      printf 'NOT CHECKED, brew failed: %s\n' "$(head -1 "$DOT_TMP/audit-err")"
    fi
    return 0
  fi

  jq -e -r --arg n "$name" '
    (.formulae[0] // .casks[0]) as $p
    | ($p.full_token // $p.full_name) as $now
    | if $now == null then error("no package") else . end
    | [ (if $now != $n then "RENAMED to " + $now else empty end),
        (if $p.disabled then "DISABLED, it will stop installing" else empty end),
        (if $p.deprecated then "DEPRECATED"
           + (if ($p.deprecation_reason // "") != "" then ": " + $p.deprecation_reason else "" end)
           else empty end) ]
    | join("; ")' <<<"$json" 2>/dev/null || printf 'NOT CHECKED, brew did not describe it\n'
}

# Read from the tap's repo: brew answers only for a tap this machine has added.
audit_tap() {
  local kind=$1 name=$2 owner tap token dir source status
  IFS=/ read -r owner tap token <<<"$name"
  local dirs=(Formula/ HomebrewFormula/ '')
  if [[ $kind == cask ]]; then dirs=(Casks/); fi
  for dir in "${dirs[@]}"; do
    status=0
    source=$("$AUDIT_CURL" -fsSL --retry 2 --max-time 20 \
      "https://raw.githubusercontent.com/$owner/homebrew-$tap/HEAD/$dir$token.rb" 2>/dev/null) || status=$?
    case $status in
      0)
        if [[ -z $source ]]; then
          printf 'NOT CHECKED, its file in the tap is empty\n'
        elif grep -qE '^[[:space:]]*disable!' <<<"$source"; then
          printf 'DISABLED, it will stop installing\n'
        elif grep -qE '^[[:space:]]*deprecate!' <<<"$source"; then
          printf 'DEPRECATED\n'
        fi
        return 0
        ;;
      22) ;;
      *)
        printf 'NOT CHECKED, the tap did not answer (curl exit %s)\n' "$status"
        return 0
        ;;
    esac
  done
  printf 'GONE, the tap has no such %s\n' "$kind"
}

@test "every package names something Homebrew still has, under that name" {
  [ -n "${DOT_BREW_AUDIT:-}" ] || skip 'talks to Homebrew -- run: make brew-audit'
  [ -n "$AUDIT_BREW" ] || {
    printf 'Homebrew is not installed, so nothing was audited.\n'
    return 1
  }

  local kind name problem checked=0 bad=()
  while read -r kind name; do
    checked=$((checked + 1))
    problem=$(audit "$kind" "$name")
    [ -z "$problem" ] || bad+=("$kind $name -- $problem")
  done < <(packages)
  printf '# %s packages audited\n' "$checked" >&3

  [ "$checked" -gt 0 ]
  [ ${#bad[@]} -eq 0 ] || {
    printf 'Homebrew no longer agrees with these Brewfile lines:\n'
    printf '  %s\n' "${bad[@]}"
    printf 'Fix the Brewfile before a fresh install hits it.\n'
    return 1
  }
}

audit_stub() {
  printf '#!/bin/bash\n%s\n' "$1" >"$DOT_TMP/audit-stub"
  chmod +x "$DOT_TMP/audit-stub"
  AUDIT_BREW=$DOT_TMP/audit-stub
  AUDIT_CURL=$DOT_TMP/audit-stub
}

@test "audit: a brew that says nothing has not vouched for the package" {
  audit_stub 'exit 0'
  [[ $(audit formula jq) == 'NOT CHECKED'* ]]
  [[ $(audit formula acme/tap/tool) == 'NOT CHECKED'* ]]
}

@test "audit: a name nobody has is gone, and a failure is not mistaken for it" {
  audit_stub 'echo "Error: No available formula with the name \"nope\"." >&2; exit 1'
  [[ $(audit formula nope) == GONE* ]]
  audit_stub 'echo "Error: Failed to download" >&2; exit 1'
  [[ $(audit formula jq) == 'NOT CHECKED'*'Failed to download' ]]
  audit_stub 'exit 22'
  [[ $(audit cask acme/tap/tool) == GONE* ]]
  audit_stub 'exit 6'
  [[ $(audit cask acme/tap/tool) == 'NOT CHECKED'* ]]
}

@test "audit: a rename, a deprecation and a disabling are each named" {
  audit_stub 'echo "{\"formulae\":[],\"casks\":[{\"token\":\"new\",\"full_token\":\"new\",\"deprecated\":true}]}"'
  [ "$(audit cask old)" = 'RENAMED to new; DEPRECATED' ]
  audit_stub 'echo "{\"formulae\":[{\"full_name\":\"jq\",\"disabled\":true}],\"casks\":[]}"'
  [[ $(audit formula jq) == DISABLED* ]]
  audit_stub 'echo "  deprecate! date: 1, because: :unmaintained"'
  [ "$(audit formula acme/tap/tool)" = DEPRECATED ]
}

@test "audit: a healthy package has no problem" {
  audit_stub 'echo "{\"formulae\":[{\"full_name\":\"jq\",\"disabled\":false,\"deprecated\":false}],\"casks\":[]}"'
  [ -z "$(audit formula jq)" ]
  audit_stub 'echo "class Tool < Formula"'
  [ -z "$(audit formula acme/tap/tool)" ]
}

@test "every package from a third-party tap is trusted on its own line" {
  local f line bad=()
  while IFS= read -r f; do
    while IFS= read -r line; do
      if [[ $line =~ ^(brew|cask)\ \"[^\"/]+/[^\"/]+/[^\"]+\" && $line != *', trusted: true'* ]]; then
        bad+=("${f#"$DOT_ROOT"/}: $line")
      fi
    done <"$f"
  done < <(brewfiles)

  [ ${#bad[@]} -eq 0 ] || {
    printf 'Homebrew refuses these on a fresh Mac -- add trusted: true:\n'
    printf '  %s\n' "${bad[@]}"
    return 1
  }
}

@test "a workflow step that pipes into tee keeps the exit status" {
  local bad
  # GitHub's default shell has no pipefail; naming bash turns it on.
  bad=$(awk '
    function done_step() { if (tee && !bash) print FILENAME ": " step }
    FNR == 1 && NR > 1 { done_step(); tee = bash = 0 }
    /^ +- (name|uses):/ { done_step(); step = $0; tee = bash = 0 }
    /^ +shell: bash$/ { bash = 1 }
    /\| *tee / { tee = 1 }
    /\| *$/ { piped = 1; next }
    piped && /^ +tee / { tee = 1 }
    { piped = 0 }
    END { done_step() }' "$DOT_ROOT"/.github/workflows/*.yml)
  [ -z "$bad" ] || {
    printf '%s\n' "$bad"
    return 1
  }
}
