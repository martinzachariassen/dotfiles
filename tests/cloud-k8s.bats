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
  with_gcloud 'echo "no route to host" >&2; exit 1'
  hook apply DOT_DRY_RUN=0
  [ "$status" -eq 1 ]
  [[ $output == *'no route to host'* ]]
  [[ $output == *'could not install gke-gcloud-auth-plugin'* ]]
}

# --- doctor: az ----------------------------------------------------------

@test "doctor az: no profile is a warning naming az login" {
  with_tool az
  AZ=az doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *'run: az login'* ]]
}

@test "doctor az: no sign-in is a step dot apply can take" {
  export DOT_UI_RECORDS=1
  with_tool az
  AZ=az doctor
  [[ $(todos) == *'|run|Azure|'*'|az login' ]]
}

@test "doctor az: a Mac that only uses GKE can turn the sign-in check off" {
  printf 'schema = 1\n\n[modules]\nenabled = ["cloud-k8s"]\n\n[settings.cloud-k8s]\naz_check = false\n' >"$DOT_CONFIG"
  with_tool az
  AZ=az doctor
  [ "$status" -eq 0 ]
  [[ $output != *'az login'* ]]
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
  mkdir -p "$DOT_TMP/tmp"
  run env -i HOME="$HOME" PATH="$BIN:/usr/bin:/bin" HOMEBREW_PREFIX="$DOT_TMP/brew" TMPDIR="$DOT_TMP/tmp" \
    zsh -f -c "source '$KUBE_ZSH'; $1"
}

# Enough of kubectl config for kube.zsh, over a file of "current: <ctx>" and "context: <ctx>" lines.
with_fake_kubectl() {
  cat >"$BIN/kubectl" <<'EOF'
#!/usr/bin/env bash
f=${KUBECONFIG:-$HOME/.kube/config}; f=${f%%:*}
case "$1 $2" in
'config current-context')
  c=$(sed -n 's/^current: //p' "$f" 2>/dev/null)
  [[ -n $c ]] || { echo 'error: current-context is not set' >&2; exit 1; }
  echo "$c" ;;
'config get-contexts') sed -n 's/^context: //p' "$f" ;;
'config use-context')
  grep -qx "context: $3" "$f" || exit 1
  { echo "current: $3"; grep -v '^current: ' "$f"; } >"$f.new" && mv "$f.new" "$f" ;;
'config view')
  ctx=${*: -1}
  grep -qx "context: $ctx" "$f" || { echo "error: cannot locate context $ctx" >&2; exit 1; }
  printf 'current: %s\ncontext: %s\n' "$ctx" "$ctx" ;;
esac
EOF
  chmod +x "$BIN/kubectl"
}

with_contexts() {
  local current=$1
  shift
  mkdir -p "$HOME/.kube"
  {
    if [[ -n $current ]]; then printf 'current: %s\n' "$current"; fi
    printf 'context: %s\n' "$@"
  } >"$HOME/.kube/config"
}

# Logs its arguments and which kubeconfig it was given, then writes a context and makes it current, as az and gcloud do.
with_fetcher() {
  local name=$1 ctx=$2 status=${3:-0}
  script "$BIN/$name" "printf '%s\\n' \"$name \$* KUBECONFIG=\$KUBECONFIG\" >>'$CALLS'
[[ $status == 0 ]] || exit $status
f=\${KUBECONFIG:-\$HOME/.kube/config}; f=\${f%%:*}; mkdir -p \"\${f%/*}\"
{ echo 'current: $ctx'; grep -v '^current: ' \"\$f\" 2>/dev/null; echo 'context: $ctx'; } >\"\$f.new\" && mv \"\$f.new\" \"\$f\""
}

shared_current() { sed -n 's/^current: //p' "$HOME/.kube/config"; }

@test "kube.zsh: kx pins the context in this shell and leaves every other shell's alone" {
  with_fake_kubectl
  with_contexts t-dev t-dev p-prod
  kube 'kx p-prod; print -r -- "now=$(kubectl config current-context) file=$KUBECONFIG"'
  [ "$status" -eq 0 ]
  [[ $output == *'Switched to context "p-prod" in this shell.'* ]]
  [[ $output == *'now=p-prod'* ]]
  [[ $output != *"file=$HOME/.kube/config"* ]]
  [ "$(shared_current)" = t-dev ]
}

@test "kube.zsh: kx - goes back to the context this shell had before" {
  with_fake_kubectl
  with_contexts t-dev t-dev p-prod
  kube 'kx p-prod 2>/dev/null; kx - 2>/dev/null; kubectl config current-context'
  [ "$status" -eq 0 ]
  [ "${lines[-1]}" = t-dev ]
}

@test "kube.zsh: kx - with no earlier switch says so and changes nothing" {
  with_fake_kubectl
  with_contexts t-dev t-dev
  kube 'kx -'
  [ "$status" -eq 1 ]
  [[ $output == *'no previous context in this shell'* ]]
}

@test "kube.zsh: kx to a context that does not exist keeps the current one and leaves no file" {
  with_fake_kubectl
  with_contexts t-dev t-dev p-prod
  kube 'kx p-prod 2>/dev/null; kx p-typo; print -r -- "status=$? now=$(kubectl config current-context)"'
  [[ $output == *'cannot locate context p-typo'* ]]
  [[ $output == *'status=1 now=p-prod'* ]]
  [ "$(find "$DOT_TMP/tmp" -name 'kx.*' | wc -l | tr -d ' ')" -eq 0 ]
}

@test "kube.zsh: kx alone lists every context and marks this shell's" {
  with_fake_kubectl
  with_contexts t-dev t-dev p-prod
  kube 'kx p-prod 2>/dev/null; kx'
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = '  t-dev' ]
  [ "${lines[1]}" = '* p-prod' ]
}

@test "kube.zsh: kx alone picks through fzf when it is installed" {
  with_fake_kubectl
  with_contexts t-dev t-dev p-prod
  script "$BIN/fzf" 'tail -n 1'
  kube 'kx 2>/dev/null; kubectl config current-context'
  [ "$status" -eq 0 ]
  [ "${lines[-1]}" = p-prod ]
  [ "$(shared_current)" = t-dev ]
}

@test "kube.zsh: a shell removes its pinned kubeconfig on exit, and a nested shell leaves its parent's alone" {
  with_fake_kubectl
  with_contexts t-dev t-dev p-prod
  kube "kx p-prod 2>/dev/null
    zsh -f -c \"source '$KUBE_ZSH'\"
    [[ -e \$KUBECONFIG ]] && print parent-file-kept"
  [ "$status" -eq 0 ]
  [[ $output == *parent-file-kept* ]]
  [ "$(find "$DOT_TMP/tmp" -name 'kx.*' | wc -l | tr -d ' ')" -eq 0 ]
}

@test "kube.zsh: kn pins the context first, so kubens writes the namespace for this shell only" {
  with_fake_kubectl
  with_contexts t-dev t-dev
  script "$BIN/kubens" "printf '%s\\n' \"kubens \$* KUBECONFIG=\$KUBECONFIG\" >>'$CALLS'"
  kube 'kn my-ns'
  [ "$status" -eq 0 ]
  [[ $(cat "$CALLS") == 'kubens my-ns KUBECONFIG='"$DOT_TMP/tmp/kx."* ]]
}

@test "kube.zsh: k9s starts read-only, and k is kubectl" {
  kube 'alias k9s k'
  [ "$status" -eq 0 ]
  [[ $output == *"k9s='k9s --readonly'"* ]]
  [[ $output == *'k=kubectl'* ]]
}

@test "kube.zsh: aks-creds fetches into the shared kubeconfig, converts it, and pins only this shell" {
  with_fake_kubectl
  with_contexts t-dev t-dev
  with_fetcher az p-aks
  with_tool kubelogin
  kube 'aks-creds my-rg p-aks; kubectl config current-context'
  [ "$status" -eq 0 ]
  [ "$(cat "$CALLS")" = "$(printf '%s\n' \
    "az aks get-credentials --resource-group my-rg --name p-aks KUBECONFIG=$HOME/.kube/config" \
    'kubelogin convert-kubeconfig -l azurecli')" ]
  [ "${lines[-1]}" = p-aks ]
  [ "$(shared_current)" = t-dev ]
}

@test "kube.zsh: the first cluster fetched becomes the shared current context" {
  with_fake_kubectl
  with_fetcher az p-aks
  with_tool kubelogin
  kube 'aks-creds my-rg p-aks'
  [ "$status" -eq 0 ]
  [ "$(shared_current)" = p-aks ]
}

@test "kube.zsh: aks-creds stops when az fails, leaving the kubeconfig unconverted" {
  with_fake_kubectl
  with_contexts t-dev t-dev
  with_fetcher az p-aks 1
  with_tool kubelogin
  kube 'aks-creds my-rg p-aks'
  [ "$status" -ne 0 ]
  ! grep -q '^kubelogin' "$CALLS"
  [ "$(shared_current)" = t-dev ]
}

@test "kube.zsh: a failed kubelogin conversion still leaves every other shell on its context" {
  with_fake_kubectl
  with_contexts t-dev t-dev
  with_fetcher az p-aks
  with_tool kubelogin 'exit 1'
  kube 'aks-creds my-rg p-aks'
  [ "$status" -ne 0 ]
  [ "$(shared_current)" = t-dev ]
}

@test "kube.zsh: aks-creds with the wrong arguments prints usage and runs nothing" {
  with_tool az
  kube 'aks-creds only-one'
  [ "$status" -eq 2 ]
  [[ $output == *'usage: aks-creds <resource-group> <cluster>'* ]]
  [ ! -e "$CALLS" ]
}

@test "kube.zsh: gke-creds fetches into the shared kubeconfig and pins only this shell" {
  with_fake_kubectl
  with_contexts t-dev t-dev
  with_fetcher gcloud gke_my-proj_europe-north1_p-gke
  kube 'gke-creds my-proj europe-north1 p-gke; kubectl config current-context'
  [ "$status" -eq 0 ]
  [ "$(cat "$CALLS")" = \
    "gcloud container clusters get-credentials p-gke --location europe-north1 --project my-proj KUBECONFIG=$HOME/.kube/config" ]
  [ "${lines[-1]}" = gke_my-proj_europe-north1_p-gke ]
  [ "$(shared_current)" = t-dev ]
}

@test "kube.zsh: gke-creds with the wrong arguments prints usage and runs nothing" {
  with_tool gcloud
  kube 'gke-creds my-proj p-gke'
  [ "$status" -eq 2 ]
  [[ $output == *'usage: gke-creds <project> <location> <cluster>'* ]]
  [ ! -e "$CALLS" ]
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
