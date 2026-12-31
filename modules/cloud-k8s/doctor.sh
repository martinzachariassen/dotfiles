#!/usr/bin/env bash
set -euo pipefail
source "${DOT_ROOT:?}/lib/dot.sh"

gcloud=${DOT_GCLOUD_BIN:-gcloud}
az=${DOT_AZ_BIN:-az}
kubectl=${DOT_KUBECTL_BIN:-kubectl}
kubelogin=${DOT_KUBELOGIN_BIN:-kubelogin}
gke_plugin=${DOT_GKE_PLUGIN_BIN:-gke-gcloud-auth-plugin}
dir=${DOT_MODULE_DIR:-$(dirname "$0")}

kube_zsh="$HOME/.config/zsh/conf.d/kube.zsh"
zshrc="$HOME/.config/zsh/.zshrc"

shell_loads=0
if [[ -L $kube_zsh ]]; then
  if [[ -r $zshrc ]] && grep -qE '^[^#]*conf\.d/\*\.zsh' "$zshrc"; then
    shell_loads=1
    ok shell 'kube.zsh loads in every zsh'
  else
    warn shell 'nothing sources ~/.config/zsh/conf.d -- k, kx, kn, aks-creds and gke-creds do not exist in your shell'
    dim 'enable the zsh module (dot add zsh), or source conf.d/*.zsh from your own .zshrc'
  fi
fi

if command -v "$az" >/dev/null 2>&1 && module_setting_bool cloud-k8s az_check true; then
  # Read from disk, never by asking az: every az call writes under ~/.azure.
  # A logout empties the subscriptions list, and only a sign-in names a user.
  profile="$HOME/.azure/azureProfile.json"
  if [[ -e $profile && ! -r $profile ]]; then
    warn az 'could not read ~/.azure/azureProfile.json -- check: ls -l ~/.azure'
  elif [[ -f $profile ]] && grep -qaE '"user"[[:space:]]*:' "$profile"; then
    ok az 'signed in'
  else
    warn az 'never signed in on this machine -- run: az login'
    dim 'what it costs: az aks get-credentials, and every token kubelogin hands kubectl for AKS'
    todo 65 run Azure 'sign in, or nothing reaches your AKS clusters' 'az login'
  fi
fi

if kubelogin_path=$(command -v "$kubelogin" 2>/dev/null); then
  kubelogin_bin=$(readlink -f "$kubelogin_path" 2>/dev/null || printf '%s' "$kubelogin_path")
  # Both programs are called kubelogin; only Azure's has this subcommand.
  if [[ ! -r $kubelogin_bin ]]; then
    warn kubelogin "could not read $kubelogin_path -- cannot tell whether it is Azure's"
  elif grep -qa 'convert-kubeconfig' "$kubelogin_bin"; then
    ok kubelogin "Azure's"
  else
    fail kubelogin "$kubelogin_path is not Azure's kubelogin -- AKS sign-ins fail"
    dim 'homebrew-core ships a different kubelogin. Fix: brew uninstall kubelogin, then dot apply'
  fi
fi

if gcloud_path=$(command -v "$gcloud" 2>/dev/null); then
  sdk_bin=$(dirname "$(readlink -f "$gcloud_path")")
  if [[ ! -x $sdk_bin/gke-gcloud-auth-plugin ]]; then
    fail gke 'gke-gcloud-auth-plugin is not installed -- kubectl cannot reach GKE. Run: dot apply'
  elif command -v "$gke_plugin" >/dev/null 2>&1; then
    ok gke 'auth plugin installed and on PATH'
  elif ((shell_loads)); then
    dim gke 'auth plugin reaches PATH with your next shell'
  else
    warn gke 'gke-gcloud-auth-plugin is not on PATH -- kubectl cannot reach GKE'
    dim "add it to PATH: $sdk_bin"
  fi
fi

if command -v "$kubectl" >/dev/null 2>&1; then
  configs=() unreadable=0
  IFS=: read -ra listed <<<"${KUBECONFIG:-$HOME/.kube/config}"
  for f in "${listed[@]}"; do
    [[ -n $f ]] || continue
    if [[ -e $f && ! -r $f ]]; then
      warn kubeconfig "could not read ${f/#$HOME/\~} -- check: ls -l ${f/#$HOME/\~}"
      unreadable=1
    elif [[ -s $f ]]; then
      configs+=("$f")
    fi
  done

  legacy_azure=0 legacy_gcp=0 devicecode=0 contexts=0
  if ((${#configs[@]})); then
    read -r legacy_azure legacy_gcp devicecode contexts < <(awk -f "$dir/data/kubeconfig.awk" "${configs[@]}")
  fi

  if ((contexts == 0)); then
    if ((! unreadable)); then
      dim 'no cluster in your kubeconfig yet -- aks-creds <resource-group> <cluster>, or gke-creds <project> <location> <cluster>'
    fi
  else
    problems=0
    if ((legacy_azure)); then
      fail kubeconfig 'an AKS cluster uses the azure auth-provider, which kubectl 1.26 removed -- run: kubelogin convert-kubeconfig -l azurecli'
      problems=1
    fi
    if ((legacy_gcp)); then
      fail kubeconfig 'a GKE cluster uses the gcp auth-provider, which kubectl 1.26 removed -- fetch it again: gke-creds <project> <location> <cluster>'
      problems=1
    fi
    if ((devicecode)); then
      warn kubeconfig 'an AKS cluster asks for a device code on every sign-in -- run: kubelogin convert-kubeconfig -l azurecli'
      problems=1
    fi
    if ((! problems)); then
      ok kubeconfig "$(ui_count "$contexts" context)"
    fi
  fi
fi
