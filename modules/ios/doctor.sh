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

xcode_select=${DOT_XCODE_SELECT:-/usr/bin/xcode-select}
developer=$("$xcode_select" -p 2>/dev/null) || developer=''
an_xcode() { compgen -G "${DOT_APPS_DIR:-/Applications}/Xcode*.app" | sort | sed -n 1p; }
xcode_ready() { [[ $developer == *.app/Contents/Developer && -x $developer/usr/bin/xcodebuild ]]; }
if xcode_ready; then
  app=${developer%/Contents/Developer}
  ok Xcode "${app##*/} selected"

  # The framework, not `xcodebuild -checkFirstLaunchStatus`: doctor runs no xcodebuild.
  if [[ ! -d ${DOT_XCODE_FRAMEWORKS:-/Library/Developer/PrivateFrameworks}/CoreSimulator.framework ]]; then
    fail components "Xcode has not installed its own components, which the simulators need. Run: dot apply"
  fi

  absent=() stale=() unread=() found=()
  for platform in "${platforms[@]}"; do
    version=$(sdk_version "${simulator[$platform]}")
    if ! has_runtime "$platform"; then
      absent+=("$platform")
    elif [[ -z $version ]]; then
      unread+=("$platform")
    elif has_sdk_runtime "$platform" "$version"; then
      found+=("$platform $version")
    else
      stale+=("$platform $version")
    fi
  done
  if ((${#absent[@]} > 0)); then
    fail runtimes "no ${absent[*]} simulator -- SweetPad lists no destination. Run: dot apply"
  fi
  for platform in "${stale[@]}"; do
    warn runtimes "no $platform simulator, which this Xcode builds for, only another one. Run: dot apply"
  done
  if ((${#unread[@]} > 0)); then
    warn runtimes "cannot tell which ${unread[*]} simulator this Xcode needs -- no versioned SDK under $developer/Platforms"
  fi
  if ((${#found[@]} == ${#platforms[@]})); then
    ok runtimes "${found[0]} and ${found[1]} simulators present"
  fi
else
  fail Xcode "no working Xcode is selected (xcode-select -p: ${developer:-nothing}) -- nothing can build an app"
  app=$(an_xcode) || app=''
  if [[ -n $app ]]; then
    app=$(printf '%q' "$app")
    dim "select it: sudo xcode-select -s $app"
    todo 90 apply Xcode 'accept its licence and select it; then come the simulators, several GB' \
      "sudo $app/Contents/Developer/usr/bin/xcodebuild -license accept" "sudo xcode-select -s $app"
  else
    dim 'install it (Apple ID, 10+ GB): xcodes install --latest --select --experimental-unxip'
    if command -v xcodes >/dev/null 2>&1; then
      todo 90 apply Xcode '10+ GB and your Apple ID; accepts the licence, turns on developer mode' \
        'xcodes install --latest --select --experimental-unxip'
    fi
  fi
  dim runtimes 'checked once Xcode is selected'
fi

have=$(installed_extensions) || have=''
missing=()
while IFS= read -r id; do
  if [[ -z $id || $id == '#'* ]]; then continue; fi
  grep -qxF "${id,,}" <<<"$have" || missing+=("$id")
done <"$extensions"

if ((${#missing[@]} == 0)); then
  ok extensions 'SweetPad and Swift installed in VS Code'
else
  fail extensions "not in VS Code: ${missing[*]} -- run: dot apply"
fi

claude=${DOT_CLAUDE_BIN:-claude}
have=$(installed_plugins) || have=''
names=() missing=()
while IFS= read -r id; do
  if [[ -z $id || $id == '#'* ]]; then continue; fi
  names+=("${id%@*}")
  grep -qxF "$id" <<<"$have" || missing+=("$id")
done <"$plugins"

if ((${#missing[@]} == 0)); then
  ok plugins "${names[*]} installed in Claude Code"
elif ! command -v "$claude" >/dev/null 2>&1; then
  dim plugins 'checked once the claude CLI is installed'
else
  fail plugins "not in Claude Code: ${missing[*]} -- run: dot apply"
fi
