# containers

Repo: [dotfiles](../../README.md) · The module contract:
[docs/modules.md](../../docs/modules.md)

Docker on this machine is [colima](https://github.com/abiosoft/colima): a Linux
VM running dockerd, driven by the ordinary `docker` CLI. Docker Desktop is not
installed and is not wanted — it ships a GUI, a licence, and a privileged helper
for a daemon this replaces in one command.

## What it manages

`colima`, the `docker` CLI, its `docker-buildx` and `docker-compose` plugins,
and `docker-credential-helper`, all as formulae. `apply.sh` links the two
plugins into `~/.docker/cli-plugins/`.

```mermaid
flowchart LR
  CLI["docker CLI<br/>(brew formula)"] --> CTX["docker context<br/>colima registers it"]
  CTX --> VM["colima VM<br/>dockerd inside"]
  P["~/.docker/cli-plugins/<br/>docker-compose · docker-buildx"] -. "apply.sh symlinks<br/>from Homebrew's prefix" .-> CLI
```

The plugins are linked rather than pointed at with `cliPluginsExtraDirs` in
`~/.docker/config.json`, which `docker login` owns. Their targets sit outside
`$DOT_ROOT`, which is why this module needs a `remove.sh` at all — the uninstall
sweep only sees links that point back into the repo.

### Not automatic

**Nothing starts the VM at login.** The previous dotfiles registered a launchd
agent for it: ~80 lines of `launchctl bootout`/`bootstrap` with a transient
failure mode, in exchange for saving one command on the mornings you actually
use Docker. `dot doctor` reports a stopped VM instead.

If you want it on a given machine, Homebrew already ships the service
definition, so there is no plist to write:

```sh
brew services start colima
```

That line stays out of `apply.sh` on purpose. Installing colima makes it
available; starting it at login changes how the machine behaves all day, for a
VM that holds its CPUs and RAM whether or not you open Docker. It is a
per-machine choice, and turning it on makes `dot doctor`'s "not running" warning
wrong — a stopped VM would be a real failure by then, not the normal state.

**The VM's shape stays a per-machine command.** `colima start --cpu 6 --memory
12` is remembered for that instance and takes effect on the next start, so a
machine that needs more says so once, there. The template below sets what a
machine's *first* boot gets, and nothing after it.

## Files

| File | In `$HOME` | How |
| --- | --- | --- |
| `home/.colima/_templates/default.yaml` | `~/.colima/_templates/default.yaml` | linked |
| Homebrew's `lib/docker/cli-plugins/docker-compose` | `~/.docker/cli-plugins/docker-compose` | linked by `apply.sh` |
| Homebrew's `lib/docker/cli-plugins/docker-buildx` | `~/.docker/cli-plugins/docker-buildx` | linked by `apply.sh` |

### The one thing that is configured here

`home/.colima/_templates/default.yaml` is linked into place so that the first
`colima start` on a machine runs with `sshConfig: false`.

Left at colima's default of `true`, every start prepends an `Include` line to
`~/.ssh/config` — which on this machine is a symlink into this repo. The write
follows the link and lands in `modules/ssh/home/.ssh/config`: an absolute
`/Users/<name>/` path committed to a public repo, above the `config.local`
`Include` that file documents as having to come first. `ssh colima` still works;
the generated config lives in `~/.colima/ssh_config` either way, and you can
`Include` it from `~/.ssh/config.local` if you want it.

Three things about that file:

- **It only reaches instances that do not exist yet.** Once
  `~/.colima/<profile>/colima.yaml` is written, the template is never read
  again. On a machine that already started colima, fix the profile instead:
  `colima stop && colima start --ssh-config=false`. `dot doctor` warns when the
  `default` profile on disk still has it on — `fs_check_tree` sees a correct link, not its
  contents, so only that check can catch it.
- **The other keys in it are colima's defaults, restated, and have to stay.**
  The template replaces the command's flag defaults rather than merging over
  them, so a file containing only `sshConfig` starts a VM with `cpu 0` and
  `disk 0`. colima 0.10.3 fills some gaps back in (`vmType`, `mountType`,
  `hostname`, `portForwarder`, `rootDisk`, `autoActivate`, `binfmt`, the
  Kubernetes version); the others start at zero. Most zeros equal colima's own
  default. Two do not, so they are stated: `cpuType: host` and the
  `host.docker.internal` entry in `network.dnsHosts`.
- **`cpu: 4` and `memory: 8` are the deliberate exception.** Since the keys have
  to be in the file regardless, stating them costs nothing, and colima's stock
  2 GiB is enough to run a container but not to build one — the failure is a
  buildkit step OOM-killed inside the VM, surfacing as a build error that never
  mentions memory. Raise or lower it per machine with the command above.

## Using it

```sh
colima start          # first run downloads the VM image; takes a few minutes
docker ps             # colima registered the docker context for you
colima stop           # reclaims the RAM
```

### The socket JVM tooling needs

`docker ps` works with nothing else set because colima registers a `docker
context` and the `docker` CLI resolves it automatically. Testcontainers
(Maven's `mvn verify`, any JUnit suite that spins up Postgres) does **not**
read that context — it only looks at `DOCKER_HOST` or the default
`unix:///var/run/docker.sock`, neither of which exists on this machine, and
fails claiming Docker is unreachable even while `docker ps` works fine.

`modules/zsh/home/.zshenv` exports two variables once `~/.colima/default`
exists:

- `DOCKER_HOST=unix://$HOME/.colima/default/docker.sock` — points every
  Docker client, Testcontainers included, at colima's socket.
- `TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE=/var/run/docker.sock` — without it,
  Testcontainers bind-mounts `DOCKER_HOST`'s macOS-side path into its Ryuk
  reaper container, which fails: that path does not exist *inside* the colima
  VM, where dockerd's own socket is the ordinary `/var/run/docker.sock`.

They live in the zsh module, not here, because `.zshenv` is the one file
sourced by every zsh process — interactive or not, exactly what a build tool
invoked from a script needs. `doctor.sh` checks the values a shell actually
has, and `tests/containers.bats` pins them to the literals in `.zshenv` so the
two cannot quietly drift apart.

## What doctor checks

- **colima is installed, and the VM is running.** No VM yet, or a stopped
  one, is a warning naming `colima start`.
- **The default profile has `sshConfig` off**, as above.
- **`DOCKER_HOST` and the Testcontainers override are set** in the shell
  running `dot doctor`, once a VM exists. While `~/.zshenv` is linked into
  this repo and neither is set yet, it says they arrive with your next shell. A
  value set to something else is named: a new shell would not fix that.

`doctor.sh` asks `colima status` only once `~/.colima/default` proves a VM
exists. That is not fussiness: **`colima status` creates `~/.colima/_lima` on a
machine that never started a VM**, and a `doctor.sh` that writes to the `$HOME`
it is checking is a contract violation `tests/contract.bats` snapshots for. It
tests the profile directory rather than `~/.colima`, which this module's own
template link makes exist regardless.

## Removing it

`dot remove containers` (and `uninstall.sh`) unlinks the two plugins, stops the
VM if it is running — and **never deletes it**, unless you ask with
[`uninstall.sh --purge`](../../docs/uninstall.md#what---purge-adds). The template link is taken back
by the orphan sweep, like any linked file. The VM holds your images and volumes, so it says
what is left instead:

```sh
colima delete --data    # yours to run; without --data the images and volumes stay
```

`remove.sh` needs proof first: the template link, still in place when it
runs, since links go after the hook. Without it the module never ran here, so
plugin links and a VM on disk are someone else's: nothing is unlinked, the VM
is not stopped, and nothing is said about either.

Without Homebrew on `PATH` the plugin links cannot be *proved* ours, since they
point outside the repo, so they are named and left alone rather than removed on
a guess. A link pointing somewhere other than Homebrew's prefix was put there by
something else — Docker Desktop — and is never touched.
