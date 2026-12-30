# shellcheck shell=bash

brew_load() {
  command -v brew >/dev/null 2>&1 && return 0
  local brew_bin=${DOT_BREW_BIN:-/opt/homebrew/bin/brew}
  if [[ -x $brew_bin ]]; then
    eval "$("$brew_bin" shellenv)"
    return 0
  fi
  return 1
}

# Homebrew's own test (its brew.sh): with an Xcode whose licence nobody accepted,
# it refuses nearly every command.
xcode_licence_missing() {
  local out
  ! out=$("${DOT_XCRUN_BIN:-/usr/bin/xcrun}" --find clang 2>&1) && [[ $out == *license* ]]
}

# 0 satisfied, 1 missing, 2 could not check -- never read 2 as installed.
# Prints `Kind name`, plus `linked` or `unlinked` when only the link is wrong.
brew_missing() {
  local file=$1 out status=0
  [[ -f $file ]] || return 0
  command -v brew >/dev/null 2>&1 || return 2

  out=$(HOMEBREW_NO_AUTO_UPDATE=1 brew bundle check --file "$file" --no-upgrade --verbose 2>&1) ||
    status=1
  ((status)) || return 0

  # Not the leading arrow: a multibyte glyph matches nothing under a C locale.
  out=$(sed -n -E \
    -e 's/^.*(Formula|Cask) ([^ ]+) needs to be installed( or updated)?\.$/\1 \2/p' \
    -e 's/^.*Formula ([^ ]+) needs to be (linked|unlinked)\.$/Formula \1 \2/p' <<<"$out")
  [[ -n $out ]] || return 2
  printf '%s\n' "$out"
  return 1
}

brew_bundle() {
  local file=$1
  local label=${2:-$(basename "$(dirname "$file")")}
  [[ -f $file ]] || return 0

  if ! brew_load; then
    fail packages "Homebrew is not installed -- cannot install for $label"
    return 1
  fi

  local named
  named=$(grep -cE '^[[:space:]]*(brew|cask)[[:space:]]' "$file") || named=0

  if [[ $DOT_DRY_RUN == 1 ]]; then
    local planned kind name link status=0
    planned=$(brew_missing "$file") || status=$?
    case $status in
      0) ok packages "$(ui_count "$named" package)" ;;
      1) while read -r kind name link; do
        if [[ -n $link ]]; then
          info "${link%ed}" "${kind,,} $name"
        else
          info install "${kind,,} $name"
        fi
      done <<<"$planned" ;;
      *) info packages "brew bundle --file ${file#"$DOT_ROOT"/}" ;;
    esac
    return 0
  fi

  local missing kind name link status=0 try=1 offline locked reason
  local -a broke
  while true; do
    offline=0 locked=0 broke=()
    __brew_follow "$file" "$named" && return 0
    if ((locked || ! offline || try == __BREW_TRIES)) || ! __brew_wait_online; then break; fi
    try=$((try + 1))
    say network "a download failed -- trying again ($try of $__BREW_TRIES)"
  done

  for name in ${broke[@]+"${broke[@]}"}; do
    reason=${name#*$'\t'}
    name=${name%%$'\t'*}
    fail packages "$(__brew_kind "$file" "$name") $name did not install"
    if [[ -n $reason ]]; then __ui_quoted "$reason"; fi
  done
  fail packages "brew bundle failed for $label"

  missing=$(brew_missing "$file") || status=$?
  case $status in
    1)
      while read -r kind name link; do
        case $link in
          linked) dim 'still unlinked' "$kind $name" ;;
          unlinked) dim 'still linked' "$kind $name" ;;
          *) dim 'still missing' "$kind $name" ;;
        esac
      done <<<"$missing"
      if ((offline == 0 && locked == 0)) && grep -q '^Cask ' <<<"$missing"; then
        dim 'a cask whose app is already in /Applications: move the app out, then run: dot apply'
      fi
      ;;
    2) dim 'brew could not say what is missing -- see its output above' ;;
  esac
  if ((locked)); then
    dim 'another brew holds the download -- let it finish, then run the same command again'
  elif ((offline)); then
    dim 'the network failed -- run the same command again once it is back'
  fi
  return 1
}

__BREW_TRIES=3
__BREW_NET_PROBES=120

__brew_online() {
  "${DOT_CURL_BIN:-curl}" -fsI -o /dev/null --max-time 5 https://formulae.brew.sh/ 2>/dev/null
}

# Counted in probes, not by the clock, so a test that shadows sleep ends at once.
__brew_wait_online() {
  local n
  __brew_online && return 0
  say network 'no connection -- waiting about 10 minutes for it to come back'
  for ((n = 1; n < __BREW_NET_PROBES; n++)); do
    sleep 5
    if __brew_online; then
      say network 'connected again'
      return 0
    fi
    if ((n % 12 == 0)); then say network 'still no connection -- waiting'; fi
  done
  say network 'no connection -- gave up waiting'
  return 1
}

# Reads what brew said into the caller's `offline` and `locked`.
__brew_diagnose() {
  local said=$1
  local net='curl: \((5|6|7|18|28|35|52|55|56)\)|Could not resolve host|Failed to connect to'
  if [[ $said == *'has already locked'* ]]; then
    locked=1
  elif [[ $said =~ $net ]]; then
    offline=1
  elif [[ $said =~ 'Download failed'|'Failed to download' && ! $said =~ 'curl: ('|mismatch ]]; then
    offline=1
  fi
}

__BREW_PID=''

# Ctrl-C does not reach brew: bash starts a process substitution with SIGINT
# ignored, and curl sits in a process group of its own.
__brew_stop() {
  local root=$__BREW_PID
  local -a pids
  __BREW_PID=''
  [[ -n $root ]] || return 0
  mapfile -t pids < <(ps -axo pid=,ppid= | awk -v root="$root" '
    { kids[$2] = kids[$2] " " $1 }
    END {
      n = split(root, todo)
      for (i = 1; i <= n; i++) {
        print todo[i]
        m = split(kids[todo[i]], more)
        for (j = 1; j <= m; j++) todo[++n] = more[j]
      }
    }')
  kill -TERM "${pids[@]}" 2>/dev/null || true
}

__brew_kind() {
  local file=$1 name=$2
  if grep -qE "^[[:space:]]*cask[[:space:]]+\"([^\"]*/)?$name\"" "$file"; then
    printf 'cask\n'
  else
    printf 'formula\n'
  fi
}

# 0 when the server will not say. Only asked for a cask, and only while a
# terminal is watching: it costs a request, and a bottle's URL needs a token.
__brew_cask_size() {
  local url
  url=$(brew info --cask --json=v2 "$1" 2>/dev/null | dasel -i json -o yaml 'casks[0].url' 2>/dev/null) || url=''
  url=${url#\"}
  url=${url%\"}
  if [[ $url != https://* ]]; then
    printf '0\n'
    return 0
  fi
  "${DOT_CURL_BIN:-curl}" -sIL --max-time 4 "$url" 2>/dev/null | tr -d '\r' |
    awk 'tolower($1) == "content-length:" { n = $2 } END { print n + 0 }'
}

# The newest download brew has open since `since` (epoch seconds), or nothing.
__brew_partial() {
  local dir=$1 since=$2 f m size best='' newest=0
  for f in "$dir"/*.incomplete; do
    [[ -f $f ]] || continue
    # One call: brew renames the file the moment its download ends.
    read -r m size < <(stat -f '%m %z' "$f" 2>/dev/null) || continue
    if ((m >= since && m >= newest)); then
      best=$size newest=$m
    fi
  done
  if [[ -n $best ]]; then printf '%s\n' "$best"; fi
}

# brew announces a whole batch before it installs any of it, so nothing is
# called installed until brew has exited and, after a failure, been asked.
__brew_settle() {
  local file=$1 status=$2 missing='' answer=0 one note='' size=$total
  ((${#announced[@]})) || return 0
  if ((status)); then
    missing=$(brew_missing "$file") || answer=$?
    ((answer != 2)) || return 0
    missing=$(awk '{ sub(/.*\//, "", $2); print $2 }' <<<"$missing")
  fi

  if ((${#announced[@]} == 1)); then
    ((size > 0)) || size=$bytes
    if ((size > 0)); then note=" ($(ui_megabytes "$size"))"; fi
    note+=$'\t'$(ui_duration $(($(ui_now) - began)))
  fi
  for one in "${announced[@]}"; do
    if grep -qxF "$one" <<<"$failed" || grep -qxF "${one##*/}" <<<"$missing"; then continue; fi
    ok installed "$(__brew_kind "$file" "$one") $one$note"
    installed=$((installed + 1))
  done
}

# brew bundle hides each install's own output, so a long silence is a download
# or a build, never a hang.
__brew_follow() {
  local file=$1 named=$2 fd pid status=0 line chunk got
  local pkg='' kind='' since=0 began=0 total=0 bytes=0 first=0 first_at=0 rate tick=0
  local using=0 installed=0 idle=0 beat=$__UI_BEAT wait_s cache='' live=0
  local failed='' name said=''
  local -a announced=()

  if ((__UI_LIVE)) && [[ -n ${DOT_UI_RECORDS:-} ]]; then
    live=1
    cache="$(brew --cache 2>/dev/null)/downloads"
  fi
  wait_s=$beat
  ((live == 0)) || wait_s=0.25

  exec {fd}< <(HOMEBREW_CURLRC=${HOMEBREW_CURLRC:-$DOT_ROOT/core/data/curlrc} \
    brew bundle --file "$file" --no-upgrade 2>&1)
  pid=$!
  __BREW_PID=$pid
  line=''
  while true; do
    chunk=''
    if IFS= read -r -t "$wait_s" -u "$fd" chunk; then status=0; else status=$?; fi
    line+=$chunk
    if ((status > 128)); then
      if ((live)) && [[ -n $pkg ]]; then
        tick=$((tick + 1))
        got=$(__brew_partial "$cache" "$since")
        rate=0
        if [[ -n $got ]]; then
          bytes=$got
          if ((first_at == 0 || bytes < first)); then first=$bytes first_at=$(ui_now); fi
          if (($(ui_now) - first_at > 500000)); then
            rate=$(((bytes - first) * 1000000 / ($(ui_now) - first_at)))
          fi
        else
          # Downloaded, or never downloading: either way what is left is the install.
          got=0
        fi
        ui_progress "$pkg" "$got" "$total" "$rate" $(($(ui_now) - began)) "$tick"
      elif ((live == 0)); then
        idle=$((idle + beat))
        dim "no output for $(ui_elapsed "$idle") -- still running"
      fi
      continue
    fi
    idle=0
    if ((status != 0)) && [[ -z $line ]]; then break; fi
    said+=$line$'\n'

    case $line in
      'Using '*) using=$((using + 1)) ;;
      'Installing '*' has failed!'* | 'Installing '*' failed.' | 'Reinstalling '*' failed.' | 'Failed to install '*': '*)
        name=${line#Installing }
        name=${name#Reinstalling }
        name=${name#Failed to install }
        name=${name%%[ :]*}
        if ! grep -qxF "$name" <<<"$failed"; then
          failed+=$name$'\n'
          if [[ $line == 'Failed to install '* ]]; then
            broke+=("$name"$'\t'"${line#*: }")
          else
            broke+=("$name"$'\t')
          fi
        elif [[ $line == 'Failed to install '* ]]; then
          __ui_quoted "${line#*: }"
        fi
        # The out-of-band form can name another package, or this one by its full tap name.
        if [[ $line != 'Failed to install '* || ${name##*/} == "${pkg##*/}" ]]; then pkg=''; fi
        ;;
      'Installing '* | 'Reinstalling '*)
        pkg=${line#Installing }
        pkg=${pkg#Reinstalling }
        pkg=${pkg%% *}
        if grep -qxF "$pkg" <<<"$failed"; then
          pkg=''
          line=''
          continue
        fi
        kind=$(__brew_kind "$file" "$pkg")
        info install "$kind $pkg"
        announced+=("$pkg")
        since=$(date +%s) began=$(ui_now) total=0 bytes=0 first=0 first_at=0 tick=0
        if ((${#announced[@]} > 1)); then
          pkg="${#announced[@]} packages"
        elif ((live)) && [[ $kind == cask ]]; then
          total=$(__brew_cask_size "$pkg")
        fi
        ((live == 0)) || ui_progress "$pkg" 0 "$total" 0 0 0
        ;;
      *'brew bundle'*' complete'[.!]* | 'Homebrew Bundle complete!'*) ;;
      *) __ui_quoted "$line" ;;
    esac
    line=''
    ((status == 0)) || break
  done
  exec {fd}<&-
  status=0
  wait "$pid" || status=$?
  __BREW_PID=''
  if ((status)); then __brew_diagnose "$said"; fi
  __brew_settle "$file" "$status"
  ((status == 0)) || return 1

  if ((installed == 0)); then
    ((using > 0)) || using=$named
    ok packages "$(ui_count "$using" package)"
  fi
  return 0
}

brew_check() {
  local file=$1
  local label=${2:-$(basename "$(dirname "$file")")}
  local missing kind name link status=0

  [[ -f $file ]] || return 0
  if ! brew_load; then
    fail packages "Homebrew is not installed -- cannot check $label"
    return 0
  fi
  if [[ -n ${DOT_BREW_REFUSED:-} ]]; then
    unasked packages 'not checked -- the Xcode licence, above'
    return 0
  fi

  missing=$(brew_missing "$file") || status=$?
  case $status in
    0) ok packages 'all installed' ;;
    1) while read -r kind name link; do
      if [[ -n $link ]]; then
        fail packages "$kind $name needs to be $link -- run: dot apply"
      else
        fail packages "$kind $name is not installed -- run: dot apply"
      fi
    done <<<"$missing" ;;
    2) warn packages 'could not be checked -- brew bundle check did not answer' ;;
  esac
}

# brew prints a tap package in full and a core one bare, so a bare install is
# vouched for only by a bare or homebrew-qualified line, never by a tap's.
__brew_unnamed() {
  awk -v kind="$1" 'NR == FNR { named[$0]; sub(/^homebrew\/(core|cask)\//, ""); named[$0]; next }
    NF && !($0 in named) { print kind, $0 }' \
    <(printf '%s\n' "$2") <(LC_ALL=C sort -u <<<"$3")
}

brew_unmanaged() {
  command -v brew >/dev/null 2>&1 || return 2

  # Two lists, never one: `brew "docker"` must not vouch for a hand-installed
  # `cask "docker"`.
  local files named_brew named_cask formulae casks out
  files=$(cat "$DOT_ROOT/core/Brewfile" "$DOT_ROOT"/modules/*/Brewfile 2>/dev/null)
  named_brew=$(sed -n -E 's/^brew "([^"]+)".*/\1/p' <<<"$files" | LC_ALL=C sort -u)
  named_cask=$(sed -n -E 's/^cask "([^"]+)".*/\1/p' <<<"$files" | LC_ALL=C sort -u)

  [[ -n $named_brew || -n $named_cask ]] || return 2

  formulae=$(HOMEBREW_NO_AUTO_UPDATE=1 brew leaves --installed-on-request 2>/dev/null) || return 2
  casks=$(HOMEBREW_NO_AUTO_UPDATE=1 brew list --cask --full-name 2>/dev/null) || return 2

  out=$(
    __brew_unnamed Formula "$named_brew" "$formulae"
    __brew_unnamed Cask "$named_cask" "$casks"
  )

  [[ -n $out ]] || return 0
  printf '%s\n' "$out"
  return 1
}
