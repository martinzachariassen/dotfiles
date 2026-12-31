# dev-cli

Repo: [dotfiles](../../README.md) · The module contract:
[docs/modules.md](../../docs/modules.md)

Command-line tools for development, plus the languages and build tools they
need, at the same versions on every Mac.

**Installs** 11 packages and 11 tools through mise · **Links** 4 files ·
**By hand** sign in to GitHub and Google Cloud · **Taste** the languages are the
owner's pick

## What you get

From Homebrew:

| Tool | For |
| --- | --- |
| `gh` | GitHub from the terminal: pull requests, issues, repos |
| `gcloud-cli` | `gcloud`, for Google Cloud |
| `lazygit` | a terminal UI for git |
| `lazydocker` | a terminal UI for Docker; needs a running Docker, as from [`containers`](../containers/README.md) |
| `jq` | reads and filters JSON |
| `gitleaks` | finds passwords and keys in a git repo |
| `zoxide` | `z <part of a name>` jumps to a folder you have been in |
| `ktlint` | checks and formats Kotlin |
| `just-lsp` | editor support for `justfile`s |
| `mise` | installs the tools below |
| `uv` | Python projects: packages, virtual environments and lock files |

From [mise](https://mise.jdx.dev), which keeps each at a fixed version:

| Tool | For |
| --- | --- |
| `java` | Java 25 (Temurin) |
| `maven`, `gradle` | Java and Kotlin builds |
| `go`, `golangci-lint` | Go, and its linter |
| `node`, `npm` | Node.js, and its package manager |
| `bun` | JavaScript runtime and package manager |
| `python` | Python, with pip |
| `just` | runs the commands in a `justfile` |
| `terraform` | infrastructure as code |

## Set up

1. `dot add dev-cli`.
2. Open a new terminal, so the tools are on your `PATH`.
3. Sign in, or say yes when `dot apply` offers it:

```sh
gh auth login --git-protocol ssh --skip-ssh-key
gcloud auth login --update-adc    # replaces application default credentials you have
```

**Without the `zsh` module**, add these to your own `~/.zshrc`. They live in that
module, and the mise tools and `z` do not work without them:

```sh
eval "$(mise activate zsh)"
eval "$(zoxide init zsh)"
```

## Files

| File | In `$HOME` | Holds |
| --- | --- | --- |
| `home/.config/mise/config.toml` | `~/.config/mise/config.toml` | the tools mise installs, and pip's release age |
| `home/.config/mise/mise.lock` | `~/.config/mise/mise.lock` | the exact version of each, with checksums |
| `home/.config/uv/uv.toml` | `~/.config/uv/uv.toml` | uv's release age |
| `home/.bunfig.toml` | `~/.bunfig.toml` | bun's release age, in seconds |
| `data/npmrc` | lines added to `~/.npmrc` by `apply.sh` | npm's release age |
| `data/signin.tsv` | not linked; read by `doctor.sh` | one row per tool that needs a sign-in |
| `data/mise-lock.awk` | not linked; run by `apply.sh` and `doctor.sh` | reads the versions out of `mise.lock` |

## What doctor checks

- **mise is installed, and every tool is there at the version in `mise.lock`.**
  After a pull that changed the lock, this fails until `dot apply`.
- **`~/.npmrc` holds npm's release age.** A value of your own is named, not
  failed.
- **`gh` and `gcloud` are signed in.**

The messages and their fixes are in
[troubleshooting](../../docs/troubleshooting.md#dev-cli).

## Removing it

`dot remove dev-cli` takes the links away, and the line it added to `~/.npmrc` if
it is unchanged. The rest of that file stays, and so do the Homebrew packages.

The mise tools stay too, since your other projects may use them. `mise implode`
deletes them all, and so does
[`uninstall.sh --purge`](../../docs/uninstall.md#what---purge-adds).

## Details

### Homebrew or mise

Homebrew owns command-line tools. mise owns languages, and the few tools a
project pins with them. A Homebrew tool moves when you run `brew upgrade`; a mise
tool moves only when `mise.lock` changes. `mise activate` installs nothing by
itself, so `apply.sh` runs the install.

### Versions are locked

`config.toml` says what to follow, such as `latest`. `mise.lock` says which
version that became. `apply.sh` runs `mise install --locked`, so a tool missing
from the lock fails instead of getting whatever is newest. When everything is
already in place, it runs nothing.

To move to newer versions, then commit the change:

```sh
cd ~/Developer/personal/dotfiles/modules/dev-cli/home/.config/mise
mise lock --global --bump    # writes the lock; installs nothing
mise install --locked
```

Keep both `--global` and the directory: together they make mise write the lock
in the repo, not in `~/.config/mise`. After adding a tool to `config.toml`, run
`mise lock --global` there too; a test fails until the lock has it.

### New releases wait a week

npm, pip, uv and bun install only releases at least seven days old, because a
harmful version is usually pulled before that
([why](../../docs/design.md#why-does-a-new-package-release-wait-a-week),
[how to skip it once](../../docs/how-to.md#install-a-package-released-this-week)).

- **pip:** covers the Python from mise, not macOS's own `/usr/bin/pip3`.
- **npm:** `~/.npmrc` is your file, since `npm login` writes its token there. So
  `apply.sh` adds only the missing line, keeps a value you chose, and writes
  through the link if you made the file one.

**Never type a token into `~/.npmrc`.** Use
`//registry.npmjs.org/:_authToken=${NPM_TOKEN}` and `op run`.

### Dependency install scripts do not run

`npm` is listed apart from `node` because npm 12 is the first that skips the
install scripts of dependencies, where recent npm worms ran. Your own project's
scripts still run. To approve one dependency, see
[the how-to](../../docs/how-to.md#let-a-dependency-run-its-install-script).

### The sign-ins a fresh machine still owes you

`doctor.sh` reads `data/signin.tsv`, and `dot apply`
[offers each missing one](../../docs/architecture.md#installed-is-not-set-up).
The tab-separated columns:

| Column | Holds |
| --- | --- |
| 1 | the command |
| 2 | the Brewfile package it comes from |
| 3 | the file, under `$HOME`, that a sign-in writes |
| 4 | the pattern (ERE) in that file that proves it |
| 5 | the command that signs in |
| 6 | what does not work without it |
| 7 | its place in the order `dot apply` offers steps |

The pattern matters because these files outlive a sign-out. If a tool changes
where or how it stores a sign-in, the warning stays on; it names the file it
looked in.

A row is silent when its tool is not installed. To drop a tool for good, delete
its row and its Brewfile line, then `brew uninstall` it. A test fails if a row
names a package this Brewfile lacks.

### The hooks read files, not mise

`mise ls` and `gcloud auth list` create directories, and a
[check must not write](../../docs/design.md#why-does-doctor-never-write). So the
hooks look in `~/.local/share/mise/installs/<tool>/<version>/`, or under
`MISE_DATA_DIR` or `XDG_DATA_HOME` when set. mise has no command for that path
that works once mise is gone, so each hook works it out itself.
