# kubectl execs gke-gcloud-auth-plugin by name, and the gcloud cask links only gcloud itself.
[[ -d $HOMEBREW_PREFIX/share/google-cloud-sdk/bin ]] && path+=("$HOMEBREW_PREFIX/share/google-cloud-sdk/bin")

alias k='kubectl'
alias kx='kubectx'
alias kn='kubens'
alias k9s='k9s --readonly'
(( $+functions[compdef] )) && compdef k=kubectl

aks-creds() {
  if (( $# != 2 )); then
    print -u2 'usage: aks-creds <resource-group> <cluster>'
    return 2
  fi
  az aks get-credentials --resource-group "$1" --name "$2" &&
    kubelogin convert-kubeconfig -l azurecli
}
