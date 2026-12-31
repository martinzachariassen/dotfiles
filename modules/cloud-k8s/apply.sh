#!/usr/bin/env bash
set -euo pipefail
source "${DOT_ROOT:?}/lib/dot.sh"

gcloud=${DOT_GCLOUD_BIN:-gcloud}

if ! gcloud_path=$(command -v "$gcloud" 2>/dev/null); then
  warn gke 'gcloud is not installed -- brew bundle should have. Run: dot apply'
  exit 0
fi

sdk_bin=$(dirname "$(readlink -f "$gcloud_path")")
if [[ -x $sdk_bin/gke-gcloud-auth-plugin ]]; then
  ok gke 'auth plugin present'
  exit 0
fi

info 'gcloud components install gke-gcloud-auth-plugin'
if [[ $DOT_DRY_RUN == 1 ]]; then exit 0; fi

ui_busy installing 'the GKE auth plugin'
if ! out=$("$gcloud" components install gke-gcloud-auth-plugin --quiet 2>&1); then
  ui_quote <<<"$out"
  fail gke 'gcloud could not install gke-gcloud-auth-plugin -- its output is above. Try: gcloud components install gke-gcloud-auth-plugin'
fi
