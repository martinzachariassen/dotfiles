#!/usr/bin/env bats

load helper

setup() {
  setup_sandbox
  BIN="$DOT_TMP/bin"
  SDK="$DOT_TMP/sdk/bin"
  mkdir -p "$BIN" "$SDK"
  CALLS="$DOT_TMP/calls"
  KUBE_ZSH="$DOT_ROOT/modules/cloud-k8s/home/.config/zsh/conf.d/kube.zsh"
}

hook() {
  local name=$1
  shift
  run env "$@" PATH="$BIN:$PATH" DOT_ROOT="$DOT_ROOT" HOME="$HOME" \
    DOT_CONFIG="$DOT_CONFIG" DOT_STATE="$DOT_STATE" \
    DOT_MODULE=cloud-k8s DOT_MODULE_DIR="$DOT_ROOT/modules/cloud-k8s" \
    "$BASH" "$DOT_ROOT/modules/cloud-k8s/$name.sh"
}

doctor() {
  hook doctor -u KUBECONFIG ${KUBECONFIG_SET:+"KUBECONFIG=$KUBECONFIG_SET"} \
    DOT_GCLOUD_BIN="${GCLOUD:-no-such-gcloud}" DOT_AZ_BIN="${AZ:-no-such-az}" \
    DOT_KUBECTL_BIN="${KUBECTL:-no-such-kubectl}" DOT_KUBELOGIN_BIN="${KUBELOGIN:-no-such-kubelogin}" \
    DOT_GKE_PLUGIN_BIN="${GKE_PLUGIN:-no-such-plugin}"
}

script() {
  printf '#!/usr/bin/env bash\n%s\n' "$2" >"$1"
  chmod +x "$1"
}

with_gcloud() {
  script "$SDK/gcloud" "printf '%s\\n' \"gcloud \$*\" >>'$CALLS'; ${1:-exit 0}"
  ln -sf "$SDK/gcloud" "$BIN/gcloud"
}

with_plugin() { script "$SDK/gke-gcloud-auth-plugin" 'exit 0'; }
with_tool() { script "$BIN/$1" "printf '%s\\n' \"$1 \$*\" >>'$CALLS'; ${2:-exit 0}"; }

with_kubelogin() {
  script "$BIN/kubelogin" "# $1"
}

with_az_profile() {
  mkdir -p "$HOME/.azure"
  printf '%s\n' "$1" >"$HOME/.azure/azureProfile.json"
}

with_kube_zsh() {
  mkdir -p "$HOME/.config/zsh/conf.d"
  ln -s "$KUBE_ZSH" "$HOME/.config/zsh/conf.d/kube.zsh"
  if [[ ${1:-sourced} == sourced ]]; then
    printf 'for conf in "$ZDOTDIR"/conf.d/*.zsh(N); do\n  source "$conf"\ndone\n' >"$HOME/.config/zsh/.zshrc"
  else
    printf 'source "$ZDOTDIR/aliases.zsh"\n# conf.d/*.zsh is not loaded here\n' >"$HOME/.config/zsh/.zshrc"
  fi
}

with_kubeconfig() {
  mkdir -p "$HOME/.kube"
  printf '%s\n' "$1" >"${2:-$HOME/.kube/config}"
}

AKS_CONVERTED='apiVersion: v1
clusters:
- cluster:
    server: https://p-example.hcp.westeurope.azmk8s.io:443
  name: p-example
contexts:
- context:
    cluster: p-example
    user: clusterUser
  name: p-example
users:
- name: clusterUser
  user:
    exec:
      command: kubelogin
      args:
      - get-token
      - --login
      - azurecli'

# --- apply ---------------------------------------------------------------

@test "apply: a dry run names the plugin install and never runs gcloud" {
  with_gcloud
  hook apply DOT_DRY_RUN=1
  [ "$status" -eq 0 ]
  [[ $output == *'gcloud components install gke-gcloud-auth-plugin'* ]]
  [ ! -e "$CALLS" ]
}

@test "apply: a missing plugin is installed through gcloud" {
  with_gcloud
  hook apply DOT_DRY_RUN=0
  [ "$status" -eq 0 ]
  grep -qx 'gcloud components install gke-gcloud-auth-plugin --quiet' "$CALLS"
}

@test "apply: a plugin next to gcloud is left alone" {
  with_gcloud
  with_plugin
  hook apply DOT_DRY_RUN=0
  [ "$status" -eq 0 ]
  [[ $output == *'auth plugin present'* ]]
  [ ! -e "$CALLS" ]
}

@test "apply: the plugin is looked for beside the real gcloud, not beside its link" {
  with_gcloud
  script "$BIN/gke-gcloud-auth-plugin" 'exit 0'
  hook apply DOT_DRY_RUN=0
  grep -qx 'gcloud components install gke-gcloud-auth-plugin --quiet' "$CALLS"
}

@test "apply: no gcloud warns and installs nothing" {
  hook apply DOT_DRY_RUN=0 DOT_GCLOUD_BIN=no-such-gcloud
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *'gcloud is not installed'* ]]
}

@test "apply: a failed install is a failure, not a silent pass" {
  with_gcloud 'exit 1'
  hook apply DOT_DRY_RUN=0
  [ "$status" -eq 1 ]
  [[ $output == *'could not install gke-gcloud-auth-plugin'* ]]
}

# --- doctor: az ----------------------------------------------------------

@test "doctor az: no profile is a warning naming az login" {
  with_tool az
  AZ=az doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *'run: az login'* ]]
}

@test "doctor az: a profile left by a logout still warns" {
  with_tool az
  with_az_profile '{"installationId": "x", "subscriptions": []}'
  AZ=az doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *'run: az login'* ]]
}

@test "doctor az: a profile naming a user is signed in" {
  with_tool az
  with_az_profile '{"subscriptions": [{"id": "x", "user": {"name": "a@b.c", "type": "user"}}]}'
  AZ=az doctor
  [ "$status" -eq 0 ]
  [[ $output == *'signed in'* ]]
}

@test "doctor az: an unreadable profile is a warning, not a sign-in verdict" {
  with_tool az
  with_az_profile '{"subscriptions": [{"user": {"name": "a"}}]}'
  chmod 000 "$HOME/.azure/azureProfile.json"
  AZ=az doctor
  chmod 600 "$HOME/.azure/azureProfile.json"
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *'could not read ~/.azure/azureProfile.json'* ]]
  [[ $output != *'never signed in'* ]]
}

# --- doctor: kubelogin ---------------------------------------------------

@test "doctor kubelogin: Azure's is green" {
  with_kubelogin 'kubelogin convert-kubeconfig get-token'
  KUBELOGIN=kubelogin doctor
  [ "$status" -eq 0 ]
  [[ $output == *"Azure's"* ]]
}

@test "doctor kubelogin: int128's under the same name fails and names the fix" {
  with_kubelogin 'kubectl oidc-login get-token'
  KUBELOGIN=kubelogin doctor
  [ "$status" -eq 1 ]
  [[ $output == *"is not Azure's kubelogin"* ]]
  [[ $output == *'brew uninstall kubelogin, then dot apply'* ]]
}

# --- doctor: gke ---------------------------------------------------------

@test "doctor gke: gcloud without the plugin fails" {
  with_gcloud
  GCLOUD=gcloud doctor
  [ "$status" -eq 1 ]
  [[ $output == *'is not installed -- kubectl cannot reach GKE'* ]]
}

@test "doctor gke: the plugin on PATH is green" {
  with_gcloud
  with_plugin
  GCLOUD=gcloud GKE_PLUGIN="$SDK/gke-gcloud-auth-plugin" doctor
  [ "$status" -eq 0 ]
  [[ $output == *'installed and on PATH'* ]]
}

@test "doctor gke: off PATH while kube.zsh loads, it arrives with the next shell" {
  with_gcloud
  with_plugin
  with_kube_zsh sourced
  GCLOUD=gcloud doctor
  [ "$status" -eq 0 ]
  [[ $output == *'reaches PATH with your next shell'* ]]
}

@test "doctor gke: off PATH with nothing to put it there is a warning naming the directory" {
  with_gcloud
  with_plugin
  GCLOUD=gcloud doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *'is not on PATH'* ]]
  [[ $output == *"$SDK"* ]]
}

# --- doctor: shell -------------------------------------------------------

@test "doctor shell: kube.zsh linked and conf.d sourced is green" {
  with_kube_zsh sourced
  doctor
  [ "$status" -eq 0 ]
  [[ $output == *'kube.zsh loads in every zsh'* ]]
}

@test "doctor shell: kube.zsh linked but never sourced warns" {
  with_kube_zsh unsourced
  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *'nothing sources ~/.config/zsh/conf.d'* ]]
}

@test "doctor shell: a commented-out conf.d line does not count" {
  with_kube_zsh unsourced
  printf '# for conf in "$ZDOTDIR"/conf.d/*.zsh(N); do\n' >>"$HOME/.config/zsh/.zshrc"
  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
}

@test "doctor shell: kube.zsh not linked says nothing about the shell" {
  doctor
  [[ $output != *shell* ]]
}

# --- doctor: kubeconfig --------------------------------------------------

@test "doctor kubeconfig: none yet is a dim hint, not a problem" {
  with_tool kubectl
  KUBECTL=kubectl doctor
  [ "$status" -eq 0 ]
  [[ $output == *'no cluster in your kubeconfig yet'* ]]
}

@test "doctor kubeconfig: a converted AKS cluster is green and counted" {
  with_tool kubectl
  with_kubeconfig "$AKS_CONVERTED"
  KUBECTL=kubectl doctor
  [ "$status" -eq 0 ]
  [[ $output == *'1 context'* ]]
}

@test "doctor kubeconfig: every file in a KUBECONFIG list is read" {
  with_tool kubectl
  with_kubeconfig "$AKS_CONVERTED" "$DOT_TMP/one"
  with_kubeconfig "$AKS_CONVERTED" "$DOT_TMP/two"
  KUBECONFIG_SET="$DOT_TMP/one:$DOT_TMP/missing:$DOT_TMP/two" KUBECTL=kubectl doctor
  [ "$status" -eq 0 ]
  [[ $output == *'2 contexts'* ]]
}

@test "doctor kubeconfig: a device-code AKS login warns with the conversion" {
  with_tool kubectl
  with_kubeconfig "${AKS_CONVERTED/azurecli/devicecode}"
  KUBECTL=kubectl doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *'asks for a device code'* ]]
  [[ $output == *'kubelogin convert-kubeconfig -l azurecli'* ]]
}

@test "doctor kubeconfig: the removed azure auth-provider fails" {
  with_tool kubectl
  with_kubeconfig 'contexts:
- context:
    cluster: c
  name: c
users:
- name: u
  user:
    auth-provider:
      config:
        tenant-id: t
      name: azure'
  KUBECTL=kubectl doctor
  [ "$status" -eq 1 ]
  [[ $output == *'uses the azure auth-provider'* ]]
}

@test "doctor kubeconfig: the removed gcp auth-provider fails" {
  with_tool kubectl
  with_kubeconfig 'contexts:
- context:
    cluster: c
  name: c
users:
- name: u
  user:
    auth-provider:
      name: gcp'
  KUBECTL=kubectl doctor
  [ "$status" -eq 1 ]
  [[ $output == *'uses the gcp auth-provider'* ]]
}

@test "doctor kubeconfig: a cluster merely named azure is not the auth-provider" {
  with_tool kubectl
  with_kubeconfig 'clusters:
- cluster:
    server: https://x
  name: azure
contexts:
- context:
    cluster: azure
  name: azure'
  KUBECTL=kubectl doctor
  [ "$status" -eq 0 ]
}

@test "doctor kubeconfig: an unreadable file is a warning, not 'no cluster yet'" {
  with_tool kubectl
  with_kubeconfig "$AKS_CONVERTED"
  chmod 000 "$HOME/.kube/config"
  KUBECTL=kubectl doctor
  chmod 600 "$HOME/.kube/config"
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *'could not read ~/.kube/config'* ]]
  [[ $output != *'no cluster'* ]]
}

# --- doctor: overall -----------------------------------------------------

@test "doctor: no tools installed is silent and green" {
  doctor
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "doctor: never writes to HOME, and never runs a tool it checks" {
  with_gcloud
  with_tool az
  with_tool kubectl
  with_kubelogin 'convert-kubeconfig'
  with_kube_zsh sourced
  with_kubeconfig "$AKS_CONVERTED"
  local before
  before=$(home_snapshot)
  GCLOUD=gcloud AZ=az KUBECTL=kubectl KUBELOGIN=kubelogin doctor
  [ "$before" = "$(home_snapshot)" ]
  [ ! -e "$CALLS" ]
}

# --- kube.zsh ------------------------------------------------------------

kube() {
  run env -i HOME="$HOME" PATH="$BIN:/usr/bin:/bin" HOMEBREW_PREFIX="$DOT_TMP/brew" \
    zsh -f -c "source '$KUBE_ZSH'; $1"
}

@test "kube.zsh: aks-creds fetches the cluster, then converts it for az login" {
  with_tool az
  with_tool kubelogin
  kube 'aks-creds my-rg my-cluster'
  [ "$status" -eq 0 ]
  [ "$(cat "$CALLS")" = "$(printf '%s\n' \
    'az aks get-credentials --resource-group my-rg --name my-cluster' \
    'kubelogin convert-kubeconfig -l azurecli')" ]
}

@test "kube.zsh: aks-creds stops when az fails, leaving the kubeconfig unconverted" {
  with_tool az 'exit 1'
  with_tool kubelogin
  kube 'aks-creds my-rg my-cluster'
  [ "$status" -ne 0 ]
  ! grep -q '^kubelogin' "$CALLS"
}

@test "kube.zsh: aks-creds with the wrong arguments prints usage and runs nothing" {
  with_tool az
  kube 'aks-creds only-one'
  [ "$status" -eq 2 ]
  [[ $output == *'usage: aks-creds <resource-group> <cluster>'* ]]
  [ ! -e "$CALLS" ]
}

@test "kube.zsh: k9s starts read-only, and k, kx, kn are the short names" {
  kube 'alias k9s k kx kn'
  [ "$status" -eq 0 ]
  [[ $output == *"k9s='k9s --readonly'"* ]]
  [[ $output == *'k=kubectl'* ]]
  [[ $output == *'kx=kubectx'* ]]
  [[ $output == *'kn=kubens'* ]]
}

@test "kube.zsh: the gcloud SDK's bin joins PATH when it exists" {
  mkdir -p "$DOT_TMP/brew/share/google-cloud-sdk/bin"
  kube 'print -r -- $PATH'
  [[ $output == *"$DOT_TMP/brew/share/google-cloud-sdk/bin"* ]]
}

@test "kube.zsh: no SDK directory leaves PATH alone" {
  kube 'print -r -- $PATH'
  [[ $output != *google-cloud-sdk* ]]
}
