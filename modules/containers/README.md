# containers

Repo: [dotfiles](../../README.md) · The module contract:
[docs/modules.md](../../docs/modules.md)

Docker from the terminal, without Docker Desktop. Containers run in a small
Linux VM that [colima](https://github.com/abiosoft/colima) manages, and you use
the ordinary `docker` command.

**Installs** 5 packages · **Links** 1 file · **By hand** `colima start` ·
**Taste** mostly generic; the VM gets 4 CPUs and 8 GiB of memory

## What you get

| Package | For |
| --- | --- |
| `colima` | creates, starts and stops the Linux VM Docker runs in |
| `docker` | the `docker` command |
| `docker-compose` | `docker compose`: several containers from one file |
| `docker-buildx` | `docker buildx`: image builds with BuildKit |
| `docker-credential-helper` | lets Docker keep registry passwords in the macOS keychain |

## Set up

```sh
dot add containers
colima start          # the first run downloads the VM image; takes a few minutes
docker ps             # an empty list means it works
```

`dot apply` offers to run `colima start` for you.

### Not automatic

**Nothing starts the VM at login.** It holds its CPUs and memory whether or not
you use Docker, so that is a choice per machine. After a restart, run
`colima start` again, or let Homebrew start it at every login:

```sh
brew services start colima
```

## Using it

| Command | Does |
| --- | --- |
| `colima start` | starts the VM |
| `colima stop` | stops it and gives the memory back |
| `colima start --cpu 6 --memory 12` | starts it with another size, and remembers that; stop a running VM first |

## Files

| File | In `$HOME` | How |
| --- | --- | --- |
| `home/.colima/_templates/default.yaml` | `~/.colima/_templates/default.yaml` | linked: the settings a new VM starts with |
| Homebrew's `docker-compose` plugin | `~/.docker/cli-plugins/docker-compose` | linked by `apply.sh` |
| Homebrew's `docker-buildx` plugin | `~/.docker/cli-plugins/docker-buildx` | linked by `apply.sh` |

## What doctor checks

- **colima is installed and the VM is running.** No VM yet, or a stopped one, is
  a warning.
- **The VM has `sshConfig` off**; see
  [below](#the-one-thing-that-is-configured-here).
- **`DOCKER_HOST` and the Testcontainers override are set** in your shell, once
  a VM exists; see [below](#the-socket-jvm-tooling-needs).

The messages and their fixes are in
[troubleshooting](../../docs/troubleshooting.md#containers).

## Removing it

`dot remove containers` takes the links away and stops the VM. It **never
deletes the VM**, which holds your images and volumes. To delete it yourself:

```sh
colima delete --data    # without --data the images and volumes stay
```

[`uninstall.sh --purge`](../../docs/uninstall.md#what---purge-adds) deletes it
too. The packages stay installed.

Only what is provably this module's is touched:

- Without the template link, the module never ran here, and nothing is done.
- A plugin link that points outside Homebrew, such as Docker Desktop's, stays.
- With Homebrew gone, the plugin links are named and left alone.

## Details

### The one thing that is configured here

The template turns colima's `sshConfig` off. With it on, colima's default, every
start adds an `Include` line to `~/.ssh/config`. With the `ssh` module that file
is a link into this repo, so a path with your user name would end up in the
checkout. For `ssh colima`, `Include` the file `~/.colima/ssh_config` from
`~/.ssh/config.local`.

- **The template only reaches a VM that does not exist yet.** For one you
  already have: `colima stop && colima start --ssh-config=false`.
- **Do not remove the other keys.** The template replaces colima's defaults
  instead of merging with them, so a file with only `sshConfig` starts a VM with
  0 CPUs and no disk. `cpuType` and `dnsHosts` are there because colima does not
  fill them in.
- **`cpu: 4` and `memory: 8` are chosen here.** With colima's own 2 GiB, an image
  build can run out of memory, and the error does not mention memory.

### The socket JVM tooling needs

`docker` finds the VM through a Docker context that colima registers.
Testcontainers, which many Java test suites use, does not read that context and
says Docker is unreachable while `docker ps` works. So the `zsh` module's
`~/.zshenv` sets two variables once `~/.colima/default` exists:

| Variable | Value | Why |
| --- | --- | --- |
| `DOCKER_HOST` | `unix://$HOME/.colima/default/docker.sock` | where the VM's socket is on the Mac |
| `TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE` | `/var/run/docker.sock` | where it is inside the VM, for Testcontainers' cleanup container |

Open a new terminal after the first `colima start` to get them. Without the
`zsh` module, set both in your own shell.

### Why the plugins are linked by a hook

`docker` could also be pointed at them in `~/.docker/config.json`, but
`docker login` owns that file. The links point into Homebrew and not into this
repo, so the general cleanup cannot see them, and `remove.sh` takes them back.

### Doctor asks colima only when there is a VM

`colima status` creates `~/.colima/_lima` on a Mac that never had one, and a
[check must not write](../../docs/design.md#why-does-doctor-never-write). Why
not Docker Desktop is in
[considered and rejected](../../docs/design.md#considered-and-rejected).
