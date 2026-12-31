#!/usr/bin/env bash
set -euo pipefail
source "${DOT_ROOT:?}/lib/dot.sh"

extensions="${DOT_MODULE_DIR:-$(dirname "$0")}/data/vscode-extensions"
coresim=${DOT_CORESIM_ROOT:-/Library/Developer/CoreSimulator}
platforms=(iOS watchOS)
# Xcode 27 mounts runtimes as cryptexes under /var/run, gone until CoreSimulator mounts them; its binary plist registry persists.
has_runtime() { compgen -G "$coresim/Volumes/*/Library/Developer/CoreSimulator/Profiles/Runtimes/$1 *.simruntime" >/dev/null || compgen -G "$coresim/Profiles/Runtimes/$1 *.simruntime" >/dev/null || grep -aqE "com\.apple\.CoreSimulator\.SimRuntime\.$1-[0-9]" "$coresim/Images/images.plist" 2>/dev/null; }
sdk_version() {
  local sdk
  for sdk in "$developer/Platforms/$1.platform/Developer/SDKs/$1"[0-9]*.sdk; do
    if [[ -e $sdk ]]; then
      sdk=${sdk##*/"$1"}
      printf '%s\n' "${sdk%.sdk}"
    fi
  done | sort -V | tail -1
}
# A runtime for one device, such as iOS-27-2-iPhone19-4, runs no other: a dash after the version is not a match.
has_sdk_runtime() { compgen -G "$coresim/Volumes/*/Library/Developer/CoreSimulator/Profiles/Runtimes/$1 $2.simruntime" >/dev/null || compgen -G "$coresim/Profiles/Runtimes/$1 $2.simruntime" >/dev/null || LC_ALL=C grep -aqE "com\.apple\.CoreSimulator\.SimRuntime\.$1-${2//./-}([^-]|\$)" "$coresim/Images/images.plist" 2>/dev/null; }
declare -A simulator=([iOS]=iPhoneSimulator [watchOS]=WatchSimulator)
installed_extensions() { jq -r '.[].identifier.id // empty' "$HOME/.vscode/extensions/extensions.json" 2>/dev/null | tr '[:upper:]' '[:lower:]'; }
plugins="${DOT_MODULE_DIR:-$(dirname "$0")}/data/claude-plugins"
installed_plugins() { jq -r '.plugins // {} | to_entries[] | select(any(.value[]?; .scope == "user")) | .key' "$HOME/.claude/plugins/installed_plugins.json" 2>/dev/null; }

code=${DOT_CODE_BIN:-code}
have=$(installed_extensions) || have=''
wanted=0 missing=()
while IFS= read -r id; do
  if [[ -z $id || $id == '#'* ]]; then continue; fi
  wanted=$((wanted + 1))
  grep -qxF "${id,,}" <<<"$have" || missing+=("$id")
done <"$extensions"

if ((${#missing[@]} == 0)); then
  ok extensions "$(ui_count "$wanted" 'VS Code extension') installed"
else
  # VS Code's Electron ignores NODE_OPTIONS when another program starts it, so Node's warnings are dropped here.
  extension_noise() { [[ $1 =~ ^\(node:[0-9]+\)\ |--trace-deprecation|^Installing\ extensions?|successfully\ installed|\ is\ already\ installed ]]; }
  done_so_far=0
  for id in "${missing[@]}"; do
    info extension "$id"
    if [[ $DOT_DRY_RUN == 1 ]]; then continue; fi
    if ! command -v "$code" >/dev/null 2>&1; then
      fail extension "$id waits for the code CLI -- the visual-studio-code cask did not install. Run: dot apply"
      continue
    fi
    began=$(ui_now)
    ui_busy installing "extension $id"
    ui_at "$done_so_far" "${#missing[@]}" count
    done_so_far=$((done_so_far + 1))
    if "$code" --install-extension "$id" 2>&1 | ui_quote extension_noise; then
      ok installed "extension $id"$'\t'"$(ui_duration $(($(ui_now) - began)))"
    else
      fail extension "$id did not install -- try: code --install-extension $id"
    fi
  done
fi

claude=${DOT_CLAUDE_BIN:-claude}
have=$(installed_plugins) || have=''
wanted=0 missing=()
while IFS= read -r id; do
  if [[ -z $id || $id == '#'* ]]; then continue; fi
  wanted=$((wanted + 1))
  grep -qxF "$id" <<<"$have" || missing+=("$id")
done <"$plugins"

if ((${#missing[@]} == 0)); then
  ok plugins "$(ui_count "$wanted" 'Claude Code plugin') installed"
elif ! command -v "$claude" >/dev/null 2>&1; then
  dim plugins "${missing[*]} waits for the claude CLI (the claude-code module)"
else
  plugin_noise() { [[ $1 == *[Ii]nstall@(ed|ing)' plugin'* ]]; }
  done_so_far=0
  for id in "${missing[@]}"; do
    info plugin "$id"
    if [[ $DOT_DRY_RUN == 1 ]]; then continue; fi
    began=$(ui_now)
    ui_busy installing "plugin ${id%@*}"
    ui_at "$done_so_far" "${#missing[@]}" count
    done_so_far=$((done_so_far + 1))
    # Not the terminal: under install.sh stdin is /dev/tty, and claude dies on it.
    if "$claude" plugin install "$id" --scope user </dev/null 2>&1 |
      ui_quote plugin_noise; then
      ok installed "plugin $id"$'\t'"$(ui_duration $(($(ui_now) - began)))"
    else
      fail plugin "$id did not install -- try: claude plugin install $id"
    fi
  done
fi

xcode_select=${DOT_XCODE_SELECT:-/usr/bin/xcode-select}
developer=$("$xcode_select" -p 2>/dev/null) || developer=''
an_xcode() { compgen -G "${DOT_APPS_DIR:-/Applications}/Xcode*.app" | sort | sed -n 1p; }
xcode_ready() { [[ $developer == *.app/Contents/Developer && -x $developer/usr/bin/xcodebuild ]]; }
if ! xcode_ready; then
  warn Xcode 'not selected -- simulator runtimes wait for it'
  app=$(an_xcode) || app=''
  if [[ -n $app ]]; then
    dim "accept its licence: sudo $(printf '%q' "$app")/Contents/Developer/usr/bin/xcodebuild -license accept"
    dim "select it: sudo xcode-select -s $(printf '%q' "$app")"
  else
    dim 'install it (Apple ID, 10+ GB): xcodes install --latest --select --experimental-unxip'
  fi
  dim 'then run: dot apply'
  exit 0
fi

xcodebuild="$developer/usr/bin/xcodebuild"
components_noise() { [[ -z $1 || $1 == 'Install Started' || $1 =~ ^[0-9]+%\. ]]; }
if ! "$xcodebuild" -checkFirstLaunchStatus >/dev/null 2>&1; then
  info components "Xcode's own, which the simulators need -- sudo asks for your Mac password"
  if [[ $DOT_DRY_RUN != 1 ]]; then
    ui_pause
    if sudo -v && ui_busy installing "Xcode's components" &&
      sudo "$xcodebuild" -runFirstLaunch 2>&1 | ui_quote components_noise && "$xcodebuild" -checkFirstLaunchStatus >/dev/null 2>&1; then
      ok components 'installed'
    else
      fail components 'did not install, so the simulators wait -- try: sudo xcodebuild -runFirstLaunch'
      exit 0
    fi
  fi
fi

absent=() unread=() found=()
declare -A label
for platform in "${platforms[@]}"; do
  version=$(sdk_version "${simulator[$platform]}")
  label[$platform]="$platform${version:+ $version}"
  if [[ -n $version ]]; then
    if has_sdk_runtime "$platform" "$version"; then found+=("${label[$platform]}"); else absent+=("$platform"); fi
  elif has_runtime "$platform"; then
    unread+=("$platform")
  else
    absent+=("$platform")
  fi
done
if ((${#unread[@]} > 0)); then
  warn runtimes "cannot tell which ${unread[*]} simulator this Xcode needs -- no versioned SDK under $developer/Platforms"
fi
if ((${#found[@]} == ${#platforms[@]})); then
  ok runtimes "${found[0]} and ${found[1]} simulators present"
fi

# Xcode writes numbers the region's way: `2,8 % (249,1 MB of 8,99 GB)` in Norway,
# with a no-break space before the percent sign.
number='([0-9]+)([.,]([0-9]+))?[^0-9A-Za-z]*'
amounts="%[^(]*\\(${number}([kKMGT]?B|bytes) of ${number}([kKMGT]?B|bytes)\\)"
in_bytes() {
  local part=${2}000 n
  n=$((10#$1 * 1000 + 10#${part:0:3}))
  case $3 in
    [kK]B) ;;
    MB) n=$((n * 1000)) ;;
    GB) n=$((n * 1000000)) ;;
    TB) n=$((n * 1000000000)) ;;
    *) n=$((n / 1000)) ;;
  esac
  printf '%s\n' "$n"
}
download_progress() {
  if [[ $1 =~ $amounts ]]; then
    local -a m=("${BASH_REMATCH[@]}")
    ui_at "$(in_bytes "${m[1]}" "${m[3]}" "${m[4]}")" "$(in_bytes "${m[5]}" "${m[7]}" "${m[8]}")" bytes
    return 0
  fi
  if [[ $1 == *': Installing'* ]]; then ui_busy installing "${label[$platform]} simulator"; fi
  [[ ! $1 =~ [^[:space:]] || $1 == 'Finding content'* || $1 == 'Automatically resolved'* || $1 =~ ^Downloading\ .*:\ *(Preparing.*|Installing.*|[0-9.,]+[^0-9A-Za-z]*%.*)?$ ]]
}

for platform in "${absent[@]}"; do
  info runtime "${label[$platform]} simulator (several GB)"
  if [[ $DOT_DRY_RUN == 1 ]]; then continue; fi
  ui_busy downloading "${label[$platform]} simulator"
  if "$xcodebuild" -downloadPlatform "$platform" 2>&1 | ui_quote download_progress; then
    ok runtime "${label[$platform]} simulator installed"
  else
    fail runtime "$platform did not download -- try: xcodebuild -downloadPlatform $platform"
  fi
done
