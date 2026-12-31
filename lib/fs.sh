# shellcheck shell=bash

DOT_N_LINKED=0
DOT_N_RELINKED=0
DOT_N_BACKED_UP=0
DOT_N_UNCHANGED=0

fs_backup_dir() {
  local dir="$DOT_STATE/backups/$DOT_RUN_ID"
  [[ $DOT_DRY_RUN == 1 ]] || mkdir -p "$dir"
  printf '%s\n' "$dir"
}

fs_backup_used() {
  ((DOT_N_BACKED_UP)) || [[ -d "$DOT_STATE/backups/$DOT_RUN_ID" ]]
}

fs_pairs() {
  local dir=$1 home="$1/home" src rel
  [[ -d $home ]] || return 0
  while IFS= read -r -d '' src; do
    rel=${src#"$home"/}
    printf '%s\t%s\n' "$src" "$HOME/$rel"
  done < <(find "$home" -type f ! -name '.DS_Store' ! -name '._*' \
    ! -name $'*\t*' ! -name $'*\n*' -print0 | sort -z)
}

# A parent linked into the checkout (a stow-style directory link) would turn
# every write at dst into a write to the repo's own file.
fs_in_repo() {
  local dir=${1%/*} real root
  while [[ -n $dir && ! -d $dir ]]; do dir=${dir%/*}; done
  [[ -n $dir ]] || return 1
  real=$(cd -P "$dir" 2>/dev/null && pwd) || return 1
  root=$(cd -P "$DOT_ROOT" 2>/dev/null && pwd) || return 1
  [[ $real == "$root" || $real == "$root"/* ]]
}

# Dangling is tested before target equality: a link to a file the repo deleted
# is not ok.
fs_classify() {
  local src=$1 dst=$2
  if fs_in_repo "$dst"; then
    printf 'in-repo\n'
  elif [[ -L $dst ]]; then
    if [[ ! -e $dst ]]; then
      printf 'broken\n'
    elif [[ $(readlink "$dst") == "$src" ]]; then
      printf 'ok\n'
    else
      printf 'wrong-target\n'
    fi
  elif [[ -e $dst ]]; then
    printf 'clobbered\n'
  else
    printf 'missing\n'
  fi
}

fs_link() {
  local src=$1 dst=$2 rel=${2#"$HOME"/} short=${2/#"$HOME"/\~} state backup what err

  state=$(fs_classify "$src" "$dst")

  if [[ $state == ok ]]; then
    DOT_N_UNCHANGED=$((DOT_N_UNCHANGED + 1))
    return 0
  fi
  if [[ $state == in-repo ]]; then
    fail 'inside the repo' "$short -- a parent directory links into the checkout"
    return 0
  fi

  case $state in
    missing) info link "$short" ;;
    wrong-target | broken) info relink "$short" ;;
    clobbered)
      if [[ -d $dst ]]; then what='directory'; else what='file'; fi
      info backup "$short  (real $what in the way)"
      ;;
  esac
  if [[ $state == clobbered ]]; then
    backup="$(fs_backup_dir)/$rel"
    if [[ -e $backup || -L $backup ]]; then
      fail 'not moved' "$short -- ${backup/#"$HOME"/\~} already holds an earlier copy"
      return 0
    fi
  fi
  # Each write is tested: the driver runs hooks with errexit off, so a failed
  # one would otherwise fall through to the next and count as a change.
  # A second apply can make the same link in between, which is no failure.
  [[ $DOT_DRY_RUN == 1 ]] || err=$({
    case $state in
      clobbered) mkdir -p "${backup%/*}" && mv "$dst" "$backup" ;;
      wrong-target | broken) rm -f "$dst" ;;
    esac && mkdir -p "${dst%/*}" && ln -s "$src" "$dst"
  } 2>&1) || [[ $(fs_classify "$src" "$dst") == ok ]] || {
    if [[ -n $err ]]; then printf '%s\n' "$err"; fi
    fail 'not linked' "$short -- the write failed"
    return 0
  }

  case $state in
    missing) DOT_N_LINKED=$((DOT_N_LINKED + 1)) ;;
    wrong-target | broken) DOT_N_RELINKED=$((DOT_N_RELINKED + 1)) ;;
    clobbered) DOT_N_BACKED_UP=$((DOT_N_BACKED_UP + 1)) ;;
  esac
}

fs_link_tree() {
  local src dst n=0 before=$DOT_N_UNCHANGED
  while IFS=$'\t' read -r src dst; do
    fs_link "$src" "$dst"
    n=$((n + 1))
  done < <(fs_pairs "$1")

  if ((n > 0 && DOT_N_UNCHANGED - before == n)); then
    ok files "$(ui_count "$n" link)"
  fi
}

# With a source, only a link to that source is ours to take.
fs_unlink() {
  local dst=$1 src=${2:-} short=${1/#"$HOME"/\~}
  [[ -L $dst ]] || return 0
  if [[ -n $src && $(readlink "$dst") != "$src" ]]; then return 0; fi
  info unlink "$short"
  [[ $DOT_DRY_RUN == 1 ]] || rm -f "$dst" || fail 'not unlinked' "$short -- the removal failed"
  return 0
}

fs_discard() {
  local dst=$1 short=${1/#"$HOME"/\~}
  [[ -f $dst ]] || return 0
  info remove "$short"
  [[ $DOT_DRY_RUN == 1 ]] || rm -f "$dst" || fail 'not removed' "$short -- the removal failed"
  return 0
}

fs_check_tree() {
  local src dst short state drift=0
  while IFS=$'\t' read -r src dst; do
    state=$(fs_classify "$src" "$dst")
    short=${dst/#"$HOME"/\~}
    case $state in
      ok) ;;
      in-repo) warn 'inside the repo' "$short" ;;
      missing) warn 'not linked' "$short" ;;
      wrong-target) warn 'wrong target' "$short" ;;
      clobbered)
        if [[ -d $dst ]]; then
          warn 'real directory' "$short"
        else
          warn 'real file' "$short"
        fi
        ;;
      broken) warn 'broken link' "$short" ;;
    esac
    [[ $state == ok ]] || drift=1
  done < <(fs_pairs "$1")
  return $drift
}

fs_report() {
  if fs_backup_used; then
    say backups "${DOT_STATE/#$HOME/\~}/backups/$DOT_RUN_ID"
    dim 'Files that were in the way. Nothing else has a copy of them.'
  fi
}

fs_repo_links() {
  local -A roots=() seen=()
  local dir src dst link target depth
  local -a scan

  while IFS= read -r dir; do
    while IFS=$'\t' read -r src dst; do
      dst=${dst%/*}
      while [[ $dst == "$HOME"/* ]]; do
        roots[$dst]=1
        dst=${dst%/*}
      done
      roots[$HOME]=1
    done < <(fs_pairs "$dir")
  done < <(
    modules_all_dirs
    printf '%s\n' "$DOT_ROOT/core"
  )

  ((${#roots[@]})) || return 0

  mapfile -t scan < <(printf '%s\n' "${!roots[@]}" | sort)

  for dir in "${scan[@]}"; do
    [[ -d $dir ]] || continue
    # Depth 2 reaches a directory no longer declared. The children of these three
    # are every app's, and under ~/Library some are behind a privacy prompt.
    case $dir in
      "$HOME" | "$HOME/Library" | "$HOME/Library/Application Support") depth=1 ;;
      *) depth=2 ;;
    esac
    while IFS= read -r -d '' link; do
      target=$(readlink "$link") || continue
      [[ $target == "$DOT_ROOT"/* ]] || continue
      [[ -z ${seen[$link]:-} ]] || continue
      seen[$link]=1
      printf '%s\n' "$link"
    done < <(find -H "$dir" -maxdepth "$depth" -type l -print0 2>/dev/null)
  done
}

# The module column goes last: tab is IFS whitespace, and `read` skips a
# leading empty field.
fs_orphans() {
  # Two maps: with two modules shipping one path, a disabled one would otherwise
  # overwrite the enabled one's claim.
  local -A claimed=() owner=()
  local dir src dst link

  while IFS= read -r dir; do
    while IFS=$'\t' read -r src dst; do
      claimed[$dst]=1
    done < <(fs_pairs "$dir")
  done < <(
    modules_enabled_dirs
    printf '%s\n' "$DOT_ROOT/core"
  )

  while IFS= read -r dir; do
    while IFS=$'\t' read -r src dst; do
      owner[$dst]=${dir##*/}
    done < <(fs_pairs "$dir")
  done < <(modules_all_dirs)

  while IFS= read -r link; do
    [[ -n ${claimed[$link]:-} ]] ||
      printf '%s\t%s\n' "$link" "${owner[$link]:-}"
  done < <(fs_repo_links)
}
