#!/usr/bin/env bash
if ((BASH_VERSINFO[0] < 5)); then
  if [[ -x /opt/homebrew/bin/bash ]]; then
    exec /opt/homebrew/bin/bash "$0" "$@"
  fi
  echo "uninstall.sh needs bash 5 or newer; this is $BASH_VERSION." >&2
  exit 1
fi

set -euo pipefail

# An inherited one could name another checkout, and this script deletes it.
unset DOT_ROOT

# shellcheck source=lib/dot.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/dot.sh"

__DOT_EXIT_WARN=0

BREW_UNINSTALL='https://raw.githubusercontent.com/Homebrew/install/HEAD/uninstall.sh'

while (($#)); do
  case $1 in
    --dry-run) DOT_DRY_RUN=1 ;;
    *) die "unknown option '$1'" next 'bash uninstall.sh [--dry-run]' ;;
  esac
  shift
done
export DOT_DRY_RUN

[[ $(uname -s) == Darwin ]] || die 'This is macOS only.'
(($(id -u) != 0)) || die 'Do not run this as root.'

if [[ $DOT_DRY_RUN != 1 ]]; then
  [[ -t 0 ]] ||
    die 'Refusing to run unattended' next 'bash uninstall.sh --dry-run'

  "$BASH" "$0" --dry-run || die 'The preview failed; nothing was changed.'

  heading 'Confirm' 'there is no undo'
  say 'Everything listed above will be removed.'
  printf '\n  Type %sremove%s to continue: ' "$__C_BOLD" "$__C_RESET"
  read -r answer || answer=''
  [[ $answer == remove ]] || die 'Nothing was changed.'
fi

# Fetched before anything goes, so a network failure changes nothing.
uninstaller=''
if [[ $DOT_DRY_RUN != 1 ]] && brew_load; then
  uninstaller=$(mktemp -t dotfiles-brew-uninstall)
  ui_watch downloading "Homebrew's uninstaller"
  if ! "${DOT_CURL_BIN:-curl}" -fsSL "$BREW_UNINSTALL" -o "$uninstaller" || [[ ! -s $uninstaller ]]; then
    rm -f "$uninstaller"
    die "Could not download Homebrew's uninstaller; nothing was changed." \
      next 'check the network, then: bash uninstall.sh'
  fi
  ui_unwatch
fi

heading 'Modules' 'every one, enabled or not'
while IFS= read -r name; do
  [[ -f "$(modules_dir "$name")/remove.sh" ]] || continue
  step '' '' "$name" "$(module_desc "$name")"
  ui_nest
  module_remove "$name"
  ui_unnest
done < <(modules_all)

heading 'Links'
mapfile -t links < <(fs_repo_links)
if ((${#links[@]})); then
  for link in "${links[@]}"; do
    fs_unlink "$link"
  done
else
  say links 'none found'
fi

heading 'CLI'
shim="$HOME/.local/bin/dot"
if [[ -f $shim ]]; then
  if grep -qF "DOT_ROOT=\"$DOT_ROOT\"" "$shim" 2>/dev/null; then
    fs_discard "$shim"
  else
    warn 'left alone' "points at a different checkout: ${shim/#$HOME/\~}"
  fi
else
  say dot 'not installed'
fi

heading 'Config'
if [[ -f $DOT_CONFIG ]]; then
  fs_discard "$DOT_CONFIG"
  [[ $DOT_DRY_RUN == 1 ]] || rmdir "$(dirname "$DOT_CONFIG")" 2>/dev/null || true
else
  say config 'none found'
fi

heading 'Logs'
if [[ -n $(find "$DOT_STATE/logs" -mindepth 1 -maxdepth 1 -type f -name '*.log' -print -quit 2>/dev/null) ]]; then
  while IFS= read -r logfile; do
    fs_discard "$logfile"
  done < <(find "$DOT_STATE/logs" -mindepth 1 -maxdepth 1 -type f -name '*.log' | sort)
  if [[ $DOT_DRY_RUN != 1 && -z $(find "$DOT_STATE/logs" -mindepth 1 -print -quit) ]]; then
    rmdir "$DOT_STATE/logs"
  fi
else
  say logs 'none found'
fi

# True when the state directory holds anything but an empty backups/ and the
# transcripts the Logs step removes.
state_foreign() {
  local entry
  while IFS= read -r entry; do
    case $entry in
      "$DOT_STATE/backups" | "$DOT_STATE/logs") continue ;;
    esac
    if [[ $(dirname "$entry") == "$DOT_STATE/logs" && $entry == *.log && -f $entry && ! -L $entry ]]; then
      continue
    fi
    return 0
  done < <(find "$DOT_STATE" -mindepth 1)
  return 1
}

heading 'Backups'
if [[ -n $(find "$DOT_STATE/backups" -mindepth 1 -print -quit 2>/dev/null) ]]; then
  warn 'kept' "${DOT_STATE/#$HOME/\~}/backups"
  dim 'Your own files, moved aside by an earlier apply. Nothing else has a copy.'
  dim 'Delete them yourself once you have looked.'
else
  say backups 'none to keep'
  if [[ -d $DOT_STATE ]]; then
    if state_foreign; then
      warn 'left alone' "${DOT_STATE/#$HOME/\~} holds files this repo did not create"
    else
      info 'remove' "${DOT_STATE/#$HOME/\~}"
      if [[ $DOT_DRY_RUN != 1 ]]; then
        for dir in "$DOT_STATE/logs" "$DOT_STATE/backups" "$DOT_STATE"; do
          if [[ -d $dir ]]; then
            rmdir "$dir" 2>/dev/null || fail 'not removed' "${dir/#$HOME/\~} -- it is not empty"
          fi
        done
      fi
    fi
  fi
fi

heading 'Applications'

have_brew=0
# Without shellenv a bare `brew` lists no casks, and the run would then destroy
# Homebrew with every cask's .app stranded in /Applications.
if brew_load; then
  have_brew=1
elif [[ -d /opt/homebrew || -d /usr/local/Homebrew ]]; then
  fail homebrew 'looks installed but could not be loaded -- refusing to guess what it owns'
fi

cask_progress() {
  if [[ $1 == '==> Uninstalling Cask '* ]]; then
    ui_at "$cask_gone" "${#casks[@]}" count "${1#==> Uninstalling Cask }"
    cask_gone=$((cask_gone + 1))
  fi
  return 1
}

remove_applications() {
  local cask listed
  local -a casks=()

  info services 'stop --all'
  if [[ $DOT_DRY_RUN != 1 ]]; then
    ui_watch stopping services
    brew services stop --all >/dev/null 2>&1 || true
    ui_unwatch
  fi

  if ! listed=$(brew list --cask 2>/dev/null); then
    fail casks 'brew could not list them -- nothing was removed'
    return 0
  fi
  if [[ -n $listed ]]; then mapfile -t casks <<<"$listed"; fi
  if ((${#casks[@]} == 0)); then
    say casks 'none installed'
    return 0
  fi
  for cask in "${casks[@]}"; do
    info 'uninstall' "$cask"
  done
  dim '--zap as well: application support, preferences and caches go too'
  [[ $DOT_DRY_RUN != 1 ]] || return 0
  cask_gone=0
  ui_watch removing "$(ui_count "${#casks[@]}" cask)"
  if brew uninstall --cask --zap --force "${casks[@]}" 2>&1 | ui_quote cask_progress; then
    ui_unwatch
  else
    ui_unwatch
    while IFS= read -r cask; do
      fail casks "could not remove $cask -- remove it by hand, then re-run"
    done < <(brew list --cask 2>/dev/null)
  fi
}

if ((have_brew)); then
  remove_applications
else
  say casks 'Homebrew is not installed; nothing to remove'
fi

brew_headcount() {
  local installed repo bundle rc=0
  command -v brew >/dev/null 2>&1 || return 1

  installed=$(mktemp) repo=$(mktemp) bundle=$(mktemp)

  {
    HOMEBREW_NO_AUTO_UPDATE=1 brew list --formula --full-name 2>/dev/null | sort -u >"$installed" &&
      { cat "$DOT_ROOT"/core/Brewfile "$DOT_ROOT"/modules/*/Brewfile 2>/dev/null >"$bundle" || true; } &&
      HOMEBREW_NO_AUTO_UPDATE=1 brew bundle list --file "$bundle" 2>/dev/null | sort -u >"$repo"
  } || rc=1

  if ((rc == 0)); then
    printf '%s %s\n' \
      "$(wc -l <"$installed" | tr -d ' ')" \
      "$(comm -23 "$installed" "$repo" | wc -l | tr -d ' ')"
  fi

  rm -f "$installed" "$repo" "$bundle"
  return $rc
}

heading 'Homebrew and the repo'

if ((DOT_FAILURES > 0)); then
  die "$(ui_count "$DOT_FAILURES" problem) above -- stopping before Homebrew and the repo"
fi

# What goes with the checkout that exists nowhere else.
repo_losses() {
  local changed unpushed
  git -C "$DOT_ROOT" rev-parse --git-dir >/dev/null 2>&1 || return 0
  if ! changed=$(git -C "$DOT_ROOT" status --porcelain 2>/dev/null); then
    warn uncommitted 'could not be checked -- git status failed'
  elif [[ -n $changed ]]; then
    warn uncommitted "$(ui_count "$(grep -c '' <<<"$changed")" file) changed in the checkout -- they go with it"
  fi
  if ! unpushed=$(git -C "$DOT_ROOT" rev-list --count HEAD --not --remotes 2>/dev/null); then
    warn unpushed 'could not be checked -- git rev-list failed'
  elif ((unpushed > 0)); then
    warn unpushed "$(ui_count "$unpushed" commit) on no remote -- they go with it"
  fi
}

# `== 0`, not `!`: shfmt 3.13 and 3.14 format `(( ! x ))` in opposite ways.
if ((have_brew == 0)); then
  dim 'Homebrew is not installed; nothing to uninstall.'
elif ui_watch counting packages && read -r n_all n_foreign < <(brew_headcount); then
  ui_unwatch
  info "uninstall Homebrew and all $n_all formulae it manages"
  if ((n_foreign == 1)); then
    warn '1 of those is named by no Brewfile here -- it goes too'
  elif ((n_foreign > 1)); then
    warn "$n_foreign of those are named by no Brewfile here -- they go too"
  fi
else
  ui_unwatch
  info 'uninstall Homebrew and every package it manages'
fi
repo_losses
info 'remove' "$DOT_ROOT"

if [[ $DOT_DRY_RUN == 1 ]]; then
  heading 'Dry run'
  dim 'Nothing was changed.'
  exit 0
fi

# The last steps remove Homebrew, which owns this bash, and the repo, which
# holds this file, so they run from a throwaway script under /bin/bash.
handoff=$(mktemp -t dotfiles-uninstall)
cat >"$handoff" <<EOF
#!/bin/bash
set -u
EOF

if ((have_brew)); then
  cat >>"$handoff" <<EOF
echo
echo "==> Uninstalling Homebrew (it will ask for your password)"
# NONINTERACTIVE=1 implies --force: you already typed 'remove' once.
if ! NONINTERACTIVE=1 /bin/bash "$uninstaller"; then
  echo "Homebrew's uninstaller failed, so $DOT_ROOT was kept." >&2
  echo "  Read its output above, then remove the checkout yourself." >&2
  rm -f "$uninstaller" "\$0"
  exit 1
fi
rm -f "$uninstaller"
EOF
fi

cat >>"$handoff" <<EOF
echo
echo "==> Removing $DOT_ROOT"
rm -rf "$DOT_ROOT"
echo
echo "==> Done."
echo "    Xcode Command Line Tools were left installed, on purpose."
echo "    Open a new terminal: this one still has the old PATH."
rm -f "\$0"
EOF

exec /bin/bash "$handoff"
