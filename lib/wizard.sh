# shellcheck shell=bash

DOT_PROFILES="$DOT_ROOT/profiles.toml"

__wizard_cancel() {
  say 'Cancelled -- no config was written.'
  dim next "$(dot_cmd) ${__WIZARD_VERB:-config --init}"
  exit 1
}

__wizard_fzf_opts() {
  printf '%s\n' \
    --reverse --height=70% --border=rounded --info=inline \
    --pointer="$__G_STEP" --marker="$__G_OK" \
    --color='border:dim,header:italic,marker:green,pointer:blue'
}

# The user's own fzf options would change what an answer looks like. fzf's 1 is
# "no match" and 130 is Esc or Ctrl-C; anything else is fzf failing, not a no.
__wizard_fzf() {
  local status=0
  FZF_DEFAULT_OPTS='' FZF_DEFAULT_OPTS_FILE='' fzf "$@" || status=$?
  case $status in
    0 | 1 | 130) return 0 ;;
    *) return "$status" ;;
  esac
}

# What the wizard cannot run without, for both verbs that start it.
wizard_require() {
  command -v fzf >/dev/null 2>&1 ||
    die 'fzf is missing, and the wizard needs it' next 'brew install fzf'
  cfg_readable ||
    die 'dasel is missing, and the wizard needs it' next 'brew install dasel'
  [[ -t 0 ]] ||
    die 'There is no config yet, and no terminal to ask' \
      config "${DOT_CONFIG/#$HOME/\~}" next 'run this again from a terminal'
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

wizard_profile_preview() {
  local name=$1 mod
  local -a mods
  case $name in
    'pick my own')
      say 'Start from nothing, and toggle each module you want in the next step.'
      return 0
      ;;
    none)
      say 'Core only: packages every machine gets, and the dot command.'
      say 'Add modules later, one at a time, with dot add.'
      return 0
      ;;
  esac
  mapfile -t mods < <(toml_list "$DOT_PROFILES" "profiles[\"$name\"]")
  say "$(ui_count "${#mods[@]}" module) to start from. You edit the list in the next step."
  printf '\n'
  for mod in "${mods[@]}"; do
    say "$mod"
    ui_nest
    dim "$(module_desc "$mod")"
    ui_unnest
  done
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
    printf -v row '%s\t%s %s %s\n' "$name" "$mark" "$(ui_cell 20 "$name")" "$(module_desc "$name")"
    rows+=$row
  done

  # The whole list before fzf starts: `load` fires while a streamed list is still
  # arriving, and pos(N) on a row that is not there toggles nothing.
  # Redirected, not piped: under pipefail a list cut off by an early Esc would
  # read as fzf failing. And --multi with nothing selected returns the row under
  # the cursor, so Enter is refused until something is.
  __wizard_fzf "${opts[@]}" --multi --prompt='Modules > ' \
    --delimiter=$'\t' --with-nth=2 \
    --border-label=' Step 2 of 4 -- what goes on this machine ' \
    --bind "load:${preselect}first" \
    --with-shell='sh -c' \
    --bind='enter:transform:if [ "$FZF_SELECT_COUNT" -gt 0 ]; then echo accept; else echo "change-header(Nothing is selected. TAB to toggle, Esc to abort.)"; fi' \
    --bind='double-click:toggle' \
    --preview "'$BASH' -c 'source \"\$DOT_ROOT/lib/dot.sh\"; wizard_preview \"\$1\"' _ {1}" \
    --preview-window='right,50%,border-left' \
    --header=$'TAB to toggle, Enter to confirm\nEsc to abort, * = in the profile' \
    < <(printf '%s' "$rows") |
    cut -f1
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
  __wizard_trim "$(__cfg_json_str "$1")"
}

__wizard_trim() {
  local v=${1//[[:cntrl:]]/ }
  v=$(tr -s ' ' <<<"$v")
  v=${v#"${v%%[! ]*}"}
  v=${v%"${v##*[! ]}"}
  printf '%s\n' "$v"
}

__wizard_json() {
  local raw
  raw=$(dasel -i json -o json "$2" <<<"$1" 2>/dev/null) || return 1
  __wizard_str "$raw"
}

__wizard_json_list() {
  local raw line
  raw=$(dasel -i json -o json "$2" <<<"$1" 2>/dev/null) || return 1
  while IFS= read -r line; do
    __wizard_str "$line"
  done < <(__cfg_json_each "$raw")
}

__wizard_login_ok() {
  [[ $1 =~ ^[A-Za-z0-9-]{1,39}$ ]]
}

# Every key of one type starts alike, so the end is what tells two apart.
__wizard_key_short() {
  local type=${1%% *} body=${1#* }
  body=${body%% *}
  if ((${#body} > 12)); then body=...${body: -12}; fi
  printf '%s %s\n' "$type" "$body"
}

# Prints name, email, what became of the signing key, and the key. Returns 1
# for no such user, 2 for no usable answer, 3 for an organisation, 4 for a cancel.
wizard_github() {
  local login=$1 user keys id name type list titles row rows='' state=ok key=''
  local -a opts
  __wizard_login_ok "$login" || return 1

  user=$(__wizard_fetch "https://api.github.com/users/$login") || return $?
  id=$(__wizard_json "$user" 'id') || return 2
  login=$(__wizard_json "$user" 'login') || return 2
  if [[ ! $id =~ ^[0-9]+$ ]] || ! __wizard_login_ok "$login"; then return 2; fi
  name=$(__wizard_json "$user" 'name') || return 2
  type=$(__wizard_json "$user" 'type') || type=''
  [[ $type != Organization ]] || return 3

  if keys=$(__wizard_fetch "https://api.github.com/users/$login/ssh_signing_keys?per_page=100") &&
    list=$(__wizard_json_list "$keys" 'map(key)'); then
    titles=$(__wizard_json_list "$keys" 'map(title)') || titles=$list
    keys=$(paste <(printf '%s\n' "$titles") <(printf '%s\n' "$list") | grep $'\t.' || true)
    # Git takes any other type for the path of a key file, and every commit fails.
    list=$(grep $'\tssh-' <<<"$keys" || true)
    if [[ -n $keys && -z $list ]]; then state=unusable; fi
    key=${list#*$'\t'}
  else
    state=failed list=''
  fi

  if (($(grep -c . <<<"$list") > 1)); then
    mapfile -t opts < <(__wizard_fzf_opts)
    while IFS= read -r row; do
      key=${row#*$'\t'}
      rows+="${row%%$'\t'*}  $(__wizard_key_short "$key")"$'\t'"$key"$'\n'
    done <<<"$list"
    row=$(__wizard_fzf "${opts[@]}" --delimiter=$'\t' --with-nth=1 --prompt='Signing key > ' \
      --header='Several signing keys on GitHub. Pick the one this Mac signs with.' \
      <<<"${rows}none -- do not sign commits"$'\t') || return 2
    [[ -n $row ]] || return 4
    key=${row#*$'\t'}
  fi

  printf '%s\t%s\t%s\t%s\n' "${name:-$login}" "$id+$login@users.noreply.github.com" "$state" "$key"
}

# Whether GitHub lists a public key as `keys` or `ssh_signing_keys`. Returns 1
# for no, 2 for no usable answer.
wizard_github_key() {
  local login=$1 kind=$2 body=$3 keys list
  [[ -n $body ]] || return 2
  __wizard_login_ok "$login" || return 2
  keys=$(__wizard_fetch "https://api.github.com/users/$login/$kind?per_page=100") &&
    list=$(__wizard_json_list "$keys" 'map(key)') || return 2
  grep -qF -- "$body" <<<"$list" || return 1
}

__wizard_yes() {
  local status=0
  ask_yes "$@" || status=$?
  if ((status == 2)); then __wizard_cancel; fi
  return "$status"
}

# Asks until the answer is one, so a slip of the finger throws nothing away.
# 0 yes, 1 no, 2 end of input.
ask_yes() {
  local reply default=${2:-y} hint='[Y/n]'
  if [[ $default == n ]]; then hint='[y/N]'; fi
  while :; do
    # A line of output, not a read prompt, and an Enter typed while GitHub was
    # asked must not answer it.
    say "$1 $hint"
    if [[ -t 0 ]]; then
      while read -r -t 0.01 _; do :; done
    fi
    # A bare read trips errexit on Ctrl-D, and falling through would read
    # end-of-input as yes.
    read -r reply || return 2
    reply=${reply//[[:space:]]/}
    reply=${reply:-$default}
    case ${reply,,} in
      y | yes) return 0 ;;
      n | no) return 1 ;;
      *) say 'Answer y or n.' ;;
    esac
  done
}

__wizard_identity() {
  local login found state
  __WIZARD_NAME='' __WIZARD_EMAIL='' __WIZARD_KEY=''
  while :; do
    say 'GitHub username (blank = no identity):'
    read -r login || __wizard_cancel
    login=${login//[[:space:]]/}
    login=${login#@}
    if [[ -z $login ]]; then
      dim 'No identity. To add one later: dot config, fill in [user], then dot apply'
      return 0
    fi
    if ! __wizard_login_ok "$login"; then
      say "'${login//[[:cntrl:]]/}' is not a GitHub username. Try again."
      continue
    fi
    say 'Asking GitHub...'
    ui_watch asking GitHub
    status=0
    found=$(wizard_github "$login") || status=$?
    ui_unwatch
    if ((status == 0)); then
      IFS=$'\t' read -r __WIZARD_NAME __WIZARD_EMAIL state __WIZARD_KEY <<<"$found"
      say found "$__WIZARD_NAME <$__WIZARD_EMAIL>"
      if ! __wizard_yes 'Is this you?'; then
        __WIZARD_NAME='' __WIZARD_EMAIL='' __WIZARD_KEY=''
        continue
      fi
      case $state in
        failed) warn wizard 'GitHub did not list your signing keys -- commits will not be signed' ;;
        unusable) warn wizard 'none of your signing keys on GitHub is an ssh-ed25519 or ssh-rsa key -- commits will not be signed' ;;
      esac
      if [[ $state != ok ]]; then
        dim 'to sign later: dot config, set signingkey under [settings.git], then dot apply'
      elif [[ -n $__WIZARD_KEY ]]; then
        say signing "$(__wizard_key_short "$__WIZARD_KEY")"
        dim 'Signing goes through 1Password. If the key is not in it, every commit fails.'
        if ! __wizard_yes 'Is this key in 1Password, and should it sign your commits?'; then
          __WIZARD_KEY=''
        fi
      fi
      return 0
    else
      case $status in
        1) say "No GitHub user named '$login'. Try again." ;;
        3) say "'$login' is an organisation, not a person. Try again." ;;
        4) __wizard_cancel ;;
        *)
          say 'No usable answer from GitHub.'
          dim 'It refuses for up to an hour after too many lookups from one network.'
          if __wizard_yes 'Type your name and email instead?' n; then
            __wizard_by_hand
            return 0
          fi
          say 'Try again, or leave it blank for no identity.'
          ;;
      esac
    fi
  done
}

__wizard_by_hand() {
  local name email
  while :; do
    say 'Your name, as commits should show it:'
    read -r name || __wizard_cancel
    name=$(__wizard_trim "$name")
    [[ -z $name ]] || break
    say 'A name is needed. Try again.'
  done
  while :; do
    say 'Your email for commits:'
    read -r email || __wizard_cancel
    email=$(__wizard_trim "$email")
    [[ ! $email =~ ^[^@[:space:]]+@[^@[:space:]]+$ ]] || break
    say "'$email' is not an email address. Try again."
  done
  __WIZARD_NAME=$name __WIZARD_EMAIL=$email __WIZARD_KEY=''
  dim 'No signing key: commits will not be signed. To sign later: dot config, set signingkey under [settings.git], then dot apply'
}

__wizard_claude_key() {
  __WIZARD_CLAUDE_KEY=0
  grep -qxF claude-code <<<"$1" || return 0
  printf '\n'
  say 'Claude Code can have a git key of its own, so it can commit and push while the screen is locked.'
  dim 'The key has no passphrase and can write to every repo you can. Without it, 1Password has to approve.'
  if __wizard_yes 'Give Claude Code its own git key on this Mac?' n; then __WIZARD_CLAUDE_KEY=1; fi
}

wizard_claude_keygen() {
  local key="$HOME/.ssh/claude_github" ask='Add this public key to GitHub twice'
  if [[ -e $key || -e $key.pub ]]; then
    say keep "${key/#$HOME/\~} -- already there"
    ask='If GitHub does not have it yet, add this public key twice'
  else
    info write "${key/#$HOME/\~}"
    [[ $DOT_DRY_RUN != 1 ]] || return 0
    if ! { { [[ -d $HOME/.ssh ]] || mkdir -m 700 "$HOME/.ssh"; } &&
      ssh-keygen -q -t ed25519 -N '' -C "claude-code@$(hostname -s)" -f "$key"; }; then
      warn wizard 'the key for Claude Code could not be made -- dot doctor prints the command'
      return 0
    fi
  fi
  if [[ ! -f $key.pub ]]; then return 0; fi
  say "$ask: as an Authentication Key and as a Signing Key."
  say "$(<"$key.pub")"
  dim copy "pbcopy < ${key/#$HOME/\~}.pub"
  dim add 'https://github.com/settings/ssh/new'
  dim 'dot doctor says when GitHub has both.'
}

# Under `dot apply` the answer also starts the install, so the question says so.
wizard_run() {
  __WIZARD_VERB=${1:-config --init}
  local profiles profile preset modules name email signingkey packages files problem
  local -a opts chosen
  mapfile -t opts < <(__wizard_fzf_opts)

  problem=$(cfg_target_problem)
  [[ -z $problem ]] ||
    die 'The config could not be written there' \
      config "${DOT_CONFIG/#$HOME/\~}" problem "$problem"
  # toml_list reads a broken file as no profiles, which would offer only none.
  if [[ -f $DOT_PROFILES ]] && ! problem=$(dasel -i toml -o json <"$DOT_PROFILES" 2>&1 >/dev/null); then
    die 'profiles.toml did not parse' \
      problem "${problem#dasel: error: }" edit "${DOT_PROFILES/#$HOME/\~}"
  fi

  heading 'Profile' 'step 1 of 4'
  say 'A profile is a starting list of modules. You edit it in the next step.'
  profiles=$(printf '%s\npick my own\nnone\n' "$(toml_list "$DOT_PROFILES" 'profiles.keys()')")
  profile=$(__wizard_fzf "${opts[@]}" --prompt='Profile > ' \
    --border-label=' Step 1 of 4 -- profile ' \
    --header=$'pick my own = start from nothing in the next step\nnone = core only, add modules later. Esc to abort.' \
    --preview "'$BASH' -c 'source \"\$DOT_ROOT/lib/dot.sh\"; wizard_profile_preview \"\$1\"' _ {}" \
    --preview-window='right,50%,border-left,wrap' \
    < <(printf '%s\n' "$profiles" | grep -v '^$')) ||
    die 'fzf failed, so nothing was asked -- its reason is above'
  [[ -z $profile ]] && __wizard_cancel

  if [[ $profile == none ]]; then
    modules=''
  else
    heading 'Modules' 'step 2 of 4'
    if [[ $profile == 'pick my own' ]]; then
      say 'Nothing is marked yet. Toggle each module you want.'
      preset=''
    else
      say "Starting from the '$profile' profile. Toggle anything you want changed."
      preset=$(toml_list "$DOT_PROFILES" "profiles[\"$profile\"]")
    fi
    modules=$(wizard_pick_modules "$preset") ||
      die 'fzf failed, so nothing was asked -- its reason is above'
    [[ -z $modules ]] && __wizard_cancel
  fi

  heading 'Identity' 'step 3 of 4'
  say 'Your name, noreply email and signing key are read from your GitHub profile.'
  __wizard_identity
  __wizard_claude_key "$modules"
  name=$__WIZARD_NAME email=$__WIZARD_EMAIL signingkey=$__WIZARD_KEY

  heading 'Review' 'step 4 of 4'
  if [[ -n $modules ]]; then
    IFS=$'\t' read -r packages files < <(__wizard_totals "$modules")
    mapfile -t chosen <<<"$modules"
    ui_list modules "${#chosen[@]} chosen:" "${chosen[@]}"
    say packages "$packages named across their Brewfiles"
    say files "$files linked into your home directory"
  else
    say modules 'none -- you add them to the config yourself'
  fi
  if [[ -z $name && -z $email ]]; then
    say identity 'none -- set [user] later with dot config'
  else
    say identity "${name:-(unset)} <${email:-(unset)}>"
  fi
  if [[ -n $signingkey ]]; then
    say signing "$(__wizard_key_short "$signingkey")"
  else
    say signing 'none -- commits will not be signed'
  fi
  if ((__WIZARD_CLAUDE_KEY)); then say 'claude key' 'a new one for this Mac, unless it has one'; fi
  say config "${DOT_CONFIG/#$HOME/\~}"
  printf '\n'
  if [[ $__WIZARD_VERB == apply ]]; then
    dim 'Nothing has been written yet. Yes also installs the packages and links the files.'
    __wizard_yes 'Write this config and apply it now?' || __wizard_cancel
  else
    dim 'Nothing has been written yet. `dot apply` is what installs and links.'
    __wizard_yes 'Write this config?' || __wizard_cancel
  fi

  config_generate "$name" "$email" "$modules" "$signingkey" "$__WIZARD_CLAUDE_KEY" || exit 1
  if ((__WIZARD_CLAUDE_KEY)); then wizard_claude_keygen; fi
  if [[ -n $modules || $__WIZARD_VERB == apply ]]; then
    dim 'Edit it any time with `dot config`.'
  else
    dim "Add modules to ${DOT_CONFIG/#$HOME/\~}, then run: dot apply"
  fi
}
