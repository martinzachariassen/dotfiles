# How-to

One recipe per task: the commands, then what to expect. Paths like
`modules/<name>/Brewfile` are relative to the checkout,
`~/Developer/personal/dotfiles`.

**Keep a machine right**
[Update after months away](#update-this-machine-after-months-away) ·
[Preview a change](#see-what-a-change-would-do-before-making-it) ·
[Upgrade packages](#upgrade-packages) ·
[Turn a module on or off](#turn-a-module-on-or-off-on-one-machine) ·
[Change the git identity](#change-the-git-identity-on-one-machine) ·
[Get back a backed-up file](#get-back-a-file-that-apply-moved-to-backups) ·
[Keep a local override](#keep-a-machine-local-override)

**Daily work**
[Install a package from this week](#install-a-package-released-this-week) ·
[Let a dependency run its install script](#let-a-dependency-run-its-install-script) ·
[Let the Mac sleep](#let-the-mac-sleep-with-claude-open) ·
[Commit with the screen locked](#let-claude-code-commit-with-the-screen-locked) ·
[Get into a Kubernetes cluster](#get-into-a-kubernetes-cluster)

**Change what the repo installs**
[Add a package](#add-a-package-to-an-existing-module) ·
[Keep a hand-installed package](#keep-a-package-you-installed-by-hand) ·
[Add a config file](#add-a-config-file-to-an-existing-module) ·
[Add a module](#add-a-new-module) ·
[Add a setting](#add-a-module-setting) ·
[Add a macOS default](#add-a-macos-default-or-a-file-handler) ·
[Change a VS Code setting](#change-a-vs-code-setting) ·
[Add or drop a VS Code extension](#add-or-drop-a-vs-code-extension) ·
[Add an API key](#add-an-api-key) ·
[Make a change to the repo](#make-a-change-to-the-repo)

## Update this machine after months away

```sh
dot doctor --fetch    # what is behind and what has drifted; writes only inside .git
dot apply --pull      # fast-forward the checkout, then apply it
```

`--pull` refuses over uncommitted changes and never merges, so commit or stash
first. If the checkout has diverged from its upstream, `dot doctor` says so, and
you resolve it by hand.

The run ends with the checks `dot doctor` runs, showing only what is off. A pull
turns no new module on: `dot --help` lists them all, and
[`dot add`](#turn-a-module-on-or-off-on-one-machine) turns one on. Packages are
[upgraded separately](#upgrade-packages).

## See what a change would do before making it

| To preview | Run |
|---|---|
| an apply | `dot apply --dry-run` |
| enabling a module | `dot add <name> --dry-run` |
| removing a module | `dot remove <name> --dry-run` |
| one hook on its own, from the checkout | `DOT_ROOT=$PWD DOT_DRY_RUN=1 bash modules/<name>/apply.sh` (or `remove.sh`) |
| taking everything back | `bash uninstall.sh --dry-run` |

It prints the same words as the real run and ends with
`Dry run: nothing was changed.` ([dry runs](architecture.md#dry-runs)).

`dot apply --pull --dry-run` does not pull, so its plan is for the checkout as it
is now. To see what a pull would bring:

```sh
git -C ~/Developer/personal/dotfiles fetch
git -C ~/Developer/personal/dotfiles log --oneline HEAD..@{u}
```

## Upgrade packages

```sh
brew outdated
brew upgrade             # --greedy also takes casks that update themselves
```

`dot apply` never upgrades anything
([why](design.md#why-does-dot-apply-never-upgrade-anything)). Languages come from
mise and a lock file in the repo; moving to newer ones is a commit
([versions are locked](../modules/dev-cli/README.md#versions-are-locked)).

## Install a package released this week

```sh
npm install --min-release-age=0 <package>
pip install --uploaded-prior-to P0D <package>
uv add --exclude-newer-package '<package>=false' <package>
bun add --minimum-release-age 0 <package>
```

Without the option, all four take only releases at least seven days old
([why](design.md#why-does-a-new-package-release-wait-a-week)) and fail with
`ETARGET` or "no version". To lift it for good in npm, set your own value in
`~/.npmrc`; `dot apply` keeps it and says so.

## Let a dependency run its install script

npm 12 skips these scripts and lists the packages it skipped. Review the package,
then:

```sh
npm install-scripts approve <package>            # in a project: pinned in package.json
npm rebuild <package>                            # run the scripts it skipped
npm install -g --allow-scripts=<package> <tool>  # a global install
```

## Add a package to an existing module

1. Add `brew "<formula>"` or `cask "<cask>"` to `modules/<name>/Brewfile`.
   Command-line tools go in `dev-cli` and apps with a window in `apps`
   ([what belongs there](../modules/apps/README.md#what-belongs-here)). A package a
   module's config needs goes in that module, even when another lists it too
   ([why](modules.md#two-shapes)).
2. `dot apply`. The module's group shows `→ install` for it.
3. `make brew-audit` checks that Homebrew still has the name. It needs the network,
   so [`make check` does not run it](development.md#what-make-check-does-not-run).
4. Commit the Brewfile.

A Brewfile holds only `brew`, `cask` and `tap` lines, comments and blanks.

## Keep a package you installed by hand

`dot doctor` ends with an `unmanaged` line naming packages no Brewfile lists, as
`Formula <name>` or `Cask <name>`. Your next Mac will not get those
([more](architecture.md#looking-the-other-way-packages-nothing-names)).

- **Keep one:** add it to a Brewfile, as [above](#add-a-package-to-an-existing-module),
  and commit. There is nothing to apply. A name with slashes (`acme/tap/tool`) goes
  in whole.
- **Drop one:** `brew uninstall <name>`.

The list is information, not a warning, so you can also leave it.

## Add a config file to an existing module

Move the real file into the module's `home/`, at its path relative to `$HOME`:

```sh
cd ~/Developer/personal/dotfiles
mkdir -p modules/<name>/home/.config/<tool>
mv ~/.config/<tool>/<file> modules/<name>/home/.config/<tool>/
dot apply
```

The run prints `link ~/.config/<tool>/<file>`. Only the file is linked, so anything
else the tool writes in `~/.config/<tool>` stays out of the repo
([the link engine](architecture.md#the-link-engine)).

**Check that the file holds no secret before you commit it.** `make check` parses
every shipped `.json`, `.toml`, `.yaml`, `.zsh` and git config, and fails on a
symlink inside `home/` or a stray file at the top of the module.

## Add a new module

```
modules/<name>/
├── module.toml    description = "..."
├── Brewfile       if it installs anything
├── home/          if it links files
├── data/          if its hooks read a file that is never linked
├── apply.sh       if it needs more than files and packages
├── doctor.sh      if something can go wrong that links and packages do not show
├── remove.sh      if apply.sh leaves something the link sweep cannot see
└── README.md
```

1. Create the directory, in lowercase, and `module.toml` with its one field. With
   only a Brewfile, the description starts with `Packages:`
   ([two shapes](modules.md#two-shapes)).
2. Add the parts you need. A hook is executable (`chmod +x`) and starts like this:

   ```sh
   #!/usr/bin/env bash
   set -euo pipefail
   source "${DOT_ROOT:?}/lib/dot.sh"

   ok <label> '<what it found>'
   ```

   The rules are in [writing one](modules.md#writing-one) and under
   [module hooks](../CLAUDE.md#module-hooks).
3. Write its `README.md`, and add a row to the
   [module table](../README.md#modules); `make check` fails until the name is
   there. To offer it in the wizard, add it to a profile in
   [`profiles.toml`](../profiles.toml).
4. `dot add <name> --dry-run`, then `dot add <name>`, then `dot doctor`.

## Add a module setting

1. Read it in the hook with `module_setting <module> <key> <default>`, or
   `module_setting_bool` for `true`/`false`. Nothing else handles a module name
   with a `-` in it.
2. On a bad value, `fail` and name the key; do not `die`. `dock_tilesize` in
   `modules/macos-defaults/apply.sh` is an example.
3. Document the key, its default and what a bad value does in the module's
   `README.md`, and name it under
   [per-module settings](configuration.md#per-module-settings). `make check` fails
   until it is in backticks in both.
4. Test it in `tests/<module>.bats`, the bad value too. `with_settings` in
   `tests/macos-defaults.bats` is the pattern.
5. Set it under `[settings.<module>]` in `config.toml`, and run `dot apply`.

A check this repo cannot fix needs a setting that turns it off
([why](design.md#why-does-every-check-this-repo-cannot-fix-have-an-off-switch)).

## Add a macOS default or a file handler

Nothing in this module can be undone.

**A default** is one row in `modules/macos-defaults/data/defaults.tsv`, with five
columns separated by tabs, not spaces: domain, key, type (`bool`, `int`, `float` or
`string`), value, and why.

```
com.apple.finder	ShowPathbar	bool	true	where am I
```

- **Write the value as `defaults read` prints it**: a float to 7 significant
  digits. A bool is `true` or `false`. A value that never compares equal is written
  again on every run.
- **A value macOS may write by itself**, as Setup Assistant does with units, goes in
  `data/locale.tsv`, so `remove.sh` does not take it as proof the module ran.
- **A value that needs a setting or a check** goes in `apply.sh`
  ([settings](../modules/macos-defaults/README.md#settings)).

`dot apply --dry-run` shows `write ShowPathbar`, or a count when more than three
keys are pending. Apply restarts the Dock, Finder, SystemUIServer or WindowManager
when needed; an `NSGlobalDomain` or `com.apple.Accessibility` key needs a log out.

**A file handler** is one row in `modules/macos-defaults/data/handlers.tsv`: bundle
id, extension, target, the app's name in `/Applications`, and why. The target is the
type's UTI, or the extension itself when it has none:

```sh
mdls -name kMDItemContentType <some file>    # the UTI
duti -x <extension>                          # after apply: which app holds it; no dot
```

`make check` fails on a row that names Xcode
([file handlers](../modules/macos-defaults/README.md#file-handlers)).

## Change a VS Code setting

Change it in VS Code as usual. `settings.json` is a link into the repo, so the change
shows up here:

```sh
git -C ~/Developer/personal/dotfiles diff modules/vscode
```

**Read the diff before you commit it**: the repo is public, and an extension can write a
token to its settings. A setting for one project goes in that project's
`.vscode/settings.json` instead.

## Add or drop a VS Code extension

**Add one:** put its id, in lowercase, in `modules/vscode/data/vscode-extensions`, then
`dot apply`. The id is on its Marketplace page, or from `code --list-extensions`.

**Drop one:** delete the line and run `code --uninstall-extension <id>`. `dot apply`
uninstalls nothing, so do both.

If only some projects need it, name it in
[the project](../modules/vscode/README.md#extensions-for-one-project) instead.

## Add an API key

1. In the 1Password app, create the item in the **Development** vault, with the key
   in its `credential` field.
2. Check it, without printing it:
   `op read "op://Development/<Item>/credential" | wc -c`
3. Add `<VARIABLE>=op://Development/<Item>/credential` to
   `modules/zsh/home/.config/op/env`, and commit.

Create the item first: one line that does not resolve stops every `op run`. How to
use the key, and the reasons, are in
[adding a key](../modules/zsh/README.md#adding-a-key).

## Turn a module on or off on one machine

```sh
dot add <name>        # into the enabled list, then apply that module
dot remove <name>     # its remove.sh, its links, then out of the list
```

`config.toml` is per machine, so nothing changes anywhere else. Both take
`--dry-run`. `remove` leaves the packages installed, and cannot undo
`macos-defaults`.

Editing the `enabled` list by hand and running `dot apply` works too, but skips
`remove.sh`; `dot doctor` then prints the commands that finish it. See
[enabling and disabling](configuration.md#enabling-and-disabling).

## Let the Mac sleep with Claude open

To sleep now, close the lid or pick Sleep in the Apple menu. To let the Mac sleep by
itself, quit Claude; closing its window is not enough. The `apps` module has the
Claude app keep the Mac awake while it runs
([how it works](../modules/apps/README.md#the-claude-app)).

If something else holds it awake, this names it:

```sh
pmset -g assertions
```

## Let Claude Code commit with the screen locked

1Password cannot approve anything behind a locked screen, so give Claude Code a key
of its own ([how it works](../modules/claude-code/README.md#a-git-key-of-its-own)).
If the wizard made one, only step 3 is left.

1. Make the key:

   ```sh
   ssh-keygen -t ed25519 -N '' -C 'claude-code' -f ~/.ssh/claude_github
   pbcopy < ~/.ssh/claude_github.pub
   ```

2. Run `dot config` and add:

   ```toml
   [settings.claude-code]
   git_key = true
   ```

3. Add the key at <https://github.com/settings/ssh/new> twice, once as an
   **Authentication Key** and once as a **Signing Key**.
4. Run `dot apply`, then `dot doctor --verbose`. It says
   `GitHub has the key for both pushing and signing`, or which is missing.

Restart open Claude sessions. `! git config user.signingkey` answers
`~/.ssh/claude_github` in one that uses the key.

**The key has no passphrase and can write to every repo you can.** Do not back it up:
if it is lost or leaked, delete both entries on GitHub and make a new one. To go back
to 1Password, take `git_key` out and run `dot apply`.

## Get into a Kubernetes cluster

```sh
dot add cloud-k8s                         # the work profile has it; then exec zsh
az login
aks-creds <resource-group> <cluster>      # AKS
gke-creds <project> <location> <cluster>  # GKE, after gcloud auth login
k get pods -n <namespace>
dot doctor                                # every cloud-k8s line green
```

A line that is not green names its fix
([troubleshooting](troubleshooting.md#cloud-k8s)). Switching clusters, live logs and
`k9s` are in [the module's guide](../modules/cloud-k8s/README.md#setting-it-up).

## Change the git identity on one machine

```sh
dot config     # edit [user], and signingkey under [settings.git]
dot apply      # rewrites ~/.config/git/config.local
```

`dot doctor --verbose` then says `commit signing configured`, or, with no key,
`commit signing off -- no signingkey in config.toml`. The wizard sets the identity
only once, when it writes `config.toml` ([identity](configuration.md#identity)).

## Get back a file that apply moved to backups

```sh
ls ~/.local/state/dotfiles/backups/
diff ~/.local/state/dotfiles/backups/<run>/<path> ~/<path>
```

When a real file is in the way of a link, `dot apply` prints
`backup <path>  (real file in the way)` and names the folder at the end. `<run>` is
the time and process id (`20261205-142301-4821`), and `<path>` is relative to
`$HOME`.

- **Lines every machine should have:** copy them into `~/<path>`. That is the link,
  so this edits the repo; commit it.
- **Lines for this machine only:** move them to a
  [local override](#keep-a-machine-local-override).

Do not copy the old file over the link: the next `dot apply` moves it aside again.

Nothing ever removes the backups. `dot doctor --verbose` counts them, and you delete
a run you are done with:

```sh
rm -r ~/.local/state/dotfiles/backups/<run>
```

## Keep a machine-local override

| Tool | File | How it wins |
|---|---|---|
| zsh | `~/.config/zsh/local.zsh` | sourced near the end of `.zshrc` |
| ssh | `~/.ssh/config.local` | `Include`d first, and ssh keeps the first value it gets |
| cmux | `~/Library/Application Support/com.cmuxterm.app/config.ghostty` | wins over the linked config ([cmux](../modules/cmux/README.md#a-file-that-overrides-this-one)) |

None is tracked, so none reaches the next machine
([before wiping](new-mac.md#before-wiping-the-old-mac)). Git has no such file:
`~/.config/git/config.local` is rewritten by every apply, from `config.toml`. How a
module behaves on one machine is a
[setting](configuration.md#per-module-settings), and
[there is no templating](design.md#why-no-templating).

## Make a change to the repo

Branch, edit, `make check`, open a pull request, `make check-pr`. The steps, and how
to try a branch on this Mac, are in
[making a change](development.md#making-a-change).
