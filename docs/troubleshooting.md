# Troubleshooting

Something is red or yellow. This page is keyed by the line `dot` prints:
search it for a few words of the message. Each entry says what the line
means and how to fix it, and links to the page that explains the why.

Lines are shown as `dot` prints them, without their indent. A part in
`<angle brackets>` changes from run to run. The glyph says how bad it is:

| | |
|---|---|
| `✗` | a problem; the run exits 1 |
| `▲` | worth a look; the run still passes |
| `→` | a change, or information; never a problem |

A module with a problem expands under its own line in `dot doctor`, and the
`Result` section repeats each finding as `<module>  <label>: <message>`,
leaving out the label when it is the module's own name. `dot doctor --verbose`
shows every check, including the ones that passed.

**General**
[Exit status](#exit-status) ·
[A crash](#a-crash) ·
[Transcripts](#transcripts) ·
[Refusals before anything runs](#refusals-before-anything-runs) ·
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
[zsh](#zsh)

`cmux`, `dotfiles-dev` and `work-apps` have no hooks, so only
[packages](#packages) and [links](#links) apply to them. The `remove.sh`
lines below also appear in `bash uninstall.sh`, which runs every module's
`remove.sh`; the script's own lines are under [uninstall.sh](#uninstallsh).

**Before and after `dot`**
[install.sh](#installsh) ·
[uninstall.sh](#uninstallsh)

`<checkout>` below is your checkout, which `dot` prints with `~` for your
home: `~/Developer/personal/dotfiles` unless `DOTFILES_DIR` named another
path when you installed.

## Exit status

| Status | Means |
|---|---|
| `0` | clean, or only warnings |
| `1` | something failed: a `✗` line, or a refusal |
| `3` | a hook run on its own that only warned; `dot` itself never exits 3 |

Warnings never change `dot`'s status, so `dot doctor && ...` survives a yellow
line. A crash in `dot` itself can exit with the status of the command that
crashed instead, the number at the end of its line. A crash with status `3`
(`jq` exits 3 on a program it cannot compile) exits `1`, so it is never taken
for a hook that only warned. The tallies behind this
are explained in [what a run prints and returns](architecture.md#what-a-run-prints-and-returns).

## A crash

```
✗ modules/macos-defaults/apply.sh:35: defaults write com.apple.dock autohide -bool true (exit 1)
```

One line: the file, the line, the command and its status. It is the same
inside a module hook, which runs as its own process, and the module's group
then adds `<module>: apply.sh failed` (see
[a hook that stopped](#a-hook-that-stopped)). When one line is not enough,
trace the hook by itself from your checkout. A doctor hook is read-only;
`DOT_DRY_RUN=1` keeps an `apply.sh` or `remove.sh` from writing:

```sh
cd <checkout>
DOT_ROOT=$PWD bash -x modules/<module>/doctor.sh
DOT_ROOT=$PWD DOT_DRY_RUN=1 bash -x modules/<module>/apply.sh
```

`DOT_ROOT` has to be set, because every hook sources the library through it;
without it the hook stops at `DOT_ROOT: parameter null or not set`. More in
[when something breaks](development.md#when-something-breaks).

## Transcripts

Every `dot apply`, `dot add` and `dot remove` that is not a dry run writes a
transcript and names it at the start and the end of the run. A refusal from
`add` or `remove` about the config or the module name still writes one, but
stops before the line that names it:

```
  log          ~/.local/state/dotfiles/logs/<run>-<verb>.log
```

A run stopped with Ctrl-C ends on this line, exit status 1:

```
✗ interrupted -- nothing is rolled back; run the same command again to carry on
```

It stops the brew it started as well. What was installed stays, a half-finished
download is picked up where it stopped, and the wizard's answers are in the
config once it has written one. See
[why a failed run is not rolled back](design.md#why-is-a-failed-run-not-rolled-back).

`<run>` is the time of the run and its process id, like `20261205-142301-4821`. It is the run's whole
output without colour or the live progress line, so it reads in an editor.
The newest twenty are kept. `dot doctor` and `dot config` write none.

## Finish setting up

```
  <step>       skipped
  <step>       stopped (exit <n>) -- it comes back on the next run
```

Neither is a failure of the run. The command's own output is above the second
line, on the screen only and not in the log. Run `dot apply` again to be
offered the step once more, or the command it shows by hand. GitHub can take a
minute to list a key just added, so the check right after may still miss it.

The steps are offered only with a terminal; without one they are printed under
*Left for you*, as `dot doctor` does.

## Refusals before anything runs

These stop the run before it links a file or runs a hook. Core packages may
already be installed, and `dot add` may already have listed the module, so
after fixing the cause, re-running the same command is safe.

```
✗ Another dot run is still working on this Mac -- nothing was changed
    next         let it finish, or press Ctrl-C in its window
    find it      lsof -w ~ | awk '$4 ~ /^1[0-9]r/'
```

Two runs at once would fight over Homebrew's download locks. A run gives
the lock back when it ends, so there is no file to delete. One that was killed,
or stopped in the middle of a `brew`, cannot: then the lock goes away with the
last process it started, a `brew` or a daemon such as `op daemon`. `find it`
lists the candidates, a few unrelated ones among them. Look for `bash`, `brew`,
`ruby` or `op`, and `kill` it by its PID if no run is going.
`lock could not be taken` means the lock could not be tried, and the run goes
on without one.

```
✗ There is no config yet
    config       ~/.config/dotfiles/config.toml
    next         dot config --init
```

A command after `next` is printed with the full path to `bin/dot` while this
shell cannot find `dot`, as before the first new terminal.

There is no `config.toml`. `dot config --init` runs the wizard and writes it.
`dot apply` runs the wizard by itself, except in two cases: a dry run prints
the line above, and a run with no terminal prints
`There is no config yet, and no terminal to ask`, as does `dot config --init`.

```
✗ The config already exists
    config       ~/.config/dotfiles/config.toml
    next         dot config
    start over   move it aside, then: dot config --init
```

`dot config --init` writes the file once and never over an existing one.

```
✗ The config could not be written there
    config       ~/.config/dotfiles/config.toml
    problem      is a directory
    problem      <path> is in the way -- it is not a directory
    problem      <path> is not writable
✗ config       ~/.config/dotfiles/config.toml could not be written -- nothing was saved
```

The first stops the wizard before it asks anything, with one `problem`. Move
what is in the way, or make the directory yours again. The last is the write
itself failing after the questions, such as on a full disk. There is no
half-written file to clean up; make room and run the command again.

```
✗ profiles.toml did not parse
    problem      <dasel's reason, with the line>
    edit         <checkout>/profiles.toml
```

The wizard reads its profiles from the checkout before it asks anything.
Fix the line named, or `git -C <checkout> checkout profiles.toml` for the
shipped one.

```
✗ config       ~/.config/dotfiles/config.toml already exists -- move it aside first to regenerate
```

The same refusal, from the function that writes the file rather than from the
verb. `dot config --init` stops before it gets there, so seeing this one means
a config appeared while the picker was open. Nothing was written over it.

```
Cancelled -- no config was written.
  next         dot config --init
```

You answered no, or pressed Esc or Ctrl-C in a picker. Nothing was written, and
the exit status is `1`, so a script does not take it for an install. The
command to start again is printed with its full path while `dot` is not on
`PATH`.

```
✗ fzf is missing, and the wizard needs it
    next         brew install fzf
✗ dasel is missing, and the wizard needs it
    next         brew install dasel
```

The wizard is an `fzf` picker and reads the profiles with `dasel`. Both come
from `core/Brewfile`, so a core package did not install.

```
✗ fzf failed, so nothing was asked -- its reason is above
```

`fzf` started and stopped with an error, which it prints itself. Nothing was
written. Run it by hand, `printf 'a\nb\n' | fzf`, to see it alone.

```
✗ Homebrew is not installed
    next         bash <checkout>/install.sh
```

`dot` found no `brew` on `PATH` or at `/opt/homebrew/bin/brew`. Run the
installer from the [quick start](../README.md#quick-start); it installs
Homebrew and updates a clean checkout that is already there.

```
✗ Core packages did not install
    next         fix the brew errors above, then re-run
```

`brew bundle` failed on `core/Brewfile`, and nothing past it can run without
those packages. Brew's own output is printed above this line.

```
✗ The Xcode licence is not accepted, and Homebrew refuses to run without it
    next         sudo xcodebuild -license accept
    and then     run the same command again
```

A new Xcode, or a new version of it, has a licence nobody accepted, and
Homebrew stops at every command until somebody does. With a terminal
`dot apply` asks, and this line means the answer was no. A dry run warns and
goes on. `dot doctor` says it once, under `core`, and shows each module's
packages as `not checked -- the Xcode licence, above`.

```
✗ config lists <n> modules that do not exist: <names>
    available    <every module in the repo>
    edit         ~/.config/dotfiles/config.toml
```

A name in `enabled` has no directory under `modules/`: a typo, or a module
the repo renamed or dropped since. Correct or delete the line.

```
✗ <n> hooks will not parse -- nothing was changed
    hooks        modules/<module>/apply.sh
    reproduce    bash -n <checkout>/modules/<module>/apply.sh
```

In `dot apply`, `dot add` and `dot remove`, every hook that could run is
parsed before anything is written. One in your checkout has a syntax error;
the `reproduce` command shows where, and `git -C <checkout> diff` shows what
changed it.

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

Every option is matched exactly, and anything unknown stops the run, so
`dot apply --dry` never applies, and `dot help aply` is an error rather than
the general usage. `add` and `remove` say the same for a
missing name (`add: which module?`), two names
(`add: one module at a time -- got '<a>' and '<b>'`) or a name with no module
(`add: there is no module '<name>'`, followed by the ones there are, and by
`did you mean` when the name is part of one, as `k8s` is of `cloud-k8s`). A path
such as `git/` or `./git` is not a module name and is refused the same way.
`add` and `remove` also refuse while `enabled` lists a module that does not
exist, as `dot apply` does.

```
dot needs bash 5 or newer; this is <version>. Run: brew install bash
```

`bin/dot` re-runs itself under `/opt/homebrew/bin/bash` and prints this only
when that is missing too. A hook run by hand under the system bash prints
`dotfiles needs bash 5 or newer` for the same reason. Why bash 5:
[development.md](development.md#bash-5).

```
dotfiles: the repo path contains a character that cannot be quoted safely:
```

The checkout's path holds `"`, a backtick, `$`, `\`, a tab or a newline, which some
scripts bake into generated files. Move the checkout to a plain path.

## dot apply --pull refuses

`--pull` refuses before it pulls, and applies nothing when it refuses.

```
✗ pull: the repo has uncommitted changes -- not pulling over them
    see          git -C <checkout> status
```

Commit or stash what `git status` shows, then run `dot apply --pull` again.
Only changes to tracked files count: an untracked file survives a
fast-forward, and `--pull` leaves it alone.

```
✗ pull: git could not fast-forward -- nothing was applied
    inspect      git -C <checkout> log --oneline --graph -20
```

The checkout has commits the remote does not, or the two have diverged. The
pull is only ever a fast-forward, so the merge or rebase is yours to do by
hand; `dot doctor` shows it as [`diverged from`](#core) too.

```
✗ pull: the repo is not a git checkout
    repo         <checkout>
```

The checkout has no `.git`. Clone it again, or install from the
[quick start](../README.md#quick-start).

```
✗ pull: git cannot read the repo -- its reason is above
    repo         <checkout>
```

The checkout is there, but `git status` failed in it. The line git printed says
why; `dubious ownership` means another user owns the directory.

```
✗ The log cannot be written, so nothing was applied
    log          ~/.local/state/dotfiles/logs/<run>-<verb>.log
    check        the disk is not full, and that directory is yours
✗ No temporary file can be made
    TMPDIR       <directory>
```

A run that writes needs both, so it stops before the first change.

## The config does not parse

`dot apply`, `add` and `remove` stop on any of these:

```
✗ The config did not parse
    problem      <one of the lines below>
    edit         ~/.config/dotfiles/config.toml
```

`dot doctor` reports the same problems in the `core` group, and `dot config`
reports them as warnings (`▲ config  ...`) once the editor closes, so a typo is
found before the next `apply`:

```
✗ config       is not valid TOML -- see:  taplo check --no-auto-config <path to config.toml>
✗ config       is not valid TOML -- line <n>, column <m>: <what dasel expected>
```

Run the `taplo check` command it names; it points at the line.
`--no-auto-config` keeps a `.taplo.toml` in the directory you run it from out
of the answer. The second
form is dasel's own error, shown where `taplo` could not run.

```
▲ editor       exited with status <n> -- the config is checked as it is on disk
```

The editor quit with an error, such as `:cq` in vim. Whatever it saved before
that stays, so `dot config` still checks the file. Run `dot config` again to
change it.

```
▲ config       cannot be read until phase 1 installs dasel -- the plan stops here
▲ config       could not be read -- dasel is not installed; run: dot apply
✗ dasel is missing -- phase 1 did not complete
    next         check the brew output above
✗ add: dasel is missing, so the config cannot be read
    next         dot apply
```

Every read of the config goes through `dasel`, which `core/Brewfile`
installs. On a new Mac a dry run reaches the config before anything is
installed, so the plan ends after phase 1 with the first line; run
`dot apply`, then the dry run again. `dot doctor` says the second line instead
of reporting problems it could not look for. A real `apply`, or `add` and
`remove`, refuse: phase 1 should have installed it, so look at the brew output.

```
✗ config       declares [<table>] but the parser cannot see it -- syntax error above that line
✗ config       has a [modules] table with no readable `enabled` list
```

An older `dasel` stops at a broken line, and everything below it would be
lost without a word. These two checks run even where `taplo` cannot. Fix the
line above the table named.

```
✗ config       has no `schema` key -- it predates this checkout; move it aside, then: dot config --init
✗ config       is empty -- move it aside, then: dot config --init
✗ config       is schema <n> but this checkout speaks schema 1 -- pull the repo, or regenerate the config
```

The file was written for another version of the repo, or, when it is empty, a
write that failed. When the number is
newer than the checkout's, `dot apply --pull` is the fix. Otherwise move the
file aside (`dot config --init` refuses to write over it), run
`dot config --init`, and copy your `[settings.<module>]` tables across.

```
▲ config       taplo could not check it -- only the fallback heuristics ran
```

`taplo` crashed instead of answering, so only dasel's own error and the two
checks above ran. Run
`taplo check --no-auto-config ~/.config/dotfiles/config.toml` by hand to see its error. Why two
parsers:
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

`dot add` and `dot remove` edit one line of the `enabled` array and refuse
any shape other than the one the wizard writes: `enabled = [` alone on its
line, one entry per line indented by two spaces with a trailing comma, and
`]` alone. Blank lines and comments in between are fine.

`dot remove` of a module the list does not name, and `dot add` of one it
already names, are the exceptions: neither writes to the list, so both go
ahead whatever the shape.

```toml
enabled = [
  "git",
  "zsh",
]
```

Put it back in that shape and `add` and `remove` work again. Or edit the list
by hand and run `dot apply`; a module taken out that way skips its
`remove.sh`, and `dot doctor` then reports what it left as
[orphans](#orphans). Why the shape is the proof:
[your files stay yours](architecture.md#your-files-stay-yours).

## add and remove

```
✗ add: could not write the config -- it was left as it was
    config       ~/.config/dotfiles/config.toml
```

The edited copy failed `taplo check`, did not list (or still listed) the
module when read back, or could not be moved over the old file. The config is unchanged and nothing was applied. Check that
`~/.config/dotfiles` is writable, or add the line by hand and run
`dot apply`.

```
✗ config       left '<module>' listed -- fix what failed above, then re-run
✗ config       could not be written -- '<module>' is still listed
```

From `dot remove`. Writing the config is the last step, so anything that
failed before it leaves the module listed, and running `dot remove <module>`
again after fixing it is the way to finish.
[Enabling and disabling](configuration.md#enabling-and-disabling) has the
order.

## Packages

From `dot doctor`, for any module with a Brewfile:

```
✗ packages     Cask <name> is not installed -- run: dot apply
```

A package the module's Brewfile names is not installed. `dot apply` installs
it; a package you no longer want comes out of the Brewfile instead.

```
✗ packages     Cask <name> is on brew's list, but its app is gone -- run: dot apply
✗ packages     cask <name> has no app, and could not be reinstalled -- try: brew reinstall --cask <name>
```

The app was dragged to the Trash, or an uninstall was cut short. `dot apply`
installs it again, at its newest version. The second line is from that attempt;
brew's own words are above it. An app you moved is found in `/Applications` and
`~/Applications` only.

```
✗ packages     Formula <name> needs to be linked -- run: dot apply
✗ packages     Formula <name> needs to be unlinked -- run: dot apply
```

The formula is installed, but its link into the Homebrew prefix is not what
the Brewfile asks for, usually after a `brew unlink` or `brew link` by hand.
`dot apply` sets it right; a dry run shows it as `link` or `unlink`.

```
▲ packages     could not be checked -- brew bundle check did not answer
✗ packages     Homebrew is not installed -- cannot check <module>
```

`brew bundle check` failed without naming a package, so nothing is known
about this module's packages. To see what brew said, run
`brew bundle check --file modules/<module>/Brewfile --verbose` in the
checkout. The second line is a machine with no Homebrew at all, which
`dot apply` reports as `cannot install for <module>`; see
[`Homebrew is not installed`](#refusals-before-anything-runs).

From `dot apply`:

```
✗ packages     cask <name> did not install
✗ packages     formula <name> did not install
✗ packages     brew bundle failed for <module>
  still missing Cask <name>
  still unlinked Formula <name>
  a cask whose app is already in /Applications: move the app out, then run: dot apply
```

Brew's own error is printed above these lines.

```
  network      no connection -- waiting about 10 minutes for it to come back
  network      connected again
  network      a download failed -- trying again (2 of 3)
  network      no connection -- gave up waiting
```

A download the network cut off is tried again, three times at most, and only
the last try counts as a failure. A transfer that stands still for 30 seconds
is cut off by `core/data/curlrc`, which brew reads unless you have set
`HOMEBREW_CURLRC` yourself. `the network failed` below the failure means the
tries ran out: run the same command again once you are online. `another brew
holds the download` means a second `brew` is running, and is not tried again.

`brew bundle` takes over an app
already in `/Applications` when it is the same version; one that differs fails.
Move it out, and `dot apply` installs the cask. `still unlinked` (or `still linked`) is a formula
whose link brew could not set; `brew link <name>` shows why. When brew cannot
say what is missing, the hint is `brew could not say what is missing -- see its
output above`.

```
  skipped      <module>/apply.sh -- its packages are not installed
```

A module's `apply.sh` runs only once its Brewfile is satisfied, so this
follows the failure above and is fixed with it.

```
  unmanaged      could not be listed -- brew did not answer
```

`brew` failed or is missing, so nothing is known about hand-installed packages.
`brew leaves` shows why.

`→ unmanaged` at the end of `dot doctor` is never a problem; see
[keep a package you installed by hand](how-to.md#keep-a-package-you-installed-by-hand).
Packages are never upgraded by `dot apply`; see
[upgrade packages](how-to.md#upgrade-packages).

## Links

From `dot doctor`, one line per file under the module's `home/` that is not
linked as it should be, then one summary line:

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
| `not linked` | nothing at the path | links it |
| `wrong target` | a link pointing somewhere other than this checkout | relinks it |
| `broken link` | a link whose target is gone | relinks it |
| `real file`, `real directory` | something of yours is in the way | moves it to the backups, then links |
| `inside the repo` | a parent directory is a link into this checkout, as Stow makes | refuses; see below |

`dot apply` prints `backup ~/<path>  (real file in the way)` for the last
kind, and [get back a file](how-to.md#get-back-a-file-that-apply-moved-to-backups)
is how to recover what was in it. In `core` the summary line is
`core files are not linked -- run: dot apply`. How the states are told
apart: [the link engine](architecture.md#the-link-engine).

From `dot apply`, when a link could not be made:

```
✗ inside the repo ~/<path> -- a parent directory links into the checkout
✗ not moved    ~/<path> -- ~/.local/state/dotfiles/backups/<run>/<path> already holds an earlier copy
✗ not linked   ~/<path> -- the write failed
```

`inside the repo`: replace the directory link with a real directory
(`rm ~/.config/<dir>; mkdir ~/.config/<dir>`), then `dot apply` links each
file. The module's `apply.sh` is skipped until then, so it cannot write into
the checkout either. `not moved`: an earlier copy from the same run is in the
backups; move one of the two aside by hand, then re-run. `not linked`: the
error printed above it says why, most often a permission; nothing was counted
as changed.

From `dot remove` and `uninstall.sh`:

```
✗ not unlinked ~/<path> -- the removal failed
✗ not removed  ~/<path> -- the removal failed
```

The link or generated file is still there, and `dot remove` keeps the module
listed. Fix what the error above it names, then re-run. A link at a module's
path that points anywhere but that module's file is not this repo's, and
`dot remove` leaves it alone without a word.

## Orphans

```
▲ orphans        <module> is not enabled, and left these links:
      ~/<path>
      dot remove <module> -- unlinks them and runs its remove.sh
  Add --dry-run to see what it would do first.
```

The module was taken out of `enabled` by hand, so its links and its
`remove.sh` never ran. `dot remove <module>` finishes the job, links and hook
together, even for a module no longer in the list. A module with no
`remove.sh` says `dot remove <module> -- unlinks them; <module> leaves nothing
else behind.` instead. The last line comes once, after every orphan. Each
module counts as one warning in the verdict; the exit status stays `0`.

```
▲ orphans        unclaimed -- no module ships these any more:
      ~/<path>
      rm them; there is nothing else to undo.
```

Links into the checkout for a file the repo no longer ships, usually after a
rename. `rm` them; they are links, so nothing is lost. Why this is found by
looking rather than from a record:
[derive, never record](architecture.md#derive-never-record).

```
  orphans        could not be checked -- the config does not parse
```

```
  orphans        could not be checked -- dasel is not installed
```

Which links are claimed is read from `enabled`, so with a config that does not
parse, or no `dasel` to read it, the scan is not run; otherwise every link would look unclaimed. Fix the
config first ([the config does not parse](#the-config-does-not-parse)).

## A hook that stopped

```
✗ <module>: apply.sh failed
✗ <module>: doctor.sh reported problems
✗ <module>: remove.sh failed
```

Inside a group, this means the hook exited non-zero without printing a `✗`
line of its own. `bash uninstall.sh` runs `remove.sh` outside a group, so
there it follows the hook's own `✗` line too. The line above it says why: a [crash](#a-crash), or a refusal from the
hook. For `core` the lines are `core apply.sh failed` and
`core checks failed`. How a hook's findings reach the driver:
[records](architecture.md#records).

```
✗ <module>: checks stopped (exit <n>)
```

The driver's own checks for that group, not a hook, ended early. Whatever
they printed before stopping is shown above the line; the rest of the run
goes on. This is a bug in the repo, so the output is worth an issue.

## core

```
✗ xcode        Command Line Tools missing -- run: xcode-select --install
✗ xcode        developer directory is broken: <path> -- run: xcode-select --install
```

The second is what a macOS upgrade leaves behind: `xcode-select -p` still
names a directory that is gone. Run the command shown.

```
✗ homebrew     not found
```

See [`Homebrew is not installed`](#refusals-before-anything-runs).

```
✗ dot          not installed at ~/.local/bin/dot -- run: dot apply
✗ dot          not executable: ~/.local/bin/dot -- run: dot apply
✗ dot          points at a different checkout: ~/.local/bin/dot
```

`~/.local/bin/dot` is a generated script that points at one checkout. Run
`bin/dot apply` from the checkout you want to use, and it writes the shim
again for that one. A file there that it did not generate, such as your own
`dot` script, is moved to the backups first (`backup ~/.local/bin/dot  (real
file in the way)`); see
[get back a file](how-to.md#get-back-a-file-that-apply-moved-to-backups). Why it is generated and not linked: the rules for
[`core/`](../CLAUDE.md#core).

```
▲ PATH         missing ~/.local/bin -- enable the zsh module, or add it
```

The shell has no `~/.local/bin` on `PATH`, so `dot` is not found by name. The
`zsh` module adds it. It is a warning, since a config without that module is a
choice, and the full path to `bin/dot` always works. When `~/.zshenv` is already linked the line is the
quiet `arrives with your next shell (~/.local/bin)` instead; open a new
terminal.

```
✗ config       missing -- run: dot config --init
```

See [`There is no config yet`](#refusals-before-anything-runs). The other
`config` lines are under [the config does not parse](#the-config-does-not-parse).

```
▲ git          <n> commits behind <upstream>, as of the last fetch -- run: dot apply --pull
▲ git          diverged from <upstream>, <n> ahead and <m> behind -- resolve it by hand
▲ git          could not compare with <upstream> -- run: git -C <checkout> status
```

The checkout against its upstream, as of the last fetch (`dot doctor --fetch`
fetches first). Behind is fixed by `dot apply --pull`. Diverged needs a merge
or rebase by hand before `--pull` will work; see
[--pull refuses](#dot-apply---pull-refuses). Uncommitted changes and
commits not yet pushed are shown dim, not as warnings.

```
▲ backups      could not read ~/.local/state/dotfiles/backups -- check: ls -ld ~/.local/state/dotfiles/backups
```

The folder exists but cannot be listed, so doctor cannot count what is in it.
Usually it belongs to another user after a run under `sudo`:
`sudo chown -R "$USER" ~/.local/state/dotfiles`.

```
▲ git          could not read the working tree -- run: git -C <checkout> status
```

`git status` failed, so doctor cannot say whether the checkout is clean. Run
the command it names to see git's own reason: usually a checkout owned by
another user (`safe.directory`) or a damaged `.git/index`.

```
  repo         <checkout> -- not a git checkout, so dot apply --pull cannot update it
```

The checkout has no `.git`, for example a downloaded archive. Nothing is
wrong with it, but the git checks above do not run and `--pull` has nothing
to pull from. Clone the repo instead to get both.

```
▲ fetch        could not reach the remote -- comparing against the last fetch
```

From `dot doctor --fetch`, offline or with no access to the remote. The
checks above still run, against the last fetch.

## apps

```
▲ Raycast      installed but never opened -- no launcher, and no hotkey to reach it
  open -a Raycast, then turn on its own "launch at login"
```

The same for Stats, with `no resource monitor in the menu bar`. A menu bar
app does nothing until it has been opened once. `dot apply` opens it; if it
did not, open it by hand, and turn on its own launch at login. A row is
silent when its app is not installed; how to decline one is in
[the one check](../modules/apps/README.md#the-one-check).

From `dot apply`:

```
▲ Raycast      did not open -- is anyone logged in at the screen? Run: open -a Raycast
```

`open` could not start the app, most often because the run has no screen
session, as over SSH. Run `dot apply` again from the Mac itself, or the
command shown.

```
  Raycast      macOS has not opened it yet -- answer its dialog, if there is one
```

Not a problem: the run went on without it. Click **Open** in the dialog macOS
shows for an app downloaded from the internet, and the app starts.

The Claude app's settings, from `dot apply`:

```
▲ Claude       is running, so its settings were not written (<keys>) -- quit it, then: dot apply
▲ Claude       could not tell whether it is running, so its settings were not written (<keys>)
```

The app rewrites its file from memory, so an edit made while it runs is lost.
Quit it, not just its window, and apply again. The second line means `pgrep`
failed.

```
✗ Claude       its settings wait for jq, which is not installed -- run: dot apply
✗ Claude       ~/Library/.../claude_desktop_config.json is not a JSON object this repo can edit -- fix it, then: dot apply
✗ Claude       ~/Library/.../claude_desktop_config.json could not be written
✗ Claude       ~/Library/.../claude_desktop_config.json could not be written -- it was left as it was
```

The file was not touched. The app cannot read a broken one either, so fix the
JSON or move it aside.

From `dot doctor`:

```
▲ Claude       its settings were not checked -- jq is not installed (run: dot apply)
✗ Claude       ~/Library/.../claude_desktop_config.json does not exist -- quit Claude, then: dot apply
✗ Claude       app settings differ from data/claude-desktop.json (<keys>) -- quit Claude, then: dot apply
```

A setting changed in the app shows here too. To keep it, change
`modules/apps/data/claude-desktop.json`.

```
▲ Claude       Remote Control was never set up -- the app cannot be reached from your phone
▲ Claude       could not tell whether Remote Control is on -- its state file was not understood
```

The first is yours to do in the app; `dot apply` opens it and names the switches,
but turns none of them on. Follow the steps it prints, or [a new Mac](new-mac.md),
or turn Remote Control off in the app to silence the line. The second means an update changed
`remote-control-state.json`, and `modules/apps/doctor.sh` has to follow.

From `dot remove apps` and `uninstall.sh`:

```
✗ Claude       is running, and would write its settings back (<keys>) -- quit it, then re-run
✗ Claude       could not tell whether it is running, so its settings were left (<keys>)
▲ left alone   ~/Library/.../claude_desktop_config.json -- jq is not installed
▲ left alone   ~/Library/.../claude_desktop_config.json is not a JSON object this repo can edit
```

Nothing was taken out of the file, and after a `✗` the module stays enabled.

## claude-code

From `dot doctor`:

```
✗ jq           not installed -- statusline.sh and this module depend on it (run: dot apply)
```

`jq` comes from this module's Brewfile; `dot apply` installs it.

```
✗ settings     ~/.claude/settings.json does not exist -- run: dot apply
✗ settings     ~/.claude/settings.json is not a JSON object -- fix it, then run: dot apply
✗ settings     .<key> differs from data/settings.json -- run: dot apply
✗ settings     a SessionStart hook runs <command>, which this repo no longer ships
```

The last one is the old `keep-awake` hook. `dot apply` takes out the entry it
wrote; one you edited is yours to delete from `~/.claude/settings.json`.

The module merges the keys in `modules/claude-code/data/settings.json` into
your `settings.json`. `dot apply` writes a differing key back, over whatever
changed it. To keep a change, make it in `data/settings.json` in the repo
instead. For `.permissions.ask` and `.permissions.deny` it means one of the
module's rules is missing, or the value is not a list; rules you added are
kept and never count as a difference. A hook of your own under `PreToolUse`
belongs in a project's settings, since the module owns that whole list; see
[gotchas](../modules/claude-code/README.md#gotchas).

```
▲ auth         never signed in on this machine -- run: claude auth login
  no "Claude Code-credentials" item in the login keychain
  a machine that authenticates another way sets auth_check = false
```

Claude Code has no credentials yet. `claude auth login` fixes it. A machine
that uses an API key, a token, Bedrock or Vertex is already green; one that
authenticates some other way sets `auth_check = false` under
`[settings.claude-code]`. See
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
```

With `git_key = true`, Claude Code commits and pushes with
`~/.ssh/claude_github`. Without the key it goes on using 1Password. `dot apply`
prints the missing-key warning too, and never makes a key.
The last line names what GitHub lacks: without the Authentication Key pushes
fail, without the Signing Key commits are not marked Verified. Add the same key
once per type at <https://github.com/settings/ssh/new>.
An empty or cut-short `.pub` cannot be looked up on GitHub; the command
derives it again from the private key.
Take a passphrase off with `ssh-keygen -p -f ~/.ssh/claude_github`; `dot apply`
prints the same warning. See
[a git key of its own](../modules/claude-code/README.md#a-git-key-of-its-own).

```
✗ plugins      not in Claude Code: <ids> -- run: dot apply
```

A plugin in `modules/claude-code/data/claude-plugins` is not installed at
user scope. `dot apply` installs it.

From `dot apply`:

```
✗ plugin       <id> did not install -- try: claude plugin install <id>
✗ plugin       <id> waits for the claude CLI -- the claude-code cask did not install. Run: dot apply
```

The output of `claude` is printed above the line. The install also downloads
the official marketplace when it is missing, so it needs the network. See
[plugins](../modules/claude-code/README.md#plugins).

```
✗ git          ~/.config/git/config.claude could not be written
```

The error from `cp` is above the line. Check who owns `~/.config/git`.

```
✗ settings     ~/.claude/settings.json is <type>, not a JSON object -- fix it or move it aside, then: dot apply
✗ settings     jq could not rewrite ~/.claude/settings.json -- it was left as it was
```

`<type>` is what `jq` read instead of an object, or `unparseable text`.
Apply merges only into an object, and never rewrites a file it cannot read; a
dry run says the same. A `settings.json` that is a symlink stays one, and the
file it points at is edited.
Fix the JSON, or move the file aside and let `dot apply` write a new one.

From `dot remove` and `uninstall.sh`:

```
▲ left alone   ~/.claude/settings.json -- jq is not installed
▲ left alone   ~/.claude/settings.json is <type>, not a JSON object
✗ left alone   ~/.claude/settings.json -- jq could not rewrite it
✗ left alone   ~/.claude/settings.json -- could not be written
▲ left alone   Claude Code plugins: <ids>
```

All of these appear only while `statusline.sh` is still linked from the
module; a Mac that never enabled it hears nothing, and its file is not
touched. The module's keys were not taken out of the file, and nothing else in
it was touched. Install `jq` or fix the JSON, then run the removal again, or
delete the keys by hand. See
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

The first means the `gcloud-cli` cask did not install; the package lines above
it in the same run say why. The second hides gcloud's own output, so run the
command shown to read it: usually no network, or a proxy gcloud does not know.

From `dot doctor`, in the order it prints them:

```
▲ shell        nothing sources ~/.config/zsh/conf.d -- k, kx, kn, aks-creds and gke-creds do not exist in your shell
  enable the zsh module (dot add zsh), or source conf.d/*.zsh from your own .zshrc
```

`kube.zsh` is linked, but no `.zshrc` loads it. With the `zsh` module this
means `~/.config/zsh/.zshrc` is not the repo's; `dot apply` relinks it.
Without the module, add the loop from
[other modules' shell lines](../modules/zsh/README.md#other-modules-shell-lines)
to your own.

```
▲ az           never signed in on this machine -- run: az login
  what it costs: az aks get-credentials, and every token kubelogin hands kubectl for AKS
▲ az           could not read ~/.azure/azureProfile.json -- check: ls -l ~/.azure
```

The first is also what a machine shows after `az logout`; `dot apply` offers the
sign-in under *Finish setting up*. A Mac that never
uses AKS sets `az_check = false` under `[settings.cloud-k8s]`. The second means the
file belongs to another user or lost its read bit, usually from an `az` run
under `sudo`: `sudo chown -R "$USER" ~/.azure`.

```
✗ kubelogin    /opt/homebrew/bin/kubelogin is not Azure's kubelogin -- AKS sign-ins fail
  homebrew-core ships a different kubelogin. Fix: brew uninstall kubelogin, then dot apply
▲ kubelogin    could not read /opt/homebrew/bin/kubelogin -- cannot tell whether it is Azure's
```

The first is int128's OIDC plugin, which `brew install kubelogin` installs; see
[why the tap](../modules/cloud-k8s/README.md#why-the-tap-for-kubelogin).
`brew uninstall kubelogin` removes it, and `dot apply` installs Azure's from the
tap. The second is a permissions problem; `ls -l` the path it names.

```
✗ gke          gke-gcloud-auth-plugin is not installed -- kubectl cannot reach GKE. Run: dot apply
▲ gke          gke-gcloud-auth-plugin is not on PATH -- kubectl cannot reach GKE
  add it to PATH: /opt/homebrew/share/google-cloud-sdk/bin
  gke          auth plugin reaches PATH with your next shell
```

`dot apply` installs the plugin. Off `PATH` means `kube.zsh` is not loaded
either, so fix the `shell` line first. The dim line is not a problem: the
window `dot doctor` ran in started before `kube.zsh` was linked, and `exec zsh`
picks it up.

```
✗ kubeconfig   an AKS cluster uses the azure auth-provider, which kubectl 1.26 removed -- run: kubelogin convert-kubeconfig -l azurecli
✗ kubeconfig   a GKE cluster uses the gcp auth-provider, which kubectl 1.26 removed -- fetch it again: gke-creds <project> <location> <cluster>
▲ kubeconfig   an AKS cluster asks for a device code on every sign-in -- run: kubelogin convert-kubeconfig -l azurecli
▲ kubeconfig   could not read ~/.kube/config -- check: ls -l ~/.kube/config
  no cluster in your kubeconfig yet -- aks-creds <resource-group> <cluster>, or gke-creds <project> <location> <cluster>
```

The two failures are kubeconfigs written by an old `az` or `gcloud`; kubectl
refuses them with `no Auth Provider found`. The warning is a cluster fetched
with plain `az aks get-credentials` instead of `aks-creds`. The command on each
line fixes it, rewriting the kubeconfig in place. In a window where you
used `kx`, that is a private copy, so put `KUBECONFIG=~/.kube/config` before the command. The last line is
information, not a problem; see
[setting it up](../modules/cloud-k8s/README.md#setting-it-up).

## containers

From `dot doctor`:

```
✗ colima       not installed (run: dot apply)
▲ colima       no VM yet (create and start one with: colima start)
▲ colima       not running (start it with: colima start)
```

Nothing starts the VM at login, on purpose, so `colima start` is the fix
whenever you need Docker. To start it at login on one machine,
`brew services start colima`; see
[not automatic](../modules/containers/README.md#not-automatic).

```
▲ colima       sshConfig is on -- `colima start` edits ~/.ssh/config, which is a link into this repo
  turn it off: colima stop && colima start --ssh-config=false
```

With it on, each start writes into `~/.ssh/config`, which is the repo's file.
Run the command shown, and check `git status` in the checkout for a line
colima already added. See
[the one thing that is configured here](../modules/containers/README.md#the-one-thing-that-is-configured-here).

```
▲ DOCKER_HOST  not set -- Testcontainers cannot find Docker (enable the zsh module)
```

`DOCKER_HOST` is exported by the `zsh` module's `~/.zshenv`, once a VM
exists, and this line shows only while that file is not linked into this repo. Enable the
`zsh` module, then open a new terminal. See
[the socket JVM tooling needs](../modules/containers/README.md#the-socket-jvm-tooling-needs).

```
▲ DOCKER_HOST  is <value>, not unix://<home>/.colima/default/docker.sock -- something after ~/.zshenv sets it
▲ DOCKER_HOST  TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE is <value>, not /var/run/docker.sock
```

`~/.zshenv` sets both, so a different value comes from something read later:
`~/.config/zsh/.zshrc`, a tool's shell hook, or the terminal you started from.
Find it with `grep -rn DOCKER_HOST ~/.config/zsh`.

From `dot apply`:

```
▲ plugins      <plugin> is not installed -- brew bundle should have. Run: dot apply
✗ Homebrew is not on PATH; cannot find the docker plugins
```

The `docker-compose` and `docker-buildx` plugins are linked from Homebrew's
prefix, and both come from this module's Brewfile. See [packages](#packages)
for why brew did not install them, then `dot apply`.

From `dot remove` and `uninstall.sh`:

```
▲ left alone   ~/.docker/cli-plugins/<plugin> -- no Homebrew left to prove it is ours
▲ colima would not stop; try: colima stop
▲ the colima VM is still on disk, with its images and volumes
  Delete it yourself with: colima delete --data
  or, once colima is gone: rm -rf ~/.colima
```

The VM holds your images and volumes, so only `uninstall.sh --purge` deletes it
for you. With no Homebrew left, nothing can prove a
plugin link is the module's, so it stays; `rm` it if it is. See
[removing it](../modules/containers/README.md#removing-it).

## dev-cli

From `dot doctor`:

```
✗ mise         not installed (run: dot apply)
✗ runtimes     not installed at the version mise.lock pins: <tool> <version> -- run: dot apply
▲ runtimes     could not be checked -- mise.lock names no runtime
```

`dot apply` installs mise, then the runtimes locked in `mise.lock`. After a
pull that bumped the lock, the first line names the new versions until then.
The warning means `mise.lock` in the repo is empty or not in the shape
`mise lock` writes; run `mise lock --global` in
`modules/dev-cli/home/.config/mise` to write it again. See
[versions are locked](../modules/dev-cli/README.md#versions-are-locked).

```
▲ gh           never signed in on this machine -- run: gh auth login --hostname github.com --git-protocol ssh --skip-ssh-key --web
  what it costs: gh pr, gh repo, and the push that asks for a password
  no credentials in ~/.config/gh/hosts.yml
```

The same for `gcloud`, with `gcloud auth login --update-adc`, which also
replaces the application default credentials you may have. Run the command shown. A
row is silent when its tool is not installed; see
[the sign-ins](../modules/dev-cli/README.md#the-sign-ins-a-fresh-machine-still-owes-you).

```
✗ npmrc        ~/.npmrc does not set min-release-age -- run: dot apply
▲ npmrc        could not read ~/.npmrc -- check: ls -l ~/.npmrc
```

`dot apply` adds the line. A value you set yourself is kept, and named in dim
text instead of failing; see
[new releases wait a week](../modules/dev-cli/README.md#new-releases-wait-a-week).
The second means the file's permissions keep you out of it, so doctor cannot
tell whether the line is there.

From `dot apply`:

```
✗ mise         not installed -- its Brewfile line did not apply. Run: dot apply
```

See [packages](#packages) for why brew did not install it.

```
✗ npmrc        could not write ~/.npmrc -- it was left as it was
```

The file or its directory is not writable; check `ls -l ~/.npmrc`. Nothing
was changed.

```
✗ npmrc        ~/.npmrc is not a file -- it was left as it was
```

Something else, usually a directory, sits at `~/.npmrc`. npm cannot read it
either. Move it aside, then run `dot apply`.

From `dot remove` and `uninstall.sh`:

```
▲ left alone   ~/.local/share/mise -- language runtimes
```

Other projects use the same runtimes, so nothing is deleted. `mise implode`
removes them all, and so does `uninstall.sh --purge`. See
[removing it](../modules/dev-cli/README.md#removing-it).

```
✗ left alone   ~/.npmrc -- could not be read
✗ left alone   ~/.npmrc -- could not be written
```

The module's `min-release-age` line is still in it. Fix the permissions
(`ls -l ~/.npmrc`), or delete that line by hand, then run the removal again.

## git

From the wizard:

```
No usable answer from GitHub.
Type your name and email instead? [y/N]
```

The lookup timed out, was refused (GitHub's API refuses when its rate limit is
spent), or got an answer that was not a user record. Yes asks for the name and
email and writes them with no signing key. No asks for the username again, and
a blank answer there writes the config without an identity; fill in `[user]`
with `dot config` later, then `dot apply`.

```
▲ wizard       GitHub did not list your signing keys -- commits will not be signed
▲ wizard       none of your signing keys on GitHub is an ssh-ed25519 or ssh-rsa key -- commits will not be signed
  to sign later: dot config, set signingkey under [settings.git], then dot apply
```

Your name and email are kept. The first is a failed request for the key list
alone. The second is an account that holds only ECDSA or hardware (`sk-`)
keys, which git cannot sign with here. See
[identity](configuration.md#identity).

```
▲ wizard       the key for Claude Code could not be made -- dot doctor prints the command
```

The error from `ssh-keygen` is above the line. The config was saved, and Claude
Code uses 1Password until there is a key.

```
No GitHub user named 'ada'. Try again.
'<login>' is an organisation, not a person. Try again.
GitHub username (blank = no identity):
```

GitHub has no such account. Type it again, or leave it blank for no
identity. An answer GitHub could never accept, with a space or a `/`, gets
`'<answer>' is not a GitHub username. Try again.` and is never sent. A leading
`@` is dropped.

From `dot apply`:

```
▲ git          user.name or user.email is empty in config.toml -- skipping config.local
```

Fill in `name` and `email` under `[user]` in `config.toml`, then `dot apply`.
`dot doctor` says `no identity in config.toml, so no config.local was written`
for the same cause.

```
▲ git          commit signing off -- 1Password is not installed yet; re-run `dot apply`
```

The module's Brewfile installs 1Password before this hook runs, so this means
`/Applications/1Password.app/Contents/MacOS/op-ssh-sign` is still missing:
1Password was moved, renamed or only half installed. Repair or reinstall it,
then `dot apply`. Until then `dot doctor` says
`signingkey is set but signing is off -- 1Password was not installed when this was written`.
See [commit signing](../modules/git/README.md#commit-signing-all-three-keys-or-none).

```
▲ git          commit signing off -- git cannot sign with a <type> key written like this
  use an ssh-ed25519 or ssh-rsa key as signingkey in config.toml
```

Git reads `signingkey` as a key only when it starts with `ssh-`, and takes an
`ecdsa-` or `sk-` key for the path of a file. Signing with one would fail every
commit, so it stays off. `dot doctor` prints the same line.

```
▲ git          signature verification off -- signingkey is not a literal public key
  put the key itself in config.toml, not a path to it
```

`signingkey` under `[settings.git]` holds a path. Signing works, but nothing
can verify a commit. Put the public key itself there (`ssh-ed25519 AAAA...`)
and `dot apply`. See
[verifying is a second setting](../modules/git/README.md#verifying-is-a-second-setting).
`dot doctor` prints the same line.

From `dot doctor`:

```
✗ git          ~/.config/git/config.local is missing or empty -- run: dot apply
✗ git          ~/.config/git/config.local does not parse -- delete it and run: dot apply
```

`config.local` is generated from `config.toml` by every `dot apply`, so
deleting it loses nothing.

```
▲ git          signing is on but nothing verifies it -- run: dot apply
✗ git          allowedSignersFile points at a missing file: ~/.config/git/allowed_signers
▲ git          ~/.config/git/allowed_signers does not hold the key in config.toml -- run: dot apply
```

`git log --show-signature` answers `No signature` for your own commits.
`dot apply` writes `allowed_signers` again from `config.toml`.

```
▲ git          ~/.config/git/allowed_signers does not name your key, and this repo did not write it
  add the key in config.toml to it, or move it aside and run: dot apply
```

The file has no header saying this repo wrote it, so it is never touched.
Add your key to it, or move it aside and let `dot apply` write its own.

## ios

From `dot doctor`:

```
✗ Xcode        no working Xcode is selected (xcode-select -p: <path>) -- nothing can build an app
  install it (Apple ID, 10+ GB): xcodes install --latest --select --experimental-unxip
```

The selected developer directory is the Command Line Tools, nothing, or an
Xcode that is gone. Run the command shown, then `dot apply` for the
simulators. `dot apply` says
`not selected -- simulator runtimes wait for it` for the same cause. See
[first time on a machine](../modules/ios/README.md#first-time-on-a-machine).
When an Xcode is in `/Applications` but not selected, the hint is
`select it: sudo xcode-select -s <path>` instead. Accept its licence first, with
the command `dot apply` prints, or brew stops working once it is selected.

```
✗ components   Xcode has not installed its own components, which the simulators need. Run: dot apply
```

An Xcode from the App Store that was never opened. `dot apply` runs
`sudo xcodebuild -runFirstLaunch` for it.

```
✗ runtimes     no <platform> simulator -- SweetPad lists no destination. Run: dot apply
✗ extensions   not in VS Code: <ids> -- run: dot apply
✗ plugins      not in Claude Code: <ids> -- run: dot apply
```

`dot apply` downloads the missing simulator, several GB, and installs the
missing extension or plugin.

```
▲ runtimes     no <platform> <version> simulator, which this Xcode builds for, only another one. Run: dot apply
▲ runtimes     cannot tell which <platforms> simulator this Xcode needs -- no versioned SDK under <path>
```

The first is what an Xcode upgrade leaves behind: each version builds against
its own simulator, and the old one may not be offered as a destination. A
runtime made for one iPhone model does not count either. See
[upgrading Xcode](../modules/ios/README.md#upgrading-xcode). The second means the
selected Xcode does not look as expected, so nothing was compared; `dot apply`
says it too.

From `dot apply`:

```
✗ components   did not install, so the simulators wait -- try: sudo xcodebuild -runFirstLaunch
✗ runtime      <platform> did not download -- try: xcodebuild -downloadPlatform <platform>
✗ extension    <id> did not install -- try: code --install-extension <id>
✗ extension    <id> waits for the code CLI -- the visual-studio-code cask did not install. Run: dot apply
✗ plugin       <id> did not install -- try: claude plugin install <id>
```

The output of the command that failed is printed above the line; the `try:`
command runs it again by hand. A plugin install also downloads the official
marketplace when it is missing, so it needs the network. See
[not automatic](../modules/ios/README.md#not-automatic).

From `dot remove` and `uninstall.sh`:

```
▲ left alone   VS Code extensions: <ids>
▲ left alone   Claude Code plugins: <ids>
▲ left alone   <platforms> simulator runtimes -- several GB each
▲ left alone   /Applications/<Xcode>.app -- over 10 GB
```

Nothing is deleted, because each may serve something else. Each line is
followed by the command that removes it. See
[removing it](../modules/ios/README.md#removing-it).

## macos-defaults

From `dot doctor`:

```
▲ defaults     <domain> <key> is <value>, expected <value>
  put them back with: dot apply
```

A macOS update or a System Settings pane changed a key the module writes.
`dot apply` writes it back. To keep the new value, change the row in
`data/defaults.tsv`, or `dock_autohide`, `dock_tilesize` or `screenshot_dir` with
`dot config` for the Dock and the screenshot folder. See
[add a macOS default](how-to.md#add-a-macos-default-or-a-file-handler).

```
▲ defaults     dock_tilesize is not a positive number, so the Dock size was not checked -- fix it with: dot config
```

`dock_tilesize` under `[settings.macos-defaults]` must be a whole number above 0.

```
✗ defaults     <domain> <key> could not be written
```

From `dot apply`: macOS refused that one key, and its own error is above the
line. The other keys are written. Run `dot apply` again; if it is refused every
time, take the row out of `data/defaults.tsv`.

```
▲ handlers     <.ext> opens in <bundle id>, not <App>
▲ handlers     <n> file types cannot be checked -- duti is not installed. Run: dot apply
```

Another app took the file type. `dot apply` sets it back, and installs
`duti` if it is missing. See
[file handlers](../modules/macos-defaults/README.md#file-handlers).

```
  handler      macOS asks about <n> file types -- answer each dialog with the new app
```

From `dot apply`: macOS shows one dialog per type and changes nothing until it
is answered. Click *Use "Code"* in each. If they are gone, `dot apply` asks
again.

```
▲ filevault    off -- the disk is readable by anyone holding the machine
  System Settings > Privacy & Security > FileVault
▲ firewall     off -- every listening port on this Mac is reachable
  turn it on: sudo /usr/libexec/ApplicationFirewall/socketfilterfw --setglobalstate on
```

Both need root or a confirmation, so the module reports them and cannot set
them. Follow the line under each. See
[what it reports and cannot write](../modules/macos-defaults/README.md#what-it-reports-and-cannot-write).

```
▲ updates      macOS no longer <checks for updates>
  System Settings > General > Software Update > the (i) beside Automatic Updates
```

`<checks for updates>` is one of `checks for updates`, `downloads them`,
`installs security responses`, `installs XProtect and system data` or
`updates App Store apps`. Turn it back on where the line says.

```
▲ updates      macOS updates are not installed automatically, and macos_auto_update asks for that
  turn it on: sudo defaults write /Library/Preferences/com.apple.SoftwareUpdate AutomaticallyInstallMacOSUpdates -bool true
```

By default every macOS version is installed as it comes, major ones included,
and this Mac has that switch off. Run the command shown, or tick "Install
macOS updates" under the (i) beside Automatic Updates. To hold versions back
instead, set `macos_auto_update = false` under `[settings.macos-defaults]`.

```
▲ updates      macOS installs new versions on its own -- including major ones
  turn it off: sudo defaults write /Library/Preferences/com.apple.SoftwareUpdate AutomaticallyInstallMacOSUpdates -bool false
  the five switches above stay on; only the version bump becomes yours
```

Only with `macos_auto_update = false`. A new Mac ships like this: run the
command shown, or drop the setting to take versions as they come. See
[software update, split six ways](../modules/macos-defaults/README.md#software-update-split-six-ways).

```
▲ browser      https links open in <bundle id>, and browser asks for <bundle id>
  System Settings > Desktop & Dock > Default web browser
▲ browser      https links still open in Safari, not <bundle id>
  open <bundle id> and accept its offer to become the default
```

The first is another browser holding https links, by default against
`com.apple.Safari`: a browser you opened asked to become the default and was
told yes. Pick Safari again where the line says. The second only appears when
`browser` under `[settings.macos-defaults]` names a browser other than Safari.
Nothing can change the default browser without your click; `browser = ""`
turns the check off. See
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

The question could not be asked, which is not the same as a healthy answer.
Run the tool named by hand to see why.

From `dot apply`:

```
✗ defaults     dock_tilesize '<value>' is not a positive number -- left as it was
```

`dock_tilesize` under `[settings.macos-defaults]` must be a whole number above
0. The rest of the run goes on. See
[per-module settings](configuration.md#per-module-settings).

```
✗ handler      <.ext> did not move to <App> -- is duti installed? Run: dot apply
```

`duti` is in this module's Brewfile; check it installed (see
[packages](#packages)), then `dot apply`.

From `dot remove` and `uninstall.sh`:

```
▲ macOS preferences were changed and cannot be put back
  Values from before this repo ran were never recorded. Domains written to:
```

Expected: this module cannot be undone, and the line lists the domains it
wrote to. Set what you want back in System Settings or with `defaults write`.
If it stops instead with
`cannot read modules/macos-defaults/data/defaults.tsv, which names the domains this warning is about`,
the table is missing or empty in the checkout;
`git -C <checkout> status` shows whether it changed. See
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

`git push` then fails with `Permission denied (publickey)`, which reads as a
key problem. Follow the line under the warning. The key has to be in the
**Development** vault. See [ssh](../modules/ssh/README.md) and
[the manual steps](new-mac.md#the-manual-steps).

## zsh

```
▲ zsh          login shell is <shell>, so none of this module is read
  change it: chsh -s <path to zsh>
▲ zsh          login shell could not be read -- /usr/bin/dscl did not answer
▲ zsh          login shell cannot be checked -- /usr/bin/dscl is not there
```

The account's login shell, read from the directory record rather than
`$SHELL`. Run the `chsh` command shown, then open a new terminal.

```
▲ zsh          ZDOTDIR is <value>, expected ~/.config/zsh
```

Something other than the module's `~/.zshenv` sets `ZDOTDIR`. Find it and
remove it.

```
▲ zsh          dead config at ~/.zshrc -- zsh reads ~/.config/zsh, so it has no effect
▲ zsh          dead config at ~/<file> likewise
  move the lines you want into ~/.config/zsh/local.zsh, then delete the file
```

With `ZDOTDIR` set, zsh never reads these files. Move what you want to keep into `local.zsh`, as the line says; see
[keep a machine-local override](how-to.md#keep-a-machine-local-override).

```
▲ op           ~/.config/op is <mode> -- op refuses it, so every op:// reference fails
  fix: dot apply
```

`op` reads its folder only at mode `700`, and `dot apply` sets it. See
[prerequisites](../modules/zsh/README.md#prerequisites).

## install.sh

`install.sh` runs before the checkout exists, so it prints plain lines with no
glyph. Each one stops the script and exits 1, except the warning.

```
This is macOS only.
Do not run this as root.
This is Apple Silicon only; this Mac reports <arch>.
```

The repo targets one kind of machine: an Apple Silicon Mac, as your own user.
Run it again without `sudo`.

```
This terminal runs under Rosetta, so this Mac looks like an Intel one.
  Turn off "Open using Rosetta" for it, or run: arch -arm64 /bin/bash
  Then re-run this script.
```

The Mac is fine, the terminal app is not. The setting is in Finder, under Get
Info on the app.

```
Warning: macOS <version> is older than 15.
  Homebrew has no prebuilt bottles for it, so every package compiles
  from source. Expect hours, and expect some of it to fail.
  Ctrl-C now to stop; continuing in 10 seconds.
```

Not a refusal. Press Ctrl-C and update macOS first, or let it carry on.

```
install.sh takes no arguments, and got: <words>
  It always installs. On a Mac that already has Homebrew, a config and
  a clone, bin/dot apply --dry-run shows what dot apply would do.
```

`install.sh` has no options, not even `--dry-run`, so it stops before it
touches anything rather than install for real. `bin/dot apply --dry-run` in a
clone is the preview.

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

Step 2 could not install Homebrew. The first is `curl` failing before it asked
for your password. The second is `sudo` refusing: a wrong password, or an
account that is not an administrator. The last two are Homebrew's own installer
failing, or exiting without the `brew` that every later step needs.

```
/opt/homebrew/bin/brew is there, but does not run.
  Fix what it says above, then re-run this script.
Homebrew could not install bash.
  Read its output above, then re-run this script.
bash 5 is installed, but /opt/homebrew/bin/bash is not there.
  Link it with: brew link bash
  Then re-run this script.
```

Homebrew is installed but broken, or belongs to another user on this Mac.
`brew doctor` names most causes.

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

The tools are missing, or `xcode-select` points at a folder a macOS upgrade
removed. In the second case the dialog was still open after 30 minutes, or the
tools were installed somewhere `xcode-select` does not look.

```
The Command Line Tools are installed, but git does not run:
  <what git said>
  If it is the licence, accept it with: sudo xcodebuild -license
  Then re-run this script.
```

Usually Xcode's licence, which has to be accepted again after an update.

```
Could not clone <repo>.
  Read the output above, then re-run this script.
```

The network, or a `DOTFILES_REPO` that does not exist.

```
<checkout> has uncommitted changes, so it cannot be updated.
  See them:      git -C <checkout> status
  Then re-run this, or install from what you have:
    <checkout>/bin/dot apply
```

Commit or stash them. Only changes to tracked files count, as for
[--pull](#dot-apply---pull-refuses).

```
git could not update <checkout>; its reason is above.
  It is not on a branch that follows the remote. To go back to one:
    git -C <checkout> switch main
  It has commits the remote does not:
    git -C <checkout> log --oneline --graph -20
  Then re-run this, or install from what you have:
    <checkout>/bin/dot apply
```

`git pull --ff-only` failed. One of the two middle parts is printed when it is
the cause; with neither, read git's own error above, often the network.
`install.sh` prints the full path here, not `~`.

```
git cannot read <checkout>; its reason is above.
  Fix that, then re-run this script.
```

The checkout is damaged, or belongs to another user. If nothing in it is
yours to keep, move it aside and run the installer again.

```
<checkout> is a git repo, but not a complete checkout of this one.
  Move it aside, or set DOTFILES_DIR to another path, then re-run
  this script.
    Note: this checkout follows <remote>, and is used as it is.
```

The first is some other repo at the path, or a clone that never finished. The
note is not a refusal: `origin` is not the repo `install.sh` would have
cloned, which is right for a fork.

```
The repo cannot live at a path with " ` $ \ tab or newline in it:
  <checkout>
  Set DOTFILES_DIR to another path, then re-run this script.
```

The path is written into generated scripts, where these cannot be quoted.

```
<checkout> exists and is not a git checkout. Move it aside first.
```

Something else is at the path. Move it, or set `DOTFILES_DIR` to another path
and run the installer again.

```
No terminal available, so the setup wizard cannot ask anything.
Run this instead, from a terminal:
  <checkout>/bin/dot apply
```

Everything up to the wizard is done. Run the line it prints from a terminal
window.

## uninstall.sh

The why of each step is in [uninstall.md](uninstall.md). These are the lines
the script prints itself; the module lines are under each module above.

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

A dry run says the same as a warning and goes on:

```
▲ terminal     this runs in <cask>, which would be removed -- do the real run from Terminal
▲ terminal     could not tell which app this is running in -- use Terminal, which stays
▲ disk access  this terminal may not read what the apps keep -- the real run needs Full Disk Access
▲ checkout     this Mac was set up from <other checkout> -- the real run must start there
▲ checkout     the links on this Mac still say <old path> -- run bin/dot apply before the real run
```

The old path is a checkout you moved, or a link to this one. `dot apply` makes
the links name this path, and only then can they be recognised and removed.

See [before you run it](uninstall.md#before-you-run-it). "Could not tell" is
what `tmux` gives; the real run goes on, so check the window yourself.
`Another dot run is still working` is the same lock
`dot apply` takes.

```
✗ Refusing to run unattended
    next         bash uninstall.sh --dry-run
✗ The preview failed; nothing was changed.
✗ Nothing was changed.
```

A real run needs a terminal, runs the dry run first, and goes on only when
you type `remove`. The second line means the dry run itself failed; its
output is above. The third means you typed something other than `remove`.

```
▲ left alone   points at a different checkout: ~/.local/bin/dot
▲ kept         ~/.local/state/dotfiles/backups
▲ left alone   ~/.local/state/dotfiles holds files this repo did not create
▲ left alone   ~/.local/state/dotfiles -- a link somewhere else, not this repo's doing
```

The shim belongs to another checkout, so this one leaves it. The backups are
your own files and are never deleted; see
[three things it will not do](uninstall.md#three-things-it-will-not-do).
Delete them, or the other files in the state folder, once you have looked.

```
▲ left alone   <mise folder> -- mise is not installed to delete it with
✗ colima       could not delete the VM, with every image and volume -- try: colima delete --data --force
✗ <n> problems above -- stopping before the links, so the next run can finish
✗ <n> problems above -- the real run will not start until that is fixed
```

The first two are from `--purge`, and `mise` gives the same two, the first only for
a folder it was told to keep somewhere else. Without the tool, delete the folder
yourself. The third follows any failure up to that
point, a module's included. The last is the dry run's: it lists everything all
the same. Fix what the lines above name and run the same command again.

```
▲ data         brew could not list it -- expect settings, sign-ins and documents the apps keep to go
▲ data         <cask> -- could not be listed
```

`--purge` could not ask Homebrew what it would take. It still takes it, so stop
here unless you have a copy of what matters.

```
✗ homebrew     looks installed but could not be loaded -- refusing to guess what it owns
✗ casks        could not remove <cask> -- brew says why above
✗ casks        brew could not list them -- nothing was removed
✗ casks        brew reported an error, and could not say what is left
▲ casks        brew reported an error, but <cask> is gone
✗ <n> problems above -- stopping before Homebrew and the repo
    next         fix what is marked, then: cd <checkout> && bash uninstall.sh
```

Any failure stops the run before Homebrew and the checkout are removed, so
nothing is stranded; see
[casks go first](uninstall.md#casks-go-first-while-homebrew-still-works).
Fix what the lines above it name, for example with
`brew uninstall --cask <cask>`, then run `bash uninstall.sh` again. If macOS
refused, allow the terminal under *Privacy & Security > App Management*. The
other casks are gone, and `dot` and the config are still there.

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

From `--purge`. A token GitHub may still accept is taken back under *Settings >
Applications* there. One left in the keychain is the item `gh:github.com` in
Keychain Access. Delete another profile with `colima delete --data <profile>`.
The copies `not put back` are still in the backups.

```
▲ <n> formulas are named by no Brewfile here -- they go too
▲ 1 cask is named by no Brewfile here -- it goes too
▲ packages     could not check for ones you installed yourself -- they go too
```

Everything Homebrew installed goes, including what you installed by hand. Note what you want to keep before the real run.

```
▲ uncommitted  <n> files changed in the checkout -- they go with it
▲ uncommitted  <n> files changed in <folder> -- they go with it
▲ ignored      by git, so on no remote -- they go with it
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

The checkout goes last, with `rm -rf`, and these are the parts of it that
exist nowhere else. Commit and push them, or copy them out, before you type
`remove`. `could not be checked` means git gave no answer, so nothing is known.

```
✗ Could not download Homebrew's uninstaller; nothing was changed.
    next         check the network, then: bash uninstall.sh
```

The real run fetches Homebrew's uninstaller before it removes anything, so a
network failure stops it with the machine as it was.

```
✗ not removed  ~/.local/state/dotfiles/<dir> -- it is not empty
```

Something appeared in the state folder between the check and the removal.
Look at what is there; the run stops before Homebrew and the repo.

```
No administrator access, so Homebrew and <checkout> were kept.
Could not remove all of <checkout>; delete what is left of it yourself.
Interrupted; <checkout> is still there. What Homebrew removed stays removed.
Interrupted; delete what is left of <checkout> yourself.
==> Not finished yet: your password is needed once more
No administrator access, so those stay. Going on with the rest.
==> Finished, but not everything could be removed: see the list above.
```

From the last step, after the apps are gone. The first means `sudo` said no this
time: run the command again with an administrator's password. The last three are
from `--purge`: Homebrew's uninstaller ends the administrator access, so it is
asked for again. What stays without it is listed at the end; delete each with
`sudo rm -rf <path>`.

```
_mise_hook:1: no such file or directory: /opt/homebrew/bin/mise
zsh: no such file or directory: /opt/homebrew/bin/starship
```

After `==> Done`, the uninstall is complete. The window was open from before and
still has the old prompt: close it and open a new one. A shell started with a
newer `.zshrc` prints `The dotfiles are gone from this Mac: this is a plain zsh
now.` instead, and needs nothing.

`--purge` can end its list with `could not be removed: <path>`, `was kept, or an
open app made it again: <path>`, or `simulators that would not go, so Xcode was
kept to delete them with`. Quit the app and delete the path yourself; for the
simulators, `xcrun simctl runtime delete all`, then Xcode.

```
Homebrew's uninstaller failed, so <checkout> was kept.
  Read its output above, then remove the checkout yourself.
```

From the last step, after everything else is gone. Homebrew may be half
removed; its own output says how far it got. The checkout is kept so the
script is still there to read.

```
uninstall.sh needs bash 5 or newer; this is <version>.
  If an earlier run already removed Homebrew, only this folder is left to delete.
```

Like `dot`, it re-runs itself under `/opt/homebrew/bin/bash`, and prints this
only when that is missing too.
