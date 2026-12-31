# Make it yours

For someone other than me: how to try this on your own Mac without committing
to it, what to change in a fork, and what to know before you run anything.

**Steps**
[Is it for you?](#is-it-for-you) ·
[Before you run anything](#before-you-run-anything) ·
[Fork and install](#fork-and-install) ·
[Try one module at a time](#try-one-module-at-a-time) ·
[Replace what is mine](#replace-what-is-mine) ·
[Keep up with this repo](#keep-up-with-this-repo) ·
[Back out](#back-out)

## Is it for you?

It fits if you have an Apple Silicon Mac, already use Homebrew or are happy to,
and want packages, config files and macOS settings in one repo you can read
from end to end.

It does not fit if you need Linux, Intel Macs or per-machine templates.
[chezmoi or Nix](design.md#why-not-chezmoi-stow-nix-or-ansible) will serve you
better there. And if you only want an idea or two, copy the file you like: the
license is MIT and most config files stand on their own.

## Before you run anything

- **Your existing config files are moved, not merged.** A `~/.zshenv` in the
  way of a link goes to `~/.local/state/dotfiles/backups/`, and mine takes its
  place. [Getting one back](how-to.md#get-back-a-file-that-apply-moved-to-backups)
  is a recipe.
- **`macos-defaults` cannot be undone.** It never records the values it
  replaces. Read [its table](../modules/macos-defaults/data/defaults.tsv) before
  you enable it.
- **`uninstall.sh` removes all of Homebrew**, including packages you had before
  you found this repo. To leave without that, see [Back out](#back-out).
- **`ssh` and `git` expect 1Password.** `ssh` points every host at 1Password's
  SSH agent, and `git` installs the app to sign commits. Without 1Password,
  leave both off: untick them in the wizard if the profile you start from
  includes them.
- **The installer has no dry run.** It ends in a real `dot apply`, and the last
  Yes in the wizard installs and links what you picked. A preview needs a config
  to preview, so `dot apply --dry-run` stops until the wizard has written one.
  That is why the steps below start from the profile `none`.
- **Installing Homebrew needs an administrator account.**

## Fork and install

Fork first. The links point into the checkout, and `dot apply --pull` follows
its remote, so a machine installed from my repo gets my next change too.

```sh
export DOTFILES_REPO=https://github.com/<you>/dotfiles.git
curl -fsSL https://raw.githubusercontent.com/<you>/dotfiles/main/install.sh | bash
```

`DOTFILES_REPO` is what gets cloned; without it the script clones mine. Set
`DOTFILES_DIR` as well to put the checkout somewhere other than
`~/Developer/personal/dotfiles`.

The wizard, the setup that runs at the end, asks for your GitHub username; leave
it blank to skip this. It reads your name, noreply email and
signing key from your public profile. Nothing in the repo holds
[an identity](configuration.md#identity), so there is none of mine to remove.

## Try one module at a time

Pick the profile **`none`** in the wizard. You get the
[core packages](../core/Brewfile) (bash, dasel, fzf, git and taplo) and the
`dot` command, and no config file of
yours is touched. Then preview a module, and add it when you like what you see:

```sh
~/.local/bin/dot add zsh --dry-run
~/.local/bin/dot add zsh
```

`zsh` is a good first one: it needs no account, and it puts `~/.local/bin` on
your `PATH`, so a new terminal finds `dot` without the full path. If you have a
`~/.zshenv` of your own, it is moved to the backups. Your `~/.zshrc` stays where
it is but is no longer read, since zsh now looks in `~/.config/zsh`; copy the
lines you want to keep into `~/.config/zsh/local.zsh`. `dot remove zsh` takes the
links away again, and zsh reads your `~/.zshrc` as before. It leaves the packages
installed, and does not put a backed-up file back for you:
[how to](how-to.md#get-back-a-file-that-apply-moved-to-backups).

If you answer No, or the installer stops, nothing of yours has been linked. Run the
same command again to pick up where it was.

## Replace what is mine

The modules hold my taste. These are the files worth reading before you enable
the module they belong to:

| Module | Look at | Because |
| --- | --- | --- |
| `apps` | [`Brewfile`](../modules/apps/Brewfile) | it is my list of apps |
| `claude-code` | [`CLAUDE.md`](../modules/claude-code/home/.claude/CLAUDE.md) | it tells Claude how *I* work, down to the language I write in |
| `git` | [`config`](../modules/git/home/.config/git/config) | aliases and defaults such as `pull.rebase`; signing goes through 1Password |
| `macos-defaults` | [`defaults.tsv`](../modules/macos-defaults/data/defaults.tsv), [`locale.tsv`](../modules/macos-defaults/data/locale.tsv), [`handlers.tsv`](../modules/macos-defaults/data/handlers.tsv) | metric units, a 24-hour clock, and VS Code for text files; the [`browser` setting](../modules/macos-defaults/README.md#settings) expects Safari, and `macos_auto_update` expects every macOS version installed as it comes |
| `ssh` | [`agent.toml`](../modules/ssh/home/.config/1Password/ssh/agent.toml) | it names a 1Password vault called `Development` |
| `vscode` | [`settings.json`](../modules/vscode/home/Library/Application%20Support/Code/User/settings.json) | theme, fonts and formatters are my taste, and it replaces yours; so are the [extensions](../modules/vscode/data/vscode-extensions) |
| `work-apps` | [`Brewfile`](../modules/work-apps/Brewfile) | it is what my employer requires |
| `zsh` | [`aliases.zsh`](../modules/zsh/home/.config/zsh/aliases.zsh) | `ls` and `cat` become `eza` and `bat`, where they are installed |

Then:

1. Delete the directories under `modules/` you will never use, their names in
   [`profiles.toml`](../profiles.toml), and their rows in the `README.md` table.
   Some tests are about one module, so expect to delete those with it.
2. Set `REPO_URL` in [`install.sh`](../install.sh) to your fork, so the
   `DOTFILES_REPO` line above is no longer needed.
3. Change the install command, the fork link and the banner in `README.md`.
4. Add your own: [a package](how-to.md#add-a-package-to-an-existing-module),
   [a config file](how-to.md#add-a-config-file-to-an-existing-module) or
   [a module](how-to.md#add-a-new-module).

Lines that belong to one machine need no fork at all: `~/.config/zsh/local.zsh`
and `~/.ssh/config.local` are
[read and never tracked](how-to.md#keep-a-machine-local-override).

## Keep up with this repo

Your fork is yours, and nothing here reaches it by itself. To take changes from
here, merge them in the checkout like any other upstream. Expect conflicts in
what you changed or deleted:

```sh
git remote add upstream https://github.com/martinzachariassen/dotfiles.git
git fetch upstream
git merge upstream/main
dot apply --dry-run
```

The [changelog](../CHANGELOG.md) says what changed, and
[design](design.md#what-does-a-major-version-protect) says what a major version
means.

## Back out

To undo one module, run `dot remove <module>`; only `macos-defaults` cannot be
put back. To undo all of them and keep Homebrew and the packages, remove each
one, then delete `~/.local/bin/dot`,
`~/.config/dotfiles/` and the checkout. Your old files are still in
`~/.local/state/dotfiles/backups/`.

`uninstall.sh` is the full reset: links, apps, Homebrew and the checkout. Run
`bash uninstall.sh --dry-run` in the checkout and read
[Uninstalling](uninstall.md#homebrew-goes-in-its-entirety) first.
