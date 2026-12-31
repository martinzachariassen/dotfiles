# Uninstalling

```sh
bash uninstall.sh --dry-run    # print every intended change, make none
bash uninstall.sh              # do it, and keep your apps' data
bash uninstall.sh --purge      # leave the Mac as it was before install.sh
```

The counterpart to `install.sh` rather than a sixth `dot` verb: `bin/dot` is
capped at five, and the most destructive thing the repo can do does not belong
behind the command you type every day. The interactive run shows you the
`--dry-run` preview and then asks you to type `remove`. The preview *is* this
script under `--dry-run`, not a hand-written summary that could drift from it.

A full reset: module `remove.sh` hooks, links, generated files, applications,
the `dot` command, config and logs, Homebrew, and finally the checkout. Without `--purge`, Xcode, its
simulators and the Command Line Tools stay. The run ends with a list of what is
still on the Mac.

[Before you run it](#before-you-run-it) ·
[What --purge adds](#what---purge-adds) ·
[Homebrew goes in its entirety](#homebrew-goes-in-its-entirety) ·
[Casks go first](#casks-go-first-while-homebrew-still-works) ·
[Three things it will not do](#three-things-it-will-not-do) ·
[Undoing one module instead](#undoing-one-module-instead)

## Before you run it

- **Run it from Terminal.** It refuses to start in a terminal app it would
  remove, such as cmux or the one inside VS Code: the app would be deleted
  under the run. Under `tmux` it cannot tell, and says so.
- **Start it in the checkout this Mac was set up from.** From another clone it
  would find none of the links, and still take the apps and Homebrew.
- **Push what you want to keep.** The preview names uncommitted and ignored files, commits
  on no remote on any branch, stashes, and worktrees that share the checkout's
  git history.
- **For `--purge`, give Terminal Full Disk Access,** under *System Settings >
  Privacy & Security*, then quit it and open it again. Homebrew may not read what
  some apps keep without it, and stops halfway through the first one. The run
  refuses to start until it is on.
- **Have an administrator password.** It is asked for before anything goes.
- **Save your work and quit your open apps,** the Claude app included. Homebrew
  asks most apps to quit and waits ten seconds, but some casks, such as Bruno
  and ZenNotes, do not name an app to ask. Either way the app is removed, open or
  not.
- **Fix what the preview marks with `✗`.** It still lists everything, but the real
  run does not start until the preview is clean.
- **Have your 1Password Secret Key elsewhere,** or you cannot sign in again.

## What --purge adds

Without it, everything you made or signed in to stays where it is, and
installing again picks it up. `--purge` also takes:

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

It also copies back the files an `apply` once moved aside, the oldest copy of
each, where nothing has taken the place. macOS settings are all that stays as
`dot apply` set it.

Your own `~/.zsh_history`, `~/.ssh/known_hosts` and `~/go/src` are not touched. A
folder that is a link to somewhere else is left alone, and so is `~/.colima` when
it holds a VM of another profile. `git` is gone with the Command Line Tools until
`install.sh` puts them back.

`--dry-run --purge` lists each file and folder of the apps that is on this disk.
Most go to the Trash, some are deleted outright. The VM and the runtimes go
before the apps, while the tools that delete them are still installed.

## Homebrew goes in its entirety

Not just the packages this repo named. Homebrew's uninstaller removes the whole
Cellar and Caskroom and keeps no record of who asked for what. The preview
counts this out rather than describing it, because the sentence version reads
as "the packages this repo installed" and that is the one misreading that
matters:

```
── Homebrew and the repo ───────────────────────────────────────────────────
  → uninstall Homebrew and all 81 formulae it manages
  → remove       /Users/you/Developer/personal/dotfiles
```

Formulae and casks you installed yourself, which no Brewfile here names, are
listed by name. What came along only because another package needs it is not.

## Casks go first, while Homebrew still works

Homebrew *moves* a cask's `.app` into `/Applications`, and its own uninstaller
deletes the prefix and nothing outside it — left to itself it would strand
every GUI app on the machine, still installed with nothing left that can remove
them. `brew services` leaks the same way, so services are stopped first.

Each cask gets a `brew uninstall` of its own, so one that fails does not stop the
rest. If a cask *fails* to uninstall, the run stops before Homebrew: destroying the
only tool that could remove an app you just failed to remove is exactly the
leftover this step prevents.

The last two steps remove Homebrew (which owns the running bash) and the
checkout (which holds the running script), so they hand off to a throwaway
script under `/bin/bash` — the one shell still there once Homebrew is gone.
Homebrew's uninstaller is downloaded before the first step, so a network
failure changes nothing, and the checkout goes only once it has succeeded.
Your password is asked for before the first step, and again here if that has run
out. `--purge` asks once more after Homebrew, whose uninstaller ends the
administrator access when it exits, and names what is left to remove. Without an
answer it skips those, lists them and removes the rest.

The last line is the verdict: `Done. The uninstall is complete.`, or `Finished,
but not everything could be removed` with exit status 1. A `zsh` window this repo
set up then turns into a plain one at its next prompt; see
[zsh](../modules/zsh/README.md#removing-it).

The `dot` command, the config and the logs go after the apps, so a run that
stopped there still has them: fix what it names and run it again.

A module hook that fails stops the run before any data or link is removed. The hooks
take those links as proof that the module ran, so the next run needs them.

## Three things it will not do

- **It never deletes your backup tree.** `~/.local/state/dotfiles/backups/`
  holds real files an earlier `apply` moved aside, and nothing else has a copy.
  It is reported as kept, and deleting it is yours to do.
- **Without `--purge`, it never deletes a real file it did not put there.** Symlinks into the
  repo, the generated files it can prove it wrote — `config.local`,
  `config.claude` and `allowed_signers` by their header, `~/.claude/settings.json` and the Claude app's settings leaf by leaf —
  and the paths that are the repo's own by definition. The directories then go
  with `rmdir`, not `rm -rf`, so a file some other tool left keeps it alive and
  gets reported.
- **It cannot undo macOS defaults.** It reports the domains instead — and only
  when more than half of them are still in force, because it runs every module's
  `remove.sh`, enabled or not, and a machine that never turned
  [that module](../modules/macos-defaults/README.md) on must not be told its
  preferences were changed.

## Undoing one module instead

`dot remove <module>` is the reversible version, and `dot add` puts it back.
See [configuration.md](configuration.md#enabling-and-disabling).
