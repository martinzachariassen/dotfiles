# Uninstalling

```sh
bash uninstall.sh --dry-run    # print every intended change, make none
bash uninstall.sh              # do it, and keep your apps' data
bash uninstall.sh --purge      # leave the Mac as it was before install.sh
```

> [!CAUTION]
> This is a full reset. It removes **all of Homebrew**, with every app and tool in
> it, also those you installed yourself. To undo one module, use
> [`dot remove`](#undoing-one-module-instead).

It removes the links, generated files, apps, the `dot` command, the config and
logs, Homebrew, and last the checkout. Without `--purge`, Xcode, its simulators and
the Command Line Tools stay.

The run first shows the preview, then asks you to type `remove`. It ends with a list
of what is still on the Mac.

[Before you run it](#before-you-run-it) ·
[What --purge adds](#what---purge-adds) ·
[Homebrew goes in its entirety](#homebrew-goes-in-its-entirety) ·
[Casks go first](#casks-go-first-while-homebrew-still-works) ·
[Three things it will not do](#three-things-it-will-not-do) ·
[Undoing one module instead](#undoing-one-module-instead)

## Before you run it

- **Run it from Terminal.** It refuses to start in an app it would remove, such as
  cmux or VS Code. Under `tmux` it cannot tell, and says so.
- **Start it in the checkout this Mac was set up from.** It refuses in another
  clone, which would find none of the links.
- **Push what you want to keep.** The preview names uncommitted and ignored files,
  commits on no remote, stashes, and worktrees that share the checkout's history.
- **For `--purge`, give Terminal Full Disk Access** under *System Settings >
  Privacy & Security*, then quit and reopen it. The run refuses to start without
  it, since Homebrew could not delete some apps' data.
- **Have an administrator password.** It is asked for before anything goes.
- **Save your work and quit your apps**, the Claude app included. An app is removed
  whether it is open or not.
- **Fix what the preview marks with `✗`.** The real run does not start until the
  preview is clean.
- **Have your 1Password Secret Key elsewhere,** or you cannot sign in again.

## What --purge adds

Without it, what you made or signed in to stays, and installing again picks it up.
`--purge` also takes:

| What | How |
|---|---|
| Your apps' settings, sign-ins and local documents | `brew uninstall --zap` |
| The colima VM, with every image and volume | `colima delete --data` |
| Every `mise` language runtime, other projects' too | `mise uninstall --all` |
| `~/.claude`, with its conversations and memory | deleted |
| What colima, Docker, mise and the languages leave: settings, state and caches | deleted |
| The GitHub sign-in | `gh auth logout`, then its folder |
| The Google Cloud sign-in, and Claude's SSH key | deleted; take the key off GitHub yourself |
| zsh history and the zoxide database under `~/.local` | deleted |
| Xcode, every simulator and the Command Line Tools | deleted with `sudo`, whoever installed them |
| What Homebrew's uninstaller leaves in `/opt/homebrew` | deleted with `sudo` |

It also copies back the files an `apply` once moved aside, the oldest copy of each,
where nothing has taken the place. macOS settings stay as `dot apply` set them.

- **Not touched:** your own `~/.zsh_history`, `~/.ssh/known_hosts` and `~/go/src`, a
  folder that is a link to somewhere else, and `~/.colima` when it holds a VM of
  another profile.
- **`git` goes too**, with the Command Line Tools, until `install.sh` puts them back.
- **`--dry-run --purge` lists each file and folder** of the apps on this disk. Most
  go to the Trash; some are deleted outright.

## Homebrew goes in its entirety

Homebrew's uninstaller takes everything and keeps no record of who asked for what,
so the preview gives the real number:

```
── Homebrew and the repo ───────────────────────────────────────────────────
  → uninstall Homebrew and all 81 formulae it manages
  → remove       /Users/you/Developer/personal/dotfiles
```

It also names the packages you installed yourself, which no Brewfile here lists.

## Casks go first, while Homebrew still works

Homebrew's own uninstaller does not remove the apps in `/Applications`, or stop the
services it started. So the order is: the modules' `remove.sh`, the links, services,
the apps one by one, the `dot` command with config and logs, Homebrew, the checkout.

- **If a module hook fails**, the run stops before any data or link is removed. The
  next run needs those links to know the module was here.
- **If an app fails**, the rest are still tried, and the run stops before Homebrew,
  the only tool that can remove it. You still have `dot`: fix what it names and run
  it again.
- **A network failure changes nothing.** Homebrew's uninstaller is downloaded before
  the first step.
- **You can be asked for the password again**: before Homebrew if the first answer
  has run out, and with `--purge` once more after it. Without that last answer, the
  run lists what needs it and removes the rest.

The last line is the verdict: `Done. The uninstall is complete.`, or `Finished, but
not everything could be removed` with exit status 1. An open `zsh` window
[becomes a plain one](../modules/zsh/README.md#removing-it) at its next prompt.

## Three things it will not do

- **Delete your backups.** `~/.local/state/dotfiles/backups/` holds the files an
  `apply` moved aside, and nothing else has a copy. Delete it yourself.
- **Delete a file it did not make, without `--purge`.** It takes links into the repo,
  files it can prove it generated, its own keys in the settings files of Claude Code
  and the Claude app, and its own config and log folders. A folder that holds
  anything else stays, and is reported.
- **Put macOS settings back.** It lists the domains
  [`macos-defaults`](../modules/macos-defaults/README.md#removing-it) wrote to, when
  more than half of its values are still in force.

## Undoing one module instead

`dot remove <module>` undoes one, and `dot add <module>` puts it back. See
[enabling and disabling](configuration.md#enabling-and-disabling). Why the full
uninstall is a script of its own is in
[design](design.md#why-is-uninstall-a-script-and-not-a-verb).
