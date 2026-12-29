#!/usr/bin/env bash
set -euo pipefail
source "${DOT_ROOT:?}/lib/dot.sh"

# `xcode-select -p` alone answers from a stored preference, so it keeps printing
# the old path after a macOS upgrade has removed the directory.
xcode_select=${DOT_XCODE_SELECT:-/usr/bin/xcode-select}
if ! clt=$("$xcode_select" -p 2>/dev/null) || [[ -z $clt ]]; then
  fail xcode 'Command Line Tools missing -- run: xcode-select --install'
elif [[ ! -x $clt/usr/bin/git ]]; then
  fail xcode "developer directory is broken: $clt -- run: xcode-select --install"
else
  ok xcode "${clt/#$HOME/\~}"
fi

if brew_load; then
  ok homebrew "$(brew --prefix)"
else
  fail homebrew 'not found'
fi

shim="$HOME/.local/bin/dot"
short=${shim/#$HOME/\~}
if [[ ! -f $shim ]]; then
  fail dot "not installed at $short -- run: dot apply"
elif [[ ! -x $shim ]]; then
  fail dot "not executable: $short -- run: dot apply"
elif grep -qF "DOT_ROOT=\"$DOT_ROOT\"" "$shim" 2>/dev/null; then
  ok dot 'installed'
else
  fail dot "points at a different checkout: $short"
fi

case ":$PATH:" in
  *":$HOME/.local/bin:"*) ok PATH 'includes ~/.local/bin' ;;
  *)
    if [[ -L $HOME/.zshenv ]]; then
      dim PATH 'arrives with your next shell (~/.local/bin)'
    else
      warn PATH 'missing ~/.local/bin -- enable the zsh module, or add it'
    fi
    ;;
esac

backups="$DOT_STATE/backups"
if [[ -d $backups ]]; then
  if ! runs=$(find "$backups" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | wc -l | tr -d ' '); then
    warn backups "could not read ${backups/#$HOME/\~} -- check: ls -ld ${backups/#$HOME/\~}"
  elif ((runs > 0)); then
    if kb=$(du -sk "$backups" 2>/dev/null | cut -f1) && [[ $kb =~ ^[0-9]+$ ]]; then
      size=$(ui_megabytes $((kb * 1024)))
    else
      size='size unknown'
    fi
    dim backups "$(ui_count "$runs" run), $size in ${backups/#$HOME/\~}"
  fi
fi

if cfg_exists; then
  # Through a file, not `$(...)`: cfg_parse_problems sets DOT_CFG_UNCHECKED, and
  # a subshell would drop it.
  problems=$(mktemp "${TMPDIR:-/tmp}/dot-cfg.XXXXXX")
  cfg_parse_problems >"$problems"

  if ! cfg_readable; then
    warn config 'could not be read -- dasel is not installed; run: dot apply'
  elif [[ ! -s $problems ]]; then
    ok config "${DOT_CONFIG/#$HOME/\~}"
  else
    while IFS= read -r problem; do
      fail config "$problem"
    done <"$problems"
  fi
  rm -f "$problems"
  if cfg_unchecked; then
    warn config "${DOT_TAPLO_BIN:-taplo} could not check it -- only the fallback heuristics ran"
  fi
else
  fail config 'missing -- run: dot config --init'
fi

repo=${DOT_ROOT/#$HOME/\~}
# status would refresh .git/index otherwise, and doctor never writes.
git() { command git --no-optional-locks "$@"; }

if ! git -C "$DOT_ROOT" rev-parse --git-dir >/dev/null 2>&1; then
  dim repo "$repo -- not a git checkout, so dot apply --pull cannot update it"
else
  ok repo "$repo"
  if ! changed=$(git -C "$DOT_ROOT" status --porcelain 2>/dev/null); then
    warn git "could not read the working tree -- run: git -C $repo status"
  elif [[ -n $changed ]]; then
    dim git 'uncommitted changes in the repo'
  else
    ok git 'clean'
  fi

  # Reads the local remote ref only, so it is as fresh as the last fetch.
  if ! upstream=$(git -C "$DOT_ROOT" rev-parse --abbrev-ref '@{u}' 2>/dev/null); then
    dim git 'no upstream branch'
  elif ! counts=$(git -C "$DOT_ROOT" rev-list --left-right --count 'HEAD...@{u}' 2>/dev/null) ||
    [[ ! $counts =~ ^[0-9]+[[:space:]]+[0-9]+$ ]]; then
    warn git "could not compare with $upstream -- run: git -C $repo status"
  else
    read -r ahead behind <<<"$counts"
    if ((ahead > 0 && behind > 0)); then
      warn git "diverged from $upstream, $ahead ahead and $behind behind -- resolve it by hand"
    elif ((behind > 0)); then
      warn git "$(ui_count "$behind" commit) behind $upstream, as of the last fetch -- run: dot apply --pull"
    elif ((ahead > 0)); then
      dim git "$(ui_count "$ahead" commit) ahead of $upstream"
    else
      ok git "level with $upstream, as of the last fetch"
    fi
  fi
fi
