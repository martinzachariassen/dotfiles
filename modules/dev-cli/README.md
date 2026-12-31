# dev-cli

Repo: [dotfiles](../../README.md) · The module contract:
[docs/modules.md](../../docs/modules.md)

Development CLI tools, plus the language runtimes they assume.

## What it manages

Two package managers, and the split is deliberate: **Homebrew owns CLIs, mise
owns runtimes** and the few tools a project pins with them: `golangci-lint`,
`just` and `terraform`. A `brew`-installed runtime moves when Homebrew decides it
does; a mise-installed one moves when you edit a file.

```mermaid
flowchart TD
  B["Brewfile<br/>gh · jq · lazygit · mise · zoxide · …"] --> M
  M["mise"] --> RT["mise install<br/>runtimes pinned in home/.config/mise/config.toml"]
```

The Brewfile: `gh`, `gitleaks`, `jq`, `just-lsp`, `ktlint`, `lazydocker`,
`lazygit`, `mise`, `zoxide`, and the `gcloud-cli` cask.

### Why `apply.sh` exists

`mise activate` never installs anything. Linking `config.toml` alone leaves it
unread until someone runs `mise install` by hand, so this hook runs it.

### Versions are locked

`config.toml` says what to track (`latest`, `temurin-25`); `mise.lock` beside it
says which build that resolved to, with checksums. `apply.sh` runs
`mise install --locked`, so a fresh machine gets exactly the runtimes this one
has, and a tool missing from the lock fails instead of resolving on the spot.
It first reads `mise.lock` against `~/.local/share/mise/installs`, and when
every pinned runtime is already there it says `11 runtimes match mise.lock`
and runs nothing.

Moving to newer versions is deliberate, and lands as a diff to commit:

```sh
cd ~/Developer/personal/dotfiles/modules/dev-cli/home/.config/mise
mise lock --global --bump    # newest within each request; installs nothing
mise install --locked
```

`--global` and the directory both matter: `config.toml` is linked from the repo,
so mise treats it as global config, and run from the repo it writes the lock
next to the real file rather than into `~/.config/mise`. Adding a runtime to
`config.toml` means re-running `mise lock --global` there too; a test fails
until every tool is in the lock.

### New releases wait a week

npm, pip, uv and bun install only releases at least seven days old, so a
compromised version is usually pulled before it can reach this machine
([why](../../docs/design.md#why-does-a-new-package-release-wait-a-week)).
uv and bun read linked files. pip reads `PIP_UPLOADED_PRIOR_TO`, which
`config.toml` sets for every tool mise runs, so the pip of mise's Python waits
and macOS's own `/usr/bin/pip3` does not. npm reads `~/.npmrc`, which `npm login` writes
its token into, so that file stays yours: `apply.sh` appends each line of
`data/npmrc` that is missing, leaves a key you set to another value alone, and
says so. If `~/.npmrc` is a link of your own, the line goes into the file it
points to. Never put a token in it by hand either; use
`//registry.npmjs.org/:_authToken=${NPM_TOKEN}` and `op run`. This module does
not install uv; `uv.toml` waits for the day you do.

### Dependency install scripts do not run

`config.toml` pins npm on its own, ahead of the one bundled with Node, because
npm 12 is the first that skips the `preinstall`, `install` and `postinstall`
scripts of dependencies, and `prepare` for one from git or a file, unless they
are approved. That is where every npm worm
of 2025-26 ran. A project's own scripts still run, so `prepare` and
`prepublishOnly` keep working. Approving one dependency is
[a how-to](../../docs/how-to.md#let-a-dependency-run-its-install-script).

## Files

| File | Linked to | Holds |
| --- | --- | --- |
| `home/.config/mise/config.toml` | `~/.config/mise/config.toml` | the runtimes to track, and pip's release age |
| `home/.config/mise/mise.lock` | `~/.config/mise/mise.lock` | the build each one resolved to, with checksums |
| `home/.config/uv/uv.toml` | `~/.config/uv/uv.toml` | uv's release age |
| `home/.bunfig.toml` | `~/.bunfig.toml` | bun's release age, in seconds |
| `data/npmrc` | not linked; its lines are added to `~/.npmrc` | npm's release age |
| `data/signin.tsv` | not linked; read by `doctor.sh` | one row per CLI that needs a login; see below |
| `data/mise-lock.awk` | not linked; run by `apply.sh` and `doctor.sh` | reads `mise.lock` as `<tool> <version>` lines, so both hooks read it alike |

## What doctor checks

- **Every runtime is installed at the version `mise.lock` pins**, as
  `~/.local/share/mise/installs/<tool>/<version>`, and mise itself is
  installed. A pull that bumped the lock fails here until `dot apply`.
- **`~/.npmrc` holds every line of `data/npmrc`.** A key you set to another
  value is named in dim text, not failed.
- **`gh` and `gcloud` are signed in**, from `data/signin.tsv`.

### `doctor.sh` never invokes mise

`mise ls` **creates** `~/.local/share/mise` and `~/.local/state/mise` on a
machine that has neither — a check that writes to the `$HOME` it is checking.
So the hook reads the install tree directly instead:

```
~/.local/share/mise/installs/<tool>/<version>/  the locked runtime present
```

`doctor.sh` reads the versions out of the repo's own `mise.lock`, with the
same `data/mise-lock.awk` as `apply.sh`, so a runtime added or bumped there is
checked without editing the hook. A lock it cannot read is a warning, not a
pass. `contract.bats`
enforces this with a `mise` stub on `PATH` that records any invocation — the
generic `$HOME` snapshot only fires on a machine that *has* mise.

### The sign-ins a fresh machine still owes you

Installing `gh` and `gcloud` is one `dot apply`. Being able to
*use* them is two more commands, and without a word about it the first 401
arrives an hour later. So `doctor.sh` reads `data/signin.tsv` and reports each
one, and `dot apply` [offers to run it](../../docs/architecture.md#installed-is-not-set-up):

| Column | |
|---|---|
| 1 | the command |
| 2 | the Brewfile package that provides it |
| 3 | the file that proves a login, under `$HOME` |
| 4 | the pattern that proves it — an ERE, matched against that file |
| 5 | the command that puts it there |
| 6 | what it costs — printed under the warning, and the reason to act on it |
| 7 | where its step comes when `dot apply` offers it |

It looks for the **credential store on disk** and never asks the tool.
`gcloud auth list` creates its config directory on a machine that has none —
a check writing to the `$HOME` it is checking, the same
trap `mise ls` sets above.

**A file is not a credential, and neither is a file with bytes in it.** That is
what column 4 is for: every one of these stores outlives the login that filled
it. `credentials.db` is still a SQLite database once its rows are revoked,
and `gh` writes an empty `hosts.yml` the first time it merely *reads* a config.
A size test calls both signed in. The pattern names what a login actually
writes, and `gcloud`'s row points at `configurations/config_default` rather
than the database precisely because `account = …` is a line a revoke clears and
a SQLite page is not.

A file is weaker evidence than a question, so the warning names the path it
looked at: a tool that moves its store — or renames what it writes into it —
would otherwise warn forever with nothing on screen to say why.

A row only speaks when `command -v` finds the tool. That, and not the
`Brewfile`, is what turns a row off: dropping a package from the `Brewfile`
leaves the tool installed, and the row keeps speaking. To decline a tool for
good, drop its row and its package together, then `brew uninstall` it. Column
2 exists for that pairing: `contract.bats` fails while a row names a package
the `Brewfile` does not, so a row here is a claim this module installs the
tool, and a CLI another module owns belongs in *that* module's `doctor.sh`.

## Removing it

It deletes no toolchain. None is safe to delete, and that is the point.
`apply.sh` downloads into a directory full of other projects' toolchains, so
`remove.sh` reports what is left rather than guessing which of it was ours:

| Left alone | Yours to run |
|---|---|
| `~/.local/share/mise` — language runtimes | `mise implode` |

[`uninstall.sh --purge`](../../docs/uninstall.md#what---purge-adds) is the one
that does delete them, because you asked it to.

The lines it added to `~/.npmrc` go, when they still hold exactly what was
written; the rest of the file stays.

Same trade as `macos-defaults`: no state file, so the warning *is* the
deliverable. It stays silent when the directory does not exist, because
`uninstall.sh` runs every module's `remove.sh` and a machine that
never enabled this one must hear nothing. The proof is the linked
`~/.config/mise/config.toml`, so a mise of your own is never mentioned.

## Gotchas

- **mise's data directory is rebuilt by hand.** All three hooks compute it
  (`MISE_DATA_DIR`, else `XDG_DATA_HOME`, else `~/.local/share/mise`), because
  mise does not expose it for scripting and it has to keep resolving once mise
  itself is gone. A test holds the lines in `doctor.sh` and `remove.sh`
  identical.
