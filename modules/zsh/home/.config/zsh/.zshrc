HISTFILE="${XDG_STATE_HOME:-$HOME/.local/state}/zsh/history"
HISTSIZE=50000
SAVEHIST=50000
mkdir -p "${HISTFILE:h}"

setopt SHARE_HISTORY
setopt HIST_IGNORE_ALL_DUPS
setopt HIST_IGNORE_SPACE
setopt HIST_VERIFY
setopt EXTENDED_HISTORY

setopt AUTO_CD
setopt AUTO_PUSHD
setopt PUSHD_IGNORE_DUPS
setopt INTERACTIVE_COMMENTS

source "$ZDOTDIR/path.zsh"
fpath=("$ZDOTDIR/completions" $fpath)

# After path.zsh, which puts Homebrew's completions on fpath. -u: its share
# directory is group-writable, and compinit would stop to ask about it.
autoload -Uz compinit
compinit -u -d "${XDG_STATE_HOME:-$HOME/.local/state}/zsh/zcompdump"

zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}'
zstyle ':completion:*' menu select
zstyle ':completion:*' list-colors ''

bindkey -e
# Not history-search-backward, which matches on the first word only.
autoload -Uz up-line-or-beginning-search down-line-or-beginning-search
zle -N up-line-or-beginning-search
zle -N down-line-or-beginning-search
bindkey '^[[A' up-line-or-beginning-search
bindkey '^[[B' down-line-or-beginning-search

source "$ZDOTDIR/aliases.zsh"

for conf in "$ZDOTDIR"/conf.d/*.zsh(N); do
  source "$conf"
done
unset conf

command -v starship >/dev/null && eval "$(starship init zsh)"
command -v zoxide   >/dev/null && eval "$(zoxide init zsh)"
command -v fzf      >/dev/null && eval "$(fzf --zsh)"
command -v mise     >/dev/null && eval "$(mise activate zsh)"

if [[ -r $HOMEBREW_PREFIX/share/zsh-autosuggestions/zsh-autosuggestions.zsh ]]; then
  source "$HOMEBREW_PREFIX/share/zsh-autosuggestions/zsh-autosuggestions.zsh"
fi

[[ -r "$ZDOTDIR/local.zsh" ]] && source "$ZDOTDIR/local.zsh"

# Must be last: it wraps the line editor.
if [[ -r $HOMEBREW_PREFIX/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]]; then
  source "$HOMEBREW_PREFIX/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"
fi

# An uninstall cannot reach the shells already open, whose prompt hooks run
# tools that are gone. env -i: mise exports names this file cannot know.
__dot_leave_removed_config() {
  [[ -e $ZDOTDIR/.zshrc || -x $HOMEBREW_PREFIX/bin/brew ]] && return
  local name
  local -a keep
  for name in HOME USER LOGNAME SHELL TMPDIR LANG LC_ALL LC_CTYPE TERM TERMINFO COLORTERM \
    TERM_PROGRAM TERM_PROGRAM_VERSION TERM_SESSION_ID SSH_AUTH_SOCK SSH_CONNECTION SSH_TTY TMUX TMUX_PANE; do
    if (( ${(P)+name} )); then keep+=("$name=${(P)name}"); fi
  done
  [[ -d $PWD ]] || builtin cd -q ~
  unset HISTFILE
  print 'The dotfiles are gone from this Mac: this is a plain zsh now.'
  exec /usr/bin/env -i $keep PATH=/usr/bin:/bin:/usr/sbin:/sbin /bin/zsh -l
}
# First, before the hooks that would fail.
precmd_functions=(__dot_leave_removed_config $precmd_functions)
