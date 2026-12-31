#!/usr/bin/env bats

load helper

setup() {
  setup_sandbox
  export XDG_CONFIG_HOME="$HOME/.config"

  DSCL="$DOT_TMP/dscl"
  with_login_shell /bin/zsh
}
with_login_shell() {
  if [[ -z $1 ]]; then
    printf '#!/usr/bin/env bash\nexit 1\n' >"$DSCL"
  else
    printf '#!/usr/bin/env bash\nprintf "UserShell: %%s\\n" "%s"\n' "$1" >"$DSCL"
  fi
  chmod +x "$DSCL"
}

doctor() {
  run env -u ZDOTDIR DOT_DSCL_BIN="$DSCL" \
    "$BASH" "$DOT_ROOT/modules/zsh/doctor.sh"
}

@test "clean home passes" {
  doctor
  [ "$status" -eq 0 ]
  [[ $output == *"no dead config"* ]]
}

@test "a stray ~/.zshrc warns, and the warning reaches the driver" {
  printf 'eval "$(some-tool init zsh)"\n' >"$HOME/.zshrc"

  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *".zshrc"* ]]
  [[ $output == *"local.zsh"* ]]
}

@test "every file zsh would read from ZDOTDIR is reported" {
  local f
  for f in .zshrc .zprofile .zlogin .zlogout; do
    printf 'x\n' >"$HOME/$f"
  done

  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  for f in .zshrc .zprofile .zlogin .zlogout; do
    [[ $output == *"$f"* ]] || {
      echo "$f not reported"
      return 1
    }
  done
}

@test "~/.zshenv is not a stray -- it is the one file that belongs there" {
  printf 'export ZDOTDIR=...\n' >"$HOME/.zshenv"
  doctor
  [ "$status" -eq 0 ]
}

@test "a hijacked ZDOTDIR is reported" {
  run env ZDOTDIR="$HOME/elsewhere" DOT_DSCL_BIN="$DSCL" \
    "$BASH" "$DOT_ROOT/modules/zsh/doctor.sh"
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"ZDOTDIR is $HOME/elsewhere"* ]]
}

@test "a login shell that is not zsh makes the whole module dead" {
  with_login_shell /bin/bash

  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"/bin/bash"* ]]
  [[ $output == *"chsh -s"* ]]
}

@test "the login shell is read from the account, not from \$SHELL" {
  with_login_shell /bin/bash

  run env -u ZDOTDIR SHELL=/bin/zsh DOT_DSCL_BIN="$DSCL" \
    "$BASH" "$DOT_ROOT/modules/zsh/doctor.sh"
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"/bin/bash"* ]]
}

@test "a homebrew zsh is still zsh" {
  with_login_shell /opt/homebrew/bin/zsh

  doctor
  [ "$status" -eq 0 ]
  [[ $output == *"/opt/homebrew/bin/zsh"* ]]
}

@test "a dscl that answers nothing is never read as healthy" {
  with_login_shell ''

  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"could not be read"* ]]
}

@test "no dscl at all says so, rather than nothing" {
  run env -u ZDOTDIR DOT_DSCL_BIN="$DOT_TMP/not-there" \
    "$BASH" "$DOT_ROOT/modules/zsh/doctor.sh"
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"cannot be checked"* ]]
}

@test "the check writes nothing" {
  local before
  before=$(home_snapshot)
  doctor
  [ "$(home_snapshot)" = "$before" ]
}

@test "an unset ZDOTDIR is not an accusation" {
  doctor
  [[ $output != *"ZDOTDIR is "*", expected"* ]]
}

@test "syntax: every zsh file this module links parses" {
  command -v zsh >/dev/null || skip 'no zsh on this machine'

  local f checked=0
  while IFS= read -r f; do
    checked=$((checked + 1))
    run zsh -n "$f"
    [ "$status" -eq 0 ] || {
      echo "zsh -n rejected ${f#"$DOT_ROOT"/}:"
      echo "$output"
      return 1
    }
  done < <(find "$DOT_ROOT/modules/zsh/home" -type f)

  [ "$checked" -gt 0 ]
}

# Starship's rule, without starship: the first [[kubernetes.contexts]] whose
# pattern matches the whole name decides the style and the alias.
kube_segment() {
  perl -e '
    my ($file, $ctx) = @ARGV;
    open my $fh, "<", $file or die "$file: $!";
    my (@rules, $rule);
    while (<$fh>) {
      if (/^\[\[kubernetes\.contexts\]\]/) { push @rules, $rule = {}; next }
      if (/^\[/) { undef $rule; next }
      next unless $rule && /^(\w+)\s*=\s*"(.*)"\s*$/;
      my ($key, $value) = ($1, $2);
      $value =~ s/\\\\/\\/g;
      $rule->{$key} = $value;
    }
    for my $r (@rules) {
      next unless $ctx =~ /^(?:$r->{context_pattern})$/;
      my %group = %+;
      (my $name = $r->{context_alias} // $ctx) =~ s/\$(\w+)/$group{$1}/g;
      print "$name ", $r->{style} // "default", "\n";
      exit;
    }
    print "$ctx default\n";
  ' "$DOT_ROOT/modules/zsh/home/.config/starship.toml" "$1"
}

@test "prompt: a production context is red, from AKS and GKE alike" {
  [ "$(kube_segment p-aks-01)" = 'p-aks-01 bold red' ]
  [ "$(kube_segment gke_my-proj_europe-north1_p-gke)" = 'p-gke bold red' ]
}

@test "prompt: any other context keeps the normal colour, and GKE's gets a short name" {
  [ "$(kube_segment t-aks-01)" = 't-aks-01 default' ]
  [ "$(kube_segment app-p-01)" = 'app-p-01 default' ]
  [ "$(kube_segment gke_my-proj_europe-north1_t-gke)" = 'gke-t-gke default' ]
}

@test "completion: a tool installed after the first shell still gets its completions" {
  command -v zsh >/dev/null || skip 'no zsh on this machine'
  local zdotdir="$HOME/.config/zsh" site="$HOME/site-functions"
  mkdir -p "$zdotdir" "$site"
  # As Homebrew leaves its share directory, which zsh calls insecure.
  chmod 775 "$site"
  cp "$DOT_ROOT/modules/zsh/home/.config/zsh/.zshrc" "$zdotdir/"
  : >"$zdotdir/aliases.zsh"
  printf 'fpath=("%s" $fpath)\n' "$site" >"$zdotdir/path.zsh"

  shell() {
    run env -u FPATH -u HOMEBREW_PREFIX PATH=/usr/bin:/bin ZDOTDIR="$zdotdir" \
      zsh -fc 'source "$ZDOTDIR/.zshrc"; print -r -- "newtool=${_comps[newtool]:-none}"' </dev/null
  }

  shell
  [[ $output == *'newtool=none'* ]]
  printf '#compdef newtool\n' >"$site/_newtool"
  shell
  [[ $output == *'newtool=_newtool'* ]]
  [[ $output != *insecure* ]]
}

@test "apply: a ~/.config/op that others can open is set to 700" {
  mkdir -p "$HOME/.config/op"
  chmod 755 "$HOME/.config/op"

  run "$BASH" "$DOT_ROOT/modules/zsh/apply.sh"
  [ "$status" -eq 0 ]
  [[ $output == *"755 -> 700"* ]]
  [ "$(stat -f '%Lp' "$HOME/.config/op")" = 700 ]
}

@test "apply: a dry run names the chmod and does not make it" {
  mkdir -p "$HOME/.config/op"
  chmod 755 "$HOME/.config/op"

  run env DOT_DRY_RUN=1 "$BASH" "$DOT_ROOT/modules/zsh/apply.sh"
  [ "$status" -eq 0 ]
  [[ $output == *"755 -> 700"* ]]
  [ "$(stat -f '%Lp' "$HOME/.config/op")" = 755 ]
}

@test "apply: a ~/.config/op already at 700 is left alone, with one ok line" {
  mkdir -p "$HOME/.config/op"
  chmod 700 "$HOME/.config/op"

  run "$BASH" "$DOT_ROOT/modules/zsh/apply.sh"
  [ "$status" -eq 0 ]
  [ "$(wc -l <<<"$output" | tr -d ' ')" = 1 ]
  says op '~/.config/op is 700'
}

@test "apply: a dry run on a Mac with no ~/.config/op names the chmod the real run makes" {
  run env DOT_DRY_RUN=1 "$BASH" "$DOT_ROOT/modules/zsh/apply.sh"
  [ "$status" -eq 0 ]
  local dry=$output
  [ ! -e "$HOME/.config/op" ]

  mkdir -p "$HOME/.config/op"
  run "$BASH" "$DOT_ROOT/modules/zsh/apply.sh"
  [ "$status" -eq 0 ]
  [ "$dry" = "$output" ]
}

@test "apply: no ~/.config/op is not created" {
  run "$BASH" "$DOT_ROOT/modules/zsh/apply.sh"
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.config/op" ]
}

@test "doctor: a ~/.config/op that op would refuse warns" {
  mkdir -p "$HOME/.config/op"
  chmod 755 "$HOME/.config/op"

  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"op refuses it"* ]]
}

@test "doctor: a ~/.config/op at 700 passes" {
  mkdir -p "$HOME/.config/op"
  chmod 700 "$HOME/.config/op"

  doctor
  [ "$status" -eq 0 ]
  [[ $output == *"op will read it"* ]]
}

@test "aliases: grep keeps grep's own flags" {
  command -v zsh >/dev/null || skip 'no zsh on this machine'
  command -v rg >/dev/null || skip 'no rg on this machine'
  printf 'hello TODO world\n' >"$DOT_TMP/f"
  run zsh -f -c "source '$DOT_ROOT/modules/zsh/home/.config/zsh/aliases.zsh'
    eval \"grep -rn TODO '$DOT_TMP/f'\""
  [ "$status" -eq 0 ]
  [[ $output == *"1:hello TODO world"* ]]
}

@test "aliases: a shell without the packages still has ls, cat and grep" {
  command -v zsh >/dev/null || skip 'no zsh on this machine'
  printf 'hello\n' >"$DOT_TMP/f"
  run env PATH=/usr/bin:/bin zsh -f -c "source '$DOT_ROOT/modules/zsh/home/.config/zsh/aliases.zsh'
    eval \"ls '$DOT_TMP' && cat '$DOT_TMP/f' && grep hello '$DOT_TMP/f'\""
  [ "$status" -eq 0 ]
  [[ $output != *"command not found"* ]]
}

complete_dot() {
  local dir="$HOME/.config/zsh/completions"
  mkdir -p "$dir"
  ln -sf "$DOT_ROOT/modules/zsh/home/.config/zsh/completions/_dot" "$dir/_dot"
  run zsh -f -c '
    fpath=("$1" $fpath)
    autoload -Uz _dot
    _describe() { print -l -- "${(@P)${@[-1]}}" }
    compadd() { while [[ $1 != -- ]]; do shift; done; shift; print -l -- "$@" }
    shift
    words=(dot "$@") CURRENT=$(($# + 1))
    _dot' zsh "$dir" "$@"
}

@test "completion: a bare dot offers the five verbs" {
  complete_dot ''
  [ "$status" -eq 0 ]
  for verb in apply add remove config doctor; do
    grep -q "^$verb:" <<<"$output"
  done
}

@test "completion: add offers every module the checkout has, found through the link" {
  complete_dot add ''
  [ "$status" -eq 0 ]
  for dir in "$DOT_ROOT"/modules/*/; do
    grep -qx "$(basename "$dir")" <<<"$output"
  done
}

@test "completion: add offers no second module once one is named" {
  complete_dot add git ''
  [ "$status" -eq 0 ]
  ! grep -qx zsh <<<"$output"
  [[ $output == *"--dry-run:"* ]]
}

@test "completion: each verb offers its own options and no other verb's" {
  complete_dot doctor ''
  [[ $output == *"--verbose:"* && $output == *"--fetch:"* ]]
  [[ $output != *"--dry-run"* ]]
  complete_dot apply ''
  [[ $output == *"--dry-run:"* && $output == *"--pull:"* ]]
  [[ $output != *"--verbose"* ]]
}

@test "completion: each verb's options are exactly the ones bin/dot parses" {
  local verb body parsed offered
  for verb in apply add remove config doctor; do
    body=$(sed -n "/^cmd_$verb() {\$/,/^}\$/p" "$DOT_ROOT/bin/dot")
    if [[ $body == *__module_arg* ]]; then
      body+=$(sed -n '/^__module_arg() {$/,/^}$/p' "$DOT_ROOT/bin/dot")
    fi
    parsed=$(grep -oE -- '--[a-z-]+\)' <<<"$body" | tr -d ')' | sort -u)
    complete_dot "$verb" ''
    offered=$(sed -n 's/^\(--[a-z-]*\):.*/\1/p' <<<"$output" | sort -u)
    [ -n "$parsed" ]
    [ "$parsed" = "$offered" ] || {
      printf '%s parses:\n%s\noffered:\n%s\n' "$verb" "$parsed" "$offered"
      return 1
    }
  done
}

@test "zshrc: the arrow keys search history by everything typed so far" {
  local widget key
  for key in 'A up' 'B down'; do
    widget=$(grep -F "bindkey '^[[${key% *}'" "$DOT_ROOT/modules/zsh/home/.config/zsh/.zshrc")
    [ "${widget##* }" = "${key#* }-line-or-beginning-search" ]
    run zsh -fc "autoload -Uz ${widget##* } && autoload +X ${widget##* }"
    [ "$status" -eq 0 ]
  done
}

@test "zshrc: the completions directory is on fpath before compinit runs" {
  local zshrc="$DOT_ROOT/modules/zsh/home/.config/zsh/.zshrc" fp ci
  fp=$(grep -n 'fpath=.*ZDOTDIR/completions' "$zshrc" | cut -d: -f1)
  ci=$(grep -n '^compinit' "$zshrc" | cut -d: -f1)
  [ -n "$fp" ] && [ "$fp" -lt "$ci" ]
}

# Sources the real hook with stand-ins around it, and runs the prompt hooks.
prompt_after_uninstall() {
  mkdir -p "$DOT_TMP/zdot" "$DOT_TMP/brew/bin" "$DOT_TMP/cwd"
  {
    printf 'precmd_functions=(broken)\nbroken() { print BROKEN; }\n'
    sed -n '/^__dot_leave_removed_config() {$/,$p' "$DOT_ROOT/modules/zsh/home/.config/zsh/.zshrc"
    printf '%s\n' "$1" 'for hook in $precmd_functions; do $hook; done'
  } >"$DOT_TMP/prompt.zsh"
  run env ZDOTDIR="$DOT_TMP/zdot" HOMEBREW_PREFIX="$DOT_TMP/brew" JAVA_HOME=/gone \
    /bin/zsh -f "$DOT_TMP/prompt.zsh" <<<'print "java=${JAVA_HOME-none} zdot=${ZDOTDIR-none} pwd=$PWD"'
}

@test "zshrc: a shell that outlives the uninstall becomes a plain one before any other hook" {
  [ -x /bin/zsh ] || skip 'no /bin/zsh'
  prompt_after_uninstall "cd '$DOT_TMP/cwd'; rmdir '$DOT_TMP/cwd'"
  [ "$status" -eq 0 ]
  [[ $output == *"this is a plain zsh now"* ]]
  [[ $output == *"java=none zdot=none pwd=$(cd "$HOME" && pwd -P)"* ]]
  [[ $output != *BROKEN* ]]
}

@test "zshrc: the shell stays while either its config or Homebrew does" {
  [ -x /bin/zsh ] || skip 'no /bin/zsh'
  prompt_after_uninstall "touch '$DOT_TMP/zdot/.zshrc'"
  [[ $output == BROKEN ]]
  rm "$DOT_TMP/zdot/.zshrc"
  prompt_after_uninstall "touch '$DOT_TMP/brew/bin/brew'; chmod +x '$DOT_TMP/brew/bin/brew'"
  [[ $output == BROKEN ]]
}
