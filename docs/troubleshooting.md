# Troubleshooting

Something is red or yellow, or a run stopped. Search this page for a few words
of the line `dot` printed. Each entry says what it means and what to do. New
here? Start with [First run](#first-run).

A part in `<angle brackets>` changes from run to run. `<checkout>` is the folder
the repo is in: `~/Developer/personal/dotfiles`, unless you set `DOTFILES_DIR`
when you installed.

| | |
|---|---|
| `✗` | a problem; the run exits 1 |
| `▲` | worth a look; the run still passes |
| `→` | a change, or information; never a problem |

`dot doctor` shows a module's problems under its own line, and again in `Result`
as `<module>  <label>: <message>`. `dot doctor --verbose` shows every check, also
those that passed.

**Start here**
[First run](#first-run) ·
[Exit status](#exit-status) ·
[A crash](#a-crash) ·
[Transcripts](#transcripts) ·
[Finish setting up](#finish-setting-up)

**A command that refuses**
[Before anything runs](#refusals-before-anything-runs) ·
[--pull refuses](#dot-apply---pull-refuses) ·
[The config does not parse](#the-config-does-not-parse) ·
[The enabled list](#the-enabled-list-is-not-in-a-shape-this-can-edit) ·
[add and remove](#add-and-remove)

**Every module**
[Packages](#packages) ·
[Links](#links) ·
[Orphans](#orphans) ·
[A hook that stopped](#a-hook-that-stopped)

**By module**
[core](#core) ·
[apps](#apps) ·
[claude-code](#claude-code) ·
[cloud-k8s](#cloud-k8s) ·
[containers](#containers) ·
[dev-cli](#dev-cli) ·
[git](#git) ·
[ios](#ios) ·
[macos-defaults](#macos-defaults) ·
[ssh](#ssh) ·
[vscode](#vscode) ·
[zsh](#zsh)

**The scripts**
[install.sh](#installsh) ·
[uninstall.sh](#uninstallsh)

`cmux`, `dotfiles-dev` and `work-apps` can only have trouble with
[packages](#packages) and [links](#links). Lines marked "From `dot remove`" also
appear in `bash uninstall.sh`, which runs every module's `remove.sh`.

## First run

| What you see | What to do |
|---|---|
| The installer stopped | Fix what its last lines say, then run it again; it skips what is done. Each message is under [install.sh](#installsh). |
| `command not found: dot` | Open a new terminal. Until then, or without the `zsh` module, use `~/.local/bin/dot`. See [PATH](#core). |
| `The Xcode licence is not accepted` | Run `sudo xcodebuild -license accept`, then the same command again. [More](#refusals-before-anything-runs) |
| `Cancelled -- no config was written.` | You left the wizard, and nothing was written. `dot config --init` starts it again. |
| `There is no config yet` | A dry run cannot ask questions. Run `dot config --init` first. |
| A question about a GitHub username | Leave it blank to go on without an identity. [More](#git) |
| `backup ~/<path>  (real file in the way)` | Your own file was moved, not deleted. [Get it back](how-to.md#get-back-a-file-that-apply-moved-to-backups). |
| macOS asks to open an app, or which app opens a file type | Answer the dialog. The run does not depend on it. |
| A `✗` for a package | Read brew's error above it, then run `dot apply` again. [More](#packages) |

**Yellow lines in the first `dot doctor` are normal.** Most are things only you can
do: sign in to `gh`, turn on 1Password's SSH agent, start `colima`. In a terminal,
`dot apply` [offers them one by one](#finish-setting-up). A red line usually names
its own fix, and that is most often `dot apply`. A run is safe to repeat.

## Exit status

| Status | Means |
|---|---|
| `0` | clean, or only warnings |
| `1` | something failed: a `✗` line, or a refusal |
| `3` | a hook run on its own that only warned; `dot` itself never exits 3 |

So `dot doctor && ...` goes on past a yellow line. A crash in `dot` itself can exit
with the status of the command that crashed. See
[what a run prints and returns](architecture.md#what-a-run-prints-and-returns).

## A crash

```
✗ modules/macos-defaults/apply.sh:35: defaults write com.apple.dock autohide -bool true (exit 1)
```

The file, the line, the command and its status. From a module's hook,
`<module>: apply.sh failed` follows. To see more, trace that hook alone; neither
command below changes anything:

```sh
cd <checkout>
DOT_ROOT=$PWD bash -x modules/<module>/doctor.sh
DOT_ROOT=$PWD DOT_DRY_RUN=1 bash -x modules/<module>/apply.sh
```

Without `DOT_ROOT`, a hook stops at `DOT_ROOT: parameter null or not set`. More in
[when something breaks](development.md#when-something-breaks).

## Transcripts

```
  log          ~/.local/state/dotfiles/logs/<run>-<verb>.log
```

`dot apply`, `dot add` and `dot remove` write everything they print to this file,
without colour. The newest twenty are kept. `<run>` is the time and the process id,
like `20261205-142301-4821`. A dry run, `dot doctor` and `dot config` write none.

```
✗ interrupted -- nothing is rolled back; run the same command again to carry on
```

You pressed Ctrl-C. Brew was stopped too, what was installed stays, and a
half-finished download goes on from where it was. See
[why a failed run is not rolled back](design.md#why-is-a-failed-run-not-rolled-back).

## Finish setting up

```
  <step>       skipped
  <step>       stopped (exit <n>) -- it comes back on the next run
```

Neither is a failure of the run. The command's own output is above the second line,
on the screen only. Run `dot apply` to be offered the step again, or run the command
yourself. GitHub can take a minute to list a key you just added.

Without a terminal, the steps are printed under *Left for you*, as in `dot doctor`.

## Refusals before anything runs

These stop the run before it links a file or runs a hook. Fix the cause and run the
same command again.

```
✗ Another dot run is still working on this Mac -- nothing was changed
    next         let it finish, or press Ctrl-C in its window
    find it      lsof -w ~ | awk '$4 ~ /^1[0-9]r/'
```

Let the other run finish. If none is going, one that was killed left a process
behind, and that holds the lock. `find it` lists the candidates: look for `bash`,
`brew`, `ruby` or `op`, and `kill` it by its PID. There is no lock file to delete.
`lock could not be taken` means the lock could not be tried; the run goes on
without one.

```
✗ There is no config yet
    config       ~/.config/dotfiles/config.toml
    next         dot config --init
```

`dot config --init` asks what you want and writes the file. `dot apply` does it by
itself, but not in a dry run. Without a terminal, the line is
`There is no config yet, and no terminal to ask`. The command after `next` has its
full path while this shell cannot find `dot`.

```
✗ The config already exists
    config       ~/.config/dotfiles/config.toml
    next         dot config
    start over   move it aside, then: dot config --init
```

`dot config --init` never writes over a config. `dot config` edits the one you have.

```
✗ The config could not be written there
    config       ~/.config/dotfiles/config.toml
    problem      is a directory
    problem      <path> is in the way -- it is not a directory
    problem      <path> is not writable
✗ config       ~/.config/dotfiles/config.toml could not be written -- nothing was saved
```

The first comes before any question, with one `problem`: move what is in the way, or
make the directory yours. The last is the write itself failing, as on a full disk.
Nothing half-written is left.

```
✗ profiles.toml did not parse
    problem      <dasel's reason, with the line>
    edit         <checkout>/profiles.toml
```

Fix the line named, or get the shipped file back with
`git -C <checkout> checkout profiles.toml`.

```
✗ config       ~/.config/dotfiles/config.toml already exists -- move it aside first to regenerate
```

A config appeared while the wizard was open. It was not written over.

```
Cancelled -- no config was written.
  next         dot config --init
```

You answered no, or pressed Esc or Ctrl-C in the wizard. The exit status is `1`.

```
✗ fzf is missing, and the wizard needs it
    next         brew install fzf
✗ dasel is missing, and the wizard needs it
    next         brew install dasel
```

A core package did not install. Run the command after `next`.

```
✗ fzf failed, so nothing was asked -- its reason is above
```

Nothing was written. Try `fzf` alone: `printf 'a\nb\n' | fzf`.

```
✗ Homebrew is not installed
    next         bash <checkout>/install.sh
```

Run that command. It installs Homebrew, and updates a checkout with no uncommitted
changes.

```
✗ Core packages did not install
    next         fix the brew errors above, then re-run
```

`brew bundle` failed on `core/Brewfile`, which everything else needs.

```
✗ The Xcode licence is not accepted, and Homebrew refuses to run without it
    next         sudo xcodebuild -license accept
    and then     run the same command again
✗ licence      the Xcode licence is not accepted, and brew refuses to run -- run: sudo xcodebuild -license accept
▲ licence      the Xcode licence is not accepted, so brew cannot answer -- run: sudo xcodebuild -license accept
```

Homebrew stops at every command until a new Xcode's licence is accepted. In a
terminal `dot apply` asks, so the first line means you said no. A dry run warns and
goes on. In `dot doctor` each module's packages then say
`not checked -- the Xcode licence, above`.

```
✗ config lists <n> modules that do not exist: <names>
    available    <every module in the repo>
    edit         ~/.config/dotfiles/config.toml
```

A typo in `enabled`, or a module the repo renamed or dropped. Correct or delete it.

```
✗ <n> hooks will not parse -- nothing was changed
    hooks        modules/<module>/apply.sh
    reproduce    bash -n <checkout>/modules/<module>/apply.sh
```

A hook in your checkout has a syntax error. `reproduce` shows where, and
`git -C <checkout> diff` shows what changed.

```
✗ doctor: unknown option '--bogus'
    next         dot doctor [--verbose] [--fetch]
✗ dot: unknown command '<word>'
    see          dot --help
✗ dot help: there is no page '<word>'
    see          dot --help
✗ dot help: one page at a time -- got '<a>' and '<b>'
    see          dot --help
✗ dot: unknown argument '<word>' after --help
    see          dot --help
```

Options are matched exactly, so `dot apply --dry` never applies. `add` and `remove`
say the same kind of thing about a module name:

- `add: which module?` when the name is missing;
- `add: one module at a time -- got '<a>' and '<b>'`;
- `add: there is no module '<name>'`, with the ones there are, and `did you mean` for
  part of a name. A path such as `git/` is not a name.

```
dot needs bash 5 or newer; this is <version>. Run: brew install bash
```

Run that command. A hook run by hand under macOS's own bash says
`dotfiles needs bash 5 or newer`. Why: [bash 5](development.md#bash-5).

```
dotfiles: the repo path contains a character that cannot be quoted safely:
```

The path holds `"`, a backtick, `$`, `\`, a tab or a newline. Move the checkout to a
plain path.

## dot apply --pull refuses

When `--pull` refuses, nothing was applied.

```
✗ pull: the repo has uncommitted changes -- not pulling over them
    see          git -C <checkout> status
```

Commit or stash them, then run it again. Only files git tracks count.

```
✗ pull: git could not fast-forward -- nothing was applied
    inspect      git -C <checkout> log --oneline --graph -20
```

The checkout has commits the remote does not have. Merge or rebase by hand.
`dot doctor` shows this as [`diverged from`](#core).

```
✗ pull: the repo is not a git checkout
    repo         <checkout>
```

There is no `.git`. Clone the repo again, or install from the
[quick start](../README.md#quick-start).

```
✗ pull: git cannot read the repo -- its reason is above
    repo         <checkout>
```

`dubious ownership` in git's own line means another user owns the folder.

```
✗ The log cannot be written, so nothing was applied
    log          ~/.local/state/dotfiles/logs/<run>-<verb>.log
    check        the disk is not full, and that directory is yours
✗ No temporary file can be made
    TMPDIR       <directory>
```

Not only from `--pull`: any run that writes needs both, so it stops before the first
change.

## The config does not parse

```
✗ The config did not parse
    problem      <one of the lines below>
    edit         ~/.config/dotfiles/config.toml
```

`dot apply`, `add` and `remove` stop here. `dot doctor` lists the same problems under
`core`, and `dot config` warns about them when the editor closes.

```
✗ config       is not valid TOML -- see:  taplo check --no-auto-config <path to config.toml>
✗ config       is not valid TOML -- line <n>, column <m>: <what dasel expected>
```

Run the command it names; it points at the line. The second form is shown where
`taplo` could not run.

```
▲ editor       exited with status <n> -- the config is checked as it is on disk
```

The editor quit with an error, such as `:cq` in vim. What it saved stays.

```
▲ config       cannot be read until phase 1 installs dasel -- the plan stops here
▲ config       could not be read -- dasel is not installed; run: dot apply
✗ dasel is missing -- phase 1 did not complete
    next         check the brew output above
✗ add: dasel is missing, so the config cannot be read
    next         dot apply
```

`dasel` reads the config and comes from `core/Brewfile`. On a new Mac a dry run ends
at the first line: run `dot apply`, then the dry run again. For the others, `dasel`
should already be there, so read the brew output, or run `dot apply`.

```
✗ config       declares [<table>] but the parser cannot see it -- syntax error above that line
✗ config       has a [modules] table with no readable `enabled` list
```

A line above that table is broken. Fix it, or everything below would be lost.

```
✗ config       has no `schema` key -- it predates this checkout; move it aside, then: dot config --init
✗ config       is empty -- move it aside, then: dot config --init
✗ config       is schema <n> but this checkout speaks schema 1 -- pull the repo, or regenerate the config
```

If the number is newer than the checkout's, run `dot apply --pull`. Otherwise move the
file aside, run `dot config --init`, and copy your `[settings.<module>]` tables over.

```
▲ config       taplo could not check it -- only the fallback heuristics ran
```

`taplo` crashed. Run `taplo check --no-auto-config ~/.config/dotfiles/config.toml` to
see its error. Why there are two parsers:
[when it does not parse](configuration.md#when-it-does-not-parse).

```
✗ config       lists unknown module '<name>' -- dot apply will refuse
```

See [`config lists <n> modules that do not exist`](#refusals-before-anything-runs).

## The enabled list is not in a shape this can edit

```
✗ add: the `enabled` list is not in a shape this can edit safely
    expected     one "name", per line
    next         edit it by hand, then run: dot apply
```

`dot add` and `dot remove` change one line of the list, and only in this shape: one
name per line, two spaces in front, a comma after, and the brackets as shown. Blank
lines and comments are fine.

```toml
enabled = [
  "git",
  "zsh",
]
```

Put it back in that shape, or edit it by hand and run `dot apply`. A module you take
out by hand skips its `remove.sh`, and shows up as an [orphan](#orphans). See
[your files stay yours](architecture.md#your-files-stay-yours).

## add and remove

```
✗ add: could not write the config -- it was left as it was
    config       ~/.config/dotfiles/config.toml
```

Nothing was applied. Check that `~/.config/dotfiles` is writable, or add the line by
hand and run `dot apply`.

```
✗ config       left '<module>' listed -- fix what failed above, then re-run
✗ config       could not be written -- '<module>' is still listed
```

From `dot remove`. The config is written last, so any failure leaves the module
listed. Fix it and run `dot remove <module>` again. See
[enabling and disabling](configuration.md#enabling-and-disabling).

## Packages

From `dot doctor`:

```
✗ packages     Cask <name> is not installed -- run: dot apply
```

`dot apply` installs it. If you do not want it, take it out of the Brewfile.

```
✗ packages     Cask <name> is on brew's list, but its app is gone -- run: dot apply
✗ packages     cask <name> has no app, and could not be reinstalled -- try: brew reinstall --cask <name>
```

The app was put in the Trash, or an uninstall was cut short. `dot apply` installs it
again, at its newest version. The second line means that failed; brew's reason is
above it. Only `/Applications` and `~/Applications` are searched.

```
✗ packages     Formula <name> needs to be linked -- run: dot apply
✗ packages     Formula <name> needs to be unlinked -- run: dot apply
```

Someone ran `brew link` or `brew unlink`. `dot apply` puts it right.

```
▲ packages     could not be checked -- brew bundle check did not answer
✗ packages     Homebrew is not installed -- cannot check <module>
```

Brew gave no answer, so nothing is known. To see why, run
`brew bundle check --file modules/<module>/Brewfile --verbose` in the checkout. The
second line means there is no Homebrew; `dot apply` says `cannot install for <module>`.
See [`Homebrew is not installed`](#refusals-before-anything-runs).

From `dot apply`:

```
✗ packages     cask <name> did not install
✗ packages     formula <name> did not install
✗ packages     brew bundle failed for <module>
  still missing Cask <name>
  still unlinked Formula <name>
  still linked Formula <name>
  app gone     Cask <name>
  a cask whose app is already in /Applications: move the app out, then run: dot apply
  brew could not say what is missing -- see its output above
  another brew holds the download -- let it finish, then run the same command again
  the network failed -- run the same command again once it is back
```

Brew's own error is above these lines. An app already in `/Applications` in another
version stops its cask: move the app out and run `dot apply`. For `still unlinked` or
`still linked`, `brew link <name>` shows why.

```
  network      no connection -- waiting about 10 minutes for it to come back
  network      connected again
  network      a download failed -- trying again (2 of 3)
  network      no connection -- gave up waiting
```

A download is tried three times, and one that stands still for 30 seconds is cut off.
When it gives up, run the same command again once you are online. The limits are in
`core/data/curlrc`, which brew uses unless you set `HOMEBREW_CURLRC`.

```
  skipped      <module>/apply.sh -- its packages are not installed
```

It follows a package failure above, and is fixed with it.

```
  unmanaged      could not be listed -- brew did not answer
```

`brew leaves` shows why. A list after `→ unmanaged` is never a problem: see
[keep a package you installed by hand](how-to.md#keep-a-package-you-installed-by-hand).

## Links

From `dot doctor`, one line per file, then a summary:

```
▲ not linked   ~/<path>
▲ wrong target ~/<path>
▲ broken link  ~/<path>
▲ real file    ~/<path>
▲ real directory ~/<path>
▲ inside the repo ~/<path>
✗ files        not linked -- run: dot apply
```

| Line | Means | `dot apply` |
|---|---|---|
| `not linked` | nothing is there | links it |
| `wrong target` | a link to somewhere else | relinks it |
| `broken link` | a link to something that is gone | relinks it |
| `real file`, `real directory` | something of yours is in the way | moves it to the backups, then links |
| `inside the repo` | a folder above it is a link into this checkout | refuses; see below |

For a moved file, `dot apply` prints `backup ~/<path>  (real file in the way)`; see
[get back a file](how-to.md#get-back-a-file-that-apply-moved-to-backups). In `core` the
summary is `core files are not linked -- run: dot apply`. More in
[the link engine](architecture.md#the-link-engine).

From `dot apply`:

```
✗ inside the repo ~/<path> -- a parent directory links into the checkout
✗ not moved    ~/<path> -- ~/.local/state/dotfiles/backups/<run>/<path> already holds an earlier copy
✗ not linked   ~/<path> -- the write failed
```

- `inside the repo`: make the folder a real one
  (`rm ~/.config/<dir>; mkdir ~/.config/<dir>`), then run `dot apply`. The module's `apply.sh` is skipped until
  then.
- `not moved`: move one of the two copies aside, then run it again.
- `not linked`: the error above says why, most often a permission.

From `dot remove`:

```
✗ not unlinked ~/<path> -- the removal failed
✗ not removed  ~/<path> -- the removal failed
```

It is still there, and the module stays listed. Fix the error above it, then run it
again.

## Orphans

```
▲ orphans        <module> is not enabled, and left these links:
      ~/<path>
      dot remove <module> -- unlinks them and runs its remove.sh
  Add --dry-run to see what it would do first.
```

You took the module out of `enabled` by hand. `dot remove <module>` finishes the job.
For a module without a `remove.sh` the line is
`dot remove <module> -- unlinks them; <module> leaves nothing else behind.`

```
▲ orphans        unclaimed -- no module ships these any more:
      ~/<path>
      rm them; there is nothing else to undo.
```

Links to files the repo no longer has, usually after a rename. `rm` them; nothing is
lost. See [derive, never record](architecture.md#derive-never-record).

```
  orphans        could not be checked -- the config does not parse
```

```
  orphans        could not be checked -- dasel is not installed
```

Fix [the config](#the-config-does-not-parse) first, or run `dot apply` to get `dasel`.

## A hook that stopped

```
✗ <module>: apply.sh failed
✗ <module>: doctor.sh reported problems
✗ <module>: remove.sh failed
```

The hook stopped without a `✗` of its own. The line above says why, often a
[crash](#a-crash). In `uninstall.sh` it can also follow the hook's own `✗`. For `core`
the lines are `core apply.sh failed` and `core checks failed`.

```
✗ <module>: checks stopped (exit <n>)
```

The checks for that group ended early; the rest of the run went on. This is a bug in
the repo, so the output is worth an issue.

## core

```
✗ xcode        Command Line Tools missing -- run: xcode-select --install
✗ xcode        developer directory is broken: <path> -- run: xcode-select --install
```

A macOS upgrade often leaves the second. Run the command shown.

```
✗ homebrew     not found
```

See [`Homebrew is not installed`](#refusals-before-anything-runs).

```
✗ dot          not installed at ~/.local/bin/dot -- run: dot apply
✗ dot          not executable: ~/.local/bin/dot -- run: dot apply
✗ dot          points at a different checkout: ~/.local/bin/dot
```

`~/.local/bin/dot` points at one checkout. Run `bin/dot apply` in the one you want to
use. A `dot` script of your own is moved to the backups first:
[get it back](how-to.md#get-back-a-file-that-apply-moved-to-backups).

```
▲ PATH         missing ~/.local/bin -- enable the zsh module, or add it
```

Your shell cannot find `dot` by name. Enable the `zsh` module, or add `~/.local/bin` to
`PATH` yourself. `arrives with your next shell (~/.local/bin)` is not a problem: open a
new terminal.

```
✗ config       missing -- run: dot config --init
```

See [`There is no config yet`](#refusals-before-anything-runs), and
[the config does not parse](#the-config-does-not-parse) for the other `config` lines.

```
▲ git          <n> commits behind <upstream>, as of the last fetch -- run: dot apply --pull
▲ git          diverged from <upstream>, <n> ahead and <m> behind -- resolve it by hand
▲ git          could not compare with <upstream> -- run: git -C <checkout> status
```

Compared with the last fetch; `dot doctor --fetch` fetches first. If it diverged, merge
or rebase by hand before you [pull](#dot-apply---pull-refuses).

```
▲ backups      could not read ~/.local/state/dotfiles/backups -- check: ls -ld ~/.local/state/dotfiles/backups
```

Usually a run under `sudo` made it another user's. Fix it with
`sudo chown -R "$USER" ~/.local/state/dotfiles`.

```
▲ git          could not read the working tree -- run: git -C <checkout> status
```

Run the command to see git's reason: usually a checkout another user owns
(`safe.directory`), or a damaged `.git/index`.

```
  repo         <checkout> -- not a git checkout, so dot apply --pull cannot update it
```

Nothing is wrong, but a downloaded archive cannot be updated. Clone the repo to get
`--pull`.

```
▲ fetch        could not reach the remote -- comparing against the last fetch
```

You are offline, or have no access to the remote. The checks used the last fetch.

## apps

```
▲ Raycast      installed but never opened -- no launcher, and no hotkey to reach it
  open -a Raycast, then turn on its own "launch at login"
```

The same for Stats, with `no resource monitor in the menu bar`. Open it once, and turn
on its launch at login. To do without the app, see
[the one check](../modules/apps/README.md#the-one-check).

From `dot apply`:

```
▲ Raycast      did not open -- is anyone logged in at the screen? Run: open -a Raycast
```

Usually a run over SSH. Run `dot apply` at the Mac itself, or the command shown.

```
  Raycast      macOS has not opened it yet -- answer its dialog, if there is one
```

Not a problem. Click **Open** in the dialog macOS shows.

The Claude app's settings, from `dot apply`:

```
▲ Claude       is running, so its settings were not written (<keys>) -- quit it, then: dot apply
▲ Claude       could not tell whether it is running, so its settings were not written (<keys>)
```

Quit the app, not just its window, and apply again; it would write its old settings
back. The second line means `pgrep` failed.

```
✗ Claude       its settings wait for jq, which is not installed -- run: dot apply
✗ Claude       ~/Library/.../claude_desktop_config.json is not a JSON object this repo can edit -- fix it, then: dot apply
✗ Claude       ~/Library/.../claude_desktop_config.json could not be written
✗ Claude       ~/Library/.../claude_desktop_config.json could not be written -- it was left as it was
```

The file was left as it was. Fix the JSON, or move the file aside.

From `dot doctor`:

```
▲ Claude       its settings were not checked -- jq is not installed (run: dot apply)
✗ Claude       ~/Library/.../claude_desktop_config.json does not exist -- quit Claude, then: dot apply
✗ Claude       app settings differ from data/claude-desktop.json (<keys>) -- quit Claude, then: dot apply
```

To keep a change you made in the app, put it in
`modules/apps/data/claude-desktop.json`.

```
▲ Claude       Remote Control was never set up -- the app cannot be reached from your phone
▲ Claude       could not tell whether Remote Control is on -- its state file was not understood
```

Turn Remote Control on, or off, in the app; both silence the first line. The steps are
in [a new Mac](new-mac.md). The second means a new version of the app changed its file,
and the check has to be updated.

From `dot remove apps`:

```
✗ Claude       is running, and would write its settings back (<keys>) -- quit it, then re-run
✗ Claude       could not tell whether it is running, so its settings were left (<keys>)
▲ left alone   ~/Library/.../claude_desktop_config.json -- jq is not installed
▲ left alone   ~/Library/.../claude_desktop_config.json is not a JSON object this repo can edit
```

Nothing was taken out of the file. After a `✗` the module stays enabled.

## claude-code

From `dot doctor`:

```
✗ jq           not installed -- statusline.sh and this module depend on it (run: dot apply)
```

`dot apply` installs it.

```
✗ settings     ~/.claude/settings.json does not exist -- run: dot apply
✗ settings     ~/.claude/settings.json is not a JSON object -- fix it, then run: dot apply
✗ settings     .<key> differs from data/settings.json -- run: dot apply
✗ settings     a SessionStart hook runs <command>, which this repo no longer ships
```

`dot apply` writes the module's value back. To keep yours, change
`modules/claude-code/data/settings.json`. Rules you add to `.permissions.ask` or
`.permissions.deny` never count as a difference. The last line is an old hook:
`dot apply` takes it out, unless you edited it, and then you delete it yourself. A hook of your own belongs in a project's settings; see
[gotchas](../modules/claude-code/README.md#gotchas).

```
▲ auth         never signed in on this machine -- run: claude auth login
  no "Claude Code-credentials" item in the login keychain
  a machine that authenticates another way sets auth_check = false
```

Run the command. An API key, a token, Bedrock or Vertex already counts as signed in; for
another way, set `auth_check = false` under `[settings.claude-code]`. See
[the one thing no key can settle](../modules/claude-code/README.md#the-one-thing-no-key-can-settle).

```
▲ git          ~/.ssh/claude_github has a passphrase or cannot be read, so Claude Code does not use it
✗ git          ~/.config/git/config.claude is missing or differs from data/gitconfig -- run: dot apply
✗ git          ~/.config/git/config.claude names a key that is gone -- run: dot apply
✗ git          git_key is off, but ~/.config/git/config.claude is still there -- run: dot apply
▲ git          ~/.config/git/config.claude is not this repo's, so git_key does nothing
  move it aside and run: dot apply, or set git_key = false to keep it
▲ git          git_key is on, but there is no ~/.ssh/claude_github
  make one: ssh-keygen -t ed25519 -N '' -C claude-code -f ~/.ssh/claude_github
▲ git          GitHub does not have ~/.ssh/claude_github.pub as: Authentication Key, Signing Key
▲ git          ~/.ssh/claude_github.pub holds no key -- run: ssh-keygen -y -f ~/.ssh/claude_github > ~/.ssh/claude_github.pub
  git          not checked on GitHub -- no usable answer
  git          not checked on GitHub -- needs the .pub file, and a noreply address in [user]
```

These are about the key Claude Code uses with `git_key = true`. With no key, or one it
cannot use, Claude Code goes on with your own git setup.

- **Passphrase:** take it off with `ssh-keygen -p -f ~/.ssh/claude_github`.
- **GitHub does not have it:** add the same key once per type at
  <https://github.com/settings/ssh/new>. Without the Authentication Key pushes fail;
  without the Signing Key commits are not marked Verified.
- **`not checked on GitHub`:** GitHub did not answer, or `[user] email` is not a noreply
  address. Not a problem by itself.

`dot apply` prints the first and the missing-key line too, and never makes a key. See
[a git key of its own](../modules/claude-code/README.md#a-git-key-of-its-own).

```
✗ plugins      not in Claude Code: <ids> -- run: dot apply
```

`dot apply` installs it.

From `dot apply`:

```
✗ plugin       <id> did not install -- try: claude plugin install <id>
✗ plugin       <id> waits for the claude CLI -- the claude-code cask did not install. Run: dot apply
```

The output of `claude` is above the line. It needs the network. See
[plugins](../modules/claude-code/README.md#plugins).

```
✗ git          ~/.config/git/config.claude could not be written
```

Check who owns `~/.config/git`.

```
✗ settings     ~/.claude/settings.json is <type>, not a JSON object -- fix it or move it aside, then: dot apply
✗ settings     jq could not rewrite ~/.claude/settings.json -- it was left as it was
```

`<type>` is what the file holds instead, or `unparseable text`. Fix the JSON, or move
the file aside and run `dot apply`. It was not changed.

From `dot remove`:

```
▲ left alone   ~/.claude/settings.json -- jq is not installed
▲ left alone   ~/.claude/settings.json is <type>, not a JSON object
✗ left alone   ~/.claude/settings.json -- jq could not rewrite it
✗ left alone   ~/.claude/settings.json -- could not be written
▲ left alone   Claude Code plugins: <ids>
```

The module's keys are still in the file, and the rest is untouched. Install `jq` or fix
the JSON and run it again, or delete the keys by hand. Each plugin is followed by the
command that removes it. See
[merging into a file you own](../modules/claude-code/README.md#merging-into-a-file-you-own).

```
▲ left alone   ~/.ssh/claude_github -- delete it, and its two entries on GitHub
```

The key is yours, so it is not deleted. Nothing uses it any more.

## cloud-k8s

From `dot apply`:

```
▲ gke          gcloud is not installed -- brew bundle should have. Run: dot apply
✗ gke          gcloud could not install gke-gcloud-auth-plugin -- its output is above. Try: gcloud components install gke-gcloud-auth-plugin
```

For the first, see the package lines above it. For the second, run the command shown to
read gcloud's own error: usually no network, or a proxy.

From `dot doctor`:

```
▲ shell        nothing sources ~/.config/zsh/conf.d -- k, kx, kn, aks-creds and gke-creds do not exist in your shell
  enable the zsh module (dot add zsh), or source conf.d/*.zsh from your own .zshrc
```

With the `zsh` module, `dot apply` relinks your `.zshrc`. Without it, add the loop from
[other modules' shell lines](../modules/zsh/README.md#other-modules-shell-lines).

```
▲ az           never signed in on this machine -- run: az login
  what it costs: az aks get-credentials, and every token kubelogin hands kubectl for AKS
▲ az           could not read ~/.azure/azureProfile.json -- check: ls -l ~/.azure
```

Run `az login`. A Mac that never uses AKS sets `az_check = false` under
`[settings.cloud-k8s]`. The second line usually follows an `az` run under `sudo`:
`sudo chown -R "$USER" ~/.azure`.

```
✗ kubelogin    /opt/homebrew/bin/kubelogin is not Azure's kubelogin -- AKS sign-ins fail
  homebrew-core ships a different kubelogin. Fix: brew uninstall kubelogin, then dot apply
▲ kubelogin    could not read /opt/homebrew/bin/kubelogin -- cannot tell whether it is Azure's
```

`brew install kubelogin` gives another tool with the same name. Run the fix shown. For
the second, check the permissions with `ls -l`. See
[why the tap](../modules/cloud-k8s/README.md#why-the-tap-for-kubelogin).

```
✗ gke          gke-gcloud-auth-plugin is not installed -- kubectl cannot reach GKE. Run: dot apply
▲ gke          gke-gcloud-auth-plugin is not on PATH -- kubectl cannot reach GKE
  add it to PATH: /opt/homebrew/share/google-cloud-sdk/bin
  gke          auth plugin reaches PATH with your next shell
```

`dot apply` installs it. If it is not on `PATH`, fix the `shell` line first. The dim
line is not a problem: run `exec zsh`.

```
✗ kubeconfig   an AKS cluster uses the azure auth-provider, which kubectl 1.26 removed -- run: kubelogin convert-kubeconfig -l azurecli
✗ kubeconfig   a GKE cluster uses the gcp auth-provider, which kubectl 1.26 removed -- fetch it again: gke-creds <project> <location> <cluster>
▲ kubeconfig   an AKS cluster asks for a device code on every sign-in -- run: kubelogin convert-kubeconfig -l azurecli
▲ kubeconfig   could not read ~/.kube/config -- check: ls -l ~/.kube/config
  no cluster in your kubeconfig yet -- aks-creds <resource-group> <cluster>, or gke-creds <project> <location> <cluster>
```

The failures come from an old `az` or `gcloud`; kubectl says `no Auth Provider found`.
The first warning is a cluster fetched without `aks-creds`. Run the command on the line.
In a window where you used `kx`, put `KUBECONFIG=~/.kube/config` before it, or only that
window's copy is fixed. The last line is information; see
[setting it up](../modules/cloud-k8s/README.md#setting-it-up).

## containers

From `dot doctor`:

```
✗ colima       not installed (run: dot apply)
▲ colima       no VM yet (create and start one with: colima start)
▲ colima       not running (start it with: colima start)
```

Run `colima start` when you need Docker. Nothing starts it at login, on purpose; to
change that, see [not automatic](../modules/containers/README.md#not-automatic).

```
▲ colima       sshConfig is on -- `colima start` edits ~/.ssh/config, which is a link into this repo
  turn it off: colima stop && colima start --ssh-config=false
```

Run the command shown, then check `git status` in the checkout for a line colima already
added. See
[the one thing that is configured here](../modules/containers/README.md#the-one-thing-that-is-configured-here).

```
▲ DOCKER_HOST  not set -- Testcontainers cannot find Docker (enable the zsh module)
```

Enable the `zsh` module, which sets it, and open a new terminal. See
[the socket JVM tooling needs](../modules/containers/README.md#the-socket-jvm-tooling-needs).

```
▲ DOCKER_HOST  is <value>, not unix://<home>/.colima/default/docker.sock -- something after ~/.zshenv sets it
▲ DOCKER_HOST  TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE is <value>, not /var/run/docker.sock
```

Something read after `~/.zshenv` sets another value. Find it with
`grep -rn DOCKER_HOST ~/.config/zsh`.

From `dot apply`:

```
▲ plugins      <plugin> is not installed -- brew bundle should have. Run: dot apply
✗ Homebrew is not on PATH; cannot find the docker plugins
```

The plugin comes from this module's Brewfile; see [packages](#packages).

From `dot remove`:

```
▲ left alone   ~/.docker/cli-plugins/<plugin> -- no Homebrew left to prove it is ours
▲ colima would not stop; try: colima stop
▲ the colima VM is still on disk, with its images and volumes
  Delete it yourself with: colima delete --data
  or, once colima is gone: rm -rf ~/.colima
```

The VM holds your images and volumes, so only `uninstall.sh --purge` deletes it for you.
The plugin link may be another app's; `rm` it if it is not. See
[removing it](../modules/containers/README.md#removing-it).

## dev-cli

From `dot doctor`:

```
✗ mise         not installed (run: dot apply)
✗ runtimes     not installed at the version mise.lock pins: <tool> <version> -- run: dot apply
▲ runtimes     could not be checked -- mise.lock names no runtime
```

`dot apply` installs them. The second line is normal after a pull with new versions. The
warning means `mise.lock` is empty or damaged: run `mise lock --global` in
`modules/dev-cli/home/.config/mise`. See
[versions are locked](../modules/dev-cli/README.md#versions-are-locked).

```
▲ gh           never signed in on this machine -- run: gh auth login --hostname github.com --git-protocol ssh --skip-ssh-key --web
  what it costs: gh pr, gh repo, and the push that asks for a password
  no credentials in ~/.config/gh/hosts.yml
```

Run the command shown. For `gcloud` it is `gcloud auth login --update-adc`, which also
replaces application default credentials you have. See
[the sign-ins](../modules/dev-cli/README.md#the-sign-ins-a-fresh-machine-still-owes-you).

```
✗ npmrc        ~/.npmrc does not set min-release-age -- run: dot apply
▲ npmrc        could not read ~/.npmrc -- check: ls -l ~/.npmrc
```

`dot apply` adds the line. A value of your own is kept, and only named. See
[new releases wait a week](../modules/dev-cli/README.md#new-releases-wait-a-week).

From `dot apply`:

```
✗ mise         not installed -- its Brewfile line did not apply. Run: dot apply
```

See [packages](#packages) for why brew did not install it.

```
✗ npmrc        could not write ~/.npmrc -- it was left as it was
```

Nothing was changed. Check `ls -l ~/.npmrc`.

```
✗ npmrc        ~/.npmrc is not a file -- it was left as it was
```

Something else, usually a directory, is there. Move it aside, then run `dot apply`.

From `dot remove`:

```
▲ left alone   ~/.local/share/mise -- language runtimes
```

Other projects may use them, so they stay. `mise implode` removes them all. See
[removing it](../modules/dev-cli/README.md#removing-it).

```
✗ left alone   ~/.npmrc -- could not be read
✗ left alone   ~/.npmrc -- could not be written
```

The module's `min-release-age` line is still there. Fix the permissions
(`ls -l ~/.npmrc`) and run it again, or delete the line by hand.

## git

From the wizard:

```
No usable answer from GitHub.
Type your name and email instead? [y/N]
```

GitHub did not answer, or refused after too many lookups, which lasts up to an hour. Yes
asks for your name and email. No asks for the username again; leave that blank to go on
without an identity, and fill in `[user]` later with `dot config`.

```
▲ wizard       GitHub did not list your signing keys -- commits will not be signed
▲ wizard       none of your signing keys on GitHub is an ssh-ed25519 or ssh-rsa key -- commits will not be signed
  to sign later: dot config, set signingkey under [settings.git], then dot apply
```

Your name and email are kept. Git cannot sign here with ECDSA or hardware (`sk-`) keys.
See [identity](configuration.md#identity).

```
▲ wizard       the key for Claude Code could not be made -- dot doctor prints the command
```

The error from `ssh-keygen` is above the line. The config was saved.

```
No GitHub user named 'ada'. Try again.
'<login>' is an organisation, not a person. Try again.
GitHub username (blank = no identity):
```

Type it again, or leave it blank for no identity. An answer that cannot be a username
gets `'<answer>' is not a GitHub username. Try again.`

From `dot apply`:

```
▲ git          user.name or user.email is empty in config.toml -- skipping config.local
```

Fill in `name` and `email` under `[user]` with `dot config`, then `dot apply`.
`dot doctor` says `no identity in config.toml, so no config.local was written`.

```
→ keep         ~/.config/git/config.local -- not generated by this repo
  config.toml's identity and signing are not applied; move it aside and run: dot apply
```

The file is your own, so it is left alone, and `config.toml` has no effect on git. Move
it aside and run `dot apply` to use the config instead.

```
▲ git          commit signing off -- 1Password is not installed yet; re-run `dot apply`
```

1Password was moved, renamed or half installed. Reinstall it, then `dot apply`. Until
then `dot doctor` says
`signingkey is set but signing is off -- 1Password was not installed when this was written`.
See [commit signing](../modules/git/README.md#commit-signing-all-three-keys-or-none).

```
▲ git          commit signing off -- git cannot sign with a <type> key written like this
  use an ssh-ed25519 or ssh-rsa key as signingkey in config.toml
```

Use another key type; with this one every commit would fail. `dot doctor` says the same.

```
▲ git          signature verification off -- signingkey is not a literal public key
  put the key itself in config.toml, not a path to it
```

Signing works, but nothing can check a commit. Put the public key itself
(`ssh-ed25519 AAAA...`) in `signingkey` and run `dot apply`. `dot doctor` says the same.
See [verifying is a second setting](../modules/git/README.md#verifying-is-a-second-setting).

From `dot doctor`:

```
✗ git          ~/.config/git/config.local is missing or empty -- run: dot apply
✗ git          ~/.config/git/config.local does not parse -- delete it and run: dot apply
```

`dot apply` writes the file from `config.toml`, so deleting it loses nothing.

```
▲ git          signing is on but nothing verifies it -- run: dot apply
✗ git          allowedSignersFile points at a missing file: ~/.config/git/allowed_signers
▲ git          ~/.config/git/allowed_signers does not hold the key in config.toml -- run: dot apply
```

`git log --show-signature` says `No signature` for your own commits. `dot apply` writes
the file again.

```
▲ git          ~/.config/git/allowed_signers does not name your key, and this repo did not write it
  add the key in config.toml to it, or move it aside and run: dot apply
```

The file is your own, so it is never touched. Do what the second line says.

## ios

From `dot doctor`:

```
✗ Xcode        no working Xcode is selected (xcode-select -p: <path>) -- nothing can build an app
  install it (Apple ID, 10+ GB): xcodes install --latest --select --experimental-unxip
```

Run the command shown, then `dot apply`, which offers it too and fetches the simulators.
If an Xcode is installed but not selected, the hint is
`select it: sudo xcode-select -s <path>`. Accept its licence first, with the command
`dot apply` prints, or brew stops working. `dot apply` says
`not selected -- simulator runtimes wait for it`. See
[first time on a machine](../modules/ios/README.md#first-time-on-a-machine).

```
✗ components   Xcode has not installed its own components, which the simulators need. Run: dot apply
```

An Xcode that was never opened. `dot apply` finishes its setup.

```
✗ runtimes     no <platform> simulator -- SweetPad lists no destination. Run: dot apply
✗ extensions   not in VS Code: <ids> -- run: dot apply
✗ plugins      not in Claude Code: <ids> -- run: dot apply
```

`dot apply` installs what is missing. A simulator is several GB.

```
▲ runtimes     no <platform> <version> simulator, which this Xcode builds for, only another one. Run: dot apply
▲ runtimes     cannot tell which <platforms> simulator this Xcode needs -- no versioned SDK under <path>
```

The first is normal after an Xcode upgrade: each version needs its own simulator. See
[upgrading Xcode](../modules/ios/README.md#upgrading-xcode). The second means this Xcode
does not look as expected, so nothing was compared.

From `dot apply`:

```
✗ components   did not install, so the simulators wait -- try: sudo xcodebuild -runFirstLaunch
✗ runtime      <platform> did not download -- try: xcodebuild -downloadPlatform <platform>
✗ extension    <id> did not install -- try: code --install-extension <id>
✗ extension    <id> waits for the code CLI -- the visual-studio-code cask did not install. Run: dot apply
✗ plugin       <id> did not install -- try: claude plugin install <id>
```

The failed command's output is above the line; `try:` runs it again. See
[not automatic](../modules/ios/README.md#not-automatic).

From `dot remove`:

```
▲ left alone   VS Code extensions: <ids>
▲ left alone   Claude Code plugins: <ids>
▲ left alone   <platforms> simulator runtimes -- several GB each
▲ left alone   /Applications/<Xcode>.app -- over 10 GB
```

Other things may use these, so they stay. Each line is followed by the command that
removes it. See [removing it](../modules/ios/README.md#removing-it).

## macos-defaults

From `dot doctor`:

```
▲ defaults     <domain> <key> is <value>, expected <value>
  put them back with: dot apply
```

A macOS update or System Settings changed it. `dot apply` writes it back. To keep the
new value, change its row in `data/defaults.tsv` or `data/locale.tsv`, or, for the Dock
and the screenshot folder, the setting in `dot config`. See
[add a macOS default](how-to.md#add-a-macos-default-or-a-file-handler).

```
▲ defaults     dock_tilesize is not a positive number, so the Dock size was not checked -- fix it with: dot config
```

```
✗ defaults     dock_tilesize '<value>' is not a positive number -- left as it was
```

`dock_tilesize` must be a whole number above 0. The second line is from `dot apply`; the
rest of that run goes on. See [per-module settings](configuration.md#per-module-settings).

```
▲ handlers     <.ext> opens in <bundle id>, not <App>
▲ handlers     <n> file types cannot be checked -- duti is not installed. Run: dot apply
```

Another app took the file type. `dot apply` sets it back, and installs `duti`. See
[file handlers](../modules/macos-defaults/README.md#file-handlers).

```
▲ filevault    off -- the disk is readable by anyone holding the machine
  System Settings > Privacy & Security > FileVault
▲ firewall     off -- every listening port on this Mac is reachable
  turn it on: sudo /usr/libexec/ApplicationFirewall/socketfilterfw --setglobalstate on
```

Only you can turn these on: follow the line under each. See
[what it reports and cannot write](../modules/macos-defaults/README.md#what-it-reports-and-cannot-write).

```
▲ updates      macOS no longer <checks for updates>
  System Settings > General > Software Update > the (i) beside Automatic Updates
```

`<checks for updates>` can also be `downloads them`, `installs security responses`,
`installs XProtect and system data` or `updates App Store apps`. Turn it on where the
line says.

```
▲ updates      macOS updates are not installed automatically, and macos_auto_update asks for that
  turn it on: sudo defaults write /Library/Preferences/com.apple.SoftwareUpdate AutomaticallyInstallMacOSUpdates -bool true
```

Run the command, or tick "Install macOS updates" in the same place. To hold new versions
back instead, set `macos_auto_update = false` under `[settings.macos-defaults]`.

```
▲ updates      macOS installs new versions on its own -- including major ones
  turn it off: sudo defaults write /Library/Preferences/com.apple.SoftwareUpdate AutomaticallyInstallMacOSUpdates -bool false
  the five switches above stay on; only the version bump becomes yours
```

You have `macos_auto_update = false`, but macOS still installs them. Run the command, or
drop the setting. See
[software update, split six ways](../modules/macos-defaults/README.md#software-update-split-six-ways).

```
▲ browser      https links open in <bundle id>, and browser asks for <bundle id>
  System Settings > Desktop & Dock > Default web browser
▲ browser      https links still open in Safari, not <bundle id>
  open <bundle id> and accept its offer to become the default
```

Another browser became the default, or the one you named in `browser` has not. Choose it
where the line says. `browser = ""` turns the check off. See
[the default browser](../modules/macos-defaults/README.md#the-default-browser).

```
▲ filevault    could not be read -- fdesetup did not answer
▲ firewall     could not be read -- socketfilterfw did not answer
▲ firewall     cannot be checked -- /usr/libexec/ApplicationFirewall/socketfilterfw is not there
▲ updates      could not be read -- whether macOS <checks for updates>
▲ updates      could not be read -- whether macOS installs new versions on its own
▲ browser      could not be read -- LaunchServices did not answer
▲ browser      could not be read -- the LaunchServices dump did not parse
```

The check got no answer, so the state is unknown. Run the tool named by hand to see why.

From `dot apply`:

```
✗ defaults     <domain> <key> could not be written
```

macOS refused that key; its error is above. The others are written. If it happens every
time, take the row out of `data/defaults.tsv`.

```
  handler      macOS asks about <n> file types -- answer each dialog with the new app
```

Nothing changes until you answer. Click *Use "Code"* in each. If the dialogs are gone,
`dot apply` asks again.

```
✗ handler      <.ext> did not move to <App> -- is duti installed? Run: dot apply
```

Check that `duti` installed; see [packages](#packages).

From `dot remove`:

```
▲ macOS preferences were changed and cannot be put back
  Values from before this repo ran were never recorded. Domains written to:
```

Expected: this module cannot be undone. Set what you want back in System Settings. If it
says
`cannot read modules/macos-defaults/data/defaults.tsv, which names the domains this warning is about`,
see `git -C <checkout> status`. More in
[removing it](../modules/macos-defaults/README.md#removing-it).

## ssh

```
▲ ssh          1Password SSH agent is not running -- keys and signing will fail
  enable it: 1Password > Settings > Developer > Use the SSH agent
▲ ssh          1Password agent holds no keys -- pushes and signing will fail
  unlock 1Password, or tick the key under 1Password > Settings > Developer
  a key outside the vault in ~/.config/1Password/ssh/agent.toml is never offered
▲ ssh          1Password agent did not answer -- ssh-add could not reach the socket
  open 1Password, or quit it and open it again
▲ ssh          1Password is not installed -- keys and signing will fail
  dot apply installs it
```

Follow the line under the warning. Until then `git push` can fail with
`Permission denied (publickey)`. The key must be in the **Development** vault. See
[ssh](../modules/ssh/README.md) and [the manual steps](new-mac.md#the-manual-steps).

## vscode

From `dot doctor`:

```
✗ extensions   not in VS Code: <ids> -- run: dot apply
```

`dot apply` installs what is missing.

```
▲ extensions   not checked -- jq is not installed. Run: dot apply
▲ extensions   not checked -- ~/.vscode/extensions/extensions.json could not be read
```

Nothing was compared. The second file is VS Code's own list. Start VS Code once, which
writes it again, and run `dot doctor`.

```
→ unlisted     <n> extensions no module lists
```

Installed by hand, and your next Mac will not get them. To keep one, add it to a list;
to drop one, run `code --uninstall-extension <id>`
([how to](how-to.md#add-or-drop-a-vs-code-extension)). You can also leave it.

```
▲ Settings Sync is on, and writes through the link into this repo
  want it on? set sync_check = false under [settings.vscode]
```

Settings Sync and this repo both want to own `settings.json`. Turn it off in VS Code:
gear > **Settings Sync is On** > **Turn Off**. If `git status` shows a change to
`settings.json` you did not make, Sync wrote it. See
[Settings Sync](../modules/vscode/README.md#settings-sync).

```
▲ Settings Sync could not tell whether it is on -- its state file was not understood
```

VS Code keeps the answer in its own database, which was locked, damaged or has changed
shape. Quit VS Code and run `dot doctor` again. If it stays, look under the gear in VS
Code.

From `dot apply`:

```
✗ extension    <id> did not install -- try: code --install-extension <id>
✗ extension    <id> waits for the code CLI -- the visual-studio-code cask did not install. Run: dot apply
```

What `code` said is above the line. The rest are installed all the same, and the next
`dot apply` takes only what is missing.

From `dot remove`:

```
▲ left alone   <n> VS Code extensions
```

They work without this module, so they stay. The ids and the command are printed below it.

## zsh

```
▲ zsh          login shell is <shell>, so none of this module is read
  change it: chsh -s <path to zsh>
▲ zsh          login shell could not be read -- /usr/bin/dscl did not answer
▲ zsh          login shell cannot be checked -- /usr/bin/dscl is not there
```

Run the `chsh` command, then open a new terminal. The last two mean the check got no
answer.

```
▲ zsh          ZDOTDIR is <value>, expected ~/.config/zsh
```

Something other than the module's `~/.zshenv` sets `ZDOTDIR`. Find it and remove it.

```
▲ zsh          dead config at ~/.zshrc -- zsh reads ~/.config/zsh, so it has no effect
▲ zsh          dead config at ~/<file> likewise
  move the lines you want into ~/.config/zsh/local.zsh, then delete the file
```

zsh no longer reads these files. Move your lines to `local.zsh`; see
[keep a machine-local override](how-to.md#keep-a-machine-local-override).

```
▲ op           ~/.config/op is <mode> -- op refuses it, so every op:// reference fails
  fix: dot apply
```

`op` needs the folder at mode `700`, and `dot apply` sets it. See
[prerequisites](../modules/zsh/README.md#prerequisites).

## install.sh

Each of these stops the installer with exit 1, except the two marked. Fix it and run the
installer again; what is done is skipped.

```
This is macOS only.
Do not run this as root.
This is Apple Silicon only; this Mac reports <arch>.
```

It needs an Apple Silicon Mac and your own user, so no `sudo`.

```
This terminal runs under Rosetta, so this Mac looks like an Intel one.
  Turn off "Open using Rosetta" for it, or run: arch -arm64 /bin/bash
  Then re-run this script.
```

The setting is in Finder, under Get Info on the terminal app.

```
Warning: macOS <version> is older than 15.
  Homebrew has no prebuilt bottles for it, so every package compiles
  from source. Expect hours, and expect some of it to fail.
  Ctrl-C now to stop; continuing in 10 seconds.
```

Not a stop: it goes on after 10 seconds. Better to update macOS first.

```
install.sh takes no arguments, and got: <words>
  It always installs. On a Mac that already has Homebrew, a config and
  a clone, bin/dot apply --dry-run shows what dot apply would do.
```

The installer has no options, not even `--dry-run`. For a preview, run
`bin/dot apply --dry-run` in a clone.

```
Could not download the Homebrew installer.
  Check the network, then re-run this script.
Homebrew needs your password, and an administrator account.
  Nothing was installed by this step; re-run this script to try again.
Homebrew's installer failed.
  Read its output above, then re-run this script.
Homebrew's installer finished, but /opt/homebrew/bin/brew is not there.
  Read its output above, then re-run this script.
```

The second is a wrong password, or an account that is not an administrator.

```
/opt/homebrew/bin/brew is there, but does not run.
  Fix what it says above, then re-run this script.
Homebrew could not install bash.
  Read its output above, then re-run this script.
bash 5 is installed, but /opt/homebrew/bin/bash is not there.
  Link it with: brew link bash
  Then re-run this script.
```

Homebrew is damaged, or belongs to another user on this Mac. `brew doctor` names most
causes.

```
Could not start the Command Line Tools installer:
  <what xcode-select said>
  Look in System Settings > General > Software Update, or point back to
  the default tools with: sudo xcode-select --reset
  Then re-run this script.
Timed out waiting for Command Line Tools.
  Finish the dialog, then re-run this script. If it has finished, run
  this first: sudo xcode-select --reset
```

The first means the tools are missing, or a macOS upgrade removed them. The second comes
after 30 minutes of waiting.

```
The Command Line Tools are installed, but git does not run:
  <what git said>
  If it is the licence, accept it with: sudo xcodebuild -license
  Then re-run this script.
```

Usually Xcode's licence, which must be accepted again after an update.

```
Could not clone <repo>.
  Read the output above, then re-run this script.
```

No network, or `DOTFILES_REPO` names a repo that does not exist.

```
<checkout> has uncommitted changes, so it cannot be updated.
  See them:      git -C <checkout> status
  Then re-run this, or install from what you have:
    <checkout>/bin/dot apply
```

Commit or stash them. Only files git tracks count.

```
git could not update <checkout>; its reason is above.
  It is not on a branch that follows the remote. To go back to one:
    git -C <checkout> switch main
  It has commits the remote does not:
    git -C <checkout> log --oneline --graph -20
  Then re-run this, or install from what you have:
    <checkout>/bin/dot apply
```

One of the two middle parts is printed when it is the cause. With neither, read git's
error above, often the network.

```
git cannot read <checkout>; its reason is above.
  Fix that, then re-run this script.
```

The checkout is damaged, or belongs to another user. If nothing in it is yours to keep,
move it aside.

```
<checkout> is a git repo, but not a complete checkout of this one.
  Move it aside, or set DOTFILES_DIR to another path, then re-run
  this script.
    Note: this checkout follows <remote>, and is used as it is.
```

Another repo is at the path, or a clone that never finished. The `Note` is not a stop:
it is right for a fork.

```
The repo cannot live at a path with " ` $ \ tab or newline in it:
  <checkout>
  Set DOTFILES_DIR to another path, then re-run this script.
```

```
<checkout> exists and is not a git checkout. Move it aside first.
```

Move what is there, or choose another path with `DOTFILES_DIR`.

```
No terminal available, so the setup wizard cannot ask anything.
Run this instead, from a terminal:
  <checkout>/bin/dot apply
```

All but the last step is done. Run the line it prints in a terminal window.

## uninstall.sh

These are the script's own lines. A module's lines are under that module. The why is in
[uninstall.md](uninstall.md).

```
✗ unknown option '<word>'
    next         bash uninstall.sh [--dry-run] [--purge]
✗ This is macOS only.
✗ Do not run this as root.
```

Run it as your own user, with those options or none.

```
✗ This runs in <cask>, which it would remove; nothing was changed
    next         open Terminal, then: cd <checkout> && bash uninstall.sh
✗ This Mac was set up from another checkout; nothing was changed
    next         cd <other checkout> && bash uninstall.sh
✗ The links on this Mac still say <old path>; nothing was changed
    next         cd <checkout> && bin/dot apply && bash uninstall.sh
✗ This terminal has no Full Disk Access, which --purge needs; nothing was changed
    allow        it in System Settings > Privacy & Security > Full Disk Access
    next         quit the terminal and open it again, then: cd <checkout> && bash uninstall.sh --purge
✗ No administrator access; nothing was changed.
    next         bash uninstall.sh
✗ brew would not say where it is installed; nothing was changed
    try          brew --prefix
```

Nothing was changed; do what `next` says. A dry run gives these as warnings and goes on:

```
▲ terminal     this runs in <cask>, which would be removed -- do the real run from Terminal
▲ terminal     could not tell which app this is running in -- use Terminal, which stays
▲ disk access  this terminal may not read what the apps keep -- the real run needs Full Disk Access
▲ checkout     this Mac was set up from <other checkout> -- the real run must start there
▲ checkout     the links on this Mac still say <old path> -- run bin/dot apply before the real run
```

"Could not tell" is what `tmux` gives. The real run does not stop there, so check the
window yourself. The old path is a checkout you moved, or a link to this one.
`Another dot run is still working` is [the same lock](#refusals-before-anything-runs) as
for `dot apply`. See [before you run it](uninstall.md#before-you-run-it).

```
✗ Refusing to run unattended
    next         bash uninstall.sh --dry-run
✗ The preview failed; nothing was changed.
✗ Nothing was changed.
```

A real run needs a terminal, shows the dry run first, and goes on only when you type
`remove`. If the preview failed, its output is above.

```
▲ left alone   points at a different checkout: ~/.local/bin/dot
▲ kept         ~/.local/state/dotfiles/backups
▲ left alone   ~/.local/state/dotfiles holds files this repo did not create
▲ left alone   ~/.local/state/dotfiles -- a link somewhere else, not this repo's doing
```

Your backups are never deleted, and what this checkout did not make is left. Look at
them, then delete them yourself. See
[three things it will not do](uninstall.md#three-things-it-will-not-do).

```
▲ left alone   <mise folder> -- mise is not installed to delete it with
✗ colima       could not delete the VM, with every image and volume -- try: colima delete --data --force
✗ <n> problems above -- stopping before the links, so the next run can finish
✗ <n> problems above -- the real run will not start until that is fixed
```

The first two are from `--purge`; `mise` can fail the same way as `colima`. Without the
tool, delete the folder yourself. The third follows any failure so far, a module's
included. The last is from a dry run. Fix the lines above and run it again.

```
▲ data         brew could not list it -- expect settings, sign-ins and documents the apps keep to go
▲ data         <cask> -- could not be listed
```

`--purge` still removes this data. Stop here unless you have a copy of what matters.

```
✗ homebrew     looks installed but could not be loaded -- refusing to guess what it owns
✗ casks        could not remove <cask> -- brew says why above
✗ casks        brew could not list them -- nothing was removed
✗ casks        brew reported an error, and could not say what is left
▲ casks        brew reported an error, but <cask> is gone
✗ <n> problems above -- stopping before Homebrew and the repo
    next         fix what is marked, then: cd <checkout> && bash uninstall.sh
```

The run stopped, and `dot` and the config are still there. Fix what is named, for example
with `brew uninstall --cask <cask>`, and run it again. If macOS refused, allow the
terminal under *Privacy & Security > App Management*. See
[casks go first](uninstall.md#casks-go-first-while-homebrew-still-works).

```
✗ GitHub CLI   could not say who is signed in -- try: gh auth logout
✗ GitHub CLI   could not sign <user> out of <host> -- try: gh auth logout
▲ GitHub CLI   <user> is signed out here, but <host> may still accept the token
▲ GitHub CLI   is not installed to sign out with -- its token stays in the keychain
▲ left alone   ~/<path> -- a link somewhere else, not this repo's doing
▲ left alone   ~/.colima -- it holds a VM of another colima profile
✗ not removed  ~/<path> -- the removal failed
✗ not put back ~/<path> -- the copy failed
▲ left alone   ~/<path> -- something is there again
```

From `--purge`.

- **A token GitHub may still accept:** take it back on GitHub, under *Settings >
  Applications*.
- **A token in the keychain:** delete `gh:github.com` in Keychain Access.
- **Another colima profile:** `colima delete --data <profile>`.
- **`not put back`:** the copy is still in the backups.

```
▲ <n> formulas are named by no Brewfile here -- they go too
▲ 1 cask is named by no Brewfile here -- it goes too
▲ packages     could not check for ones you installed yourself -- they go too
```

Everything Homebrew installed goes. Note what you want to keep first.

```
▲ uncommitted  <n> files changed in the checkout -- they go with it
▲ uncommitted  <n> files changed in <folder> -- they go with it
▲ ignored      by git, so on no remote -- they go with it
▲ ignored      by git in <folder>, so on no remote -- they go with it
▲ unpushed     <n> commits on no remote, on any branch -- they go with it
▲ stashed      <n> changes set aside with git stash -- they go with it
▲ worktrees    <n> other folders using this checkout's git history -- git stops working there
▲ uncommitted  could not be checked -- git status failed
▲ uncommitted  could not be checked in <folder> -- git status failed
▲ unpushed     could not be checked -- git rev-list failed
▲ stashed      could not be checked -- git stash failed
▲ worktrees    could not be checked -- git worktree failed
▲ unsaved work could not be checked -- git would not read the checkout
```

The checkout is deleted last, and this work exists nowhere else. Commit and push it, or
copy it out, before you type `remove`. `could not be checked` means git gave no answer.

```
✗ Could not download Homebrew's uninstaller; nothing was changed.
    next         check the network, then: bash uninstall.sh
```

Check the network. Nothing had been removed.

```
✗ not removed  ~/.local/state/dotfiles/<dir> -- it is not empty
```

Something new appeared in the folder. Look at what is there, then run it again.

```
No administrator access, so Homebrew and <checkout> were kept.
Could not remove all of <checkout>; delete what is left of it yourself.
Interrupted; <checkout> is still there. What Homebrew removed stays removed.
Interrupted; delete what is left of <checkout> yourself.
==> Not finished yet: your password is needed once more
No administrator access, so those stay. Going on with the rest.
==> Finished, but not everything could be removed: see the list above.
```

From the last step, after the apps are gone. For the first, run the command again with an
administrator's password. The last three are from `--purge`: what stays is listed at the
end, and `sudo rm -rf <path>` deletes each.

```
_mise_hook:1: no such file or directory: /opt/homebrew/bin/mise
zsh: no such file or directory: /opt/homebrew/bin/starship
```

After `==> Done` nothing is wrong: the window still has the old prompt, so close it. A
newer shell says `The dotfiles are gone from this Mac: this is a plain zsh now.` and needs
nothing.

`--purge` can end its list with `could not be removed: <path>`, or
`was kept, or an open app made it again: <path>`. Quit the app and delete the path. For
`simulators that would not go, so Xcode was kept to delete them with`, run
`xcrun simctl runtime delete all`, then delete Xcode.

```
Homebrew's uninstaller failed, so <checkout> was kept.
  Read its output above, then remove the checkout yourself.
```

Homebrew may be half removed; its output says how far it got.

```
uninstall.sh needs bash 5 or newer; this is <version>.
  If an earlier run already removed Homebrew, only this folder is left to delete.
```

If that folder is all that is left, delete it. Otherwise run `brew install bash`.
