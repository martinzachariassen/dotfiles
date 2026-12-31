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
# Prints `Kind name`, plus `linked` or `unlinked` when only the link is wrong,
# and `gone` for a cask brew has on its list with no app on this Mac.
brew_missing() {
  local file=$1 out gone status=0
  [[ -f $file ]] || return 0
  command -v brew >/dev/null 2>&1 || return 2

  out=$(HOMEBREW_NO_AUTO_UPDATE=1 brew bundle check --file "$file" --no-upgrade --verbose 2>&1) ||
    status=1
  gone=$(__brew_gone "$file")
  if ((status == 0)); then
    [[ -n $gone ]] || return 0
    printf '%s\n' "$gone"
    return 1
  fi

  # Not the leading arrow: a multibyte glyph matches nothing under a C locale.
  out=$(sed -n -E \
    -e 's/^.*(Formula|Cask) ([^ ]+) needs to be installed( or updated)?\.$/\1 \2/p' \
    -e 's/^.*Formula ([^ ]+) needs to be (linked|unlinked)\.$/Formula \1 \2/p' <<<"$out")
  [[ -n $out ]] || return 2
  printf '%s\n' "$out"
  if [[ -n $gone ]]; then printf '%s\n' "$gone"; fi
  return 1
}

# brew bundle asks only whether a cask is on brew's list. An uninstall cut short,
# or an app dragged to the Trash, leaves it there. The receipt names the app; a
# cask that installs none names none.
__brew_gone() {
  local file=$1 caskroom name app link found
  local -a names
  mapfile -t names < <(sed -n -E 's/^[[:space:]]*cask[[:space:]]+"([^"]+)".*/\1/p' "$file")
  ((${#names[@]})) || return 0
  caskroom=$(brew --caskroom 2>/dev/null) || return 0
  for name in "${names[@]}"; do
    while IFS= read -r app; do
      [[ $app == *.app ]] || continue
      found=0
      for link in "$caskroom/${name##*/}"/*/"$app"; do
        if [[ -L $link && -e $link ]]; then found=1; fi
      done
      if ((found)) || [[ -d ${DOT_APPS_DIR:-/Applications}/$app || -d $HOME/Applications/$app ]]; then continue; fi
      printf 'Cask %s gone\n' "$name"
      break
    done < <("$__BREW_JQ" -r '.uninstall_artifacts[]?.app? // empty
      | (map(objects | .target // empty) + map(strings))[0] // empty | split("/") | last' \
      "$caskroom/${name##*/}/.metadata/INSTALL_RECEIPT.json" 2>/dev/null)
  done
}

# Puts back the app of each cask that lost it.
__brew_restore() {
  local file=$1 gone name left
  gone=$(__brew_gone "$file")
  [[ -n $gone ]] || return 0
  while read -r _ name _; do
    info reinstall "cask $name -- its app is gone"
    ui_busy installing "$name"
    HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_CURLRC=${HOMEBREW_CURLRC:-$DOT_ROOT/core/data/curlrc} \
      brew reinstall --cask "$name" </dev/null 2>&1 | ui_quote || true
  done <<<"$gone"
  left=$(__brew_gone "$file")
  [[ -n $left ]] || return 0
  while read -r _ name _; do
    fail packages "cask $name has no app, and could not be reinstalled -- try: brew reinstall --cask $name"
  done <<<"$left"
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
        if [[ $link == gone ]]; then
          info reinstall "${kind,,} $name -- its app is gone"
        elif [[ -n $link ]]; then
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
    if __brew_follow "$file" "$named"; then
      __brew_restore "$file"
      return
    fi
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
          gone) dim 'app gone' "$kind $name" ;;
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
  ui_busy waiting 'for the network'
  for ((n = 1; n < __BREW_NET_PROBES; n++)); do
    sleep 5
    if __brew_online; then
      say network 'connected again'
      return 0
    fi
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
__BREW_EXPECT=''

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

# What brew is about to fetch, one `path size name` a line, into FILE: its own cache
# path for each package and each dependency not yet there, and the size the
# server gives, 0 when it will not. Moved into place whole, so a reader sees all
# or nothing.
__brew_expect() {
  local file=$1 brewfile=$2 cellar one kind path tag url
  local -a formulae=() casks=() deps=() paths=() urls=() names=()
  shift 2
  export HOMEBREW_NO_AUTO_UPDATE=1
  cellar=$(brew --cellar 2>/dev/null) || cellar=''
  for one in "$@"; do
    kind=$(__brew_kind "$brewfile" "$one")
    if [[ $kind == cask ]]; then casks+=("$one"); else formulae+=("$one"); fi
  done
  if ((${#formulae[@]})); then
    mapfile -t deps < <(brew deps --union --formula "${formulae[@]}" 2>/dev/null)
    for one in ${deps[@]+"${deps[@]}"}; do
      if [[ ! -d $cellar/${one##*/} ]]; then formulae+=("$one"); fi
    done
    mapfile -t paths < <(brew --cache --formula "${formulae[@]}" 2>/dev/null)
    tag=$(sed -n -E 's/.*\.([a-z0-9_]+)\.bottle\..*/\1/p' <<<"${paths[0]:-}")
    mapfile -t urls < <(brew info --json=v2 --formula "${formulae[@]}" 2>/dev/null |
      "$__BREW_JQ" -r --arg tag "$tag" '.formulae[] | .bottle.stable.files | (.[$tag] // .all // {}).url // "-"' 2>/dev/null)
  fi
  if ((${#casks[@]})); then
    mapfile -t -O "${#paths[@]}" paths < <(brew --cache --cask "${casks[@]}" 2>/dev/null)
    mapfile -t -O "${#urls[@]}" urls < <(brew info --json=v2 --cask "${casks[@]}" 2>/dev/null |
      "$__BREW_JQ" -r '.casks[].url // "-"' 2>/dev/null)
  fi

  names=(${formulae[@]+"${formulae[@]}"} ${casks[@]+"${casks[@]}"})

  : >"$file.part"
  if ((${#paths[@]} == ${#names[@]} && ${#urls[@]} == ${#names[@]})); then
    for one in "${!paths[@]}"; do
      path=${paths[one]} url=${urls[one]}
      printf '%s\t%s\t%s\n' "$path" "$(__brew_url_size "$url")" "${names[one]##*/}" >>"$file.part" &
    done
    wait
  fi
  mv "$file.part" "$file"
}

__BREW_JQ=${DOT_JQ_BIN:-/usr/bin/jq}

__brew_url_size() {
  local url=$1
  local -a auth=()
  if [[ $url != https://* ]]; then
    printf '0\n'
    return 0
  fi
  # The anonymous token Homebrew itself sends; the registry refuses without one.
  if [[ $url == https://ghcr.io/* ]]; then auth=(-H 'Authorization: Bearer QQ=='); fi
  "${DOT_CURL_BIN:-curl}" -sIL --max-time 4 ${auth[@]+"${auth[@]}"} "$url" 2>/dev/null | tr -d '\r' |
    awk 'tolower($1) == "content-length:" { n = $2 } END { print n + 0 }'
}

# Reads __brew_expect's rows and the disk: `got total left what`, where total is
# 0 when a size is unknown, left counts the files not yet whole, and what names
# the one under way, and how many are done when there are several.
__brew_fetched() {
  local path size name got=0 total=0 left=0 known=1 n=0 now='' next='' have one
  while IFS=$'\t' read -r path size name; do
    n=$((n + 1))
    have=''
    if [[ -f $path ]]; then
      have=$(stat -f %z "$path" 2>/dev/null) || have=''
      size=${have:-$size}
    else
      left=$((left + 1)) next=${next:-$name}
      one=${path##*/}
      # A cask's name is known only once its download has ended: brew writes to the
      # URL's hash alone until then.
      for one in "$path.incomplete" "${path%/*}/${one%%--*}"*.incomplete; do
        [[ -f $one ]] || continue
        have=$(stat -f %z "$one" 2>/dev/null) || have=''
        now=${now:-$name}
        break
      done
    fi
    got=$((got + ${have:-0})) total=$((total + size))
    ((size > 0)) || known=0
  done <"$1"
  ((known)) || total=0
  now=${now:-$next}
  if ((n > 1)); then now+=" ($((n - left))/$n)"; fi
  printf '%s %s %s %s\n' "$got" "$total" "$left" "$now"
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

# One look at what brew is doing, for the progress line. brew bundle hides each
# install's own output, so the disk is asked instead.
__brew_look() {
  local n=${#announced[@]} what got left now one there=0
  ((n)) || return 0
  what=${announced[0]##*/}
  if ((n > 1)); then what="$n packages"; fi

  if ((n != looked)); then
    looked=$n phase=''
    if [[ -n $expect_pid ]]; then wait "$expect_pid" 2>/dev/null || true; fi
    rm -f "$__BREW_EXPECT"
    # Off brew's pipe and this group's: neither may wait for a slow server.
    __brew_expect "$__BREW_EXPECT" "$file" "${announced[@]}" >/dev/null 2>&1 {fd}<&- &
    expect_pid=$!
    ui_busy preparing "$what"
  fi
  [[ -e $__BREW_EXPECT ]] || return 0

  read -r got total left now < <(__brew_fetched "$__BREW_EXPECT")
  bytes=$got
  if ((left)); then
    if [[ $phase != downloading ]]; then ui_busy downloading "$now"; fi
    phase=downloading
    ui_at "$got" "$total" bytes "$now"
    return 0
  fi
  if [[ $phase != installing ]]; then ui_busy installing "$what"; fi
  phase=installing
  if ((n > 1)); then
    for one in "${announced[@]}"; do
      if [[ -d $prefix/Cellar/${one##*/} || -d $prefix/Caskroom/${one##*/} ]]; then there=$((there + 1)); fi
    done
    ui_at "$there" "$n" count
  fi
}

__brew_follow() {
  local file=$1 named=$2 fd pid status=0 line chunk
  local pkg='' kind='' began=0 total=0 bytes=0 using=0 installed=0
  local failed='' name said='' live=0 prefix='' expect_pid='' looked=0 phase=''
  local -a announced=() wait_for=()

  ui_busy checking packages
  if ((__UI_LIVE)) && [[ -n ${DOT_UI_RECORDS:-} ]]; then
    prefix=$(brew --prefix 2>/dev/null) || prefix=''
    if __BREW_EXPECT=$(mktemp -u "${TMPDIR:-/tmp}/dot-expect.XXXXXX"); then live=1 wait_for=(-t 0.5); fi
  fi

  exec {fd}< <(HOMEBREW_CURLRC=${HOMEBREW_CURLRC:-$DOT_ROOT/core/data/curlrc} \
    brew bundle --file "$file" --no-upgrade 2>&1)
  pid=$!
  __BREW_PID=$pid
  line=''
  while true; do
    chunk=''
    if IFS= read -r ${wait_for[@]+"${wait_for[@]}"} -u "$fd" chunk; then status=0; else status=$?; fi
    line+=$chunk
    if ((status > 128)); then
      if ((live)); then __brew_look; fi
      continue
    fi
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
        ;;
      'Installing '* | 'Reinstalling '*)
        pkg=${line#Installing }
        pkg=${pkg#Reinstalling }
        pkg=${pkg%% *}
        if grep -qxF "$pkg" <<<"$failed"; then
          line=''
          continue
        fi
        kind=$(__brew_kind "$file" "$pkg")
        info install "$kind $pkg"
        announced+=("$pkg")
        began=$(ui_now)
        ui_busy preparing "${pkg##*/}"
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
  if [[ -n $expect_pid ]]; then wait "$expect_pid" 2>/dev/null || true; fi
  if [[ -n $__BREW_EXPECT ]]; then rm -f "$__BREW_EXPECT" "$__BREW_EXPECT.part"; fi
  __BREW_EXPECT=''
  if ((status)); then
    ui_busy checking 'what is missing'
    __brew_diagnose "$said"
  fi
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
      if [[ $link == gone ]]; then
        fail packages "$kind $name is on brew's list, but its app is gone -- run: dot apply"
      elif [[ -n $link ]]; then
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
