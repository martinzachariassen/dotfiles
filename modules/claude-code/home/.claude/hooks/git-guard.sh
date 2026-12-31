#!/usr/bin/env bash
set -euo pipefail

# macOS's bash 3.2 has no mapfile, and Claude Code lets a hook that crashes pass.
bash5=${DOT_BASH_BIN:-/opt/homebrew/bin/bash}
if ((BASH_VERSINFO[0] < 5)) && [[ -x $bash5 ]]; then exec "$bash5" "$0" "$@"; fi

input=$(cat)

# Without jq the command cannot be read, so any git command the guard would look at is refused.
if ! command -v jq >/dev/null 2>&1; then
  case ${input#*'"tool_input"'} in
    *git*push* | *git*commit* | *git*reset* | *git*clean*)
      printf '%s\n' '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"git-guard: jq is not installed, so this git command cannot be checked. Run: brew install jq"}}'
      ;;
  esac
  exit 0
fi

cmd=$(jq -r '.tool_input.command // empty' <<<"$input")
cwd=$(jq -r '.cwd // empty' <<<"$input")
[[ -n $cmd ]] || exit 0

deny() {
  jq -nc --arg why "git-guard: $1. Ask the user to run it themselves if it is really meant." \
    '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $why}}'
  exit 0
}

protected() { [[ $1 == main || $1 == master ]]; }

# git takes any unambiguous prefix of a long option, so --no-verif is
# --no-verify. An ambiguous one git refuses anyway, so denying it costs nothing.
abbrev() { [[ ${#1} -ge 4 && $2 == "$1"* ]]; }

check_push() {
  local a name positional=() dst tags=0 here skip=0 rest
  here=$(git -C "${cwd:-.}" branch --show-current 2>/dev/null) || here=''
  for a in "$@"; do
    if ((skip)); then
      skip=0
      continue
    fi
    case $a in
      --) skip=0 ;;
      --*)
        name=${a%%=*}
        if abbrev "$name" --force; then
          deny 'force-push is refused; use --force-with-lease only if the user asks'
        elif abbrev "$name" --no-verify; then
          deny '--no-verify skips the hooks the repo relies on'
        elif abbrev "$name" --mirror; then
          deny '--mirror force-updates every ref on the remote'
        elif [[ $name == --all ]] || abbrev "$name" --branches; then
          deny "$name pushes every branch, main included"
        elif [[ $name == --tags ]]; then
          tags=1
        elif [[ $a != *=* ]] && { abbrev "$name" --push-option || abbrev "$name" --repo ||
          abbrev "$name" --receive-pack || abbrev "$name" --exec; }; then
          skip=1
        fi
        ;;
      -*)
        rest=${a#-}
        while [[ -n $rest ]]; do
          case ${rest:0:1} in
            f) deny 'force-push is refused; use --force-with-lease only if the user asks' ;;
            o)
              if [[ -z ${rest:1} ]]; then skip=1; fi
              break
              ;;
          esac
          rest=${rest:1}
        done
        ;;
      +*) deny "a + refspec ($a) is a force-push" ;;
      *) positional+=("$a") ;;
    esac
  done
  if ((${#positional[@]} > 1)); then
    for a in "${positional[@]:1}"; do
      dst=${a##*:}
      dst=${dst#refs/heads/}
      if [[ $dst == HEAD || $dst == @ ]]; then dst=$here; fi
      if protected "$dst"; then deny "pushing to $dst directly; open a pull request instead"; fi
    done
  elif ((! tags)) && protected "$here"; then
    deny "pushing to $here directly; open a pull request instead"
  fi
}

check_commit() {
  local a skip=0 rest
  for a in "$@"; do
    if ((skip)); then
      skip=0
      continue
    fi
    case $a in
      --no-verify) deny '--no-verify skips the hooks the repo relies on' ;;
      --message | --file | --author | --date | --template | --reuse-message | --reedit-message | \
        --fixup | --squash | --trailer | --cleanup | --pathspec-from-file) skip=1 ;;
      --*) if abbrev "${a%%=*}" --no-verify; then deny '--no-verify skips the hooks the repo relies on'; fi ;;
      -*)
        rest=${a#-}
        while [[ -n $rest ]]; do
          case ${rest:0:1} in
            n) deny '--no-verify skips the hooks the repo relies on' ;;
            m | F | c | C | t)
              if [[ -z ${rest:1} ]]; then skip=1; fi
              break
              ;;
            S | u) break ;;
          esac
          rest=${rest:1}
        done
        ;;
    esac
  done
}

check_git() {
  local sub a dry=0 force=0 skip=0 rest
  while (($#)) && [[ $1 == -* ]]; do
    case $1 in
      -C)
        cwd=${2:-$cwd}
        shift 2 || return 0
        ;;
      -c)
        if [[ ${2:-} =~ ^[Cc][Oo][Rr][Ee]\.[Hh][Oo][Oo][Kk][Ss][Pp][Aa][Tt][Hh]= ]]; then
          deny 'pointing core.hooksPath elsewhere skips the hooks the repo relies on'
        fi
        shift 2 || return 0
        ;;
      --config-env | --config-env=*)
        a=${1#--config-env=}
        if [[ $1 == --config-env ]]; then
          a=${2:-}
          shift
        fi
        if [[ $a =~ ^[Cc][Oo][Rr][Ee]\.[Hh][Oo][Oo][Kk][Ss][Pp][Aa][Tt][Hh]= ]]; then
          deny 'pointing core.hooksPath elsewhere skips the hooks the repo relies on'
        fi
        shift || return 0
        ;;
      --git-dir | --work-tree | --namespace | --super-prefix | --exec-path)
        shift 2 || return 0
        ;;
      *) shift ;;
    esac
  done
  (($#)) || return 0
  sub=$1
  shift
  case $sub in
    push) check_push "$@" ;;
    commit) check_commit "$@" ;;
    reset)
      for a in "$@"; do
        if abbrev "$a" --hard; then deny 'reset --hard throws away uncommitted work'; fi
      done
      ;;
    clean)
      for a in "$@"; do
        if ((skip)); then
          skip=0
          continue
        fi
        case $a in
          --*)
            if abbrev "${a%%=*}" --dry-run; then dry=1; fi
            if abbrev "${a%%=*}" --force; then force=1; fi
            if [[ $a != *=* ]] && abbrev "$a" --exclude; then skip=1; fi
            ;;
          -*)
            rest=${a#-}
            while [[ -n $rest ]]; do
              case ${rest:0:1} in
                n) dry=1 ;;
                f) force=1 ;;
                e)
                  if [[ -z ${rest:1} ]]; then skip=1; fi
                  break
                  ;;
              esac
              rest=${rest:1}
            done
            ;;
        esac
      done
      if ((force && ! dry)); then deny 'clean -f deletes untracked files for good'; fi
      ;;
  esac
}

shells=' bash sh zsh dash ksh '

# Sets `at` to the index of the word that runs, past assignments, keywords
# and wrappers with their options. Code a wrapper carries in one word
# (env -S) is checked on the way.
locate() {
  local -n w=$1
  at=0
  while ((at < ${#w[@]})); do
    case ${w[at]} in
      [A-Za-z_]*=* | '!' | '{' | '}' | if | then | elif | else | do | while | until) ((at += 1)) ;;
      *)
        case ${w[at]##*/} in
          env)
            ((at += 1))
            while ((at < ${#w[@]})) && [[ ${w[at]} == -* ]]; do
              case ${w[at]} in
                -S | --split-string)
                  scan "${w[*]:at+1}"
                  ((at += 2))
                  ;;
                -u | -C | -P | --unset | --chdir) ((at += 2)) ;;
                *) ((at += 1)) ;;
              esac
            done
            ;;
          sudo | doas)
            ((at += 1))
            while ((at < ${#w[@]})) && [[ ${w[at]} == -* ]]; do
              case ${w[at]} in
                --)
                  ((at += 1))
                  break
                  ;;
                -u | -g | -h | -p | -C | -D | -R | -T | -U | --user | --group | --host | --prompt | --chdir)
                  ((at += 2))
                  ;;
                *) ((at += 1)) ;;
              esac
            done
            ;;
          command | builtin | exec | nohup | time | nice | xargs)
            ((at += 1))
            while ((at < ${#w[@]})) && [[ ${w[at]} == -* ]]; do
              case ${w[at]} in
                -n | -a | -I | -J | -L | -P | -s | -E) ((at += 2)) ;;
                *) ((at += 1)) ;;
              esac
            done
            ;;
          *) return 0 ;;
        esac
        ;;
    esac
  done
}

# Fed to a shell, a here-document or here-string is code.
feeds_shell() {
  local -a cw=("$@")
  local at
  locate cw
  ((at < ${#cw[@]})) && [[ $shells == *" ${cw[at]##*/} "* ]]
}

check_words() {
  local -a cw=("$@")
  local at i
  locate cw
  ((at < ${#cw[@]})) || return 0
  case ${cw[at]##*/} in
    git) check_git "${cw[@]:at+1}" ;;
    eval) scan "${cw[*]:at+1}" ;;
    *)
      if [[ $shells == *" ${cw[at]##*/} "* ]]; then
        for ((i = at + 1; i < ${#cw[@]}; i++)); do
          if [[ ${cw[i]} == -*c* && ${cw[i]} != --* ]]; then
            scan "${cw[i + 1]:-}"
            return 0
          fi
        done
      fi
      ;;
  esac
}

# A command line, split the way the shell splits it: quotes removed, a
# backslash-newline joined, $(...) and backticks checked as code of their
# own, and here-document bodies skipped unless a shell reads them.
scan() {
  local -a ch words=() delims=() strips=() feeds=() pending=()
  local n i=0 c word='' have=0 target='' j body line delim strip k part
  # One byte per element: ${s:i:1} copies the string, which made a long
  # heredoc quadratic, past the hook's timeout.
  mapfile -d '' -t ch < <(printf '%s' "$1" |
    LC_ALL=C awk 'BEGIN { RS = "\001" } { n = split($0, c, ""); for (i = 1; i <= n; i++) printf "%s%c", c[i], 0 }')
  n=${#ch[@]}

  finish_word() {
    if ((have)); then
      case $target in
        heredoc*)
          delims+=("$word")
          strips+=("${target#heredoc}")
          feeds+=('?')
          ;;
        herestring) pending+=("$word") ;;
        discard) ;;
        *) words+=("$word") ;;
      esac
      target=''
    fi
    word='' have=0
  }

  end_command() {
    finish_word
    local fed=0 p
    if ((${#words[@]})) && feeds_shell "${words[@]}"; then fed=1; fi
    for ((k = 0; k < ${#feeds[@]}; k++)); do
      if [[ ${feeds[k]} == '?' ]]; then feeds[k]=$fed; fi
    done
    if ((fed)); then
      for p in "${pending[@]}"; do scan "$p"; done
    fi
    if ((${#words[@]})); then check_words "${words[@]}"; fi
    words=() pending=()
  }

  # Sets part to what a $( opened just before $1 holds, and j past its ).
  # Built a byte at a time: bash walks an array from the start to slice it.
  closing() {
    local d=1
    j=$1 part=''
    while ((j < n)); do
      case ${ch[j]} in
        '(') d=$((d + 1)) ;;
        ')') d=$((d - 1)) ;;
        \\)
          part+=${ch[j]}
          j=$((j + 1))
          ;;
      esac
      if ((d == 0)); then break; fi
      part+=${ch[j]:-}
      j=$((j + 1))
    done
    j=$((j + 1))
  }

  # Sets part to everything from $2 up to the next $1, and j to that $1.
  upto() {
    j=$2 part=''
    while ((j < n)) && [[ ${ch[j]} != "$1" ]]; do
      part+=${ch[j]}
      j=$((j + 1))
    done
  }

  while ((i < n)); do
    c=${ch[i]}
    case $c in
      \\)
        if [[ ${ch[i + 1]:-} == $'\n' ]]; then
          ((i += 2))
          continue
        fi
        word+=${ch[i + 1]:-} have=1
        ((i += 2))
        ;;
      "'")
        upto "'" $((i + 1))
        word+=$part have=1
        i=$((j + 1))
        ;;
      '"')
        ((i += 1))
        have=1
        while ((i < n)) && [[ ${ch[i]} != '"' ]]; do
          case ${ch[i]} in
            \\)
              word+=${ch[i + 1]:-}
              ((i += 2))
              ;;
            '$')
              if [[ ${ch[i + 1]:-} == '(' ]]; then
                closing $((i + 2))
                scan "$part"
                i=$j
              else
                word+='$'
                ((i += 1))
              fi
              ;;
            '`')
              upto '`' $((i + 1))
              scan "$part"
              i=$((j + 1))
              ;;
            *)
              word+=${ch[i]}
              ((i += 1))
              ;;
          esac
        done
        ((i += 1))
        ;;
      '$')
        if [[ ${ch[i + 1]:-} == '(' ]]; then
          closing $((i + 2))
          scan "$part"
          i=$j
          have=1
        elif [[ ${ch[i + 1]:-} == "'" ]]; then
          j=$((i + 2))
          while ((j < n)) && [[ ${ch[j]} != "'" ]]; do
            if [[ ${ch[j]} == \\ ]]; then
              word+=${ch[j]}
              j=$((j + 1))
            fi
            word+=${ch[j]:-}
            j=$((j + 1))
          done
          have=1
          i=$((j + 1))
        else
          word+='$' have=1
          ((i += 1))
        fi
        ;;
      '`')
        upto '`' $((i + 1))
        scan "$part"
        i=$((j + 1))
        have=1
        ;;
      ' ' | $'\t')
        finish_word
        ((i += 1))
        ;;
      $'\n')
        end_command
        ((i += 1))
        for ((k = 0; k < ${#delims[@]}; k++)); do
          body=''
          while ((i < n)); do
            upto $'\n' "$i"
            line=$part
            i=$((j + 1))
            delim=${delims[k]}
            strip=${strips[k]}
            if [[ $strip == - ]]; then line=${line#"${line%%[!$'\t']*}"}; fi
            [[ $line == "$delim" ]] && break
            body+=$line$'\n'
          done
          if [[ ${feeds[k]} == 1 ]]; then scan "$body"; fi
        done
        delims=() strips=() feeds=()
        ;;
      ';' | '&' | '|' | '(' | ')')
        end_command
        ((i += 1))
        ;;
      '<' | '>')
        if [[ $word =~ ^[0-9]+$ ]]; then word='' have=0; fi
        finish_word
        part=${ch[i]}${ch[i + 1]:-}${ch[i + 2]:-}
        if [[ $part == '<<<' ]]; then
          target=herestring
          ((i += 3))
        elif [[ $part == '<<-' ]]; then
          target=heredoc-
          ((i += 3))
        elif [[ $part == '<<'* ]]; then
          target=heredoc
          ((i += 2))
        else
          target=discard
          ((i += 1))
          case ${ch[i]:-} in
            '>' | '&' | '|') ((i += 1)) ;;
          esac
        fi
        while ((i < n)) && [[ ${ch[i]} == [' '$'\t'] ]]; do ((i += 1)); done
        ;;
      *)
        word+=$c have=1
        ((i += 1))
        ;;
    esac
  done
  end_command
}

scan "$cmd"

exit 0
