#!/usr/bin/env bash
set -euo pipefail

pid=$PPID
while ((pid > 1)); do
  comm=$(ps -o comm= -p "$pid") || exit 0
  if [[ ${comm##*/} == claude ]]; then break; fi
  pid=$(ps -o ppid= -p "$pid" | tr -d ' ') || exit 0
done
((pid > 1)) || exit 0

# SessionStart also fires on resume, clear and compact, in the same process.
if pgrep -qf "^caffeinate -di -w $pid\$"; then exit 0; fi
nohup caffeinate -di -w "$pid" >/dev/null 2>&1 &
