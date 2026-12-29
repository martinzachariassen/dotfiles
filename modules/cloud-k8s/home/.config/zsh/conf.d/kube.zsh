# kubectl execs gke-gcloud-auth-plugin by name, and the gcloud cask links only gcloud itself.
[[ -d $HOMEBREW_PREFIX/share/google-cloud-sdk/bin ]] && path+=("$HOMEBREW_PREFIX/share/google-cloud-sdk/bin")

# Exported so a nested shell still finds every context once its parent has pinned one.
export KUBECONFIG_SHARED=${KUBECONFIG_SHARED:-${KUBECONFIG:-$HOME/.kube/config}}

alias k='kubectl'
alias k9s='k9s --readonly'

__kx_contexts() {
  KUBECONFIG=$KUBECONFIG_SHARED kubectl config get-contexts -o name
}

__kx_pin() {
  local ctx=$1 previous file
  previous=$(kubectl config current-context 2>/dev/null)
  file=$(mktemp "${TMPDIR:-/tmp}/kx.XXXXXX") || return
  if ! KUBECONFIG=$KUBECONFIG_SHARED kubectl config view --minify --flatten --context "$ctx" >"$file"; then
    rm -f -- "$file"
    return 1
  fi
  if [[ -n $__kx_file ]]; then
    rm -f -- "$__kx_file"
  fi
  __kx_file=$file
  export KUBECONFIG=$file
  if [[ -n $previous && $previous != "$ctx" ]]; then
    __kx_previous=$previous
  fi
  print -u2 "Switched to context \"$ctx\" in this shell."
}

__kx_cleanup() {
  if [[ -n $__kx_file ]]; then
    rm -f -- "$__kx_file"
  fi
}
autoload -Uz add-zsh-hook
add-zsh-hook zshexit __kx_cleanup

kx() {
  local target current name
  if (( $# > 1 )); then
    print -u2 'usage: kx [<context> | -]'
    return 2
  fi
  if (( $# == 0 )); then
    if (( ! $+commands[fzf] )); then
      current=$(kubectl config current-context 2>/dev/null)
      for name in ${(f)"$(__kx_contexts)"}; do
        if [[ $name == "$current" ]]; then print -r -- "* $name"; else print -r -- "  $name"; fi
      done
      return 0
    fi
    target=$(__kx_contexts | fzf --height=40% --reverse) || return 0
  elif [[ $1 == - ]]; then
    if [[ -z $__kx_previous ]]; then
      print -u2 'kx: no previous context in this shell'
      return 1
    fi
    target=$__kx_previous
  else
    target=$1
  fi
  __kx_pin "$target"
}

kn() {
  local ctx
  if [[ $1 != (-h|--help|-c|--current) && ( -z $__kx_file || $KUBECONFIG != "$__kx_file" ) ]]; then
    ctx=$(kubectl config current-context) || return
    __kx_pin "$ctx" 2>/dev/null || return
  fi
  kubens "$@"
}

# az and gcloud make the cluster they fetch current for every shell; keep that to this one.
__kube_fetch() {
  local -x KUBECONFIG=$KUBECONFIG_SHARED
  local before code=0
  before=$(kubectl config current-context 2>/dev/null)
  # A fetch can fail after it moved the context, so a failure restores it too.
  "$@" || code=$?
  REPLY=$(kubectl config current-context 2>/dev/null) || return $(( code ? code : 1 ))
  if [[ -n $before && $before != "$REPLY" ]]; then
    kubectl config use-context "$before" >/dev/null || return
  fi
  return $code
}

__aks_fetch() {
  az aks get-credentials --resource-group "$1" --name "$2" &&
    kubelogin convert-kubeconfig -l azurecli
}

aks-creds() {
  if (( $# != 2 )); then
    print -u2 'usage: aks-creds <resource-group> <cluster>'
    return 2
  fi
  __kube_fetch __aks_fetch "$1" "$2" && __kx_pin "$REPLY"
}

gke-creds() {
  if (( $# != 3 )); then
    print -u2 'usage: gke-creds <project> <location> <cluster>'
    return 2
  fi
  __kube_fetch gcloud container clusters get-credentials "$3" --location "$2" --project "$1" &&
    __kx_pin "$REPLY"
}

_kx() {
  compadd -- - ${(f)"$(__kx_contexts 2>/dev/null)"}
}

if (( $+functions[compdef] )); then
  compdef k=kubectl
  compdef _kx kx
  compdef kn=kubens
fi
