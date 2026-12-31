# cloud-k8s

Repo: [dotfiles](../../README.md) · The module contract:
[docs/modules.md](../../docs/modules.md)

Look inside Kubernetes clusters on Azure (AKS) and Google Cloud (GKE) from the
terminal: pods, events and live logs. Short commands switch cluster in one
window without moving the others.

**Installs** 7 packages · **Links** 1 file · **By hand** sign in to Azure or
Google Cloud, and fetch your clusters · **Taste** mostly generic; red marks
clusters named `p-`

## What you get

| Shortcut | Does |
| --- | --- |
| `k` | `kubectl`, with tab completion |
| `kx` | pick a cluster from a list; `kx <name>` goes straight to it, `kx -` goes back; Tab completes the names |
| `kn` | pick a namespace; `kn <name>` goes straight to it; Tab completes the names |
| `aks-creds <resource-group> <cluster>` | fetch an AKS cluster and switch this window to it |
| `gke-creds <project> <location> <cluster>` | fetch a GKE cluster and switch this window to it |
| `k9s` | a terminal UI for the cluster, read-only |

| Package | For |
| --- | --- |
| `kubernetes-cli` | `kubectl`, the main Kubernetes command |
| `stern` | live logs from many pods at once |
| `k9s` | the terminal UI |
| `kubectx` | `kubectx` and `kubens`; `kn` uses the second |
| `azure-cli` | `az`, for signing in to Azure and fetching AKS clusters |
| `azure/kubelogin/kubelogin` | signs kubectl in to AKS clusters with Entra ID |
| `gcloud-cli` | `gcloud`, the same for Google Cloud; also in `dev-cli` |

`apply.sh` adds `gke-gcloud-auth-plugin` to gcloud, which kubectl needs for GKE
and Homebrew does not ship.

The shortcuts and the prompt need the [`zsh`](../zsh/README.md) module. Its
prompt shows the cluster and namespace, in **bold red** when the cluster name
starts with `p-`, for production. Look at it before you change anything. A
production cluster with any other name is not red; see
[the Kubernetes segment](../zsh/README.md#the-kubernetes-segment).

## Set up

### Setting it up

The `work` profile already has the module. Do only the cloud you use.

**1. Install.**

```sh
dot add cloud-k8s
exec zsh                 # load the shortcuts into this window
```

**2. Azure.** The resource group and name are on the cluster's page in the Azure
portal. `dot apply` also offers `az login` as a step.

```sh
az login                                # opens a browser
az account set --subscription <name>    # if it picked the wrong one
aks-creds <resource-group> <cluster>
k get ns                                # a list of namespaces means it works
```

**3. Google Cloud.**

```sh
gcloud auth login                                    # if you have not already
gcloud container clusters list --project <project>   # LOCATION is the region or zone
gke-creds <project> <location> <cluster>
k get ns
```

**4. Check.** `dot doctor` should show nothing yellow or red under `cloud-k8s`.

`Forbidden` means you are signed in but have no role on the cluster; see
[When access fails](#when-access-fails).

## Using it

### Pods

```sh
kx <context>; kn <namespace>
k get pods -o wide                      # status, restarts, node
k describe pod <pod>                    # events at the bottom: why it does not start
k get events --sort-by=.lastTimestamp   # everything recent in the namespace
k logs <pod> --previous                 # the container that crashed before this one
k logs deploy/<name> --since=2h         # one pod of a deployment
k exec -it <pod> -- sh                  # a shell inside
k top pod                               # CPU and memory, if metrics-server runs
k auth can-i --list                     # what your role lets you do
```

### Live logs

`stern` follows every pod whose name matches, new ones included, so a deploy does
not cut you off.

```sh
stern <name>                       # all matching pods
stern <name> --since 30m           # start half an hour back
stern <name> -i ERROR -e health    # only lines with ERROR, without health
stern <name> -c <container>        # one container per pod
stern -l app=<label>               # by label
stern <name> -o raw | jq .         # JSON logs, made readable
```

### k9s

`:pods`, `:deploy` and `:events` switch views, `/` filters, `l` shows logs, `d`
describes, `?` lists every key. Only the alias makes it read-only: `command k9s`,
or a k9s another program starts, can delete and edit.

### Logs older than the pod

kubectl and stern read the log on the node, which is rotated at about 10 MB and
goes away with the pod. For older logs, search the cluster's log store:

- **Datadog:** `kube_namespace:<namespace> kube_deployment:<name> "<text>"`.
- **Google Cloud Logging:** `resource.type="k8s_container"` and
  `resource.labels.namespace_name="<namespace>"`.
- **Azure**, on the cluster's page under Logs. Keep `tostring`: without it, a
  search in JSON logs finds nothing.

  ```kusto
  ContainerLogV2
  | where TimeGenerated > ago(3d)
  | where PodNamespace == "<namespace>" and PodName startswith "<name>"
  | where tostring(LogMessage) has "<text>"
  | project TimeGenerated, PodName, LogMessage
  | order by TimeGenerated asc
  ```

## Settings

```toml
[settings.cloud-k8s]
az_check = true
```

| Key | Default | Notes |
| --- | --- | --- |
| `az_check` | `true` | `false` stops doctor asking for `az login`, for a Mac that only uses GKE; any other value also turns it off, silently |

## Files

| File | In `$HOME` | How |
| --- | --- | --- |
| `home/.config/zsh/conf.d/kube.zsh` | `~/.config/zsh/conf.d/kube.zsh` | linked: the shortcuts, and gcloud's `bin` on `PATH` |
| `data/kubeconfig.awk` | not linked; run by `doctor.sh` | counts clusters and finds outdated sign-in settings |

## What doctor checks

- **`shell`:** your zsh loads the shortcuts.
- **`az`:** you have signed in to Azure. An expired sign-in still shows green.
- **`kubelogin`:** the one on `PATH` is Azure's.
- **`gke`:** the GKE plugin is installed and on `PATH`.
- **`kubeconfig`:** the file is readable, and no cluster in it uses a sign-in
  kubectl has removed or asks for a device code each time.

The checks only read files, and the tool checks are silent when the tool is not
installed. The messages and their fixes are in
[troubleshooting](../../docs/troubleshooting.md#cloud-k8s).

## Removing it

`dot remove cloud-k8s` takes the link away. The packages stay, and so does the
GKE plugin: `gcloud components remove gke-gcloud-auth-plugin`. `~/.kube/config`
and `~/.azure` are yours and are never touched.

## Details

### One context per shell

A *context* is a cluster plus a user and a namespace. `kubectx` and
`kubectl config use-context` change it in `~/.kube/config`, which every window
reads. `kx` and `kn` instead copy the context to a private file, point this
window's `KUBECONFIG` at it, and delete it when the shell exits
([why](../../docs/design.md#why-does-kx-switch-only-one-shell)).

- A new window starts on the context `~/.kube/config` names. Only a plain
  `kubectl config use-context` or `kubectx` changes that.
- After `kx`, `kubectx`, `kubectl config use-context` and `dot doctor` see only
  that one context in the window. Switch with `kx`.
- `KUBECONFIG_SHARED` holds the path of the shared file, which `kx`,
  `aks-creds` and `gke-creds` use.
- Without fzf, `kx` lists the contexts instead of opening a picker.

### What the fetch commands run

`aks-creds` runs `az aks get-credentials`, then
`kubelogin convert-kubeconfig -l azurecli`, so kubectl uses your `az login`
instead of asking for a device code. `az` asks before it overwrites a cluster you
already have; saying yes is safe. `gke-creds` runs
`gcloud container clusters get-credentials`.

### No cluster names here

This repo is public, and cluster names belong to an employer, so none are in it
([why](../../docs/design.md#why-does-cloud-k8s-name-no-cluster)). Keep your own
shortcuts in `~/.config/zsh/local.zsh`, which is not in the repo:

```sh
alias aks-prod='aks-creds <resource-group> <cluster>'
```

### Why the tap for kubelogin

Homebrew's own `kubelogin` is a different program with the same name, and it
cannot sign in to AKS. Azure's is in the `Azure/kubelogin` tap.

### When access fails

- **`AADSTS` errors, or kubectl asks you to sign in:** `az login` has expired.
  Run it again.
- **`Forbidden`:** production may need an elevated role (PIM or an Entra group).
  Activate it, then `az login` again so the sign-in carries it.
- **`gke-gcloud-auth-plugin not found` in an editor or script:** `kube.zsh` loads
  only in interactive zsh. Add `$(brew --prefix)/share/google-cloud-sdk/bin` to
  that program's `PATH`, or start it from a terminal.
