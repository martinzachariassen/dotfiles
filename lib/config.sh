# shellcheck shell=bash

cfg_exists() { [[ -f $DOT_CONFIG ]]; }

# Where a new config lands. `readlink -f` fails on a link to a missing file.
__cfg_target() {
  local to
  if [[ -L $DOT_CONFIG ]]; then
    to=$(readlink "$DOT_CONFIG")
    [[ $to == /* ]] || to=$(dirname "$DOT_CONFIG")/$to
    printf '%s\n' "$to"
  else
    printf '%s\n' "$DOT_CONFIG"
  fi
}

# Prints why a new config could not be written, or nothing.
cfg_target_problem() {
  local dir
  if [[ -d $DOT_CONFIG ]]; then
    printf 'is a directory\n'
    return 0
  fi
  dir=$(dirname "$(__cfg_target)")
  while [[ ! -e $dir ]]; do dir=$(dirname "$dir"); done
  if [[ ! -d $dir ]]; then
    printf '%s is in the way -- it is not a directory\n' "${dir/#$HOME/\~}"
  elif [[ ! -w $dir ]]; then
    printf '%s is not writable\n' "${dir/#$HOME/\~}"
  fi
}

DOT_CONFIG_SCHEMA=1

# One escape at a time, left to right: a placeholder for `\\` would collide
# with whatever a `\u` escape decodes to.
__cfg_json_str() {
  local v=$1 out='' c
  case $v in
    null) return 0 ;;
    '"'*'"') ;;
    *)
      printf '%s\n' "$v"
      return 0
      ;;
  esac
  v=${v:1:${#v}-2}
  while [[ $v == *\\* ]]; do
    out+=${v%%\\*}
    v=${v#*\\}
    case ${v:0:1} in
      b) out+=$'\b' ;;
      f) out+=$'\f' ;;
      n) out+=$'\n' ;;
      r) out+=$'\r' ;;
      t) out+=$'\t' ;;
      u)
        printf -v c '%b' "\\u${v:1:4}"
        out+=$c
        v=${v:4}
        ;;
      *) out+=${v:0:1} ;;
    esac
    v=${v:1}
  done
  printf '%s\n' "$out$v"
}

__cfg_json_each() {
  local line
  while IFS= read -r line; do
    line=${line#"${line%%[! ]*}"}
    line=${line%,}
    case $line in
      '[' | ']' | '[]') ;;
      *) printf '%s\n' "$line" ;;
    esac
  done <<<"$1"
}

toml_get() {
  local file=$1 key=$2 default=${3:-} raw
  [[ -f $file ]] || {
    printf '%s\n' "$default"
    return 0
  }
  if raw=$(dasel -i toml -o json "$key" <"$file" 2>/dev/null); then
    __cfg_json_str "$raw"
  else
    printf '%s\n' "$default"
  fi
}

toml_list() {
  local file=$1 key=$2 raw line
  [[ -f $file ]] || return 0
  raw=$(dasel -i toml -o json "$key" <"$file" 2>/dev/null) || return 0
  while IFS= read -r line; do
    line=$(__cfg_json_str "$line")
    if [[ -n $line ]]; then printf '%s\n' "$line"; fi
  done < <(__cfg_json_each "$raw")
}

cfg_get() { toml_get "$DOT_CONFIG" "$1" "${2:-}"; }
cfg_list() { toml_list "$DOT_CONFIG" "$1"; }

DOT_CFG_UNCHECKED=0

cfg_unchecked() { ((DOT_CFG_UNCHECKED)); }

# Phase 1 installs dasel, so a dry run on a new Mac reaches here without it.
cfg_readable() { command -v dasel >/dev/null 2>&1; }

# Only taplo's documented exit 1 means invalid; a panic exits 101.
__cfg_taplo() {
  local taplo=${DOT_TAPLO_BIN:-taplo} status=0
  command -v "$taplo" >/dev/null 2>&1 || return 3
  "$taplo" check --no-auto-config "$DOT_CONFIG" >/dev/null 2>&1 || status=$?
  case $status in
    0) return 0 ;;
    1) return 1 ;;
    *) return 2 ;;
  esac
}

# Older dasel stops at a malformed line and exits 0, so taplo is asked first.
cfg_parse_problems() {
  local -A seen=()
  local name keys status=0

  DOT_CFG_UNCHECKED=0
  if [[ ! -s $DOT_CONFIG ]]; then
    printf 'is empty -- move it aside, then: dot config --init\n'
    return 0
  fi
  __cfg_taplo || status=$?
  case $status in
    1)
      printf 'is not valid TOML -- see:  %s check --no-auto-config %s\n' \
        "${DOT_TAPLO_BIN:-taplo}" "$DOT_CONFIG"
      return 0
      ;;
    2) DOT_CFG_UNCHECKED=1 ;;
  esac

  # What dasel cannot read is unknown, not broken: every caller asks
  # cfg_readable before it trusts this silence.
  cfg_readable || return 0

  if ! keys=$(dasel -i toml -o yaml 'keys()' <"$DOT_CONFIG" 2>&1) &&
    [[ $keys == *'error reading input: '* ]]; then
    printf 'is not valid TOML -- %s\n' "${keys##*error reading input: }"
    return 0
  fi

  # Names are only compared, never built into a selector: dasel reads `-` as
  # subtraction.
  while IFS= read -r name; do
    seen[$name]=1
  done < <(dasel -i toml -o yaml 'keys()' <"$DOT_CONFIG" 2>/dev/null | sed 's/^- //')

  # Only for an older dasel taplo could not vouch for: a line inside a
  # multi-line string can look like a table header.
  if ((status != 0)); then
    while IFS= read -r name; do
      if [[ -z ${seen[$name]:-} ]]; then
        printf 'declares [%s] but the parser cannot see it -- syntax error above that line\n' "$name"
      fi
    done < <(sed -n 's/^\[\[*\([A-Za-z0-9_-]\{1,\}\)[].].*/\1/p' "$DOT_CONFIG" | sort -u)
  fi

  if [[ -n ${seen[modules]:-} ]] &&
    ! dasel -i toml -o yaml 'modules.enabled' <"$DOT_CONFIG" >/dev/null 2>&1; then
    printf 'has a [modules] table with no readable `enabled` list\n'
  fi

  local schema
  schema=$(toml_get "$DOT_CONFIG" 'schema' '')
  if [[ -z $schema ]]; then
    printf 'has no `schema` key -- it predates this checkout; move it aside, then: dot config --init\n'
  elif [[ $schema != "$DOT_CONFIG_SCHEMA" ]]; then
    printf 'is schema %s but this checkout speaks schema %s -- pull the repo, or regenerate the config\n' \
      "$schema" "$DOT_CONFIG_SCHEMA"
  fi
}

# One stray `"` in a value makes dasel drop every table below it, and TOML
# refuses a raw control byte in a basic string.
__cfg_quote() {
  local v=$1 c esc
  v=${v//\\/\\\\}
  v=${v//\"/\\\"}
  while [[ $v =~ [[:cntrl:]] ]]; do
    c=${BASH_REMATCH[0]}
    printf -v esc '\\u%04X' "'$c"
    v=${v//"$c"/$esc}
  done
  printf '"%s"' "$v"
}

config_generate() {
  local name=$1 email=$2 modules=$3 signingkey=${4:-} claude_key=${5:-0} line text file tmp

  # Both callers check first, but this is what stands between any new caller
  # and the user's own file.
  if cfg_exists; then
    fail config "${DOT_CONFIG/#$HOME/\~} already exists -- move it aside first to regenerate"
    return 1
  fi

  info write "${DOT_CONFIG/#$HOME/\~}"
  [[ $DOT_DRY_RUN != 1 ]] || return 0

  # Some prefixes of this file are valid TOML, so it appears whole or not at all.
  text=$(
    cat <<'HEADER'
# dotfiles configuration.
#
# Generated once by `dot config --init`. From here on this file is yours --
# edit it freely, comments and all. Nothing in the tool rewrites it.
#
# Apply changes with:  dot apply
# Check the machine:   dot doctor

HEADER
    printf 'schema = %s\n\n' "$DOT_CONFIG_SCHEMA"

    printf '[user]\nname  = %s\nemail = %s\n\n' \
      "$(__cfg_quote "$name")" "$(__cfg_quote "$email")"

    printf '[modules]\n'
    printf '# Add or remove names, then run `dot apply`.\n'
    printf '# Available: %s\n' "$(modules_all | tr '\n' ' ' | sed 's/ $//')"
    printf 'enabled = [\n'
    while IFS= read -r line; do
      if [[ -n $line ]]; then printf '  %s,\n' "$(__cfg_quote "$line")"; fi
    done <<<"$modules"
    printf ']\n\n'

    cat <<'FOOTER'
# Per-module settings live under [settings.<module>]. A module reads them with
# module_setting, and ignores anything it does not recognise.
FOOTER

    if ((claude_key)); then printf '\n[settings.claude-code]\ngit_key = true\n'; fi
    if [[ -n $signingkey ]]; then
      printf '\n[settings.git]\nsigningkey = %s\n' "$(__cfg_quote "$signingkey")"
    else
      if ((claude_key)); then printf '\n'; else printf '#\n'; fi
      printf '# [settings.git]\n# signingkey = "ssh-ed25519 AAAA..."\n'
    fi
  )
  file=$(__cfg_target)
  if mkdir -p "$(dirname "$file")" && tmp=$(mktemp "$file.XXXXXX"); then
    # mktemp creates 0600; a new file gets what the umask says.
    if printf '%s\n' "$text" >"$tmp" &&
      chmod "$(printf '%o' $((0666 & ~$(umask))))" "$tmp" && mv "$tmp" "$file"; then
      return 0
    fi
    rm -f "$tmp"
  fi
  fail config "${DOT_CONFIG/#$HOME/\~} could not be written -- nothing was saved"
  return 1
}

__cfg_enabled_span() {
  local -a lines
  local i n start=0 end=0 table=''
  mapfile -t lines <"$DOT_CONFIG"
  n=${#lines[@]}

  for ((i = 0; i < n; i++)); do
    if [[ ${lines[i]} =~ ^\[([^]]*)\][[:space:]]*(#.*)?$ ]]; then
      table=${BASH_REMATCH[1]}
    elif [[ $table == modules && ${lines[i]} == 'enabled = [' ]]; then
      start=$((i + 1))
      break
    fi
  done
  ((start)) || return 1

  for ((i = start; i < n; i++)); do
    [[ ${lines[i]} == ']' ]] && {
      end=$i
      break
    }
    [[ ${lines[i]} =~ ^\ \ \"[^\"]+\",$ || ${lines[i]} =~ ^[[:space:]]*(#.*)?$ ]] ||
      return 1
  done
  ((end)) || return 1

  printf '%s %s\n' "$start" "$end"
}

cfg_enabled_editable() { __cfg_enabled_span >/dev/null; }

# The first argument is the post-condition: +name or -name in modules.enabled,
# checked on the edited copy before it replaces anything.
__cfg_write_lines() {
  local want=$1 file tmp taplo=${DOT_TAPLO_BIN:-taplo} listed=0 wanted=0
  shift
  # Through a link the user's own file is the one edited; mv onto the link
  # would replace it with a plain file.
  file=$(readlink -f "$DOT_CONFIG") || return 1
  tmp=$(mktemp "${file}.XXXXXX")
  # mktemp creates 0600, and `mv` would carry that onto the user's file.
  chmod "$(stat -f '%Lp' "$file")" "$tmp"

  if ! printf '%s\n' "$@" >"$tmp"; then
    rm -f "$tmp"
    return 1
  fi
  if command -v "$taplo" >/dev/null 2>&1 && ! "$taplo" check --no-auto-config "$tmp" >/dev/null 2>&1; then
    rm -f "$tmp"
    return 1
  fi
  if grep -qxF -- "${want:1}" <<<"$(toml_list "$tmp" 'modules.enabled')"; then listed=1; fi
  if [[ ${want:0:1} == + ]]; then wanted=1; fi
  if ((listed != wanted)); then
    rm -f "$tmp"
    return 1
  fi
  # `if`, never `... && mv`: set -e ignores a non-final member of an && list.
  if mv "$tmp" "$file"; then
    return 0
  fi
  rm -f "$tmp"
  return 1
}

cfg_module_add() {
  local name=$1 start end i at
  local -a lines
  read -r start end < <(__cfg_enabled_span) || return 1
  mapfile -t lines <"$DOT_CONFIG"

  at=$end
  for ((i = start; i < end; i++)); do
    if [[ ${lines[i]} =~ ^\ \ \"([^\"]+)\",$ && ${BASH_REMATCH[1]} > $name ]]; then
      at=$i
      break
    fi
  done

  __cfg_write_lines "+$name" "${lines[@]:0:at}" "  \"$name\"," "${lines[@]:at}"
}

cfg_module_remove() {
  local name=$1 start end i
  local -a lines out=()
  read -r start end < <(__cfg_enabled_span) || return 1
  mapfile -t lines <"$DOT_CONFIG"

  for ((i = 0; i < ${#lines[@]}; i++)); do
    if ((i >= start && i < end)) && [[ ${lines[i]} == "  \"$name\"," ]]; then
      continue
    fi
    out+=("${lines[i]}")
  done

  __cfg_write_lines "-$name" "${out[@]}"
}
