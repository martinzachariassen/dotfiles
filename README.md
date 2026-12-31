<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/assets/banner-dark.svg">
    <img src=".github/assets/banner-light.svg" alt="dotfiles: my Mac as code. A terminal runs dot apply, then dot doctor, which says everything looks right." width="100%">
  </picture>
</p>

<p align="center">
  <a href="#quick-start"><b>Quick start</b></a>
  &nbsp;·&nbsp;
  <a href="#modules"><b>Modules</b></a>
  &nbsp;·&nbsp;
  <a href="#commands"><b>Commands</b></a>
  &nbsp;·&nbsp;
  <a href="docs/adopting.md"><b>Make it yours</b></a>
  &nbsp;·&nbsp;
  <a href="#documentation"><b>Documentation</b></a>
  &nbsp;·&nbsp;
  <a href="LICENSE"><b>MIT</b></a>
</p>

Set up a Mac from one repo: apps, config files and macOS settings. `dot apply`
makes the Mac match the repo. `dot doctor` shows what no longer matches, and
changes nothing.

This is my own setup, public so you can read it, borrow from it or fork it. The
engine is generic and holds no identity; the modules are my taste.

## How it works

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/assets/how-it-works-dark.svg">
    <img src=".github/assets/how-it-works-light.svg" alt="dot apply takes the repo and makes your Mac match it: packages, links, settings, for the modules you picked. dot doctor compares the two and changes nothing." width="640">
  </picture>
</p>

- **A module is one folder**, such as `git` or `zsh`: the packages it needs, the
  config files it brings, and small scripts for the rest. You pick the modules.
- **Config files are linked, not copied.** `~/.config/git/config` points into the
  repo, so editing one edits the other.
- **There is no state file.** `dot` looks at the Mac every time, so what it
  reports is what is there. [More on the design](docs/design.md).

## Quick start

You need an Apple Silicon Mac with macOS 15 or newer, and an administrator
account.

> [!IMPORTANT]
> **This is a real install, not a preview.** The script installs Homebrew before
> it asks you anything. Later, a config file in the way of a link is moved to a
> backup folder, not merged. Read [what to know first](docs/adopting.md#before-you-run-anything).

**1. [Fork this repo](https://github.com/martinzachariassen/dotfiles/fork)**, so
that updates come from you and not from me. Then install from your fork:

```sh
export DOTFILES_REPO=https://github.com/<you>/dotfiles.git
curl -fsSL https://raw.githubusercontent.com/<you>/dotfiles/main/install.sh | bash
```

**2. Choose the profile `none`** when the setup asks for one. A profile is a
starting list of modules, and `none` gives you only the `dot` command and the few
tools it runs on. None of your config files are touched.

**3. Preview one module, then add it:**

```sh
~/.local/bin/dot add zsh --dry-run    # shows every change, makes none
~/.local/bin/dot add zsh
```

Open a new terminal, and `dot` works without the full path. Your own `~/.zshrc`
stays on disk but is no longer read; see
[one module at a time](docs/adopting.md#try-one-module-at-a-time) for keeping
lines from it. `dot remove zsh` takes the links away, and zsh reads your
`~/.zshrc` again. Next: [make it yours](docs/adopting.md).

Moving my own setup to a new machine is [a new Mac](docs/new-mac.md).

## What it looks like

`dot add cloud-k8s --dry-run`, a preview:

```
── Applying ─────────────────────────────────────────────────────── 1 module
  ▸ cloud-k8s      Kubernetes on AKS and GKE: kubectl, stern, k9s, az, kube…
      → install      cask azure-cli
      → install      formula azure/kubelogin/kubelogin
      → install      formula k9s
      → install      formula kubectx
      → install      formula kubernetes-cli
      → install      formula stern
      → link         ~/.config/zsh/conf.d/kube.zsh
      → gcloud components install gke-gcloud-auth-plugin
      ✓ 8 changes                                                       0.3s
```

<details>
<summary><strong><code>dot doctor</code> when something is wrong</strong></summary>

A module with no problems is one line. One with a problem opens and says what to
do.

```
── Checking ────────────────────────────────────────────── core + 10 modules
  ✓ core           packages · xcode · homebrew · dot · PATH · config +2
  ✓ apps           packages · Raycast · Stats · Claude
  ✓ claude-code    packages · files · settings · git · auth · plugins
  ✓ cmux           packages · files
  ✓ containers     packages · files · colima · DOCKER_HOST
  ✓ dev-cli        packages · files · runtimes · npmrc · gh · gcloud
  ✓ dotfiles-dev   packages
  ✓ git            packages · files
  ✓ macos-defaults packages · defaults · handlers · filevault · firewall +2
  ▲ ssh            SSH client config; keys come from the 1Password agent
      ▲ ssh          1Password agent holds no keys -- pushes and signing will fail
        unlock 1Password, or tick the key under 1Password > Settings > Developer
        a key outside the vault in ~/.config/1Password/ssh/agent.toml is never offered
  ✓ zsh            packages · files · op
  ✓ orphans        none
  ✓ unmanaged      none

── Result ──────────────────────────────────────────────────────────────────
      ▲ ssh            1Password agent holds no keys -- pushes and signing will fail
  ✓ 10 modules clean

── Left for you ───────────────────────────────────────────────────── 1 step
    1Password    unlock it, so the agent can offer your key
      open -a 1Password
    dot apply goes through these with you.
    Every check, including the ones that passed: dot doctor --verbose
```

</details>

## Modules

Pick the ones you want. Each name links to what it installs, changes and leaves
behind.

| Module | What you get | Good to know |
| --- | --- | --- |
| [`apps`](modules/apps/README.md) | Everyday Mac apps | My app list |
| [`claude-code`](modules/claude-code/README.md) | Claude Code with a status line, a git guard and skills | Its `CLAUDE.md` is mine |
| [`cloud-k8s`](modules/cloud-k8s/README.md) | Tools and shortcuts for Kubernetes on Azure and Google Cloud | Needs cloud accounts |
| [`cmux`](modules/cmux/README.md) | A configured terminal; Option still types æ, ø and å | |
| [`containers`](modules/containers/README.md) | Docker on the command line, without Docker Desktop | |
| [`dev-cli`](modules/dev-cli/README.md) | Developer tools and pinned language versions | My tool list |
| [`dotfiles-dev`](modules/dotfiles-dev/README.md) | The tools that test this repo | Contributors only |
| [`git`](modules/git/README.md) | Git defaults, aliases, your identity and signed commits | Installs 1Password |
| [`ios`](modules/ios/README.md) | iPhone and Apple Watch apps from VS Code | Downloads Xcode |
| [`macos-defaults`](modules/macos-defaults/README.md) | Dock, Finder, keyboard, screenshot and region settings | **Cannot be undone** |
| [`ssh`](modules/ssh/README.md) | SSH with the keys kept in 1Password | Needs 1Password |
| [`vscode`](modules/vscode/README.md) | VS Code with its settings and extensions | My editor setup |
| [`work-apps`](modules/work-apps/README.md) | Intune, Office, Teams and Slack | My employer's list |
| [`zsh`](modules/zsh/README.md) | A ready-made shell: prompt, suggestions, aliases | A good first module |

## Commands

```
dot apply              Make this Mac match the repo
dot add <module>       Turn one module on and apply it
dot remove <module>    Undo one module; its packages stay installed
dot config             Open your config file: name, modules, settings
dot doctor             Check this Mac; changes nothing
```

`apply`, `add` and `remove` take `--dry-run`. `dot apply --pull` updates the repo
first. `dot <command> --help` explains the rest.

## Guarantees

- **`dot` never deletes a file of yours.** One in the way of a link is moved to
  `~/.local/state/dotfiles/backups/`, and that folder is never emptied.
- **A dry run is the real run without the writes,** so it prints the same words.
- **Running it again is safe.** What is already right is left alone.

> [!WARNING]
> `uninstall.sh` is a full reset, not a sixth command. It removes **all of
> Homebrew** and this checkout, and with `--purge` your apps' data too. To leave
> without that, [back out](docs/adopting.md#back-out) instead.

## Documentation

| | Read | For |
| --- | --- | --- |
| **Start** | [Make it yours](docs/adopting.md) | trying it, changing it in a fork, backing out |
| | [Glossary](docs/glossary.md) | a word you do not know |
| **Use** | [How-to](docs/how-to.md) | one task at a time: update, add a package, restore a file |
| | [Configuration](docs/configuration.md) | the one file you edit, and profiles |
| | [Troubleshooting](docs/troubleshooting.md) | looking up a red or yellow line |
| | [A new Mac](docs/new-mac.md) | moving machines, and the sign-ins no script can do |
| | [Uninstalling](docs/uninstall.md) | what the full reset takes and keeps |
| **Understand** | [Design](docs/design.md) | why not chezmoi or Nix, and other whys |
| | [Architecture](docs/architecture.md) | how a run works, and a tour of the code |
| **Extend** | [Modules](docs/modules.md) | writing your own module |
| | [Development](docs/development.md) | testing a change; the rules are in [`CLAUDE.md`](CLAUDE.md) |

## Contributing

Fork freely and take what is useful. This is a personal setup rather than a
product, so pull requests are not expected.
