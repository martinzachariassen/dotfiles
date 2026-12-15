# shellcheck shell=bash

DOT_PROFILES="$DOT_ROOT/profiles.toml"

__wizard_cancel() {
  say 'Cancelled -- no config was written.'
  exit 0
}

__wizard_fzf_opts() {
  printf '%s\n' \
    --reverse --height=70% --border=rounded --info=inline \
    --pointer="$__G_STEP" --marker="$__G_OK" \
    --color='border:dim,header:italic,marker:green,pointer:blue'
}

wizard_preview() {
  local name=$1 dir file n
  dir=$(modules_dir "$name")

  say "$(module_desc "$name")"
  printf '\n'

  if [[ -f $dir/Brewfile ]]; then
    n=$(grep -cE '^[[:space:]]*(brew|cask|tap|mas) ' "$dir/Brewfile" || true)
    say packages "$(ui_count "$n" package)"
  fi

  n=0
  while IFS=$'\t' read -r _ file; do
    n=$((n + 1))
  done < <(fs_pairs "$dir")
  if ((n > 0)); then
    say links "$(ui_count "$n" file) into your home directory:"
    ui_nest
    while IFS=$'\t' read -r _ file; do
      say "${file/#$HOME/\~}"
    done < <(fs_pairs "$dir")
    ui_unnest
  fi

  local hooks=''
  for file in apply.sh doctor.sh remove.sh; do
    if [[ -f $dir/$file ]]; then hooks+=", ${file%.sh}"; fi
  done
  if [[ -n $hooks ]]; then say hooks "${hooks:2}"; fi
}

wizard_pick_modules() {
  local preset=$1 name mark i=0 preselect=''
  local -a names opts
  mapfile -t names < <(modules_all)
  mapfile -t opts < <(__wizard_fzf_opts)

  for name in "${names[@]}"; do
    i=$((i + 1))
    # `*` is cosmetic to fzf; pos(N)+toggle is what selects the preset rows.
    grep -qxF -- "$name" <<<"$preset" && preselect+="pos($i)+toggle+"
  done

  local rows='' row
  for name in "${names[@]}"; do
    mark=' '
    grep -qxF -- "$name" <<<"$preset" && mark='*'
    printf -v row '%s\t%s %-20s %s\n' "$name" "$mark" "$name" "$(module_desc "$name")"
    rows+=$row
  done

  # The whole list before fzf starts: `load` fires while a streamed list is still
  # arriving, and pos(N) on a row that is not there toggles nothing.
  printf '%s' "$rows" |
    fzf "${opts[@]}" --multi --prompt='Modules > ' \
      --delimiter=$'\t' --with-nth=2 \
      --border-label=' Step 2 of 4 -- what goes on this machine ' \
      --bind "load:${preselect}first" \
      --preview "$BASH -c 'source \"$DOT_ROOT/lib/dot.sh\"; wizard_preview {1}'" \
      --preview-window='right,50%,border-left' \
      --header='TAB to toggle, Enter to confirm, Esc to abort. * = in the profile.' |
    cut -f1 || true
}

__wizard_totals() {
  local modules=$1 name files=0 packages=0 n
  while IFS= read -r name; do
    [[ -n $name ]] || continue
    n=$(fs_pairs "$(modules_dir "$name")" | wc -l | tr -d ' ')
    files=$((files + n))
    if [[ -f $(modules_dir "$name")/Brewfile ]]; then
      n=$(grep -cE '^[[:space:]]*(brew|cask|tap|mas) ' "$(modules_dir "$name")/Brewfile" || true)
      packages=$((packages + n))
    fi
  done <<<"$modules"
  printf '%s\t%s\n' "$packages" "$files"
}

__wizard_fetch() {
  local out code
  out=$("${DOT_CURL_BIN:-curl}" -s --max-time 5 -H 'Accept: application/vnd.github+json' \
    -w '\n%{http_code}' "$1" 2>/dev/null) || return 2
  code=${out##*$'\n'}
  case $code in
    200) printf '%s\n' "${out%$'\n'*}" ;;
    404) return 1 ;;
    *) return 2 ;;
  esac
}

__wizard_str() {
  local v=$1
  [[ $v == null ]] && v='""'
  [[ $v == '"'*'"' ]] || return 1
  v=${v:1:${#v}-2}
  v=${v//\\\\/$'\x01'}
  v=${v//\\\"/\"}
  v=${v//\\\//\/}
  v=$(sed -E 's/\\(u[0-9a-fA-F]{4}|[bfnrt])/ /g' <<<"$v" | tr -s ' ')
  v=${v//$'\x01'/\\}
  v=${v#"${v%%[! ]*}"}
  v=${v%"${v##*[! ]}"}
  printf '%s\n' "$v"
}

__wizard_json() {
  local raw
  raw=$(dasel -i json -o json "$2" <<<"$1" 2>/dev/null) || return 1
  case $raw in
    '"'* | null) __wizard_str "$raw" ;;
    *) printf '%s\n' "$raw" ;;
  esac
}

__wizard_json_list() {
  local raw line
  raw=$(dasel -i json -o json "$2" <<<"$1" 2>/dev/null) || return 1
  while IFS= read -r line; do
    line=${line#"${line%%[! ]*}"}
    line=${line%,}
    case $line in
      '[' | ']' | '[]') ;;
      *) __wizard_str "$line" || return 1 ;;
    esac
  done <<<"$raw"
}

__wizard_login_ok() {
  [[ $1 =~ ^[A-Za-z0-9-]{1,39}$ ]]
}

wizard_github() {
  local login=$1 user keys id name list titles key status=0
  local -a opts
  __wizard_login_ok "$login" || return 1

  user=$(__wizard_fetch "https://api.github.com/users/$login") || return $?
  id=$(__wizard_json "$user" 'id') || return 2
  login=$(__wizard_json "$user" 'login') || return 2
  if [[ ! $id =~ ^[0-9]+$ ]] || ! __wizard_login_ok "$login"; then return 2; fi
  name=$(__wizard_json "$user" 'name') || return 2

  keys=$(__wizard_fetch "https://api.github.com/users/$login/ssh_signing_keys") || status=$?
  ((status == 0)) || return 2
  list=$(__wizard_json_list "$keys" 'map(key)') || return 2
  titles=$(__wizard_json_list "$keys" 'map(title)') || titles=$list
  keys=$(paste <(printf '%s\n' "$titles") <(printf '%s\n' "$list") | grep $'\t.' || true)
  if (($(grep -c . <<<"$keys") > 1)); then
    mapfile -t opts < <(__wizard_fzf_opts)
    keys=$(printf '%s\n' "$keys" |
      fzf "${opts[@]}" --delimiter=$'\t' --with-nth=1 --prompt='Signing key > ' \
        --header='Several signing keys on GitHub. Pick the one this Mac signs with. Esc = none.' || true)
  fi
  key=${keys#*$'\t'}

  printf '%s\t%s\t%s\n' "${name:-$login}" "$id+$login@users.noreply.github.com" "$key"
}

__wizard_identity() {
  local login found
  __WIZARD_NAME='' __WIZARD_EMAIL='' __WIZARD_KEY=''
  while :; do
    say 'GitHub username (blank = no identity):'
    read -r login || __wizard_cancel
    login=${login//[[:space:]]/}
    login=${login#@}
    [[ -z $login ]] && return 0
    if ! __wizard_login_ok "$login"; then
      say "'$login' is not a GitHub username. Try again."
    elif found=$(wizard_github "$login"); then
      IFS=$'\t' read -r __WIZARD_NAME __WIZARD_EMAIL __WIZARD_KEY <<<"$found"
      return 0
    else
      case $? in
        1) say "No GitHub user named '$login'. Try again." ;;
        *)
          warn wizard 'no usable answer from GitHub -- identity left empty'
          dim 'fill in [user] by hand afterwards: dot config'
          return 0
          ;;
      esac
    fi
  done
}

wizard_run() {
  local profiles profile modules name email signingkey reply packages files
  local -a opts
  mapfile -t opts < <(__wizard_fzf_opts)

  heading 'Profile' 'step 1 of 4'
  say 'A profile is a starting list of modules. You edit it in the next step.'
  profiles=$(printf '%s\nnone\n' "$(toml_list "$DOT_PROFILES" 'profiles.keys()')")
  profile=$(printf '%s\n' "$profiles" | grep -v '^$' |
    fzf "${opts[@]}" --prompt='Profile > ' \
      --border-label=' Step 1 of 4 -- profile ' \
      --header='none = choose them yourself, in the config. Esc to abort.' || true)
  [[ -z $profile ]] && __wizard_cancel

  if [[ $profile == none ]]; then
    modules=''
  else
    heading 'Modules' 'step 2 of 4'
    say "Starting from the '$profile' profile. Toggle anything you want changed."
    modules=$(wizard_pick_modules "$(toml_list "$DOT_PROFILES" "profiles[\"$profile\"]")")
    [[ -z $modules ]] && __wizard_cancel
  fi

  heading 'Identity' 'step 3 of 4'
  say 'Your name, noreply email and signing key are read from your GitHub profile.'
  __wizard_identity
  name=$__WIZARD_NAME email=$__WIZARD_EMAIL signingkey=$__WIZARD_KEY

  heading 'Review' 'step 4 of 4'
  if [[ -n $modules ]]; then
    IFS=$'\t' read -r packages files < <(__wizard_totals "$modules")
    say modules "$(grep -c . <<<"$modules") chosen: $(tr '\n' ' ' <<<"$modules" | sed 's/ *$//')"
    say packages "$packages named across their Brewfiles"
    say files "$files linked into your home directory"
  else
    say modules 'none -- you add them to the config yourself'
  fi
  say identity "${name:-(unset)} <${email:-(unset)}>"
  if [[ -n $signingkey ]]; then
    say signing "${signingkey:0:36}..."
  else
    say signing 'none -- commits will not be signed'
  fi
  say config "${DOT_CONFIG/#$HOME/\~}"
  dim 'Nothing has been written yet. `dot apply` is what installs and links.'

  printf '\n'
  say 'Write this config? [Y/n]'
  # A bare read trips errexit on Ctrl-D, and falling through would read
  # end-of-input as yes.
  read -r reply || __wizard_cancel
  [[ ${reply:-y} == [Yy]* ]] || __wizard_cancel

  config_generate "$name" "$email" "$modules" "$signingkey"
  if [[ -n $modules ]]; then
    dim 'Edit it any time with `dot config`.'
  else
    dim "Add modules to ${DOT_CONFIG/#$HOME/\~}, then run: dot apply"
  fi
}
