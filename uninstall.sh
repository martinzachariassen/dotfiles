#!/usr/bin/env bash
if ((BASH_VERSINFO[0] < 5)); then
  if [[ -x /opt/homebrew/bin/bash ]]; then
    exec /opt/homebrew/bin/bash "$0" "$@"
  fi
  echo "uninstall.sh needs bash 5 or newer; this is $BASH_VERSION." >&2
  echo "  If an earlier run already removed Homebrew, only this folder is left to delete." >&2
  exit 1
fi

set -euo pipefail

# An inherited one could name another checkout, and this script deletes it.
unset DOT_ROOT

# An app a run opened passes its hook's variables on to every terminal it starts:
# output would come out as raw records, and a new run overwrite an old one's log.
if [[ -n ${DOT_UI_RECORDS:-} ]]; then
  unset DOT_UI_RECORDS DOT_UI_INDENT DOT_RUN_ID DOT_MODULE DOT_MODULE_DIR
fi

# shellcheck source=lib/dot.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/dot.sh"

__DOT_EXIT_WARN=0

BREW_UNINSTALL='https://raw.githubusercontent.com/Homebrew/install/HEAD/uninstall.sh'

DOT_PURGE=0
while (($#)); do
  case $1 in
    --dry-run) DOT_DRY_RUN=1 ;;
    --purge) DOT_PURGE=1 ;;
    *) die "unknown option '$1'" next 'bash uninstall.sh [--dry-run] [--purge]' ;;
  esac
  shift
done
export DOT_DRY_RUN DOT_PURGE
again='bash uninstall.sh'
here=$(printf %q "$DOT_ROOT")
if ((DOT_PURGE)); then again+=' --purge'; fi

[[ $(uname -s) == Darwin ]] || die 'This is macOS only.'
(($(id -u) != 0)) || die 'Do not run this as root.'

have_brew=0
caskroom='' prefix=''
if brew_load; then
  have_brew=1
  prefix=$(brew --prefix 2>/dev/null) || prefix=''
  [[ -n $prefix ]] || die 'brew would not say where it is installed; nothing was changed' try 'brew --prefix'
  caskroom=$(brew --caskroom 2>/dev/null) || caskroom=''
fi

# The app this shell runs in. 1: not an app on this Mac (ssh). 2: cannot tell,
# as under tmux, whose server belongs to no window.
host_app() {
  local pid=$$ line parent comm
  while ((pid > 1)); do
    line=$("${DOT_PS_BIN:-/bin/ps}" -o ppid=,comm= -p "$pid" 2>/dev/null) || return 2
    read -r parent comm <<<"$line"
    [[ $parent =~ ^[0-9]+$ ]] || return 2
    case $comm in
      # The first .app: an editor's terminal runs in a helper app inside it.
      */*.app/*)
        printf '%s.app\n' "${comm%%.app/*}"
        return 0
        ;;
      sshd* | */sshd*) return 1 ;;
    esac
    pid=$parent
  done
  return 2
}

cask_owning() {
  local app=$1 link
  for link in "$caskroom"/*/*/*.app; do
    if [[ -L $link && $(readlink "$link") == "$app" ]]; then
      link=${link#"$caskroom"/}
      printf '%s\n' "${link%%/*}"
      return 0
    fi
  done
  return 1
}

check_terminal() {
  local app cask rc=0
  ((have_brew)) || return 0
  app=$(host_app) || rc=$?
  if ((rc == 1)); then return 0; fi
  if ((rc == 2)) || [[ -z $caskroom ]]; then
    if [[ $DOT_DRY_RUN == 1 ]]; then
      warn terminal 'could not tell which app this is running in -- use Terminal, which stays'
    fi
    return 0
  fi
  cask=$(cask_owning "$app") || return 0
  if [[ $DOT_DRY_RUN == 1 ]]; then
    warn terminal "this runs in $cask, which would be removed -- do the real run from Terminal"
  else
    die "This runs in $cask, which it would remove; nothing was changed" \
      next "open Terminal, then: cd $here && $again"
  fi
}

check_checkout() {
  local shim="$HOME/.local/bin/dot" other
  [[ -f $shim ]] || return 0
  other=$(sed -n 's/^export DOT_ROOT="\(.*\)"$/\1/p' "$shim" 2>/dev/null) || return 0
  if [[ -z $other || $other == "$DOT_ROOT" ]]; then return 0; fi
  # Moved, or reached through a link: ours is the only copy, but every link
  # still names the other path, and nothing here would recognise them.
  if [[ ! -f $other/uninstall.sh || $other -ef $DOT_ROOT ]]; then
    if [[ $DOT_DRY_RUN == 1 ]]; then
      warn checkout "the links on this Mac still say $other -- run bin/dot apply before the real run"
    else
      die "The links on this Mac still say $other; nothing was changed" \
        next "cd $here && bin/dot apply && $again"
    fi
    return 0
  fi
  if [[ $DOT_DRY_RUN == 1 ]]; then
    warn checkout "this Mac was set up from $other -- the real run must start there"
  else
    die 'This Mac was set up from another checkout; nothing was changed' \
      next "cd $(printf %q "$other") && $again"
  fi
}

# Without it brew stops on the first app whose recent-documents list it may not
# read, with that app deleted and still on its list.
check_disk_access() {
  local dir="$HOME/Library/Application Support/com.apple.sharedfilelist"
  ((DOT_PURGE)) && [[ -n $caskroom && -d $dir ]] || return 0
  compgen -G "$caskroom/*" >/dev/null || return 0
  if ls "$dir" >/dev/null 2>&1; then return 0; fi
  if [[ $DOT_DRY_RUN == 1 ]]; then
    warn 'disk access' 'this terminal may not read what the apps keep -- the real run needs Full Disk Access'
  else
    die "This terminal has no Full Disk Access, which --purge needs; nothing was changed" \
      allow 'it in System Settings > Privacy & Security > Full Disk Access' \
      next "quit the terminal and open it again, then: cd $here && $again"
  fi
}

check_terminal
check_checkout
check_disk_access

apps_dir=${DOT_APPS_DIR:-/Applications}
developer_dir=${DOT_DEVELOPER_DIR:-/Library/Developer}
homebrew_dir=${DOT_HOMEBREW_DIR:-/opt/homebrew}

# What the tools here leave in $HOME, and nothing that a Mac without them has.
leftovers=(
  .claude
  .colima
  .docker
  Library/Caches/colima
  .local/share/mise
  .local/state/mise
  Library/Caches/mise
  .npm
  .bun
  .gradle
  .m2
  .cache/uv
  go/pkg
  Library/Caches/go-build
  Library/Caches/golangci-lint
  Library/Caches/pip
  .config/gh
  .config/gcloud
  .ssh/claude_github
  .ssh/claude_github.pub
  .local/state/zsh
  .local/share/zoxide
  .cache/gh
  .cache/starship
  .local/state/gh
  .local/state/cmux
  .vscode-shared
  .sts4
  'Library/Application Support/JetBrains/IntelliJServer'
  Library/Caches/JetBrains/IntelliJServer
  .ipython
  'Library/Application Support/vitest'
  .copilot
  .homebrew
  'Library/Group Containers/group.2BUA8C4S2C.com.1password'
)

other_colima() {
  local file
  for file in "$HOME"/.colima/*/colima.yaml; do
    if [[ -f $file && $file != */default/colima.yaml ]]; then return 0; fi
  done
  return 1
}

# Reached through a link, it is a folder the owner keeps somewhere else.
linked_away() {
  local path=$1 parent home
  [[ ! -L $path ]] || return 0
  parent=$(cd -P "${path%/*}" 2>/dev/null && pwd) || return 0
  home=$(cd -P "$HOME" && pwd)
  path=${path%/*}
  [[ $parent != "$home${path#"$HOME"}" ]]
}

# Read before anything goes, so the preview and the real run see the same disk.
gone=() put_back=() last=() xcodes=()
claude_key=0
if ((DOT_PURGE)); then
  if [[ -f $HOME/.ssh/claude_github ]]; then claude_key=1; fi
  for path in "${leftovers[@]}"; do
    if [[ -e $HOME/$path || -L $HOME/$path ]]; then gone+=("$HOME/$path"); fi
  done
  for path in "$apps_dir"/Xcode*.app; do
    if [[ -d $path ]]; then xcodes+=("$path"); fi
  done
  if ((${#xcodes[@]})); then
    last=("${xcodes[@]}")
    for path in CoreSimulator CoreDevice DeviceKit PrivateFrameworks; do last+=("$developer_dir/$path"); done
    last+=("$HOME/Library/Developer" "$HOME/Library/Caches/com.apple.dt.Xcode" "$HOME/Library/Logs/CoreSimulator"
      "$HOME/Library/Preferences/com.apple.dt.Xcode.plist" "$HOME/Library/Preferences/com.apple.iphonesimulator.plist")
  fi
  last+=("$developer_dir/CommandLineTools")
  for path in "${!last[@]}"; do
    if [[ ! -e ${last[path]} ]]; then unset 'last[path]'; fi
  done
  last=(${last[@]+"${last[@]}"})

  # The oldest copy is the one from before the first apply.
  declare -A seen=()
  while IFS= read -r -d '' path; do
    rel=${path#"$DOT_STATE/backups/"}
    rel=${rel#*/}
    if [[ -n ${seen[$rel]:-} ]]; then continue; fi
    seen[$rel]=1
    if [[ -L $HOME/$rel && $(readlink "$HOME/$rel") == "$DOT_ROOT/"* || ! -e $HOME/$rel && ! -L $HOME/$rel ]] ||
      { [[ $rel == .local/bin/dot ]] && grep -qF "DOT_ROOT=\"$DOT_ROOT\"" "$HOME/$rel" 2>/dev/null; }; then
      put_back+=("$path"$'\t'"$HOME/$rel")
    fi
  done < <(find -H "$DOT_STATE/backups" -mindepth 2 \( -type f -o -type l \) -print0 2>/dev/null | sort -z)
fi

if [[ $DOT_DRY_RUN != 1 ]]; then
  [[ -t 0 ]] ||
    die 'Refusing to run unattended' next "$again --dry-run"
  __run_lock

  preview=(--dry-run)
  if ((DOT_PURGE)); then preview+=(--purge); fi
  "$BASH" "$0" "${preview[@]}" || die 'The preview failed; nothing was changed.'

  heading 'Confirm' 'there is no undo'
  say 'Everything listed above will be removed.'
  say 'Save your work and quit your open apps first. Homebrew asks most of them'
  say 'to quit, and removes them even if they stay open.'
  if [[ -n $caskroom && -d $caskroom/1password ]]; then
    say 'Have your 1Password Secret Key somewhere other than this Mac.'
  fi
  printf '\n  Type %sremove%s to continue: ' "$__C_BOLD" "$__C_RESET"
  read -r answer || answer=''
  [[ $answer == remove ]] || die 'Nothing was changed.'
  trap __run_interrupted INT TERM
fi

# Fetched before anything goes, so a network failure changes nothing.
if [[ $DOT_DRY_RUN != 1 ]] && ((have_brew)); then
  __DOT_UNINSTALLER=$(mktemp -t dotfiles-brew-uninstall)
  ui_watch downloading "Homebrew's uninstaller"
  if ! "${DOT_CURL_BIN:-curl}" -fsSL "$BREW_UNINSTALL" -o "$__DOT_UNINSTALLER" || [[ ! -s $__DOT_UNINSTALLER ]]; then
    die "Could not download Homebrew's uninstaller; nothing was changed." \
      next "check the network, then: $again"
  fi
  ui_unwatch
fi

# Asked for here, or a no would only come once the apps are gone.
if [[ $DOT_DRY_RUN != 1 ]] && ((have_brew || ${#last[@]})); then
  say 'Homebrew and Xcode need an administrator password to go.'
  sudo -v || die 'No administrator access; nothing was changed.' next "$again"
fi

# Asked before the config goes, for the closing list.
defaults_changed=0
if cfg_exists && grep -qx macos-defaults < <(modules_enabled 2>/dev/null); then defaults_changed=1; fi

heading 'Modules' 'every one, enabled or not'
while IFS= read -r name; do
  [[ -f "$(modules_dir "$name")/remove.sh" ]] || continue
  step '' '' "$name" "$(module_desc "$name")"
  ui_nest
  module_remove "$name" </dev/null
  ui_unnest
done < <(modules_all)

colima_data() {
  [[ -d $HOME/.colima/default || -d $HOME/.colima/_lima/_disks/colima ]]
}

mise_data=${MISE_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mise}
mise_runtimes() {
  [[ -n $(find "$mise_data/installs" -mindepth 2 -maxdepth 2 -type d -print -quit 2>/dev/null) ]]
}

# LABEL WHAT DIR COMMAND...
purge_with() {
  local label=$1 what=$2 full=$3 dir=${3/#$HOME/\~}
  shift 3
  if ! command -v "$1" >/dev/null 2>&1; then
    if [[ $full == "$HOME/.colima" || $full == "$HOME/.local/share/mise" ]]; then
      say "$label" "$1 is not installed -- $dir goes below"
      return 0
    fi
    warn 'left alone' "$dir -- $1 is not installed to delete it with"
    return 0
  fi
  info "$label" "$what"
  [[ $DOT_DRY_RUN != 1 ]] || return 0
  ui_watch deleting "$what"
  # From $HOME: mise reads the config of the directory it is in.
  if (cd "$HOME" && "$@") </dev/null >/dev/null 2>&1; then
    ui_unwatch
  else
    fail "$label" "could not delete $what -- try: $*"
  fi
}

# The hooks take the links as proof they ran, so a failed one needs them there
# on the next try. A dry run goes on: its reader needs the whole list.
stop_before_links() {
  if ((DOT_FAILURES > 0)) && [[ $DOT_DRY_RUN != 1 ]]; then
    die "$(ui_count "$DOT_FAILURES" problem) above -- stopping before the links, so the next run can finish" \
      next "$again"
  fi
}
stop_before_links

if ((DOT_PURGE)); then
  heading 'Data' '--purge'
  if colima_data; then
    purge_with colima 'the VM, with every image and volume' "$HOME/.colima" colima delete --data --force
  else
    say colima 'no VM'
  fi
  if mise_runtimes; then
    purge_with mise "every language runtime, other projects' too" "$mise_data" mise uninstall --all --yes
  else
    say mise 'no runtimes'
  fi
fi

hook_failures=$DOT_FAILURES
stop_before_links

heading 'Links'
mapfile -t links < <(fs_repo_links)
if ((${#links[@]})); then
  for link in "${links[@]}"; do
    fs_unlink "$link"
  done
  dim 'a folder this leaves empty goes too'
else
  say links 'none found'
fi

# FILE...: the folders above each, up to $HOME. rmdir takes only an empty one.
prune_above() {
  local dir
  [[ $DOT_DRY_RUN != 1 ]] || return 0
  for dir in "$@"; do
    dir=${dir%/*}
    while [[ $dir == "$HOME"/* ]] && { [[ ! -d $dir ]] || rmdir "$dir" 2>/dev/null; }; do dir=${dir%/*}; done
  done
}
prune_above ${links[@]+"${links[@]}"} "$HOME/.docker/cli-plugins/x" "$HOME/.config/git/x"

heading 'Applications'

# Without shellenv a bare `brew` lists no casks, and the run would then destroy
# Homebrew with every cask's .app stranded in /Applications.
if ((have_brew == 0)) && [[ -d /opt/homebrew || -d /usr/local/Homebrew ]]; then
  fail homebrew 'looks installed but could not be loaded -- refusing to guess what it owns'
fi

# Both read before the casks go, or the real run would count other packages than
# its preview did.
foreign='' foreign_rc=0 n_formulae=''
if ((have_brew)); then
  ui_watch counting packages
  foreign=$(brew_unmanaged) || foreign_rc=$?
  if n_formulae=$(HOMEBREW_NO_AUTO_UPDATE=1 brew list --formula 2>/dev/null); then
    n_formulae=$(grep -c . <<<"$n_formulae" || true)
  else
    n_formulae=''
  fi
  ui_unwatch
fi

# KIND NOUN: what goes although no Brewfile here put it on this Mac.
warn_foreign() {
  local -a names
  mapfile -t names < <(sed -n "s/^$1 //p" <<<"$foreign")
  ((${#names[@]})) || return 0
  if ((${#names[@]} == 1)); then
    warn "1 $2 is named by no Brewfile here -- it goes too"
  else
    warn "${#names[@]} $2s are named by no Brewfile here -- they go too"
  fi
  ui_list "$2" "${names[@]}"
}

# What of a cask's zap list is on this disk. 1: brew or jq did not answer.
zap_paths() {
  local json=$1 cask=$2 list pattern path
  list=$("${DOT_JQ_BIN:-jq}" -r --arg cask "$cask" '
    .casks[] | select(.token == $cask) | .artifacts[] | .zap? // empty
    | .[] | (.trash?, .delete?) | select(.) | if type == "array" then .[] else . end' <<<"$json" 2>/dev/null) ||
    return 1
  while IFS= read -r pattern; do
    [[ -n $pattern ]] || continue
    while IFS= read -r path; do
      if [[ ! -L $path || $(readlink "$path") != "$DOT_ROOT/"* ]]; then
        printf '%s\n' "${path/#$HOME/\~}"
      fi
    done < <(compgen -G "${pattern/#\~/$HOME}" || true)
  done <<<"$list"
}

zapped=()
show_zap() {
  local json cask paths path
  dim 'and their data, to the Trash or deleted, whatever is there:'
  if ! json=$(HOMEBREW_NO_AUTO_UPDATE=1 brew info --json=v2 --cask --installed 2>/dev/null) ||
    ! "${DOT_JQ_BIN:-jq}" -e '.casks | length > 0' <<<"$json" >/dev/null 2>&1; then
    warn data 'brew could not list it -- expect settings, sign-ins and documents the apps keep to go'
    return 0
  fi
  for cask in "$@"; do
    if ! paths=$(zap_paths "$json" "$cask"); then
      warn data "$cask -- could not be listed"
    elif [[ -n $paths ]]; then
      while IFS= read -r path; do
        say "$cask" "$path"
        zapped+=("${path/#\~/$HOME}")
      done <<<"$paths"
    fi
  done
}

remove_applications() {
  local cask listed n=0
  local -a casks=() zap=() failed=()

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
  warn_foreign Cask cask
  if ((DOT_PURGE)); then
    zap=(--zap)
    show_zap "${casks[@]}"
  else
    dim 'their settings and data stay; --purge takes those too'
  fi
  [[ $DOT_DRY_RUN != 1 ]] || return 0
  # One brew each: brew gives up on every cask after the one it exits on.
  ui_watch removing "$(ui_count "${#casks[@]}" cask)"
  for cask in "${casks[@]}"; do
    ui_at "$n" "${#casks[@]}" count "$cask"
    n=$((n + 1))
    if ! HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_AUTOREMOVE=1 \
      brew uninstall --cask "${zap[@]}" --force "$cask" 2>&1 | ui_quote; then
      failed+=("$cask")
    fi
  done
  ui_unwatch
  ((${#failed[@]})) || return 0
  if ! listed=$(brew list --cask 2>/dev/null); then
    fail casks 'brew reported an error, and could not say what is left'
    return 0
  fi
  for cask in "${failed[@]}"; do
    if grep -qxF "$cask" <<<"$listed"; then
      fail casks "could not remove $cask -- brew says why above"
    else
      warn casks "brew reported an error, but $cask is gone"
    fi
  done
}

if ((have_brew)); then
  remove_applications
else
  say casks 'Homebrew is not installed; nothing to remove'
fi

# gh keeps its token in the keychain, where deleting its folder leaves it.
sign_out_gh() {
  local logins host user
  if ! command -v gh >/dev/null 2>&1; then
    warn 'GitHub CLI' 'is not installed to sign out with -- its token stays in the keychain'
    return 0
  fi
  info 'sign out' 'the GitHub CLI, from every account'
  [[ $DOT_DRY_RUN != 1 ]] || return 0
  if ! logins=$(env -u GH_TOKEN -u GITHUB_TOKEN gh auth status --json hosts --jq '.hosts[][] | "\(.host) \(.login)"' 2>/dev/null); then
    fail 'GitHub CLI' 'could not say who is signed in -- try: gh auth logout'
    return 1
  fi
  while read -r host user; do
    [[ -n $user ]] || continue
    if env -u GH_TOKEN -u GITHUB_TOKEN gh auth logout --hostname "$host" --user "$user" </dev/null >/dev/null 2>&1; then continue; fi
    if env -u GH_TOKEN -u GITHUB_TOKEN gh auth logout --no-revoke --hostname "$host" --user "$user" </dev/null >/dev/null 2>&1; then
      warn 'GitHub CLI' "$user is signed out here, but $host may still accept the token"
    else
      fail 'GitHub CLI' "could not sign $user out of $host -- try: gh auth logout"
      return 1
    fi
  done <<<"$logins"
}

take_leftover() {
  local path=$1 short=${1/#$HOME/\~}
  if linked_away "$path"; then
    warn 'left alone' "$short -- a link somewhere else, not this repo's doing"
    return 0
  fi
  if [[ $path == "$HOME/.colima" ]] && other_colima; then
    warn 'left alone' "$short -- it holds a VM of another colima profile"
    return 0
  fi
  if [[ $path == "$HOME/.config/gh" && -f $path/hosts.yml ]] && ! sign_out_gh; then return 0; fi
  info remove "$short"
  [[ $DOT_DRY_RUN != 1 ]] || return 0
  # Go writes its module cache read-only.
  rm -rf "$path" 2>/dev/null || { chmod -R u+w "$path" 2>/dev/null && rm -rf "$path" 2>/dev/null; } ||
    fail 'not removed' "$short -- the removal failed"
}

if ((DOT_PURGE)); then
  heading 'Leftovers' '--purge'
  if ((${#gone[@]})); then
    for path in "${gone[@]}"; do take_leftover "$path"; done
  else
    say leftovers 'none found'
  fi
fi

# Zap can fail to move a file to the Trash and still exit 0.
stuck=()
for path in ${zapped[@]+"${zapped[@]}"} ${gone[@]+"${gone[@]}"}; do
  if [[ $path != "$prefix"/* ]] && [[ -e $path || -L $path ]]; then stuck+=("$path"); fi
done

stop_before_brew() {
  local rerun="cd $here && $again"
  ((DOT_FAILURES > hook_failures)) || return 0
  if [[ $DOT_DRY_RUN == 1 ]]; then rerun+=' --dry-run'; fi
  die "$(ui_count "$DOT_FAILURES" problem) above -- stopping before Homebrew and the repo" \
    next "fix what is marked, then: $rerun"
}
stop_before_brew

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
for pair in ${put_back[@]+"${put_back[@]}"}; do
  copy=${pair%%$'\t'*} path=${pair#*$'\t'}
  info 'put back' "${path/#$HOME/\~}"
  [[ $DOT_DRY_RUN != 1 ]] || continue
  # Another program can have made one since.
  if [[ -e $path || -L $path ]]; then
    warn 'left alone' "${path/#$HOME/\~} -- something is there again"
  elif ! { mkdir -p "${path%/*}" && cp -pP "$copy" "$path"; }; then
    fail 'not put back' "${path/#$HOME/\~} -- the copy failed"
  fi
done
if [[ -n $(find -H "$DOT_STATE/backups" -mindepth 1 -print -quit 2>/dev/null) ]]; then
  warn 'kept' "${DOT_STATE/#$HOME/\~}/backups"
  dim 'Your own files, moved aside by an earlier apply. Nothing else has a copy.'
  dim 'Delete them yourself once you have looked.'
else
  say backups 'none to keep'
  if [[ -L $DOT_STATE || -L $DOT_STATE/backups || -L $DOT_STATE/logs ]]; then
    warn 'left alone' "${DOT_STATE/#$HOME/\~} -- a link somewhere else, not this repo's doing"
  elif [[ -d $DOT_STATE ]]; then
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

prune_above "$shim" "$DOT_CONFIG" "$DOT_STATE" ${links[@]+"${links[@]}"} ${gone[@]+"${gone[@]}"}

heading 'Homebrew and the repo'
stop_before_brew

ignored_files() {
  git -C "$1" --no-optional-locks status --porcelain --ignored 2>/dev/null |
    sed -n 's/^!! //p' | grep -vE '(^|/)\.DS_Store$|^\.claude/worktrees/$' || true
}

# What goes with the checkout that exists nowhere else.
repo_losses() {
  local changed unpushed stashes trees tree inside others=0
  local -a ignored
  if ! git -C "$DOT_ROOT" rev-parse --git-dir >/dev/null 2>&1; then
    if [[ -e $DOT_ROOT/.git ]]; then warn 'unsaved work' 'could not be checked -- git would not read the checkout'; fi
    return 0
  fi
  if ! changed=$(git -C "$DOT_ROOT" --no-optional-locks status --porcelain 2>/dev/null); then
    warn uncommitted 'could not be checked -- git status failed'
  elif [[ -n $changed ]]; then
    warn uncommitted "$(ui_count "$(grep -c '' <<<"$changed")" file) changed in the checkout -- they go with it"
  fi
  mapfile -t ignored < <(ignored_files "$DOT_ROOT")
  if ((${#ignored[@]})); then
    warn ignored 'by git, so on no remote -- they go with it'
    ui_list files "${ignored[@]}"
  fi
  if ! unpushed=$(git -C "$DOT_ROOT" rev-list --count --branches HEAD --not --remotes 2>/dev/null); then
    warn unpushed 'could not be checked -- git rev-list failed'
  elif ((unpushed > 0)); then
    warn unpushed "$(ui_count "$unpushed" commit) on no remote, on any branch -- they go with it"
  fi
  if ! stashes=$(git -C "$DOT_ROOT" stash list 2>/dev/null); then
    warn stashed 'could not be checked -- git stash failed'
  elif [[ -n $stashes ]]; then
    warn stashed "$(ui_count "$(grep -c '' <<<"$stashes")" change) set aside with git stash -- they go with it"
  fi
  if ! trees=$(git -C "$DOT_ROOT" worktree list --porcelain 2>/dev/null); then
    warn worktrees 'could not be checked -- git worktree failed'
    return 0
  fi
  while IFS= read -r tree; do
    if [[ ! -d $tree || $tree -ef $DOT_ROOT ]]; then continue; fi
    others=$((others + 1))
    # One inside the checkout is deleted with it, and git status there skips it.
    [[ $tree == "$DOT_ROOT"/* ]] || continue
    if ! inside=$(git -C "$tree" --no-optional-locks status --porcelain 2>/dev/null); then
      warn uncommitted "could not be checked in ${tree#"$DOT_ROOT"/} -- git status failed"
    elif [[ -n $inside ]]; then
      warn uncommitted "$(ui_count "$(grep -c '' <<<"$inside")" file) changed in ${tree#"$DOT_ROOT"/} -- they go with it"
    fi
    mapfile -t ignored < <(ignored_files "$tree")
    if ((${#ignored[@]})); then
      warn ignored "by git in ${tree#"$DOT_ROOT"/}, so on no remote -- they go with it"
      ui_list files "${ignored[@]}"
    fi
  done < <(sed -n 's/^worktree //p' <<<"$trees")
  if ((others)); then
    warn worktrees "$(ui_count "$others" 'other folder') using this checkout's git history -- git stops working there"
  fi
}

# `== 0`, not `!`: shfmt 3.13 and 3.14 format `(( ! x ))` in opposite ways.
if ((have_brew == 0)); then
  dim 'Homebrew is not installed; nothing to uninstall.'
else
  if [[ -n $n_formulae ]]; then
    info "uninstall Homebrew and all $n_formulae formulae it manages"
  else
    info 'uninstall Homebrew and every package it manages'
  fi
  if ((foreign_rc == 2)); then
    warn packages 'could not check for ones you installed yourself -- they go too'
  fi
  warn_foreign Formula formula
fi
repo_losses
if ((${#xcodes[@]})); then info remove 'every iOS, watchOS, tvOS and visionOS simulator'; fi
for path in ${last[@]+"${last[@]}"}; do info remove "${path/#$HOME/\~}"; done
if ((DOT_PURGE && have_brew)) && [[ $prefix == "$homebrew_dir" ]]; then info remove "$prefix"; fi
info 'remove' "$DOT_ROOT"

if [[ $DOT_DRY_RUN == 1 ]]; then
  heading 'Dry run'
  dim 'Nothing was changed.'
  if ((DOT_FAILURES > 0)); then
    die "$(ui_count "$DOT_FAILURES" problem) above -- the real run will not start until that is fixed" \
      next "$again --dry-run"
  fi
  exit 0
fi

# LABEL PATH, for each thing on this disk that no step above takes.
still_here() {
  local path
  if [[ -n $(find -H "$DOT_STATE/backups" -mindepth 1 -print -quit 2>/dev/null) ]]; then
    printf '%s\n' "your own files, moved aside by an apply: $DOT_STATE/backups"
  fi
  if ((DOT_PURGE == 0)); then
    printf '%s\n' "the apps' settings and data: in ~/Library, and folders such as ~/.claude"
  fi
  if mise_runtimes; then printf '%s\n' "language runtimes: $mise_data"; fi
  if ((claude_key)); then
    printf '%s\n' "Claude's public key on GitHub, twice: delete it at https://github.com/settings/keys"
  elif [[ -f $HOME/.ssh/claude_github ]]; then
    printf '%s\n' "Claude's SSH key, which GitHub still accepts: $HOME/.ssh/claude_github"
  fi
  if ((DOT_PURGE)); then
    for path in ${stuck[@]+"${stuck[@]}"}; do
      printf '%s\n' "was kept, or an open app made it again: $path"
    done
  else
    if colima_data; then printf '%s\n' "the colima VM, with its images and volumes: $HOME/.colima"; fi
    if [[ -f $HOME/.config/gh/hosts.yml ]]; then printf '%s\n' "the GitHub sign-in: $HOME/.config/gh"; fi
    if [[ -d $HOME/.config/gcloud ]]; then printf '%s\n' "the Google Cloud sign-in: $HOME/.config/gcloud"; fi
    for path in "$apps_dir"/Xcode*.app; do
      if [[ -d $path ]]; then printf '%s\n' "Xcode, and its simulators: $path"; fi
    done
    printf '%s\n' 'Xcode Command Line Tools, on purpose'
  fi
  if ((defaults_changed)); then printf '%s\n' 'macOS settings, as dot apply set them'; fi
}

# The last steps remove Homebrew, which owns this bash, and the repo, which
# holds this file, so they run from a throwaway script under /bin/bash.
handoff=$(mktemp -t dotfiles-uninstall)
{
  printf '#!/bin/bash\nset -u\n'
  printf '%s=%q\n' root "$DOT_ROOT" here "$here" prefix "$prefix" uninstaller "$__DOT_UNINSTALLER" again "$again" \
    purge "$DOT_PURGE" homebrew_dir "$homebrew_dir" developer_dir "$developer_dir" xcode "${xcodes[0]:-}" xcrun "${DOT_XCRUN_BIN:-/usr/bin/xcrun}"
  printf 'last=('
  if ((${#last[@]})); then printf ' %q' "${last[@]}"; fi
  printf ' )\n'
  cat <<'EOF'
trap 'rm -f "$uninstaller" "$0"' EXIT
trap 'echo; echo "Interrupted; $root is still there. What Homebrew removed stays removed." >&2; exit 1' INT TERM
cd "$HOME" || exit 1
EOF
  if ((have_brew || ${#last[@]})); then
    cat <<'EOF'
# Asked again: the first answer runs out during a long removal, and Homebrew's
# script needs it only after the packages are gone.
if ! sudo -v; then
  echo "No administrator access, so Homebrew and $root were kept." >&2
  echo "  Try again: cd $here && $again" >&2
  exit 1
fi
EOF
  fi
  if ((have_brew)); then
    cat <<'EOF'
echo
echo "==> Uninstalling Homebrew"
# NONINTERACTIVE=1 implies --force: you already typed 'remove' once.
if ! NONINTERACTIVE=1 /bin/bash "$uninstaller" --path="$prefix"; then
  echo "Homebrew's uninstaller failed, so $root was kept." >&2
  echo "  Read its output above, then remove the checkout yourself." >&2
  exit 1
fi
EOF
  fi
  if ((DOT_PURGE)); then
    cat <<'EOF'
admin=1
if { [ "$prefix" = "$homebrew_dir" ] && [ -e "$prefix" ]; } || [ "${#last[@]}" -gt 0 ]; then
  # Homebrew's script ends with `sudo -k`, so the access asked for above is gone.
  if ! sudo -n -v 2>/dev/null; then
    echo
    echo "==> Not finished yet: your password is needed once more"
    echo "    Homebrew's uninstaller ended the administrator access. Still to go:"
    if [ "$prefix" = "$homebrew_dir" ] && [ -e "$prefix" ]; then echo "    $prefix"; fi
    if [ "${#last[@]}" -gt 0 ]; then printf '    %s\n' "${last[@]}"; fi
    if ! sudo -v; then
      admin=0
      echo "No administrator access, so those stay. Going on with the rest." >&2
    fi
  fi
fi
if [ "$admin" = 1 ] && [ "$prefix" = "$homebrew_dir" ] && [ -e "$prefix" ]; then sudo rm -rf "$prefix"; fi
simulators() {
  DEVELOPER_DIR="$xcode/Contents/Developer" "$xcrun" simctl runtime "$@"
}
kept=''
if [ "$admin" = 1 ] && [ -n "$xcode" ]; then
  echo
  echo "==> Removing the simulators"
  simulators delete all
  tries=0
  # simctl answers before the images are gone, and only Xcode can delete them.
  while true; do
    if ! list=$(simulators list 2>&1); then kept=1; break; fi
    printf '%s\n' "$list" | grep -qE ' [0-9A-F]{8}-[0-9A-F-]{27} ' || break
    tries=$((tries + 1))
    if [ "$tries" -ge 60 ]; then kept=1; break; fi
    if [ "$tries" = 1 ]; then echo "    waiting for macOS to delete them, five minutes at most"; fi
    sudo -n -v 2>/dev/null
    sleep 5
  done
fi
if [ "$admin" = 1 ] && [ "${#last[@]}" -gt 0 ]; then
  echo
  echo "==> Removing Apple's developer tools"
  for path in "${last[@]}"; do
    if [ -n "$kept" ]; then
      case $path in *.app | "$developer_dir/CoreSimulator" | "$HOME/Library/Developer") continue ;; esac
    fi
    echo "    $path"
    sudo rm -rf "$path"
  done
  if [ -z "$kept" ]; then sudo xcode-select --reset; fi
fi
EOF
  fi
  cat <<'EOF'
echo
echo "==> Removing $root"
trap 'echo; echo "Interrupted; delete what is left of $root yourself." >&2; exit 1' INT TERM
if ! rm -rf "$root"; then
  echo "Could not remove all of $root; delete what is left of it yourself." >&2
  exit 1
fi
if [ "$purge" = 1 ]; then rmdir -p "${root%/*}" 2>/dev/null; fi
incomplete=0 listed=''
left() {
  if [ -z "$listed" ]; then
    echo
    echo "==> Still on this Mac:"
    listed=1
  fi
  echo "    $1"
}
if [ -n "$prefix" ] && [ -e "$prefix" ]; then
  left "what Homebrew's uninstaller left: $prefix"
  if [ "$purge" = 1 ] && [ "$prefix" = "$homebrew_dir" ]; then incomplete=1; fi
fi
EOF
  if ((DOT_PURGE)); then
    cat <<'EOF'
if [ -n "$kept" ]; then
  incomplete=1
  left "simulators that would not go, so Xcode was kept to delete them with"
fi
if [ "${#last[@]}" -gt 0 ]; then
  for path in "${last[@]}"; do
    if [ -e "$path" ]; then
      incomplete=1
      left "could not be removed: $path"
    fi
  done
fi
EOF
  fi
  while IFS= read -r line; do printf 'left %q\n' "$line"; done < <(still_here)
  cat <<'EOF'
echo
if [ "$incomplete" = 1 ]; then
  echo "==> Finished, but not everything could be removed: see the list above." >&2
  exit 1
fi
echo "==> Done. The uninstall is complete."
echo "    Close this window and open a new one."
EOF
} >"$handoff"

exec /bin/bash "$handoff"
