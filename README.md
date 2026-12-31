<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/assets/banner-dark.svg">
    <img src=".github/assets/banner-light.svg" alt="dotfiles: my Mac as code. A terminal runs dot apply, then dot doctor, which says everything looks right." width="100%">
  </picture>
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/github/license/martinzachariassen/dotfiles" alt="License: MIT"></a>
</p>

<p align="center">
  <a href="#why-this-exists"><b>Why</b></a>
  &nbsp;·&nbsp;
  <a href="#quick-start"><b>Quick start</b></a>
  &nbsp;·&nbsp;
  <a href="#commands"><b>Commands</b></a>
  &nbsp;·&nbsp;
  <a href="#modules"><b>Modules</b></a>
  &nbsp;·&nbsp;
  <a href="docs/adopting.md"><b>Make it yours</b></a>
  &nbsp;·&nbsp;
  <a href="#documentation"><b>Documentation</b></a>
  &nbsp;·&nbsp;
  <a href="docs/uninstall.md"><b>Uninstall</b></a>
</p>

One Mac described as code: Homebrew packages, config files symlinked into
`$HOME`, and the few macOS settings that are not files at all. `dot apply` makes
a machine match the repo, and `dot doctor` tells you, without changing
anything, whether it still does.

It is my own setup, kept public so you can read it, borrow from it, or fork it.
The machinery is generic and holds no identity; the modules are my taste.
[Make it yours](docs/adopting.md) shows how to try it one module at a time, and
what to swap out.

## Why this exists

I wanted one question answered at any time: does this Mac still match the
repo, and if not, what exactly is off? Stow, chezmoi, Nix and Ansible each
cover part of the setup, but none of them installs the packages, links the
files, sets the `defaults` and then reports the drift, read-only, in one
place. So this is a few thousand lines of plain bash with no state file, and
[docs/design.md](docs/design.md) answers each "why not X" in turn.

## Quick start

You need an Apple Silicon Mac running macOS 15 or newer. Nothing else has to be
installed first.

> [!IMPORTANT]
> **Not me? Fork it first.** The command below installs from *my* repo, so
> `dot apply --pull` would bring you my next change too.
> [Make it yours](docs/adopting.md#fork-and-install) has the command for a fork,
> and [what to know before you run it](docs/adopting.md#before-you-run-anything).

**1. Run the installer.**

```sh
curl -fsSL https://raw.githubusercontent.com/martinzachariassen/dotfiles/main/install.sh | bash
```

It installs the Xcode Command Line Tools, Homebrew and bash 5, and clones this
repo to `~/Developer/personal/dotfiles`.

**2. Pick your modules.** A first-run wizard asks which parts of the repo this
machine should have and writes your answer to `~/.config/dotfiles/config.toml`.
From then on, `dot apply` applies it.

**3. Finish by hand.** Open a new terminal, then follow
[the manual steps](docs/new-mac.md#the-manual-steps): sign-ins and switches no
script can take for you, which the first run lists as warnings. After them,
`dot doctor` should end with *Everything looks right.*

## What it does

| | |
| --- | --- |
| **Installs packages** | Homebrew, with one `Brewfile` per module plus a small core every machine gets. |
| **Links config files** | Symlinks into `$HOME`, so editing `~/.config/git/config` edits the file in this repo. |
| **Runs module hooks** | For what a symlink cannot do: macOS `defaults`, a generated git include, a `jq` merge into `~/.claude/settings.json` and the Claude app's settings. |
| **Reports drift** | `dot doctor` is read-only. A healthy module is one line; a broken one expands to say what. It also names packages installed by hand that no `Brewfile` would put on your next machine. |
| **Takes it back** | `dot remove` undoes one module. [`uninstall.sh`](docs/uninstall.md) is the full reset: it never deletes a config file of yours, but it does remove all of Homebrew. |

`dot apply --dry-run` on a Mac that already matches the repo. A module with
nothing to do is one line: what it found, and how long it took.

```
── dot apply ──────────────────────────────── DRY RUN -- nothing will change
    repo         ~/Developer/personal/dotfiles
    config       ~/.config/dotfiles/config.toml
  ✓ packages       5 packages                                           0.2s
  ✓ read           config parses · 11 modules known · 25 hooks parse

── Applying ────────────────────────────────────────────── core + 11 modules
  ✓ core           shim current                                         0.0s
  ✓ apps           9 packages · 2 apps opened once                      0.3s
  ✓ claude-code    2 packages · 14 links · 1 Claude Code plugin insta…  0.4s
  ✓ cmux           2 packages · 2 links                                 0.3s
  ✓ containers     5 packages · 1 link                                  0.2s
  ✓ dev-cli        10 packages · 4 links · ~/.npmrc holds 1 setting ·…  0.3s
  ✓ dotfiles-dev   4 packages                                           0.2s
  ✓ git            1 package · 1 link · identity: Martin Zachariassen…  0.3s
  ✓ ios            9 packages · 1 link · 2 VS Code extensions install…  0.4s
  ✓ macos-defaults 1 package · 52 keys already set                      0.6s
  ✓ ssh            2 packages · 2 links                                 0.3s
  ✓ zsh            7 packages · 7 links · ~/.config/op is 700           0.3s

── Plan ──────────────────────────────────────────────────────────── dry run
  ✓ changes      none -- this Mac already matches the repo
    Dry run: nothing was changed.
```

A module with something to do opens instead, and shows each change as it
happens: `→ install  cask spotify`, then a live line with the download's
progress, then `✓ installed  cask spotify`. A real run ends on `Done` and the
same checks `dot doctor` runs.

<details>
<summary><strong>What a problem looks like</strong></summary>

`dot doctor` on a machine where colima is stopped and one cask was installed
by hand. A healthy module stays one line; one with a finding expands, and the
result repeats what needs attention.

```
── Checking ────────────────────────────────────────────── core + 11 modules
  ✓ core           packages · xcode · homebrew · dot · PATH · config +2
  ✓ apps           packages · Raycast · Stats
  ✓ claude-code    packages · files · settings · auth · plugins
  ✓ cmux           packages · files
  ▲ containers     Docker via colima (a Linux VM, no Docker Desktop)
      ▲ colima       not running (start it with: colima start)
  ✓ dev-cli        packages · files · runtimes · npmrc · gh · gcloud
  ✓ dotfiles-dev   packages
  ✓ git            packages · files
  ✓ ios            packages · files · Xcode · runtimes · extensions +1
  ✓ macos-defaults packages · defaults · handlers · filevault · firewall +2
  ✓ ssh            packages · files
  ✓ zsh            packages · files · op
  ✓ orphans        none
  → unmanaged      1 package no Brewfile names
        Cask curseforge
        add one to a module Brewfile and the next machine gets it too.

── Result ──────────────────────────────────────────────────────────────────
  ▲ 1 warning in 1 of 12 modules
      ▲ containers     colima: not running (start it with: colima start)
  ✓ 11 modules clean
    Every check, including the ones that passed: dot doctor --verbose
```

</details>

## Guarantees

- **Nothing deletes a real file.** A file in the way is moved to
  `~/.local/state/dotfiles/backups/`, and that tree is never removed.
- **Dry run and real run print the same words.** `--dry-run` is the real code
  path with every mutating step turned into a `printf`, so the preview is what
  happens.
- **Re-running is safe, and quiet.** Every step compares before it writes, so a
  module with nothing to do is one line and a second `dot apply` ends on
  `none -- this Mac already matches the repo`.

## Commands

```
dot apply              Install packages, link configs, run module hooks
dot apply --pull       Fast-forward this repo first, then apply
dot apply --dry-run    Show every intended change, make none
dot add <module>       Enable one module and apply it
dot remove <module>    Undo one module and disable it
dot config             Open the config file in $EDITOR
dot config --init      Create it for the first time (runs the wizard)
dot doctor             Check this machine; read-only
dot doctor --verbose   The same, including every check that passed
dot doctor --fetch     The same, after a git fetch, so it sees what origin has now
dot <command> --help   One command in full; dot --help lists the modules
```

`add` and `remove` take `--dry-run` too. While brew downloads a cask, a live
line shows its progress and the time left; `DOT_PROGRESS=0` turns it off.

<details>
<summary><strong>Updating</strong></summary>

```sh
dot apply --pull
```

It refuses over uncommitted changes and only fast-forwards, then hands over to
the `dot` it just pulled.

`dot doctor` warns when the checkout is behind its upstream. It compares
against the last fetch and writes nothing; `dot doctor --fetch` fetches first.

This updates the *configuration*, not the packages. `apply` runs
`brew bundle --no-upgrade`, so a package a Brewfile gained arrives and a newer
version of one you already have does not. Upgrading is `brew upgrade`, on your
schedule.

After months away, start with `dot doctor --fetch`: it shows what is behind and
what has drifted. The
[how-to](docs/how-to.md#update-this-machine-after-months-away) covers the rest.

</details>

<details>
<summary><strong>Configuration</strong></summary>

Everything you choose lives in `~/.config/dotfiles/config.toml`, generated once
by the wizard and yours from then on: your name and email, the list of enabled
modules, and a `[settings.<module>]` table for modules that take options.

Edit it and run `dot apply`, or let `dot add` and `dot remove` edit the module
list for you. They change one line and leave every other byte, comments
included, alone. See [docs/configuration.md](docs/configuration.md).

</details>

## Modules

A module is a directory under [`modules/`](modules/). Enable the ones you want;
the rest stay out of the way.

### Tool modules

These manage a tool's configuration and install the tool as well, so a module
is never half-enabled.

| Module | What it manages |
| --- | --- |
| `git` | [config, aliases, and a generated machine-local include](modules/git/README.md) |
| `ssh` | [client config; keys stay in 1Password's agent](modules/ssh/README.md) |
| `zsh` | [XDG layout, aliases, PATH, `$EDITOR`, starship](modules/zsh/README.md), and API keys as 1Password references |
| `cmux` | [the terminal, plus the Ghostty config it reads](modules/cmux/README.md): Option stays native for Æ/Ø/Å |
| `claude-code` | [the CLI, and keys merged into `~/.claude/settings.json`](modules/claude-code/README.md) |
| `containers` | [Docker via colima](modules/containers/README.md), no Docker Desktop |
| `cloud-k8s` | [Kubernetes on AKS and GKE](modules/cloud-k8s/README.md): kubectl, stern, k9s, az, kubelogin, and a red prompt on production |
| `dev-cli` | [CLI tools and mise-managed language runtimes](modules/dev-cli/README.md) |
| `ios` | [iPhone and Apple Watch apps from VS Code](modules/ios/README.md): Xcode toolchain, simulators, SweetPad, SwiftLint, Swift in Claude Code |
| `macos-defaults` | [Dock, Finder, keyboard, screenshots, locale units, file handlers](modules/macos-defaults/README.md), set imperatively with no files at all |
| `apps` | [GUI casks and fonts](modules/apps/README.md): Raycast, Chrome, VS Code and more; opens the menu bar ones once, and sets up the Claude app |

### Package sets

A Brewfile and nothing else: tools this repo installs but does not configure.

| Module | What it installs |
| --- | --- |
| `work-apps` | [what an employer's machine needs](modules/work-apps/README.md): Intune, Office, Teams, Slack |
| `dotfiles-dev` | [the toolchain `make check` runs](modules/dotfiles-dev/README.md), for a machine you develop *this repo* on |

> [!WARNING]
> [`macos-defaults`](modules/macos-defaults/README.md) is the one
> module nothing can undo. The old values were never read, so they exist
> nowhere, and removing the module names the settings it wrote rather than
> putting them back.

## Documentation

| To | Read | What is in it |
| --- | --- | --- |
| **Use it yourself** | [Make it yours](docs/adopting.md) | For a fork: what to know first, trying one module at a time, what to replace, and how to back out |
| **Set up a Mac** | [A new Mac](docs/new-mac.md) | Moving to a new machine: what to save first, the manual steps after install, and how to verify |
| | [Uninstalling](docs/uninstall.md) | What `uninstall.sh` removes, what it keeps, and why casks go first |
| **Change something** | [How-to](docs/how-to.md) | Recipes for one task each: update after months away, add a package, a config file, a module or a setting, get back a backed-up file |
| | [Configuration](docs/configuration.md) | `config.toml`, enabling and disabling modules, profiles |
| | [Modules](docs/modules.md) | The module contract, the two shapes a module takes, and writing one |
| **Fix something** | [Troubleshooting](docs/troubleshooting.md) | Every red or yellow line `dot` prints, what it means and the fix, by module |
| **Understand it** | [Design](docs/design.md) | Why it is built this way, as questions: why not chezmoi or Nix, why no state file, why five verbs |
| | [Architecture](docs/architecture.md) | The three phases, the link engine, the orphan scan, and a tour of the code |
| | [Glossary](docs/glossary.md) | The repo's words, one entry each: orphan, claim, record, group, tally, shim, the `DOT_*` variables |
| **Work on the repo** | [Development](docs/development.md) | `make check`, the structural limits it enforces, and reading a crash |
| | [`CLAUDE.md`](CLAUDE.md) | The rules for changing the repo, for a person or an agent |

Each module also has its own `README.md`, linked from the tables above, in
one shared shape that starts with what it manages.

## Development

```sh
make check     # shellcheck, shfmt, bats
```

That is the whole list. On a pull request, `make check-pr` runs it on the Mac
and reports the result, so no merge waits for a GitHub runner. The tools are the
`dotfiles-dev` module rather than part of the core, so install them with
`brew bundle --file modules/dotfiles-dev/Brewfile`. See
[docs/development.md](docs/development.md).

<details>
<summary><strong>Project layout</strong></summary>

```
bin/dot          The CLI: dispatches each verb
lib/             The shared library: config, filesystem, Homebrew, output, wizard
core/            What every machine gets: a Brewfile and its apply/doctor hooks
modules/         One directory per module: Brewfile, home/, hooks, README
tests/           bats suites, plus contract.bats for the repo's structural rules
docs/            The longer explanations linked above
install.sh       The bootstrap, run before the repo exists
uninstall.sh     Takes everything back
profiles.toml    Wizard presets: the module profiles
```

</details>

## Contributing

Fork freely, and take whatever is useful; [Make it yours](docs/adopting.md) is
written for that. This is a personal setup rather than a tool built for others,
so pull requests are not expected.

## License

[MIT](LICENSE)
