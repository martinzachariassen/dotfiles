# How-to

Recipes, one per task: the commands, the file to touch, and how to check that
it worked. Each links to the page that explains the why, rather than repeating
it. Paths like `modules/<name>/Brewfile` are relative to the checkout,
`~/Developer/personal/dotfiles`.

**Keep a machine right**
[Update after months away](#update-this-machine-after-months-away) ·
[Preview a change](#see-what-a-change-would-do-before-making-it) ·
[Upgrade packages](#upgrade-packages) ·
[Turn a module on or off](#turn-a-module-on-or-off-on-one-machine) ·
[Change the git identity](#change-the-git-identity-on-one-machine) ·
[Get back a backed-up file](#get-back-a-file-that-apply-moved-to-backups) ·
[Keep a local override](#keep-a-machine-local-override) ·
[Let the Mac sleep](#let-the-mac-sleep-with-claude-code-open) ·
[Commit with the screen locked](#let-claude-code-commit-with-the-screen-locked) ·
[Get into a Kubernetes cluster](#get-into-a-kubernetes-cluster)

**Change what the repo installs**
[Add a package](#add-a-package-to-an-existing-module) ·
[Keep a hand-installed package](#keep-a-package-you-installed-by-hand) ·
[Add a config file](#add-a-config-file-to-an-existing-module) ·
[Add a module](#add-a-new-module) ·
[Add a setting](#add-a-module-setting) ·
[Add a macOS default](#add-a-macos-default-or-a-file-handler) ·
[Add an API key](#add-an-api-key)

**Work on the repo**
[Make a change](#make-a-change-to-the-repo)

## Update this machine after months away

```sh
dot doctor --fetch    # what is behind and what has drifted; writes only inside .git
dot apply --pull      # fast-forward the checkout, then apply it
```

`--pull` refuses over uncommitted changes and never merges, so commit or stash
what `git -C ~/Developer/personal/dotfiles status` shows first. If the checkout
has diverged from its upstream, `dot doctor` says so and the pull is yours to
resolve by hand.

A real apply ends with the same checks `dot doctor` runs, showing only what
failed. Modules added to the repo since are not turned on by a pull: `dot --help`
lists every module and which of them this machine has, and
[`dot add`](#turn-a-module-on-or-off-on-one-machine) turns one on.

This updates the configuration, not the packages; see
[Upgrade packages](#upgrade-packages).

## See what a change would do before making it

| To preview | Run |
|---|---|
| an apply | `dot apply --dry-run` |
| enabling a module | `dot add <name> --dry-run` |
| removing a module | `dot remove <name> --dry-run` |
| one hook on its own, from the checkout | `DOT_ROOT=$PWD DOT_DRY_RUN=1 bash modules/<name>/apply.sh` (or `remove.sh`) |
| taking everything back | `bash uninstall.sh --dry-run` |

A dry run is the real run with every write turned into a line saying it, so it
prints the same words. It ends on `Plan` instead of `Done`, then
`Dry run: nothing was changed.` See [dry runs](architecture.md#dry-runs).

`dot apply --pull --dry-run` names the pull and does not make it, so its plan
is for the checkout as it is now. To see what a pull would bring down:

```sh
git -C ~/Developer/personal/dotfiles fetch
git -C ~/Developer/personal/dotfiles log --oneline HEAD..@{u}
```

## Upgrade packages

```sh
brew outdated
brew upgrade
```

`brew upgrade` can leave out casks that update themselves and casks whose
version is `latest`; `brew upgrade --greedy` takes those too. `dot apply` never upgrades anything,
on purpose: see
[why](design.md#why-does-dot-apply-never-upgrade-anything).

Language runtimes are not Homebrew's. mise installs them from a lock file in
the repo, and moving to newer ones is a commit; see
[versions are locked](../modules/dev-cli/README.md#versions-are-locked).

## Install a package released this week

npm, pip, uv and bun take only releases at least seven days old
([why](design.md#why-does-a-new-package-release-wait-a-week)). An install
that needs a newer one fails with `ETARGET` or "no version". For one install:

```sh
npm install --min-release-age=0 <package>
pip install --uploaded-prior-to P0D <package>
uv add --exclude-newer-package '<package>=false' <package>
bun add --minimum-release-age 0 <package>
```

To lift it for good, set your own value in `~/.npmrc`; `dot apply` keeps it
and says so.

## Let a dependency run its install script

npm 12 skips dependency install scripts and ends the install with a list of
the packages it skipped. Review the package, then:

```sh
npm install-scripts approve <package>            # in a project: pinned in package.json
npm rebuild <package>                            # run the scripts it skipped
npm install -g --allow-scripts=<package> <tool>  # a global install
```

Approving only records the choice; the skipped scripts run on `npm rebuild`.

## Add a package to an existing module

1. Add one line to `modules/<name>/Brewfile`: `brew "<formula>"` or
   `cask "<cask>"`. CLIs go in `dev-cli` and apps with a window in `apps`
   ([what belongs there](../modules/apps/README.md#what-belongs-here)). A
   package a module's own config needs goes in that module, even when another
   module lists it too ([why](modules.md#two-shapes)).
2. `dot apply`. The module's group opens and shows `→ install` for the new
   package.
3. Commit the Brewfile.

`make check` refuses a Brewfile line that is not `brew`, `cask`, `tap`, a
comment or blank. Whether the name still exists in Homebrew is
`make brew-audit`, which needs the network
([what CI does not run](development.md#what-ci-does-not-run)). A package added
to `dotfiles-dev` also goes on the `brew install` line in
`.github/workflows/ci.yml`; `make check` compares the two.

## Keep a package you installed by hand

`dot doctor` ends with an `unmanaged` line listing packages that no Brewfile
names, as `Formula <name>` or `Cask <name>`. Those exist only on this disk, and
the next machine will not get them
([why the list exists](architecture.md#looking-the-other-way-packages-nothing-names)).

For each one to keep, add `brew "<name>"` for a formula or `cask "<name>"` for
a cask to a module Brewfile, as in
[Add a package](#add-a-package-to-an-existing-module), and commit. A name with
slashes (`acme/tap/tool`) comes from a tap and goes in the Brewfile whole. It is
already installed, so there is nothing to apply: the next `dot doctor` no
longer lists it. One you do not want is `brew uninstall <name>`.

The list is information, never a warning, so leaving it alone is fine too.

## Add a config file to an existing module

A file goes under the module's `home/`, at its path relative to `$HOME`. Move
the real file into the repo first, so its content is kept, then apply:

```sh
cd ~/Developer/personal/dotfiles
mkdir -p modules/<name>/home/.config/<tool>
mv ~/.config/<tool>/<file> modules/<name>/home/.config/<tool>/
dot apply
```

The run prints `link ~/.config/<tool>/<file>`, and `dot doctor` shows the
module's `files` check green. Only the file is linked; `~/.config/<tool>` stays
a real directory, so anything else the tool writes there stays out of the repo
([the link engine](architecture.md#the-link-engine)).

Check the file holds no secret before committing it. `make check` parses every
shipped `.json`, `.toml`, `.yaml`, `.zsh` and git config, and fails on a file
at the top of the module rather than under `home/`, or on a symlink inside
`home/`.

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

1. Create the directory and `module.toml` with its one field. The name is
   lowercase and matches the directory. For a package set, a Brewfile and
   nothing else, the description starts with `Packages:`
   ([two shapes](modules.md#two-shapes)).
2. Add a Brewfile, files under `home/`, and hooks as needed. A hook starts the
   same way every time, and is executable (`chmod +x`):

   ```sh
   #!/usr/bin/env bash
   set -euo pipefail
   source "${DOT_ROOT:?}/lib/dot.sh"

   ok <label> '<what it found>'
   ```

   The rules a hook follows are in [writing one](modules.md#writing-one) and
   under [module hooks](../CLAUDE.md#module-hooks).
3. Add a row to the tool-module or package-set table in the
   [README](../README.md#modules); `make check` fails until the name is there.
   Write the module's own `README.md`. To offer it in the wizard, add it to a
   profile in [`profiles.toml`](../profiles.toml).
4. `dot add <name> --dry-run`, then `dot add <name>`, then `dot doctor`.

## Add a module setting

1. Read it in the hook with `module_setting <module> <key> <default>`, or
   `module_setting_bool <module> <key> <default>` for `true`/`false`. Nothing
   else gets dasel's syntax right for a module name with a `-` in it.
2. Check the value yourself, and `fail` on a bad one, naming the key, rather
   than `die`. `dock_tilesize` in `modules/macos-defaults/apply.sh` is an
   example.
3. Document the key, its default and what a bad value does in the module's
   `README.md`, and name it under
   [per-module settings](configuration.md#per-module-settings).
   `make check` fails until the key appears in backticks in both.
4. Test it in `tests/<module>.bats`: write a config holding the setting, run
   the hook, assert on the result, and test the bad value too.
   `with_settings` in `tests/macos-defaults.bats` is the pattern.
5. On a machine, put the key under `[settings.<module>]` in `config.toml` and
   run `dot apply`.

A check this repo cannot fix needs a setting that turns it off
([why](design.md#why-does-every-check-this-repo-cannot-fix-have-an-off-switch)).

## Add a macOS default or a file handler

**A default** is one row in `modules/macos-defaults/data/defaults.tsv`, five
columns separated by tabs (`tests/macos-defaults.bats` refuses a row typed with
spaces): domain, key, type (`bool`, `int`, `float` or
`string`), value, and why.

```
com.apple.finder	ShowPathbar	bool	true	where am I
```

A value macOS may write on its own, the way Setup Assistant writes the units,
goes in `data/locale.tsv` instead, so `remove.sh` does not take it as proof the
module ran.

`dot apply --dry-run` shows `write ShowPathbar` in the `macos-defaults` group,
or a count of keys and domains when more than three keys are pending.
Write the value the way `defaults read` prints it (a bool as `true` or
`false`, a float to 7 significant digits); a value that never compares equal is written again on every run.
After a real apply, `defaults read <domain> <key>` shows it. Apply restarts
Dock, Finder, SystemUIServer or WindowManager when it wrote a key one of them
reads; an `NSGlobalDomain` or `com.apple.Accessibility` key needs a log out and back in. A value that needs a
setting or a check goes in `apply.sh` instead
([settings](../modules/macos-defaults/README.md#settings)).
Nothing in this module can be undone.

**A file handler** is one row in `modules/macos-defaults/data/handlers.tsv`:
bundle id, extension, target, the app's name as it is in `/Applications`, and
why. The target is the type's UTI, which
`mdls -name kMDItemContentType <some file>` shows; use the extension itself
only when the type has none. After `dot apply`, `duti -x <extension>` (no dot)
shows which app holds it. Xcode is never a handler, and `make check` fails on a row
that names it ([file handlers](../modules/macos-defaults/README.md#file-handlers)).

## Add an API key

1. Create the item in the **Development** vault in the 1Password app, with the
   key in its `credential` field.
2. Check that it resolves, without printing it:
   `op read "op://Development/<Item>/credential" | wc -c`
3. Add one line to `modules/zsh/home/.config/op/env`:
   `<VARIABLE>=op://Development/<Item>/credential`, and commit.

The order matters: a line whose item does not exist makes every `op run`
abort. The value reaches a command only through
`op run --env-file="$HOME/.config/op/env" -- <command>`, and `make check`
fails on any line that is not a reference. Full steps and the reasons:
[adding a key](../modules/zsh/README.md#adding-a-key).

## Turn a module on or off on one machine

`config.toml` is per machine, so this changes nothing anywhere else:

```sh
dot add <name>        # into the enabled list, then apply that module
dot remove <name>     # its remove.sh, its links, then out of the list
```

Both take `--dry-run`. `remove` leaves the packages installed; removing them is
`brew uninstall`. Editing the `enabled` list by hand and running `dot apply`
works too, but skips `remove.sh`, so `dot doctor` then reports what was left
and prints the commands to finish it. `macos-defaults` is the exception that
nothing undoes. See
[enabling and disabling](configuration.md#enabling-and-disabling).

## Let the Mac sleep with Claude Code open

The `claude-code` module keeps the Mac awake for as long as a session is open,
idle or not, and its display on until you lock the screen
([how it works](../modules/claude-code/README.md#keeping-the-mac-awake)). To
turn only the display off, lock with Ctrl-Cmd-Q and leave it. To sleep now,
close the lid or pick Sleep in the Apple menu.

To let it sleep by itself again, end every session with `/exit`. To keep the
sessions, stop only what the hook started:

```sh
pkill -f 'keep-awake\.sh --watch'
```

It lets go within five seconds, and that lasts until a session starts, resumes,
is cleared or is compacted.
Something else may still hold the Mac awake; this names it:

```sh
pmset -g assertions
```

## Let Claude Code commit with the screen locked

1Password cannot approve a signature or an SSH connection behind a locked
screen. Give Claude Code a key of its own instead
([how it works](../modules/claude-code/README.md#a-git-key-of-its-own)). The
wizard offers this on a new Mac, and then only the GitHub step is left. On a Mac
already set up, run `dot config` and add:

```toml
[settings.claude-code]
git_key = true
```

Then make the key:

```sh
ssh-keygen -t ed25519 -N '' -C 'claude-code' -f ~/.ssh/claude_github
pbcopy < ~/.ssh/claude_github.pub
```

Add it at <https://github.com/settings/ssh/new> twice, once as an
**Authentication Key** and once as a **Signing Key**. Then:

```sh
dot apply
dot doctor --verbose
```

Doctor says `GitHub has the key for both pushing and signing`, or which of the
two is missing. `! git config user.signingkey` in an open session answers
`~/.ssh/claude_github` once it uses the key; restart one that does not.

The key has no passphrase and can write to every repo you can. Do not back it
up: if it is lost or leaked, delete both entries on GitHub and make a new one.
To go back to 1Password, take `git_key` out and run `dot apply`.

## Get into a Kubernetes cluster

The `cloud-k8s` module, on in the `work` profile, installs the tools. The
sign-ins and clusters are per person, so they are yours to do once:

```sh
dot add cloud-k8s                         # if the profile has not; then exec zsh
az login
aks-creds <resource-group> <cluster>      # AKS
gke-creds <project> <location> <cluster>  # GKE
k get pods -n <namespace>
dot doctor                                # every cloud-k8s line green
```

Each line `dot doctor` prints names its fix; see
[troubleshooting](troubleshooting.md#cloud-k8s). Switching clusters, logs with
`stern`, `k9s`, and logs older than the pod are in
[the module's guide](../modules/cloud-k8s/README.md#setting-it-up).

## Change the git identity on one machine

The wizard reads the identity from GitHub once, when it writes `config.toml`,
and never runs again on that machine. To change it afterwards, edit `[user]`
and `[settings.git] signingkey` by hand:

```sh
dot config     # opens config.toml in $EDITOR
dot apply      # rewrites ~/.config/git/config.local
```

`dot doctor` then says `commit signing configured`, or, with no key,
`commit signing off -- no signingkey in config.toml`. See
[identity](configuration.md#identity).

## Get back a file that apply moved to backups

When a real file is in the way of a link, `dot apply` prints
`backup <path>  (real file in the way)`, moves it, and names the folder at the
end of the run. The folder is `~/.local/state/dotfiles/backups/<run>/`, where
`<run>` is the time of the run and its process id (`20261205-142301-4821`), and the file keeps its path
relative to `$HOME` below it.

```sh
ls ~/.local/state/dotfiles/backups/
diff ~/.local/state/dotfiles/backups/<run>/<path> ~/<path>
```

- **Lines every machine should have:** copy them into `~/<path>`. That is the
  link, so this edits the file in the repo; commit it.
- **Lines for this machine only:** move them to a
  [local override](#keep-a-machine-local-override).

Copying the old file back over the link lasts only until the next
`dot apply`, which moves it aside again. Nothing ever removes the backup tree;
delete a run's folder yourself once you are done with it.
`dot doctor --verbose` counts what is there, under core:

```
        backups      2 runs, 2.0 MB in ~/.local/state/dotfiles/backups
```

```sh
ls ~/.local/state/dotfiles/backups/
rm -r ~/.local/state/dotfiles/backups/<run>
```

## Keep a machine-local override

| Tool | File | How it wins |
|---|---|---|
| zsh | `~/.config/zsh/local.zsh` | sourced near the end of `.zshrc` |
| ssh | `~/.ssh/config.local` | `Include`d first, and ssh keeps the first value it gets |
| cmux | `~/Library/Application Support/com.cmuxterm.app/config.ghostty` | cmux-only, and wins over the linked config ([cmux](../modules/cmux/README.md#a-file-that-overrides-this-one)) |

None of them is tracked, so they do not reach the next machine
([before wiping](new-mac.md#before-wiping-the-old-mac)). Git has no hand-edited
override: `~/.config/git/config.local` is generated and rewritten by every
apply, from `[user]` and `[settings.git]` in `config.toml`. Values that differ
between machines in a module's behaviour are
[settings](configuration.md#per-module-settings), and
[there is no templating](design.md#why-no-templating).

## Make a change to the repo

```sh
cd ~/Developer/personal/dotfiles
git switch -c <type>/<topic>
# edit
make check
git commit          # fix(ui): count what a hook reported
# push, open the pull request
make check-pr       # again after every push
```

- **Tools:** `make check` needs the `dotfiles-dev` module, or
  `brew bundle --file modules/dotfiles-dev/Brewfile` without enabling it. It
  is exactly what CI runs on `main`; `bats tests/<file>.bats` runs one suite while you
  work ([development](development.md)).
- **Try it here:** the links point into this checkout, so the branch you have
  checked out is what this machine runs. `dot apply --dry-run`, then
  `dot apply`.
- **Docs in the same commit:** see
  [a change lands with its doc](../CLAUDE.md#a-change-lands-with-its-doc). The
  rules for the change itself are the rest of [`CLAUDE.md`](../CLAUDE.md).
- **Commit and PR:** the subject is a Conventional Commit. The pull request
  fills in `.github/pull_request_template.md` and is titled like its commit. If
  the output changed, paste a real `DOT_COLUMNS=76 dot doctor`.
- **The required check:** `make check-pr` runs `make check` here and posts the
  result ([development](development.md#checking-a-pull-request)).
- **Release:** a release is a `CHANGELOG.md` entry merged as
  `chore(release): <version>`, then a `v<version>` tag and a GitHub release.
  The `release` skill the `claude-code` module installs does those steps.
- **Afterwards:** `git switch main`, then `dot apply --pull` once the PR is
  merged.
