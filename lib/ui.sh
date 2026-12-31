# shellcheck shell=bash

# Settled at source time, the last moment stdout is still the terminal.
if [[ ${DOT_COLOR:-} == 1 ]]; then
  __ui_colour=1
elif [[ ${DOT_COLOR:-} == 0 || -n ${NO_COLOR:-} || ! -t 1 || ${TERM:-} == dumb ]]; then
  __ui_colour=0
else
  __ui_colour=1
fi

if ((__ui_colour)); then
  __C_RESET=$'\033[0m'
  __C_DIM=$'\033[2m'
  __C_BOLD=$'\033[1m'
  __C_RED=$'\033[31m'
  __C_GREEN=$'\033[32m'
  __C_YELLOW=$'\033[33m'
  __C_BLUE=$'\033[34m'
else
  __C_RESET='' __C_DIM='' __C_BOLD='' __C_RED='' __C_GREEN='' __C_YELLOW='' __C_BLUE=''
fi
unset __ui_colour

__UI_STRIP_SGR="s/$(printf '\033')\[[0-9;]*[mFK]//g"
__UI_FRAME_SED="/$(printf '\033')\[28m/b"

__ui_locale=${LC_ALL:-${LC_CTYPE:-${LANG:-}}}
if [[ ${DOT_ASCII:-} == 1 ]] ||
  [[ $__ui_locale != *UTF-8* && $__ui_locale != *UTF8* && $__ui_locale != *utf8* ]]; then
  __G_OK='+' __G_FAIL='x' __G_WARN='!' __G_INFO='>' __G_STEP='*' __G_RULE='-'
  __G_MORE='...' __G_SPIN="|/-\\" __G_BAR='#' __G_BAR_HALF='#' __G_BAR_EMPTY='-'
  __G_ON='*' __G_OFF='o' __G_DOT='-'
else
  __G_OK='✓' __G_FAIL='✗' __G_WARN='▲' __G_INFO='→' __G_STEP='▸' __G_RULE='─'
  __G_MORE='…' __G_SPIN='⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏' __G_BAR='━' __G_BAR_HALF='╸' __G_BAR_EMPTY='━'
  __G_ON='●' __G_OFF='○' __G_DOT='·'
fi
unset __ui_locale

# Settled at source time like colour: a hook's stdout is a pipe, so only the
# driver that owns the terminal ever draws.
if [[ ${DOT_PROGRESS:-} == 1 ]]; then
  __UI_LIVE=1
elif [[ ${DOT_PROGRESS:-} == 0 || ! -t 1 || ${TERM:-} == dumb ]]; then
  __UI_LIVE=0
else
  __UI_LIVE=1
fi

# A frame is a whole line, so it keeps its place in the transcript's
# line-buffered stream; the transcript drops any line carrying this tag.
__UI_FRAME=$'\033[28m'

if [[ -n ${DOT_COLUMNS:-} ]]; then
  __UI_COLS=$DOT_COLUMNS
elif [[ -n ${COLUMNS:-} ]]; then
  __UI_COLS=$COLUMNS
elif [[ -t 1 ]]; then
  # Not tput: it needs a TERM it knows, and complains on screen about any other.
  __UI_COLS=$({ stty size </dev/tty; } 2>/dev/null) || __UI_COLS=80
  __UI_COLS=${__UI_COLS#* }
  [[ $__UI_COLS != 0 ]] || __UI_COLS=80
else
  __UI_COLS=80
fi
[[ $__UI_COLS =~ ^[0-9]{1,4}$ ]] || __UI_COLS=80
__UI_COLS=$((10#$__UI_COLS))
((__UI_COLS >= 40)) || __UI_COLS=40
((__UI_COLS <= 100)) || __UI_COLS=100

__UI_LABEL_W=12
__UI_GROUP_W=14

DOT_UI_INDENT=${DOT_UI_INDENT:-}
export DOT_UI_INDENT

ui_nest() {
  DOT_UI_INDENT+='  '
  export DOT_UI_INDENT
}

ui_unnest() {
  DOT_UI_INDENT=${DOT_UI_INDENT%'  '}
  export DOT_UI_INDENT
}

DOT_FAILURES=0
DOT_WARNINGS=0

# 3, not 2: bash owns 2 for syntax errors.
DOT_STATUS_WARN=3

__UI_RS=$'\036'
__UI_FS=$'\037'

__ui_line() {
  local sev=$1 label=''
  shift
  if (($# > 1)); then
    label=$1
    shift
  fi

  if [[ -n ${DOT_UI_RECORDS:-} ]]; then
    printf '%s%s%s%s%s%s\n' "$__UI_RS" "$sev" "$__UI_FS" "$label" "$__UI_FS" "$*"
    return 0
  fi
  # A group's renderer tallies its own; this is a change made between groups.
  if [[ $sev == info && -n $__UI_TALLY ]]; then
    printf '%s\t%s\n' "$label" "${*%% *}" >>"$__UI_TALLY"
  fi
  ui_unwatch
  __ui_render "$sev" "$label" "$*"
}

__ui_fit() {
  local text=$1 room=$2
  if ((room < ${#__G_MORE} + 1)); then room=$((${#__G_MORE} + 1)); fi
  if ((${#text} <= room)); then
    printf '%s' "$text"
  else
    printf '%s%s' "${text:0:room-${#__G_MORE}}" "$__G_MORE"
  fi
}

# A message may end in a tab and a short note, which goes flush right.
__ui_render() {
  local sev=$1 label=$2 msg=$3 width=${4:-$__UI_LABEL_W} glyph colour body
  local right='' room pad

  if [[ $msg == *$'\t'* ]]; then
    right=${msg#*$'\t'}
    msg=${msg%%$'\t'*}
  fi

  case $sev in
    ok) glyph=$__G_OK colour=$__C_GREEN ;;
    fail) glyph=$__G_FAIL colour=$__C_RED ;;
    warn) glyph=$__G_WARN colour=$__C_YELLOW ;;
    info) glyph=$__G_INFO colour=$__C_BLUE ;;
    step) glyph=$__G_STEP colour=$__C_BOLD ;;
    *) glyph=' ' colour='' ;;
  esac

  if [[ -n $label ]]; then
    printf -v body '%-*s %s' "$width" "$label" "$msg"
  else
    body=$msg
  fi

  if [[ -n $right ]]; then
    room=$((__UI_COLS - ${#DOT_UI_INDENT} - 4 - ${#right} - 2))
    body=$(__ui_fit "$body" "$room")
    # Padded by hand: printf pads bytes, and a middle dot is two of them.
    printf -v pad '%*s' $((room - ${#body} + 2)) ''
    body+="$pad$__C_DIM$right$__C_RESET"
  fi

  if [[ $sev == dim || $sev == unasked ]]; then
    printf '%s    %s%s%s\n' "$DOT_UI_INDENT" "$__C_DIM" "$body" "$__C_RESET"
  elif [[ $sev == say ]]; then
    printf '%s    %s\n' "$DOT_UI_INDENT" "$body"
  else
    printf '%s  %s%s%s %s\n' "$DOT_UI_INDENT" "$colour" "$glyph" "$__C_RESET" "$body"
  fi
}

ui_cell() { printf '%-*s' "$1" "$2"; }

say() { __ui_line say "$@"; }
dim() { __ui_line dim "$@"; }
ok() { __ui_line ok "$@"; }
info() { __ui_line info "$@"; }
# A check not made, for a reason already reported: never green, never a finding.
unasked() { __ui_line unasked "$@"; }

warn() {
  __ui_line warn "$@" >&2
  DOT_WARNINGS=$((DOT_WARNINGS + 1))
}

fail() {
  __ui_line fail "$@" >&2
  DOT_FAILURES=$((DOT_FAILURES + 1))
}

# A step only the user can take, declared by a doctor hook beside its `warn`:
# todo ORDER KIND LABEL WHY [COMMAND...]. It is a record and nothing else; the
# kinds are in __finish_step (bin/dot).
todo() {
  local order=$1 kind=$2 label=$3 why=$4 one
  shift 4
  [[ -n ${DOT_UI_RECORDS:-} ]] || return 0
  printf '%s%s%s%s%s%s%s%s%s%s' "$__UI_RS" todo "$__UI_FS" "$order" "$__UI_FS" "$kind" \
    "$__UI_FS" "$label" "$__UI_FS" "$why"
  for one in "$@"; do printf '%s%s' "$__UI_FS" "$one"; done
  printf '\n'
}

heading() {
  local title=$1 note=${2:-} tone=${3:-} left right fill n colour=''

  left="$__G_RULE$__G_RULE $title "
  if [[ -n $note ]]; then right=" $note"; else right=''; fi
  if [[ $tone == warn ]]; then colour=$__C_YELLOW$__C_BOLD; fi

  n=$((__UI_COLS - ${#left} - ${#right}))
  if ((n < 1)) && [[ $right == *' -- '* ]]; then
    right=${right%% -- *}
    n=$((__UI_COLS - ${#left} - ${#right}))
  fi
  if ((n < 1)) && [[ -n $right ]]; then
    right=" $(__ui_fit "${right:1}" $((__UI_COLS - ${#left} - 2)))"
    n=$((__UI_COLS - ${#left} - ${#right}))
  fi
  if ((n < 1)); then
    left="$__G_RULE$__G_RULE $(__ui_fit "$title" $((__UI_COLS - 5 - ${#right}))) "
    n=$((__UI_COLS - ${#left} - ${#right}))
  fi
  ((n > 0)) || n=1
  printf -v fill '%*s' "$n" ''
  fill=${fill// /$__G_RULE}

  printf '\n%s%s%s%s%s%s%s%s\n' \
    "$__C_BOLD" "$left" "$__C_RESET$__C_DIM" "$fill" "$__C_RESET" \
    "$colour" "$right" "${colour:+$__C_RESET}"
}

step() {
  local i=$1 n=$2 name=$3 note=${4:-} counter=''
  if [[ -n $i ]]; then printf -v counter '[%s/%s] ' "$i" "$n"; fi
  printf '\n%s  %s%s%s %s%s%s%s%-*s%s %s%s%s\n' \
    "$DOT_UI_INDENT" "$__C_BOLD" "$__G_STEP" "$__C_RESET" \
    "$__C_DIM" "$counter" "$__C_RESET" \
    "$__C_BOLD" "$__UI_GROUP_W" "$name" "$__C_RESET" \
    "$__C_DIM" "$note" "$__C_RESET"
}

ui_elapsed() {
  local s=$1
  if ((s >= 60)); then
    printf '%dm%02ds' $((s / 60)) $((s % 60))
  else
    printf '%ds' "$s"
  fi
}

# Microseconds. Digits only: EPOCHREALTIME takes the locale's decimal mark.
ui_now() { printf '%s\n' "${EPOCHREALTIME//[!0-9]/}"; }

ui_duration() {
  local us=$1 s tenths
  ((us >= 0)) || us=0
  s=$((us / 1000000))
  if ((s >= 60)); then
    ui_elapsed "$s"
  else
    tenths=$((us / 100000 % 10))
    printf '%d.%ds' "$s" "$tenths"
  fi
}

ui_megabytes() {
  local bytes=$1
  if ((bytes >= 10000000)); then
    printf '%d MB' $((bytes / 1000000))
  else
    printf '%d.%d MB' $((bytes / 1000000)) $((bytes / 100000 % 10))
  fi
}

__ui_quoted() {
  local text
  printf -v text '%s      %s%s%s' "$DOT_UI_INDENT" "$__C_DIM" "$1" "$__C_RESET"
  if [[ -z ${DOT_UI_RECORDS:-} && -n $__UI_WATCH ]]; then
    printf '%s\n' "$text" >&"$__UI_WATCH"
  else
    printf '%s\n' "$text"
  fi
}

# Shows another program's lines, less those PARSER takes: a function that is
# given each one, says what it knows with ui_at, and returns 0 to keep it quiet.
ui_quote() {
  local parser=${1:-} line
  # -u: tr holds back what it writes to a pipe, for minutes at a download's pace.
  tr -u '\r' '\n' | while IFS= read -r line || [[ -n $line ]]; do
    if [[ -n $parser ]] && "$parser" "$line"; then continue; fi
    __ui_quoted "$line"
  done
}

# The one progress line. Whatever runs says what it is doing, and how far it is
# when it knows; whoever owns the terminal draws it, and keeps it moving.
__UI_WATCH=''
__UI_WATCH_PID=''

__ui_send() {
  local record
  printf -v record "%s$__UI_FS" "$@"
  record=$__UI_RS${record%"$__UI_FS"}
  if [[ -n ${DOT_UI_RECORDS:-} ]]; then
    printf '%s\n' "$record"
  elif [[ -n $__UI_WATCH ]]; then
    printf '%s\n' "$record" >&"$__UI_WATCH"
  fi
}

# ui_busy VERB WHAT: starts the line over. Any ok, info, warn or fail ends it.
ui_busy() { __ui_send busy "$1" "${2:-}"; }

# ui_at GOT TOTAL UNIT [WHAT]: bytes, count or percent; a TOTAL of 0 is unknown.
ui_at() { __ui_send at "$1" "$2" "$3" "${4:-}"; }

# Draws nothing until the next ui_busy: for a prompt that is about to come.
ui_pause() { __ui_send pause; }

# The same line outside a group, until ui_unwatch. What the caller prints itself
# must wait for that; __ui_line and die see to it.
ui_watch() {
  ((__UI_LIVE)) || return 0
  if [[ -z ${DOT_UI_RECORDS:-} && -z $__UI_WATCH ]]; then
    exec {__UI_WATCH}> >(__ui_watching)
    __UI_WATCH_PID=$!
  fi
  ui_busy "$1" "${2:-}"
}

ui_unwatch() {
  local pid=$__UI_WATCH_PID
  if [[ -z $__UI_WATCH || $BASHPID != "$$" ]]; then return 0; fi
  # Said, not only closed: a child may still hold the pipe.
  __ui_send stop
  exec {__UI_WATCH}>&-
  __UI_WATCH='' __UI_WATCH_PID=''
  wait "$pid" 2>/dev/null || true
}

__ui_watching() {
  local line held=0 name='' outside=1
  __ui_live_reset
  while __ui_next; do
    if [[ $line == "${__UI_RS}stop"* ]]; then break; fi
    if [[ $line == "$__UI_RS"* ]]; then
      __ui_live_record "${line#"$__UI_RS"}" || true
    else
      __ui_unframe
      printf '%s\n' "$line"
    fi
  done
  __ui_unframe
}

__ui_live_reset() {
  __L_VERB='' __L_WHAT='' __L_PAUSED=0 __L_FRAMED=0 __L_TICK=0
  __ui_live_begin
  __L_DRAWN=$__L_BEGAN
}

__ui_live_begin() {
  __L_GOT=0 __L_TOTAL=0 __L_UNIT='' __L_RATE=0 __L_FIRST=0 __L_FIRST_AT=0
  __L_BEGAN=${EPOCHREALTIME//[!0-9]/}
}

# 0 when the record was about the progress line.
__ui_live_record() {
  local sev verb got total unit what now
  IFS=$__UI_FS read -r sev verb what <<<"$1"
  case $sev in
    busy)
      __L_VERB=$verb __L_WHAT=$what __L_PAUSED=0
      __ui_live_begin
      __ui_draw
      ;;
    at)
      IFS=$__UI_FS read -r _ got total unit what <<<"$1"
      [[ $got =~ ^[0-9]+$ && $total =~ ^[0-9]+$ ]] || return 0
      now=${EPOCHREALTIME//[!0-9]/}
      # A file renamed as it ends is missed by one look; that is not going back.
      if [[ $unit != "$__L_UNIT" ]] || ((got > __L_GOT)); then __L_GOT=$got; fi
      __L_TOTAL=$total __L_UNIT=$unit
      if [[ -n $what ]]; then __L_WHAT=$what; fi
      if ((__L_FIRST_AT == 0 && got > 0)); then
        __L_FIRST=$got __L_FIRST_AT=$now
      elif ((__L_FIRST_AT && now - __L_FIRST_AT > 500000)); then
        __L_RATE=$(((__L_GOT - __L_FIRST) * 1000000 / (now - __L_FIRST_AT)))
      fi
      __ui_draw_due
      ;;
    pause)
      __L_PAUSED=1
      __ui_unframe
      ;;
    *) return 1 ;;
  esac
}

# Sets the caller's `line`, and draws for as long as none comes.
__ui_next() {
  local chunk status
  line=''
  while true; do
    chunk='' status=0
    if ((__UI_LIVE)); then
      # In an `if`, so set -e survives a timeout; a timeout can split a line.
      if IFS= read -r -t 0.25 chunk; then :; else status=$?; fi
    else
      IFS= read -r chunk || status=$?
    fi
    line+=$chunk
    if ((status > 128)); then
      __ui_draw_due
      continue
    fi
    ((status == 0)) || [[ -n $line ]]
    return
  done
}

__ui_unframe() {
  if ((__L_FRAMED)); then printf '\033[F\033[2K'; fi
  __L_FRAMED=0
}

__ui_draw_due() {
  local now=${EPOCHREALTIME//[!0-9]/}
  if ((now - __L_DRAWN >= 200000)); then __ui_draw; fi
}

# sudo turns echo off before it asks, and a frame would wipe its question away.
__ui_prompting() {
  local state
  state=$({ stty -a <"${DOT_TTY:-/dev/tty}"; } 2>/dev/null) || return 1
  [[ $state == *' -echo '* ]]
}

__ui_draw() {
  local label=${__L_VERB:-working} what=$__L_WHAT width=$__UI_LABEL_W indent="$DOT_UI_INDENT    "
  ((__UI_LIVE)) || return 0
  __L_DRAWN=${EPOCHREALTIME//[!0-9]/}
  ((__L_PAUSED == 0)) || return 0
  if __ui_prompting; then
    __L_FRAMED=0
    return 0
  fi
  if ((held)); then
    what="${__L_VERB:-checking}${what:+ $what}"
    label=$name
  fi
  if ((held || ${outside:-0})); then width=$__UI_GROUP_W indent=$DOT_UI_INDENT; fi
  if ((__L_FRAMED)); then printf '\033[F'; fi
  printf '\033[2K%s' "$__UI_FRAME"
  __ui_bar "$indent" "$width" "$label" "$what" $((__L_DRAWN - __L_BEGAN))
  __L_FRAMED=1 __L_TICK=$((__L_TICK + 1))
}

# Always the same parts in the same order: what, bar, how far, how fast, time.
# A frame that wraps leaves a row the next one cannot reach to overwrite, so
# what does not fit is left out: the speed first, then the amount, then the time.
__ui_bar() {
  local indent=$1 width=$2 label=$3 what=$4 us=$5
  local got=$__L_GOT total=$__L_TOTAL secs=$((us / 1000000)) room bar=20 w at span
  local far='' amount='' speed='' clock before on half='' after

  ((__UI_COLS >= 90)) || bar=12
  ((__UI_COLS >= 60)) || bar=6
  room=$((__UI_COLS - ${#indent} - width - 6 - bar))
  printf -v clock '  %d:%02d' $((secs / 60)) $((secs % 60))
  if ((got > total && total > 0)); then got=$total; fi

  if ((total > 0)); then printf -v far '  %3d%%' $((got * 100 / total)); fi
  case $__L_UNIT in
    count) amount="  $got/$total" ;;
    bytes)
      if ((total > 0)); then
        amount="  $((got / 1000000))/$(ui_megabytes "$total")"
      elif ((got > 0)); then
        amount="  $(ui_megabytes "$got")"
      fi
      if ((__L_RATE > 0)); then
        speed="  $(ui_megabytes "$__L_RATE")/s"
        if ((total > got)); then clock="  ~$(ui_elapsed $(((total - got) / __L_RATE + 1)))"; fi
      fi
      ;;
  esac

  w=$((room - ${#far} - 2))
  if ((w > 32)); then w=32; fi
  if [[ -n $what ]]; then what="$(__ui_fit "$what" "$w")  "; fi
  room=$((room - ${#what} - ${#far}))
  if ((${#amount} + ${#speed} + ${#clock} > room)); then speed=''; fi
  if ((${#amount} + ${#clock} > room)); then amount=''; fi
  if ((${#clock} > room)); then clock=''; fi

  if ((total > 0)); then
    at=0 w=$((got * bar / total))
    if (((got * bar * 2 / total) % 2)) && ((w < bar)); then half=$__G_BAR_HALF; fi
  else
    w=$((bar / 4)) span=$((bar - bar / 4))
    at=$((__L_TICK % (2 * span)))
    if ((at > span)); then at=$((2 * span - at)); fi
  fi
  printf -v before '%*s' "$at" ''
  printf -v on '%*s' "$w" ''
  printf -v after '%*s' $((bar - at - w - ${#half})) ''
  printf -v label '%-*s' "$width" "$(__ui_fit "$label" "$width")"
  printf '%s  %s%s%s %s %s%s%s%s%s%s%s%s%s%s%s\n' "$indent" \
    "$__C_BLUE" "${__G_SPIN:__L_TICK%${#__G_SPIN}:1}" "$__C_RESET" "$label" "$what" \
    "$__C_DIM" "${before// /$__G_BAR_EMPTY}" "$__C_RESET" \
    "$__C_GREEN" "${on// /$__G_BAR}$half" "$__C_RESET" \
    "$__C_DIM" "${after// /$__G_BAR_EMPTY}" "$far$amount$speed$clock" "$__C_RESET"
}

# The driver's side of a module while it applies: held back while every record
# is good news, so a module with nothing to do costs one line; let out the
# moment something changes, so a slow install is watched rather than awaited.
__UI_TALLY=''

__ui_lg_item() {
  local DOT_UI_INDENT="$DOT_UI_INDENT    "
  __ui_render "$@"
}

__ui_lg_open() {
  local entry room
  ((held)) || return 0
  __ui_unframe
  held=0
  room=$((__UI_COLS - ${#DOT_UI_INDENT} - 4 - __UI_GROUP_W - 1))
  printf '%s  %s%s %-*s%s %s%s%s\n' "$DOT_UI_INDENT" "$__C_BOLD" "$__G_STEP" \
    "$__UI_GROUP_W" "$name" "$__C_RESET" "$__C_DIM" "$(__ui_fit "$note" "$room")" "$__C_RESET"
  for entry in ${kept[@]+"${kept[@]}"}; do
    __ui_lg_item "${entry%%"$__UI_FS"*}" "$(__ui_lg_field 1 "$entry")" "$(__ui_lg_field 2 "$entry")"
  done
  kept=()
}

__ui_lg_field() {
  local n=$1 rest=$2
  rest=${rest#*"$__UI_FS"}
  if ((n == 2)); then rest=${rest#*"$__UI_FS"}; else rest=${rest%%"$__UI_FS"*}; fi
  printf '%s' "$rest"
}

# A record can follow another program's partial line, and a stream can end
# without a newline; read whole, either would hide the record or lose the text.
__ui_lines() {
  local line rest
  while IFS= read -r line || [[ -n $line ]]; do
    while [[ ${line:1} == *"$__UI_RS"* ]]; do
      rest=${line:1}
      printf '%s\n' "${line:0:1}${rest%%"$__UI_RS"*}"
      line=$__UI_RS${rest#*"$__UI_RS"}
    done
    printf '%s\n' "$line"
  done
}

# The renderer runs in the background, so what its folds change in the tallies
# goes back through a file, for ui_settle in the driver's shell.
ui_settle() {
  local file=$1 dfail=0 dwarn=0
  if [[ -s $file ]]; then IFS=$'\t' read -r dfail dwarn <"$file"; fi
  rm -f "$file"
  DOT_FAILURES=$((DOT_FAILURES + dfail))
  DOT_WARNINGS=$((DOT_WARNINGS + dwarn))
}

__ui_lg_change() {
  changes=$((changes + 1))
  if [[ -n $__UI_TALLY ]]; then printf '%s\t%s\n' "$1" "$2" >>"$__UI_TALLY"; fi
}

ui_live_group() {
  local name=$1 note=$2 settle=${3:-} start line rest sev label msg text
  local held=1 changes=0 fails=0 warns=0
  local in_fold=0 fold_fail=0 fold_warn=0 dfail=0 dwarn=0
  local -a kept=() said=()
  start=$(ui_now)

  __ui_live_reset
  while __ui_next; do
    if [[ $line != "$__UI_RS"* ]]; then
      [[ -n $line ]] || continue
      __ui_lg_open
      __ui_unframe
      printf '%s\n' "$line"
      continue
    fi

    rest=${line#"$__UI_RS"}
    if __ui_live_record "$rest"; then continue; fi
    sev=${rest%%"$__UI_FS"*}
    rest=${rest#*"$__UI_FS"}
    case $sev in
      ok | info | warn | fail)
        __L_VERB='' __L_WHAT=''
        __ui_live_begin
        ;;
    esac
    case $sev in
      foldopen)
        in_fold=1 fold_fail=0 fold_warn=0
        continue
        ;;
      foldshut)
        label=${rest%%"$__UI_FS"*}
        msg=${rest#*"$__UI_FS"}
        dfail=$((dfail + fold_fail)) dwarn=$((dwarn + fold_warn))
        in_fold=0
        if [[ $label == fail ]] && ((fold_fail == 0)); then
          sev=fail
        elif [[ $label == warn ]] && ((fold_fail + fold_warn == 0)); then
          sev=warn
        else
          case $label in
            fail) dfail=$((dfail - 1)) ;;
            warn) dwarn=$((dwarn - 1)) ;;
          esac
          continue
        fi
        label=''
        ;;
      *)
        label=${rest%%"$__UI_FS"*}
        msg=${rest#*"$__UI_FS"}
        ;;
    esac

    if ((held)) && [[ $sev == ok || $sev == dim ]]; then
      kept+=("$sev$__UI_FS$label$__UI_FS$msg")
      if [[ $sev == ok ]]; then said+=("${msg%%$'\t'*}"); fi
      continue
    fi

    case $sev in
      info)
        # These end in an `installed` line or a failure, and only the first is a change.
        case ${DOT_DRY_RUN:-0}:$label in
          0:install | 0:extension | 0:plugin) ;;
          *) __ui_lg_change "$label" "${msg%% *}" ;;
        esac
        ;;
      ok)
        if [[ $label == installed ]]; then
          case ${msg%% *} in
            cask | formula) __ui_lg_change install "${msg%% *}" ;;
            *) __ui_lg_change "${msg%% *}" '' ;;
          esac
        fi
        ;;
      fail) fails=$((fails + 1)) fold_fail=$((fold_fail + in_fold)) ;;
      warn) warns=$((warns + 1)) fold_warn=$((fold_warn + in_fold)) ;;
    esac
    __ui_lg_open
    __ui_unframe
    __ui_lg_item "$sev" "$label" "$msg"
  done < <(__ui_lines)

  if [[ -n $settle ]]; then printf '%s\t%s\n' "$dfail" "$dwarn" >"$settle"; fi
  msg=$(ui_duration $(($(ui_now) - start)))
  __ui_unframe
  if ((held)); then
    if ((${#said[@]})); then
      text=$(ui_join "${said[@]}")
    else
      text=$note
    fi
    __ui_render ok "$name" "$text"$'\t'"$msg" "$__UI_GROUP_W"
    return 0
  fi

  if ((fails)); then
    __ui_lg_item fail '' "$(ui_count "$fails" problem)"$'\t'"$msg"
  elif ((warns)); then
    __ui_lg_item warn '' "$(ui_count "$warns" warning)"$'\t'"$msg"
  elif ((changes)); then
    __ui_lg_item ok '' "$(ui_count "$changes" change)"$'\t'"$msg"
  else
    __ui_lg_item ok '' "done"$'\t'"$msg"
  fi
}

# Reads what every group's changes were, from the tally file, as one line.
ui_changes() {
  local file=$1 label word n=0 casks=0 formulae=0 runtimes=0 extensions=0 plugins=0 links=0 moved=0 written=0 part
  local -A other=()
  local -a parts=() order=()
  [[ -f $file ]] || return 0
  while IFS=$'\t' read -r label word; do
    n=$((n + 1))
    case $label in
      install)
        if [[ $word == cask ]]; then casks=$((casks + 1)); else formulae=$((formulae + 1)); fi
        ;;
      link | relink) links=$((links + 1)) ;;
      backup) moved=$((moved + 1)) ;;
      write) written=$((written + 1)) ;;
      runtime) runtimes=$((runtimes + 1)) ;;
      extension) extensions=$((extensions + 1)) ;;
      plugin) plugins=$((plugins + 1)) ;;
      *)
        [[ -n ${other[$label]:-} ]] || order+=("$label")
        other[$label]=$((${other[$label]:-0} + 1))
        ;;
    esac
  done <"$file"
  ((n)) || return 0

  ((casks)) && parts+=("$(ui_count "$casks" cask)")
  ((formulae)) && parts+=("$(ui_count "$formulae" formula)")
  ((runtimes)) && parts+=("$(ui_count "$runtimes" runtime)")
  ((extensions)) && parts+=("$(ui_count "$extensions" extension)")
  ((plugins)) && parts+=("$(ui_count "$plugins" plugin)")
  ((links)) && parts+=("$(ui_count "$links" link)")
  ((written)) && parts+=("$(ui_count "$written" file) written")
  ((moved)) && parts+=("$moved moved to backups")
  for label in ${order[@]+"${order[@]}"}; do parts+=("${other[$label]} $label"); done
  printf '%s\t%s\n' "$n" "$(ui_join "${parts[@]}")"
}

DOT_PROBLEMS=()
DOT_TODOS=()
DOT_GROUPS_CLEAN=0
DOT_GROUPS_TOTAL=0
DOT_GROUPS_UNASKED=0

ui_forget_groups() {
  DOT_PROBLEMS=() DOT_TODOS=()
  DOT_GROUPS_CLEAN=0 DOT_GROUPS_TOTAL=0 DOT_GROUPS_UNASKED=0
}

ui_group() {
  local name=$1 note=$2 file=$3
  local line sev label msg rest entry counted raw=0
  local -a detail=()
  local worst='ok' news=0
  local in_fold=0 fold_fail=0 fold_warn=0 add_fail=0 add_warn=0
  local room=$((__UI_COLS - ${#DOT_UI_INDENT} - 5 - __UI_GROUP_W))

  while IFS= read -r line; do
    if [[ $line != "$__UI_RS"* ]]; then
      if [[ -n $line ]]; then
        detail+=("raw$__UI_FS$__UI_FS${line//$'\t'/  }")
        raw=1
      fi
      continue
    fi
    rest=${line#"$__UI_RS"}
    sev=${rest%%"$__UI_FS"*}
    rest=${rest#*"$__UI_FS"}

    case $sev in
      busy | at | pause) continue ;;
      todo)
        # The order first, so the list sorts as text; then the group it came from.
        DOT_TODOS+=("${rest%%"$__UI_FS"*}$__UI_FS$name$__UI_FS${rest#*"$__UI_FS"}")
        continue
        ;;
      foldopen)
        in_fold=1 fold_fail=0 fold_warn=0
        continue
        ;;
      foldshut)
        counted=${rest%%"$__UI_FS"*}
        msg=${rest#*"$__UI_FS"}
        case $counted in
          fail)
            if ((fold_fail > 0)); then
              DOT_FAILURES=$((DOT_FAILURES - 1))
            else
              detail+=("fail$__UI_FS$__UI_FS$msg")
            fi
            ;;
          warn)
            if ((fold_fail + fold_warn > 0)); then
              DOT_WARNINGS=$((DOT_WARNINGS - 1))
            else
              detail+=("warn$__UI_FS$__UI_FS$msg")
            fi
            ;;
        esac
        add_fail=$((add_fail + fold_fail))
        add_warn=$((add_warn + fold_warn))
        in_fold=0 fold_fail=0 fold_warn=0
        continue
        ;;
    esac

    detail+=("$sev$__UI_FS$rest")
    if ((in_fold)); then
      case $sev in
        fail) fold_fail=$((fold_fail + 1)) ;;
        warn) fold_warn=$((fold_warn + 1)) ;;
      esac
    fi
  done < <(__ui_lines <"$file")

  DOT_FAILURES=$((DOT_FAILURES + add_fail))
  DOT_WARNINGS=$((DOT_WARNINGS + add_warn))

  for entry in ${detail[@]+"${detail[@]}"}; do
    sev=${entry%%"$__UI_FS"*}
    rest=${entry#*"$__UI_FS"}
    label=${rest%%"$__UI_FS"*}
    msg=${rest#*"$__UI_FS"}

    if [[ $label == "$name" ]]; then label=''; fi

    case $sev in
      fail)
        worst='fail'
        DOT_PROBLEMS+=("fail$__UI_FS$name$__UI_FS${label:+$label: }$msg")
        ;;
      warn)
        [[ $worst == fail ]] || worst='warn'
        DOT_PROBLEMS+=("warn$__UI_FS$name$__UI_FS${label:+$label: }$msg")
        ;;
      unasked) [[ $worst != ok ]] || worst='unasked' ;;
      info) news=1 ;;
    esac
  done

  DOT_GROUPS_TOTAL=$((DOT_GROUPS_TOTAL + 1))
  if [[ $worst == unasked ]]; then DOT_GROUPS_UNASKED=$((DOT_GROUPS_UNASKED + 1)); fi
  if [[ $worst == ok ]]; then
    DOT_GROUPS_CLEAN=$((DOT_GROUPS_CLEAN + 1))
    if [[ -n ${DOT_UI_HIDE_CLEAN:-} && -z ${DOT_VERBOSE:-} && $raw == 0 ]]; then return 0; fi
    note=$(__ui_checked "$name" "$note" "$room" ${detail[@]+"${detail[@]}"})
  fi

  __ui_render "$worst" "$name" "$(__ui_fit "$note" "$room")" "$__UI_GROUP_W"
  if [[ $worst != ok ]] || ((raw || news)) || [[ -n ${DOT_VERBOSE:-} ]]; then
    __ui_detail ${detail[@]+"${detail[@]}"}
  fi
}

# A clean group names what passed rather than repeating its description, and
# drops whole names rather than cutting one.
__ui_checked() {
  local name=$1 note=$2 room=$3 entry sev label out more i
  local -a names=()
  local -A seen=()
  shift 3
  for entry in "$@"; do
    sev=${entry%%"$__UI_FS"*}
    entry=${entry#*"$__UI_FS"}
    label=${entry%%"$__UI_FS"*}
    [[ $sev == ok && -n $label && $label != "$name" && -z ${seen[$label]:-} ]] || continue
    seen[$label]=1
    names+=("$label")
  done
  if ((${#names[@]} == 0)); then
    printf '%s\n' "$note"
    return 0
  fi
  out=${names[0]}
  for ((i = 1; i < ${#names[@]}; i++)); do
    more=''
    if ((i < ${#names[@]} - 1)); then more=" +$((${#names[@]} - i - 1))"; fi
    if ((${#out} + 3 + ${#names[i]} + ${#more} > room)); then
      out+=" +$((${#names[@]} - i))"
      break
    fi
    out+=" $__G_DOT ${names[i]}"
  done
  printf '%s\n' "$out"
}

__ui_detail() {
  local entry sev label msg
  ui_nest
  ui_nest
  for entry in "$@"; do
    sev=${entry%%"$__UI_FS"*}
    entry=${entry#*"$__UI_FS"}
    label=${entry%%"$__UI_FS"*}
    msg=${entry#*"$__UI_FS"}

    if [[ $sev == ok && -z ${DOT_VERBOSE:-} ]]; then
      continue
    fi
    if [[ $sev == raw ]]; then
      __ui_render dim '' "$msg"
    else
      __ui_render "$sev" "$label" "$msg"
    fi
  done
  ui_unnest
  ui_unnest
}

__UI_PROBLEM_CAP=10

ui_problems() {
  local entry sev group msg want n=0 hidden=0
  ((${#DOT_PROBLEMS[@]})) || return 0

  ui_nest
  ui_nest
  for want in fail warn; do
    for entry in "${DOT_PROBLEMS[@]}"; do
      sev=${entry%%"$__UI_FS"*}
      [[ $sev == "$want" ]] || continue
      entry=${entry#*"$__UI_FS"}
      group=${entry%%"$__UI_FS"*}
      msg=${entry#*"$__UI_FS"}
      if ((n >= __UI_PROBLEM_CAP)) && [[ -z ${DOT_VERBOSE:-} ]]; then
        hidden=$((hidden + 1))
        continue
      fi
      n=$((n + 1))
      __ui_render "$sev" "$group" "$msg" "$__UI_GROUP_W"
    done
  done
  if ((hidden > 0)); then
    __ui_render dim '' "and $hidden more above -- all of them: dot doctor --verbose"
  fi
  ui_unnest
  ui_unnest
}

ui_count() {
  if (($1 == 1)); then printf '%s %s' "$1" "$2"; else printf '%s %ss' "$1" "$2"; fi
}

ui_verdict() {
  local good=$1 unit=${2:-group} line='' more=$((DOT_FAILURES + DOT_WARNINGS - ${#DOT_PROBLEMS[@]}))

  if ((DOT_FAILURES > 0)); then
    line=$(ui_count "$DOT_FAILURES" problem)
    if ((DOT_WARNINGS > 0)); then line+=", $(ui_count "$DOT_WARNINGS" warning)"; fi
  elif ((DOT_WARNINGS > 0)); then
    line=$(ui_count "$DOT_WARNINGS" warning)
  fi

  if ((DOT_GROUPS_TOTAL > 0 && DOT_FAILURES + DOT_WARNINGS > 0)) &&
    ((${#DOT_PROBLEMS[@]} == DOT_FAILURES + DOT_WARNINGS)); then
    line+=" in $((DOT_GROUPS_TOTAL - DOT_GROUPS_CLEAN - DOT_GROUPS_UNASKED)) of $(ui_count "$DOT_GROUPS_TOTAL" "$unit")"
  fi

  if ((DOT_FAILURES > 0)); then
    fail "$line"
  elif ((DOT_WARNINGS > 0)); then
    warn "$line"
  else
    if [[ -n $good ]]; then ok "$good"; fi
    return 0
  fi

  ui_problems
  if ((${#DOT_PROBLEMS[@]} > 0 && more > 0)); then
    dim "$more of them came up earlier in the run, and are shown there"
  fi
  if ((DOT_GROUPS_CLEAN > 0)); then
    ok "$(ui_count "$DOT_GROUPS_CLEAN" "$unit") clean"
  fi
  if ((DOT_GROUPS_UNASKED > 0)); then
    dim "$(ui_count "$DOT_GROUPS_UNASKED" "$unit") not checked in full"
  fi
}

ui_todos_sort() {
  ((${#DOT_TODOS[@]})) || return 0
  mapfile -t DOT_TODOS < <(printf '%s\n' "${DOT_TODOS[@]}" | sort -s -t "$__UI_FS" -k1,1n)
}

ui_todos() {
  local entry one
  local -a f
  ((${#DOT_TODOS[@]})) || return 0
  ui_todos_sort
  heading 'Left for you' "$(ui_count "${#DOT_TODOS[@]}" step)"
  for entry in "${DOT_TODOS[@]}"; do
    IFS=$__UI_FS read -ra f <<<"$entry"
    say "${f[3]}" "${f[4]}"
    ui_nest
    for one in "${f[@]:5}"; do dim "$one"; done
    ui_unnest
  done
}

fold_status() {
  local msg=$1 status=0 counted='' records=${DOT_UI_RECORDS:-}
  shift
  if [[ -n $records ]]; then printf '%s%s\n' "$__UI_RS" foldopen >&2; fi

  "$@" || status=$?
  case $status in
    0) ;;
    "$DOT_STATUS_WARN")
      counted=warn
      DOT_WARNINGS=$((DOT_WARNINGS + 1))
      ;;
    *)
      counted=fail
      DOT_FAILURES=$((DOT_FAILURES + 1))
      ;;
  esac

  if [[ -n $records ]]; then
    printf '%s%s%s%s%s%s\n' \
      "$__UI_RS" foldshut "$__UI_FS" "$counted" "$__UI_FS" "$msg" >&2
  elif [[ $counted == fail ]]; then
    __ui_render fail '' "$msg" >&2
  fi
}

die() {
  local msg=$1
  shift
  ui_unwatch
  __ui_render fail '' "$msg" >&2
  ui_nest
  while (($# > 1)); do
    __ui_render dim "$1" "$2" >&2
    shift 2
  done
  if (($#)); then __ui_render dim '' "$1" >&2; fi
  ui_unnest
  exit 1
}

ui_legend() {
  __ui_render ok '' 'passed, or already the way the repo wants it'
  __ui_render info '' 'a change, announced before it is made'
  __ui_render warn '' 'worth a look; the run still passes'
  __ui_render fail '' 'a problem; the run exits 1'
  __ui_render step '' 'a module with something to do, shown in full'
}

ui_toggle() {
  local on=$1 name=$2 desc=$3 glyph colour room
  if ((on)); then glyph=$__G_ON colour=$__C_GREEN; else glyph=$__G_OFF colour=$__C_DIM; fi
  room=$((__UI_COLS - ${#DOT_UI_INDENT} - 5 - __UI_GROUP_W))
  printf '%s  %s%s%s %-*s %s%s%s\n' "$DOT_UI_INDENT" "$colour" "$glyph" "$__C_RESET" \
    "$__UI_GROUP_W" "$name" "$__C_DIM" "$(__ui_fit "$desc" "$room")" "$__C_RESET"
}

ui_join() {
  local out='' part
  for part in "$@"; do out+=" $__G_DOT $part"; done
  printf '%s\n' "${out:3}"
}

ui_list() {
  local label=$1 line='' item room=$((__UI_COLS - ${#DOT_UI_INDENT} - 4 - __UI_LABEL_W - 1))
  shift
  for item in "$@"; do
    if [[ -n $line ]] && ((${#line} + 1 + ${#item} > room)); then
      say "$label" "$line"
      label=' ' line=$item
    else
      line+=${line:+ }$item
    fi
  done
  say "$label" "$line"
}

ui_row() {
  __ui_render say "$2" "$3" "$1"
}

ui_warn_group() {
  __ui_render warn "$1" "$2" "$__UI_GROUP_W" >&2
  DOT_WARNINGS=$((DOT_WARNINGS + 1))
}
