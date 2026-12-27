#!/usr/bin/env bash
set -euo pipefail

screen_locked() { [[ $(ioreg -n Root -d1) == *'"IOConsoleLocked" = Yes'* ]]; }

watch() {
  local pid=$1 display=''
  trap 'kill $(jobs -p) 2>/dev/null || :' EXIT
  trap 'exit 0' TERM
  caffeinate -i -w "$pid" &
  while ps -p "$pid" >/dev/null; do
    if screen_locked; then
      if [[ -n $display ]]; then kill "$display" 2>/dev/null || :; fi
      display=''
    elif [[ -z $display ]]; then
      caffeinate -d -w "$pid" &
      display=$!
    fi
    sleep 5
  done
}

if [[ ${1:-} == --watch ]]; then
  watch "$2"
  exit 0
fi

pid=$PPID
while ((pid > 1)); do
  comm=$(ps -o comm= -p "$pid") || exit 0
  if [[ ${comm##*/} == claude ]]; then break; fi
  pid=$(ps -o ppid= -p "$pid" | tr -d ' ') || exit 0
done
((pid > 1)) || exit 0

# SessionStart also fires on resume, clear and compact, in the same process.
if pgrep -qf "keep-awake\.sh --watch $pid\$"; then exit 0; fi
nohup "$0" --watch "$pid" >/dev/null 2>&1 &
