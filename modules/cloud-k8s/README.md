# cloud-k8s

Repo: [dotfiles](../../README.md) · The module contract:
[docs/modules.md](../../docs/modules.md)

Everything needed to look inside Kubernetes clusters on Azure (AKS) and Google
Cloud (GKE) from the terminal: pods, events, `exec`, and live logs. Only the
`work` profile in `profiles.toml` enables it; on another Mac,
`dot add cloud-k8s` installs it.

- [What it manages](#what-it-manages)
- [Setting it up](#setting-it-up): from a fresh install to `k get pods`
- [Using it](#using-it): switching clusters, pods, logs, k9s
- [Logs older than the pod](#logs-older-than-the-pod)
- [What doctor checks](#what-doctor-checks)
- [Gotchas](#gotchas)

## What it manages

| Package | Why |
| --- | --- |
| `kubernetes-cli` | `kubectl` |
| `stern` | tails logs from every pod matching a name, across restarts |
| `k9s` | a terminal UI for pods, logs, events and `exec` |
| `kubectx` | `kubectx` and `kubens`, to switch cluster and namespace |
| `azure-cli` | `az login` and `az aks get-credentials` |
| `azure/kubelogin/kubelogin` | the credential plugin AKS clusters with Entra ID need |
| `gcloud-cli` | also in `dev-cli`; listed here because GKE needs it too |

`apply.sh` does one thing: it runs
`gcloud components install gke-gcloud-auth-plugin` when the plugin is missing.
kubectl cannot reach a GKE cluster without it, and Homebrew does not ship it.

### Why the tap for kubelogin

homebrew-core's `kubelogin` is int128's generic OIDC plugin, a different
program under the same name. AKS needs Azure's, which lives in the
`Azure/kubelogin` tap. If both were ever installed, `dot doctor` names the
one on `PATH` that is wrong.

### No cluster names here

This repo is public. Cluster names, resource groups, subscriptions and tenants
are an employer's, so none of them are in it. `aks-creds` takes them as
arguments, and the kubeconfig that `az` and `gcloud` write lives in
`~/.kube/config`, which nothing here links. Keep your own shortcuts in
`~/.config/zsh/local.zsh`, which is not in the repo:

```sh
alias aks-prod='aks-creds <resource-group> <cluster>'
```

## Files

| `home/` file | Linked to | Holds |
| --- | --- | --- |
| `.config/zsh/conf.d/kube.zsh` | `~/.config/zsh/conf.d/kube.zsh` | the aliases, `kx`, `kn`, `aks-creds`, `gke-creds`, and the gcloud SDK's `bin` on `PATH` |

| `data/` file | Read by | Holds |
| --- | --- | --- |
| `kubeconfig.awk` | `doctor.sh` | counts contexts and finds auth settings kubectl no longer accepts |

The `zsh` module sources `kube.zsh`; see
[other modules' shell lines](../zsh/README.md#other-modules-shell-lines).

## Setting it up

Every step ends with something to check. `dot doctor` follows along: each step
turns one of its lines green.

**1. Install.** On the work profile `dot apply` already did this. Anywhere
else:

```sh
dot add cloud-k8s
exec zsh                 # load kube.zsh into this window
dot doctor               # the cloud-k8s block: shell, kubelogin and gke green
```

**2. Sign in to Azure.** This opens a browser. Pick the subscription that holds
the cluster when it asks.

```sh
az login
az account show --query name -o tsv     # the subscription you are in
az account set --subscription <name>    # if it is the wrong one
```

**3. Fetch an AKS cluster.** The cluster's resource group and name are on its
page in the Azure portal (Kubernetes services).

```sh
aks-creds <resource-group> <cluster>
k get ns                                # proves the sign-in works end to end
```

`aks-creds` runs `az aks get-credentials`, then
`kubelogin convert-kubeconfig -l azurecli`, so kubectl reuses your `az login`
instead of asking for a device code every time. `Forbidden` from `k get ns`
means you are signed in but have no role on the cluster; see
[Gotchas](#gotchas).

**4. Fetch a GKE cluster.**

```sh
gcloud auth login                       # once per machine, if dev-cli has not
gcloud container clusters list --project <project>   # LOCATION is the region or zone
gke-creds <project> <location> <cluster>
k get ns
```

`gke-creds` runs `gcloud container clusters get-credentials`. GKE names the
context `gke_<project>_<location>_<cluster>`; the prompt shows it as
`gke-<cluster>`, or as the bare name for a production cluster, one starting with
`p-`.

Both `aks-creds` and `gke-creds` add the cluster to `~/.kube/config` and switch
only the shell you ran them in. Every other window stays on its own context.

**5. Check.** `dot doctor` should show the kubeconfig line green with your
context count, and nothing in yellow or red under `cloud-k8s`. A cluster whose
name starts with `p-` shows in bold red in the prompt.

## Using it

| Command | Does |
| --- | --- |
| `k` | `kubectl`, with its completion |
| `kx` | pick a context with fzf, or list them without it; `kx <name>` switches this shell, `kx -` goes back |
| `kn` | `kubens`, for this shell's namespace |
| `k9s` | `k9s --readonly` |
| `aks-creds <rg> <cluster>` | fetch an AKS cluster, convert it for `az login`, and switch this shell to it |
| `gke-creds <project> <location> <cluster>` | fetch a GKE cluster and switch this shell to it |

The prompt shows `☸ <context> (<namespace>)` whenever a kubeconfig exists, in
red for `p-` clusters on AKS and GKE alike. Look at it before every command
that changes something.

### One context per shell

`kubectx` and `kubectl config use-context` write the current context into
`~/.kube/config`, so a switch in one window moves every window, and the others'
prompts stay stale until their next command. `kx` instead copies the chosen
context into a private file under `$TMPDIR` and points this shell's
`KUBECONFIG` at it. kubectl, stern, k9s and the prompt all read it. `kn` copies
the current context the same way before it changes the namespace. The file is
removed when the shell exits.

A new window starts on the context `~/.kube/config` names, which only a plain
`kubectl config use-context` or `kubectx` changes. `KUBECONFIG_SHARED` holds
the path of that file; `kx`, `aks-creds` and `gke-creds` read and write it.

### Pods and what happened to them

```sh
kx <context>; kn <namespace>
k get pods -o wide                      # status, restarts, node
k describe pod <pod>                    # events at the bottom: pulls, OOMKilled, probes
k get events --sort-by=.lastTimestamp   # everything recent in the namespace
k logs <pod>                            # this container's log
k logs <pod> --previous                 # the container that crashed before this one
k logs deploy/<name> --since=2h         # one pod of a deployment, last two hours
k exec -it <pod> -- sh                  # a shell inside; look at mounted files
k top pod                               # CPU and memory, if metrics-server runs
k auth can-i --list                     # what your role lets you do here
```

### Live logs across pods with stern

stern follows every pod whose name matches, and picks up new ones as they
start, so a rolling deploy does not cut you off.

```sh
stern <name-prefix>                       # all matching pods, all containers
stern <name-prefix> --since 30m           # start from half an hour back
stern <name-prefix> -i ERROR -e health    # only lines with ERROR, without health checks
stern <name-prefix> -c <container>        # one container per pod
stern -l app=<label>                      # by label instead of name
stern <name-prefix> -o raw | jq .         # JSON logs, pretty-printed
```

### k9s

`k9s` opens on the current context and namespace. `:pods`, `:deploy`,
`:events` switch views; `/` filters; `l` shows logs, `d` describes, `?` lists
every key. The alias starts it read-only, so the keys that delete, edit or
scale do nothing. `command k9s` starts it without the alias.

## Logs older than the pod

kubectl and stern read the log file on the node. It is rotated at about 10 MB
and disappears with the pod, so yesterday's logs are not there. Search the
cluster's log store instead:

- **Datadog**, if the cluster ships to it: Logs, then
  `kube_namespace:<namespace> kube_deployment:<name> "<text>"`.
- **Azure Log Analytics**: the cluster's page in the portal, then Logs:

  ```kusto
  ContainerLogV2
  | where TimeGenerated > ago(3d)
  | where PodNamespace == "<namespace>" and PodName startswith "<name>"
  | where tostring(LogMessage) has "<text>"
  | project TimeGenerated, PodName, LogMessage
  | order by TimeGenerated asc
  ```

  `LogMessage` is dynamic when the app logs JSON, so `has` against it without
  `tostring` finds nothing.
- **GKE**: Cloud Logging, `resource.type="k8s_container"` and
  `resource.labels.namespace_name="<namespace>"`.

## What doctor checks

Every check reads files; none runs `az`, `gcloud`, `kubectl` or `kubelogin`.
Each is silent when its tool is not installed. The messages and what to do
about each are in
[troubleshooting](../../docs/troubleshooting.md#cloud-k8s).

| Line | Green when | Otherwise |
| --- | --- | --- |
| `shell` | `kube.zsh` is linked and `~/.config/zsh/.zshrc` sources `conf.d/*.zsh` | warning: the aliases and functions do not exist |
| `az` | `~/.azure/azureProfile.json` names a signed-in user | warning: `az login`; also when the file is unreadable; silent with `az_check = false` |
| `kubelogin` | the `kubelogin` on `PATH` is Azure's | failure when it is int128's; warning when it cannot be read |
| `gke` | the plugin sits next to `gcloud` and is on `PATH` | failure when not installed; warning when off `PATH`; dim when the next shell fixes it |
| `kubeconfig` | every file in `KUBECONFIG` (or `~/.kube/config`) is readable and uses current auth | failure for the removed `azure` and `gcp` auth-providers; warning for device-code AKS logins; dim when there is no cluster yet |

The `az` check reads the profile, not the token: a sign-in that has since
expired still shows green, and kubectl's own error is how you learn of it.

## Settings

```toml
[settings.cloud-k8s]
az_check = true
```

| Key | Default | Notes |
|---|---|---|
| `az_check` | `true` | anything but `true` turns the `az` check off, silently |

`azure-cli` comes with the module, so a Mac that only reaches GKE would warn
about `az login` forever. Nothing is written for it; it only decides whether
the `az` check speaks.

## Removing it

`dot remove cloud-k8s` disables the module and unlinks `kube.zsh`. The packages
stay installed, as does the GKE plugin:
`gcloud components remove gke-gcloud-auth-plugin`. `~/.kube/config` and
`~/.azure` are yours and are never touched.

## Gotchas

- **kubectl and stern see only what is still on the node.** See
  [logs older than the pod](#logs-older-than-the-pod).
- **An expired `az login` looks like kubectl asking you to sign in**, or like
  `AADSTS` errors. `az login` again; the kubeconfig does not change.
- **Production access may need an elevated role** (PIM or an Entra group).
  `az login` succeeds without it, and kubectl answers `Forbidden`. Activate the
  role, then `az login` again so the token carries it.
- **`kube.zsh` loads in interactive zsh only.** An editor started from the Dock,
  or a script, has neither the aliases nor the GKE plugin on `PATH`, and
  kubectl there fails with `gke-gcloud-auth-plugin not found`. Add
  `$(brew --prefix)/share/google-cloud-sdk/bin` to that tool's `PATH`, or start
  it from a terminal.
- **k9s is read-only through the alias only.** `command k9s` skips it, and so
  does a k9s started by another program.
- **The prompt is red only for `p-` clusters.** A production cluster named any
  other way stays the normal colour; see
  [the Kubernetes segment](../zsh/README.md#the-kubernetes-segment).
- **In a shell where `kx` has run, `kubectx` and `kubectl config use-context`
  see one context.** The private file holds only the one `kx` chose. Switch
  with `kx`.
- **`az aks get-credentials` overwrites a context of the same name** after
  asking. Running `aks-creds` again on a cluster you already have is safe.
