#!/usr/bin/env bash
set -euo pipefail
source "${DOT_ROOT:?}/lib/dot.sh"

op_dir="$HOME/.config/op"
short=${op_dir/#$HOME/\~}

if [[ -d $op_dir ]]; then
  mode=$(stat -f '%Lp' "$op_dir")
elif [[ $DOT_DRY_RUN == 1 ]]; then
  # A real run links op/env first, and the linker's mkdir gives the umask's mode.
  mode=$(printf '%o' $((0777 & ~$(umask))))
else
  ok op "no $short to lock down"
  exit 0
fi

if [[ $mode == 700 ]]; then
  ok op "$short is 700"
  exit 0
fi

info chmod "$short $mode -> 700  (op refuses a folder others can open)"
if [[ $DOT_DRY_RUN == 1 ]]; then exit 0; fi
# op refuses its config dir, and every op:// reference, unless it is 700.
chmod 700 "$op_dir"
