#!/usr/bin/env bash
set -euo pipefail

# macOS's bash 3.2 prints the \u escapes below as text.
bash5=${DOT_BASH_BIN:-/opt/homebrew/bin/bash}
if ((BASH_VERSINFO[0] < 5)) && [[ -x $bash5 ]]; then exec "$bash5" "$0" "$@"; fi

input="$(cat)"

RESET=$'\033[0m' BOLD=$'\033[1m' DIM=$'\033[2m'
RED=$'\033[31m' GREEN=$'\033[32m' YELLOW=$'\033[33m'
BLUE=$'\033[34m' MAGENTA=$'\033[35m' CYAN=$'\033[36m'
SEP=" ${DIM}·${RESET} "
DIVIDER=" ${DIM}|${RESET} "

# Escapes, never literal glyphs: editors and tools drop private-use characters
# without a trace, which once left every icon here an empty string.
I_DIR=$'\uf07b'
I_BRANCH=$'\ue0a0'
I_TAG=$'\uf02b'
I_DIFF=$'\uf440'
I_PR=$'\uf407'
I_OK=$'\uf00c'
I_NO=$'\uf00d'
I_CTX=$'\U000f035b'
I_RESET_ICO=$'\uf021'
I_CACHE=$'\uf06d'
I_TREE=$'\uf1bb'
I_AGENT=$'\U000f06a9'
I_FAST=$'\uf0e7'

fmt_tokens() {
  local n=$1
  if ((n >= 1000000)); then
    printf '%d.%dM' $((n / 1000000)) $(((n % 1000000) / 100000))
  elif ((n >= 1000)); then
    printf '%dk' $((n / 1000))
  else
    printf '%d' "$n"
  fi
}

fmt_eta() {
  local s=$1
  if ((s < 0)); then s=0; fi
  if ((s >= 86400)); then
    if (((s % 86400) / 3600 > 0)); then
      printf '%dd%dh' $((s / 86400)) $(((s % 86400) / 3600))
    else
      printf '%dd' $((s / 86400))
    fi
  elif ((s >= 3600)); then
    printf '%dh%02dm' $((s / 3600)) $(((s % 3600) / 60))
  elif ((s >= 60)); then
    printf '%dm' $((s / 60))
  else
    printf '<1m'
  fi
}

pct_color() {
  if (($1 >= 90)); then
    printf '%s' "$RED"
  elif (($1 >= 70)); then
    printf '%s' "$YELLOW"
  else
    printf '%s' "$GREEN"
  fi
}

pace_mark() {
  local used=$1 left=$2 window=$3 expected delta
  if ((left < 0)); then left=0; fi
  if ((left > window)); then left=$window; fi
  expected=$(((window - left) * 100 / window))
  delta=$((used - expected))
  if ((delta >= 10)); then
    printf ' %s\u25b2%d%s' "$RED" "$delta" "$RESET"
  elif ((delta >= 5)); then
    printf ' %s\u25b2%d%s' "$YELLOW" "$delta" "$RESET"
  elif ((delta <= -10)); then
    printf ' %s\u25bc%d%s' "$DIM" $((-delta)) "$RESET"
  fi
}

quota() {
  local label=$1 used=$2 left=$3 window=$4
  printf '%s%s:%s%s%s%%%s' "$label" "$DIM" "$RESET" "$(pct_color "$used")" "$used" "$RESET"
  if [[ -n $left ]]; then
    pace_mark "$used" "$left" "$window"
    printf ' %s%s %s%s' "$DIM" "$I_RESET_ICO" "$(fmt_eta "$left")" "$RESET"
  fi
}

effort_label() {
  case "$1" in
    medium) printf 'med' ;;
    *) printf '%s' "$1" ;;
  esac
}

trunc() {
  local max=$1 s=$2
  if ((${#s} > max)); then printf '%s…' "${s:0:max-1}"; else printf '%s' "$s"; fi
}

osc8() {
  local esc=$'\033' st=$'\033\\'
  printf '%s]8;;%s%s%s%s]8;;%s' "$esc" "$1" "$st" "$2" "$esc" "$st"
}

git_op() {
  local g=$1 step=""
  if [[ -d $g/rebase-merge ]]; then
    [[ -f $g/rebase-merge/msgnum && -f $g/rebase-merge/end ]] &&
      step=" $(<"$g/rebase-merge/msgnum")/$(<"$g/rebase-merge/end")"
    printf 'REBASE%s' "$step"
  elif [[ -d $g/rebase-apply ]]; then
    [[ -f $g/rebase-apply/next && -f $g/rebase-apply/last ]] &&
      step=" $(<"$g/rebase-apply/next")/$(<"$g/rebase-apply/last")"
    printf 'REBASE%s' "$step"
  elif [[ -f $g/MERGE_HEAD ]]; then
    printf 'MERGE'
  elif [[ -f $g/CHERRY_PICK_HEAD ]]; then
    printf 'CHERRY-PICK'
  elif [[ -f $g/REVERT_HEAD ]]; then
    printf 'REVERT'
  elif [[ -f $g/BISECT_LOG ]]; then
    printf 'BISECT'
  fi
}

# The jq escape, never a literal \037 byte: editors silently drop it, and the
# whole record lands in MODEL. The IFS below must match.
fields="$(jq -r '
    def clean: if . == null then "" else tostring | gsub("[[:cntrl:]]"; " ") end;
    # Every number reaches bash arithmetic, which evaluates a string as code.
    def num($lo; $hi): if type == "number" then ([[., $lo] | max, $hi] | min | floor) else 0 end;
    def num: num(0; 1e12);
    def pct: num(0; 100);
    def eta: if type == "number" then (. - now | [[., -1e9] | max, 1e9] | min | floor | tostring) else "" end;
    [ (.model.display_name // "?" | clean),
      (.workspace.current_dir // "" | clean),
      (.session_id // "" | clean),
      (.session_name // "" | clean),
      (.effort.level // "" | clean),
      (.context_window.used_percentage | pct | tostring),
      (.context_window.total_input_tokens | num | tostring),
      (.context_window.context_window_size | num | tostring),
      (.cost.total_lines_added | num | tostring),
      (.cost.total_lines_removed | num | tostring),
      (.pr.number // "" | clean),
      (.pr.url // "" | clean),
      (.pr.review_state // "" | clean),
      (if .rate_limits.five_hour then (.rate_limits.five_hour.used_percentage | pct | tostring) else "" end),
      (.rate_limits.five_hour.resets_at | eta),
      (if .rate_limits.seven_day then (.rate_limits.seven_day.used_percentage | pct | tostring) else "" end),
      (.rate_limits.seven_day.resets_at | eta),
      (.worktree.name // .workspace.git_worktree // "" | clean),
      (.agent.name // "" | clean),
      (if .fast_mode == true then "1" else "" end),
      (if .prompt_cache == null then "" elif .prompt_cache.warm == true then "warm" else "cold" end),
      (if .prompt_cache.warm == true then (.prompt_cache.expires_at | eta) else "" end)
    ] | join("\u001f")' <<<"$input" 2>/dev/null)" || fields='?'

IFS=$'\037' read -r \
  MODEL DIR SESSION_ID SESSION_NAME EFFORT PCT USED_TOKENS CTX_SIZE \
  LINES_ADDED LINES_REMOVED PR_NUMBER PR_URL PR_STATE \
  FIVE_H FIVE_H_ETA SEVEN_D SEVEN_D_ETA \
  WORKTREE AGENT FAST CACHE CACHE_LEFT <<<"$fields"

SESSION_ID=${SESSION_ID:-default}
PCT=${PCT:-0} LINES_ADDED=${LINES_ADDED:-0} LINES_REMOVED=${LINES_REMOVED:-0} CTX_SIZE=${CTX_SIZE:-0}

LINE1="${CYAN}${BOLD}${MODEL}${RESET}"
[[ -n $EFFORT ]] && LINE1+=" ${DIM}$(effort_label "$EFFORT")${RESET}"
[[ -n $FAST ]] && LINE1+=" ${YELLOW}${I_FAST}${RESET}"

if [[ -n $WORKTREE ]]; then
  LINE1+="${SEP}${GREEN}${I_TREE} $(trunc 24 "$WORKTREE")${RESET}"
fi

if [[ -n $AGENT ]]; then
  LINE1+="${SEP}${MAGENTA}${I_AGENT} $(trunc 24 "$AGENT")${RESET}"
fi

if [[ -n $DIR ]]; then
  D="$(trunc 30 "${DIR##*/}")"
  LINE1+="${SEP}${DIM}${I_DIR}${RESET} ${BLUE}${BOLD}${D}${RESET}"
fi

if [[ -n $SESSION_NAME ]]; then
  S="$(trunc 28 "$SESSION_NAME")"
  LINE1+="${SEP}${DIM}${I_TAG}${RESET} ${DIM}${S}${RESET}"
fi

if [[ -n $DIR ]] && GIT_DIR_ABS=$(git -C "$DIR" rev-parse --absolute-git-dir 2>/dev/null); then
  cache="${TMPDIR:-/tmp}/claude-statusline-git-${SESSION_ID}"
  age=999
  if [[ -f $cache ]]; then
    mtime=$(stat -f %m "$cache" 2>/dev/null || stat -c %Y "$cache" 2>/dev/null || echo 0)
    age=$(($(date +%s) - mtime))
  fi
  if ((age > 5)); then
    git -C "$DIR" status --porcelain=v2 --branch 2>/dev/null | awk '
            /^# branch.oid / && $3 != "(initial)" { oid = substr($3, 1, 7) }
            /^# branch.head / { head = $3 }
            /^# branch.ab / { ahead = $3; behind = $4 }
            /^[12] / {
                if (substr($2, 1, 1) != ".") staged++
                if (substr($2, 2, 1) != ".") modified++
            }
            /^u / { conflicts++ }
            /^\? / { untracked++ }
            END {
                gsub(/[+-]/, "", ahead); gsub(/[+-]/, "", behind)
                printf "%s|%s|%d|%d|%d|%d|%d|%d|", head, oid, staged+0, \
                    modified+0, untracked+0, ahead+0, behind+0, conflicts+0
            }
        ' >"$cache" || printf '|||||||' >"$cache"
    printf '%s\n' "$(git_op "$GIT_DIR_ABS")" >>"$cache"
  fi
  IFS='|' read -r BRANCH OID STAGED MODIFIED UNTRACKED AHEAD BEHIND CONFLICTS OP <"$cache"
  STAGED=${STAGED:-0} MODIFIED=${MODIFIED:-0} UNTRACKED=${UNTRACKED:-0}
  AHEAD=${AHEAD:-0} BEHIND=${BEHIND:-0} CONFLICTS=${CONFLICTS:-0}
  B=""
  if [[ $BRANCH == '(detached)' ]]; then
    [[ -n $OID ]] && B="@${OID}"
  elif [[ -n $BRANCH ]]; then
    B="$(trunc 32 "$BRANCH")"
  fi
  if [[ -n $B ]]; then
    G="${DIM}${I_BRANCH}${RESET} ${MAGENTA}${B}${RESET}"
    [[ -n $OP ]] && G+=" ${YELLOW}${BOLD}${OP}${RESET}"
    ((STAGED > 0)) && G+=" ${GREEN}+${STAGED}${RESET}"
    ((MODIFIED > 0)) && G+=" ${YELLOW}!${MODIFIED}${RESET}"
    ((UNTRACKED > 0)) && G+=" ${BLUE}?${UNTRACKED}${RESET}"
    ((CONFLICTS > 0)) && G+=" ${RED}✗${CONFLICTS}${RESET}"
    ((AHEAD > 0)) && G+=" ${CYAN}⇡${AHEAD}${RESET}"
    ((BEHIND > 0)) && G+=" ${CYAN}⇣${BEHIND}${RESET}"
    LINE1+="${SEP}${G}"
  fi
fi

if ((LINES_ADDED > 0 || LINES_REMOVED > 0)); then
  LINE1+="${SEP}${DIM}${I_DIFF}${RESET} ${GREEN}+${LINES_ADDED}${RESET}${DIM}/${RESET}${RED}-${LINES_REMOVED}${RESET}"
fi

if [[ -n $PR_NUMBER ]]; then
  case "$PR_STATE" in
    approved) PR_TEXT="${GREEN}${I_OK} #${PR_NUMBER}${RESET}" ;;
    changes_requested) PR_TEXT="${RED}${I_NO} #${PR_NUMBER}${RESET}" ;;
    draft) PR_TEXT="${DIM}${I_PR} #${PR_NUMBER} draft${RESET}" ;;
    *) PR_TEXT="${YELLOW}${I_PR} #${PR_NUMBER}${RESET}" ;;
  esac
  [[ -n $PR_URL ]] && PR_TEXT="$(osc8 "$PR_URL" "$PR_TEXT")"
  LINE1+="${SEP}${PR_TEXT}"
fi

BAR_WIDTH=14
EIGHTHS=$((PCT * BAR_WIDTH * 8 / 100))
((EIGHTHS > BAR_WIDTH * 8)) && EIGHTHS=$((BAR_WIDTH * 8))
FILLED=$((EIGHTHS / 8)) PART=$((EIGHTHS % 8))
PARTS=('' ▏ ▎ ▍ ▌ ▋ ▊ ▉)
EMPTY=$((BAR_WIDTH - FILLED - (PART > 0 ? 1 : 0)))
BAR="" REST=""
((FILLED > 0)) && printf -v tmp '%*s' "$FILLED" '' && BAR+="${tmp// /█}"
BAR+="${PARTS[PART]}"
((EMPTY > 0)) && printf -v tmp '%*s' "$EMPTY" '' && REST="${tmp// /░}"
BAR_COLOR="$(pct_color "$PCT")"

LINE2="${DIM}${I_CTX}${RESET} ${BAR_COLOR}${BAR}${RESET}${DIM}${REST}${RESET} ${BAR_COLOR}${PCT}%${RESET}"
if ((CTX_SIZE > 0)); then
  T="$(fmt_tokens "$USED_TOKENS")/$(fmt_tokens "$CTX_SIZE")"
  LINE2+="${SEP}${DIM}${T}${RESET}"
fi

QUOTA=""
[[ -n $FIVE_H ]] && QUOTA="$(quota 5h "$FIVE_H" "$FIVE_H_ETA" 18000)"
if [[ -n $SEVEN_D ]]; then
  [[ -n $QUOTA ]] && QUOTA+="$SEP"
  QUOTA+="$(quota 7d "$SEVEN_D" "$SEVEN_D_ETA" 604800)"
fi
[[ -n $QUOTA ]] && LINE2+="${DIVIDER}${QUOTA}"

case "$CACHE" in
  warm) LINE2+="${DIVIDER}${CYAN}${I_CACHE}${RESET}${CACHE_LEFT:+ ${DIM}$(fmt_eta "$CACHE_LEFT")${RESET}}" ;;
  cold) LINE2+="${DIVIDER}${DIM}${I_CACHE} cold${RESET}" ;;
esac

printf '%s\n%s\n' "$LINE1" "$LINE2"
