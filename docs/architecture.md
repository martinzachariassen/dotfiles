# Architecture

How a run is put together, and the four rules the whole design turns on.

[Three phases](#three-phases) · [Order of operations](#order-of-operations) ·
[The link engine](#the-link-engine) ·
[Derive, never record](#derive-never-record) ·
[Your files stay yours](#your-files-stay-yours) ·
[Dry runs](#dry-runs) ·
[What a run prints and returns](#what-a-run-prints-and-returns) ·
[Records](#records) ·
[Templating](#templating) ·
[Reading the code](#reading-the-code)

## Three phases

The order is load-bearing: each phase installs the tools the next one assumes.

```mermaid
flowchart TD
  subgraph P0["Phase 0 — install.sh · no library, runs before the repo exists"]
    direction LR
    A[Xcode CLT] --> B[Homebrew] --> C[bash 5] --> D[clone] --> E[hand off]
  end
  subgraph P1["Phase 1 — core/ (every machine)"]
    direction LR
    F["core/Brewfile<br/>bash · dasel · fzf · git · taplo"] --> G["~/.local/bin/dot shim"]
  end
  subgraph P2["Phase 2 — modules/ (only what you pick)"]
    direction LR
    H["Brewfile"] --> I["home/ → $HOME links"] --> J["apply.sh"]
  end
  P0 --> P1 --> P2
```

Phase 1 is why the first-run picker can be one `fzf` call, and why
`config.toml` is read by a real TOML parser. `core/Brewfile` is machinery only:
something in `lib/`, `bin/` or `core/` runs each package, or every machine
needs it.

Within a module the order is fixed — **Brewfile → links → `apply.sh`** — so
`apply.sh` may always assume its packages and config files are in place.

`install.sh` shares nothing with the rest of the repo: plain `echo`, no
library, because it is fetched by `curl` and runs before the clone exists. A
`source` of anything under `lib/` would work on the developer's machine and
fail on every fresh one.

## Order of operations

No module and no link is touched before everything has been read.

```mermaid
flowchart TD
  A["dot apply"] --> L["the Xcode licence, asked if brew needs it"] --> B["core/Brewfile — phase 1"]
  B --> C{"config.toml exists?"}
  C -- no --> W["wizard (fzf picker)"] --> D
  C -- yes --> D["cfg_parse_problems — TOML parses, schema matches"]
  D --> E["modules_require_known — every enabled name is a real module"]
  E --> F["modules_preflight — bash -n on every hook that may run"]
  F ==> G["core links + ~/.local/bin/dot"]
  G --> H["each module: Brewfile → links → apply.sh"]
  H --> I["run_checks — the same checks dot doctor runs"]
  I --> J["Finish setting up — offers what only you can do, then checks again"]
```

Above the thick arrow, only the core packages are installed and a missing config
is written by the wizard; the rest reads. `modules_preflight` is the last
gate: a syntax error in `modules/x/apply.sh` must not surface halfway through
an apply that has already relinked.

An apply ends by *observing* the machine rather than reporting what it
attempted. That tail is `dot doctor`'s own code, safe there because
`tests/contract.bats` proves no `doctor.sh` writes to `$HOME`.

## The link engine

Leaf files under a module's `home/` are **symlinked** into `$HOME` at the same
relative path, so editing `~/.config/git/config` edits the file in the repo.

```mermaid
flowchart TD
  A["destination path"] --> I{"a parent resolves into the checkout?"}
  I -- yes --> X["in-repo → refuse, skip the module's apply.sh"]
  I -- no --> B{"is a symlink?"}
  B -- no --> C{"anything there?"}
  C -- no --> M["missing → link"]
  C -- yes --> K["clobbered → move to backups/, then link"]
  B -- yes --> E{"target exists?"}
  E -- no --> R["broken → relink"]
  E -- yes --> T{"points at this repo's file?"}
  T -- yes --> O["ok → nothing, print nothing"]
  T -- no --> V["wrong target → relink"]
```

Three rules, and a bug in any loses files:

- **Directories are never symlinked, only traversed.** If `~/.config` were a
  link into the repo, one module would own the whole tree and every other
  tool's files would vanish.
- **A real file in the way is moved, never overwritten** — to
  `~/.local/state/dotfiles/backups/<run>/`. After a collision it exists
  in exactly one place. A real *directory* is moved the same way, whole, and
  both `apply` and `doctor` say "directory" rather than "file" so the report
  matches the size of what just happened. A backup path already taken by an
  earlier copy is never written over; the file stays where it is.
- **Nothing is written through a link into the checkout.** A stow-style
  `~/.config/git -> <repo>/modules/git/home/.config/git` would make every write
  at that path a write to the repo's own file, so `apply` refuses it as
  `inside the repo` and skips that module's `apply.sh`.

The same classifier drives linking and the drift report, so `dot doctor` names
these states in the words you will actually see — `not linked`, `wrong target`,
`real file`, `real directory`, `broken link`, `inside the repo`. It reports them; it never deletes
anything in your home directory on its own.

## Derive, never record

There is no state file. What is installed is worked out by looking, so it
cannot go stale — and uninstall becomes a special case of a scan that already
existed:

```mermaid
flowchart TD
  R["fs_repo_links — every symlink under $HOME pointing into the repo<br/>all modules, enabled or not"]
  R --> O["fs_orphans — minus the paths ENABLED modules claim"]
  O --> DOC["dot doctor: group by the module that ships them, report, never delete"]
  R --> UN["uninstall.sh: nothing is enabled,<br/>so every link is unclaimed by definition"]
```

The scan is bounded rather than a walk of your whole home directory: every
directory on the path to a file some module ships, and one level past each.
That extra level catches a directory the repo *stopped* shipping into — rename
a skill and the link left behind is still found. The boundary is pinned in
`tests/orphans.bats`.

Orphans are grouped by the module that ships them, because the two causes need
opposite advice. A path the repo no longer ships is finished by the `rm`. A
module you switched off is not: `rm` would leave you believing the machine was
clean while its `defaults`, generated files and links outside the repo are all
still there. So the report names `dot remove <module>`, which runs its
`remove.sh` too — or says outright that the module leaves nothing else behind.

A module therefore only needs a `remove.sh` for what the sweep structurally
cannot see. The four kinds are listed in [modules.md](modules.md#removesh).

## Looking the other way: packages nothing names

Every check above asks whether the repo made it onto the machine. One asks the
opposite, and it is the only one that does: **what does this machine have that
no `Brewfile` names?**

```
  ✓ orphans        none
  → unmanaged      4 packages no Brewfile names
        Formula fd
        Formula goreleaser
        Formula poppler
        Cask curseforge
        add one to a module Brewfile and the next machine gets it too.
```

That is `brew leaves --installed-on-request` and
`brew list --cask --full-name`, minus every package named by **any** `Brewfile`
in the repo — enabled or not, since `dot add work-apps` still brings back what
a disabled module names, and reading only the enabled list would make a
machine with one module switched off report that module's whole `Brewfile`. What is left exists nowhere but on this disk,
and a rebuild would silently do without it.

Both commands print a tap's package in full (`acme/tap/tool`) and a core one
bare, so names are compared whole. `brew "acme/tap/tool"` never vouches for a
core `tool` installed by hand; `homebrew/core/` and `homebrew/cask/` are the
only prefixes dropped.

It is `info`, never `warn`, and bumps no tally. Installing something by hand is
not a defect and never becomes one; a line that is yellow on every machine
forever is the same bug as a summary that is green on a broken one. Like the
orphan scan it sits outside every module group, because it is about the machine
and not about any one module.

`brew leaves` is what "by hand" means to Homebrew: it drops dependencies, so a
tool is named and its tree is not. The blind spot it inherits is a formula that
*later* becomes something else's dependency — it falls out of the list, and
finding it again would mean reading the install receipt of every keg.

## Installed is not set up

There is a third question, and it is the one a fresh Mac actually fails. The
checks above ask whether the repo reached the machine; the one before it asks
what the machine has that the repo does not. Neither notices that `gh` is
installed and signed in to nothing, that Claude Code has every managed key and
no credentials, that the SSH agent is serving a socket and no keys, or that
Raycast is in `/Applications` and has never been opened.

Each of those is a machine `dot apply` finishes green on and that does not
work, with the symptom arriving hours later as a 401, a login prompt or a
hotkey that does nothing. They are spread across the modules that own the
tools:

| Where | Asks |
|---|---|
| `core` | the Command Line Tools are still there, and the developer directory is not a dead path |
| `dev-cli` | `gh` and `gcloud` have credentials on disk |
| `claude-code` | the CLI can authenticate at all — keychain item, API key, token, Bedrock or Vertex; with `git_key`, GitHub has Claude's key |
| `cloud-k8s` | `az` is signed in; the `kubelogin` on `PATH` is Azure's; the GKE auth plugin is installed and on `PATH`; no kubeconfig uses an auth kubectl removed |
| `ssh` | the 1Password agent is live **and** holds a key |
| `apps` | the menu bar apps have been opened at least once; the Claude app has its settings, and Remote Control has been answered |
| `ios` | the selected developer directory is a working Xcode, not the Command Line Tools; Xcode has installed its own components; the iOS and watchOS simulators exist, in the version that Xcode builds for; SweetPad and Swift are in VS Code; `swift-lsp` is in Claude Code |
| `zsh` | the account's login shell is zsh, so any of it is read; `~/.config/op` is `700`, the only mode `op` will read its references from |
| `macos-defaults` | FileVault, the firewall, the update switches, the default browser, file handlers |

A check whose cure is yours to give declares a step beside its warning:
`todo ORDER KIND LABEL WHY COMMAND...`. It is a record like any other, so
`doctor.sh` still changes nothing. `dot doctor` prints the steps as *Left for
you*. `dot apply` with a terminal goes through them as *Finish setting up*,
and runs the checks once more if one was taken. The order is a number on each
step, since modules cannot depend on each other. The kinds:

| Kind | Enter means | Does |
|---|---|---|
| `run` | yes | runs the commands, stopping at the first that fails |
| `ask` | no | the same |
| `wait` | yes | runs a command if there is one, then waits for Enter |
| `apply` | no | runs the commands, then applies the module again |

A command gets the terminal itself, past the transcript, so a one-time code
never reaches the log. Ctrl-C there stops that step and not the run.

Four rules keep this from becoming noise, and they are the same four
everywhere:

- **The evidence is on disk, never the tool's own answer.** `gcloud auth list`
  creates its config directory on a machine that has none, which would make a
  read-only check write to the thing it is checking.
  For the same reason the login shell is read from the account's directory
  record and not from `$SHELL`, which answers for the running window.
  On disk is not the same as *present*, though: a credential store outlives the
  login that filled it, so each row names the pattern a login actually writes
  rather than asking whether the file has bytes in it.
- **A row is silent when the thing is not installed.** Not the Brewfile:
  `dot apply` never uninstalls, so dropping a package or a cask leaves the tool
  in place and its row speaking. Declining a tool is dropping its row and its
  Brewfile line together, then `brew uninstall`. `contract.bats` holds each
  table against its Brewfile.
- **A question that could not be asked is a warning**, never a green line — the
  three-state rule `brew_missing` keeps. `defaults read` is where this is
  easiest to get wrong: it fails the same way for a key macOS never wrote and
  for a domain that cannot be read, and the first of those is a healthy machine.
  So the domain is asked as well, and only a domain that will not answer warns.
- **Anything reported and not fixable from here has an off switch.** A check
  that cannot be satisfied and cannot be silenced goes yellow on every run
  forever, which says exactly as little as a summary that is green on a broken
  machine. `macos_auto_update`, `browser` and `auth_check` are that switch; for
  the table-driven checks it is uninstalling the tool.

## Your files stay yours

**`dot` never deletes a real file.** It removes symlinks and provably-generated
files only, and never the backup tree. The exceptions are not in `dot`:
`uninstall.sh` removes the checkout, and with `--purge`
[a fixed list of paths](uninstall.md#what---purge-adds).

Where the repo must touch a file you own, it does so key-by-key and gives it
back the same way. `~/.claude/settings.json` is merged into with `jq`, and only
the leaves still holding exactly what was written are ever taken back. A list
of strings is a set: our rules join yours, and only ours leave. The Claude app's
`claude_desktop_config.json` gets the same treatment, and only while the app is
not running, since it writes the file back from memory.
`config.toml` is the same trade: `dot add` and `dot remove` splice one line
into one array, the `enabled` under `[modules]`, and copy every other byte
through, comments and spacing included. The edited copy must parse and must
list (or no longer list) the module before it replaces the file, and a
symlinked config is edited at its target, so it stays a link.

A file the repo *generates* is the same trade read the other way. `config.local`
and `allowed_signers` both sit at conventional paths, so both carry a header
saying this repo wrote them — and `apply.sh` checks it before writing exactly as
`remove.sh` checks it before deleting. A file already there without the header
belongs to whoever wrote it, and a run says so and leaves it untouched.

The proof is the array's shape. `dot config --init` writes one `"name",` per
line, and that is the only shape these will edit. Reformat it by hand —
`enabled = ["git", "zsh"]` — and they refuse and tell you to edit it yourself,
rather than rewrite a file they can no longer claim to understand.
Hand-editing is a supported workflow; being reformatted behind your back is
not.

## When the network goes away

curl has no stall limit of its own under Homebrew, so a transfer that lost its
network would hang for good. `brew bundle` therefore runs with
`core/data/curlrc`, which cuts off a transfer after 30 seconds near zero.
`brew_bundle` then reads what brew said: a network failure is waited out and
the same Brewfile run again, three tries in all. A held lock, a bad checksum,
a 404 and everything else fail at once, since trying again would not help.

Only one `apply`, `add` or `remove` runs at a time. The lock is `lockf` on an
open `$HOME`, so nothing is written and nothing goes stale. Every process a
run starts inherits it, and a package may leave a daemon behind, so the EXIT trap
unlocks it instead of only closing it. After a `brew` cut short it does not:
that brew may still be working. Ctrl-C does not
reach brew by itself, since bash starts it with that signal ignored, so the
EXIT trap stops brew and every process below it.

## Dry runs

`--dry-run` is not a hand-written summary: it is the real code path with every
mutating helper turned into a `printf`, so the two print the same words.
Packages are the one step asked differently: a dry run lists what
`brew bundle check` says is missing. Intent is announced before acting. `tests/contract.bats` snapshots `$HOME`
around every `apply.sh` and every `remove.sh` to hold this.

## What a run prints and returns

Exit status is derived from tallies, never propagated by hand: `0` clean, `1`
if anything failed, `3` from a *hook* that only warned. Warnings never change
the status at the top level, so `dot doctor && …` survives an orphaned link.

`apply`, `add` and `remove` each keep a transcript and say where at the end —
`~/.local/state/dotfiles/logs/<run>-<verb>.log`, one file per run, twenty
kept for the directory. Colour is stripped on the way into the file, so the log
reads in an editor as well as in a pager. `config` hands the terminal to your
editor and `doctor` changes nothing, so neither writes one. A dry run opens no
transcript either.

Every module of an apply runs as a group. Its records are held back while they
are all good news, so a module with nothing to do costs one line: what it found,
joined, and how long it took on the right. The first change, problem or line of
another program's output lets the group out, header first, and from then on it
streams, so a two-minute `brew bundle` is watched rather than awaited. A group
that opened closes on a line counting its changes. A dry run is the same run, so
it reads the same; in a narrow terminal its heading keeps `DRY RUN` and drops the
rest. This Mac already matches:

```
── dot apply ──────────────────────────────── DRY RUN -- nothing will change
    repo         ~/Developer/personal/dotfiles
    config       ~/.config/dotfiles/config.toml
  ✓ packages       5 packages                                           0.1s
  ✓ read           config parses · 10 modules known · 23 hooks parse

── Applying ────────────────────────────────────────────── core + 10 modules
  ✓ core           shim current                                         0.0s
  ✓ apps           10 packages · 2 apps opened once · app settings in…  0.2s
  ✓ claude-code    2 packages · 13 links · 1 Claude Code plugin insta…  0.3s
  ✓ cmux           2 packages · 2 links                                 0.2s
  ✓ containers     5 packages · 1 link                                  0.2s
  ✓ dev-cli        10 packages · 4 links · ~/.npmrc holds 1 setting ·…  0.2s
  ✓ dotfiles-dev   4 packages                                           0.2s
  ✓ git            1 package · 1 link · identity: Martin Zachariassen…  0.3s
  ✓ macos-defaults 1 package · 52 keys already set                      0.5s
  ✓ ssh            2 packages · 2 links                                 0.2s
  ✓ zsh            7 packages · 7 links · ~/.config/op is 700           0.3s

── Plan ──────────────────────────────────────────────────────────── dry run
  ✓ changes      none -- this Mac already matches the repo
    Dry run: nothing was changed.
```

A module with something to do opens instead. This is `dot add cloud-k8s --dry-run`:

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

── Plan ──────────────────────────────────────────────────────────── dry run
  → 9 changes    1 cask · 5 formulas · 1 link · 1 enable · 1 gcloud
    Dry run: nothing was changed. To make these changes: dot add cloud-k8s
```

The last section adds up the `→` lines of every group by kind. A real run calls
it `Done` and gives the run's time instead of `Plan`, then runs the same checks
`dot doctor` does, showing only the groups that failed and a count of the rest.

`brew bundle` hides each install's own output, so the silence after its
`Installing` lines is a download or a build. It names a whole batch before it
installs any of it, so a package gets its `installed` line only once brew has
exited, and after a failure only if `brew bundle check` no longer misses it. A
package installed alone also gets its size and time.

### The progress line

Every step that takes time is drawn as one line, redrawn in place, always with
the same parts in the same order:

```
      ⠧ downloading  slack (1/3)  ━━━━━╸━━━━━━━━━━━━━━   28%  43/153 MB  35 MB/s  ~4s
      ⠹ installing   3 packages  ━━━━━━╸━━━━━━━━━━━━━   33%  1/3  0:01
      ⠴ installing   Xcode's components  ━━━━━━━━━━━━━━━━━━━━  0:00
```

What is done, to what, a bar, how far, how fast, and the time left, or the time
gone when that is unknown. With no percentage to show, the bar moves back and
forth rather than guess one.

- **Whoever does the work only says so.** `ui_busy VERB WHAT` starts a step and
  `ui_at GOT TOTAL UNIT [WHAT]` says how far it is, in bytes, a count or
  percent. Both are records like `ok` and `info`, and any of those ends the step.
- **One place draws,** in `lib/ui.sh`: the group's renderer, or `ui_watch`
  outside a group, for `git`, GitHub and the checks. It keeps the clock, the
  speed and the motion, so a step that says nothing at all still has a line.
- **`ui_quote PARSER`** reads another program's output. The parser turns the
  lines it knows into `ui_at`, and the rest is shown.
- **Homebrew says nothing while it downloads,** so the disk is asked instead.
  brew names its cache path for each package and missing dependency, the server
  gives each size in one request, and the files' growth is the progress. A size
  nobody gives leaves the total out. Installed packages are counted in the
  Cellar and the Caskroom.
- **Nothing is drawn while something asks for a password.** sudo turns the
  terminal's echo off while it asks, and that is what is looked for.
- **`install.sh` has its own copy, in ASCII,** since it runs before the clone
  exists. There a command's output is kept back, and shown if it fails.
- **A step that owns the terminal has none:** the sign-ins, `colima start`,
  `xcodes install` and Homebrew's uninstaller.

The line is a frame: a whole line tagged with an escape sequence that draws
nothing, moved over by the next with a cursor-up. Whole lines keep their place in
the transcript's line-buffered stream, and the transcript's `sed` drops any line
carrying the tag, so the log holds the `installed` line and never the frames.
A frame is fitted to the width, since a wrapped one leaves a row the cursor-up
cannot reach: the speed goes first, then the amount, then the time.
Without a terminal, with `TERM=dumb`, or with `DOT_PROGRESS=0`, there are no
frames, and a slow step is silent between its `→` line and its result.

In `dot doctor` a module that reports nothing wrong collapses to one line naming
the checks that passed; names that do not fit are counted, as `+2`, rather than
cut. One that does expands, showing only what needs
attention, and the run ends by repeating those findings rather than telling you
to scroll:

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

A question the wizard needs answered — `Write this config? [Y/n]` — is a line
of output followed by a bare `read`, never a `read -p` prompt: the transcript
is a line-buffered `sed`, and a prompt with no trailing newline sits in its
buffer until the answer supplies one.

The warning count in the result is the count of the lines under it: a hook is a
separate process, so its findings reach the driver as records rather than as an
exit status, and three problems in one hook are counted as three. `dot doctor
--verbose` prints every check, passed ones included. `dot doctor --fetch` runs
`git fetch` first, announced, and warns instead of dying when the remote cannot
be reached; without it the repo check compares against the last fetch and
writes nothing. `NO_COLOR` turns colour
off; a locale that is not UTF-8, or `DOT_ASCII=1`, falls back to ASCII markers
of the same width. `dot --help` lists all of these, with the enabled modules.
One more is left out of it: `DOT_COLOR=1` or `DOT_COLOR=0` forces colour on or
off, over both `NO_COLOR` and the check for a terminal. Without it, colour is
on only when stdout is a terminal, `TERM` is not `dumb` and `NO_COLOR` is
unset. The width is the terminal's own, or 80 when stdout is not one.
`DOT_COLUMNS` overrides it with a decimal width. Both are clamped to 40..100; a
heading too long for it shortens its note, then its title.

## Records

A hook is a separate process, so its exit status is all a driver would
otherwise see, and one number cannot say which three things went wrong. With
`DOT_UI_RECORDS` set, the printers in `lib/ui.sh` emit a record instead of a
rendered line: severity, label and message behind a marker. The driver captures
a module's whole stream, and `ui_group` renders it as a single green line when
every record is `ok`, or expanded to the findings when not. A line *without*
the marker is another program's output; it is shown, never hidden, and it keeps
the group from collapsing over it.

Reconciling the tallies happens in the renderer, `ui_group` or `ui_live_group`,
because only it sees both halves.
A hook's `fail` and `warn` run in another process and never touch the driver's
counters, while `fold_status` can add only one failure for a non-zero exit. So
`fold_status` brackets the child with `foldopen`/`foldshut` records, and
`ui_group` adds every finding inside that scope and takes the roll-up back
**when that same child named the problem** — never because something else in
the group failed, which would eat the only line naming a hook that died before
it could print. `ui_live_group` runs in the background, so it writes what its
folds change to a settle file, and `__apply_group` adds that to the driver's
tallies with `ui_settle` once the renderer has been waited for.

A record is recognised wherever it starts on a line: a hook whose last
`printf` had no newline would otherwise glue the `foldshut` record to its
text, and the group would show green over a failure. `__ui_lines` splits such a
line before a record and keeps a last line that has no newline.

The verdict counts what went wrong during the whole run, and lists what the
checks found at the end. When the two differ, a line under the list says how
many came up earlier.

A check that was not made for a reason already reported is `unasked`: its
module is neither clean nor a finding, and the verdict counts it on a line of
its own. brew under an unaccepted Xcode licence is the one case.

The verdict's "in X of Y modules" is earned the same way: it is appended only
when the grouped findings account for every counted one. Orphan links, the
unmanaged-package report and everything `apply` and `remove` print sit outside
any group, so they never get blamed on a module.

The transcript sits on top of all of this. `bin/dot` points stdout at one
line-buffered `sed` that writes a colourless copy to the log and passes the
coloured line on to the terminal; `lib/dot.sh`'s EXIT trap restores the saved
file descriptors and waits for it, so even a `die` reaches the log whole.

## Templating

There isn't any, and that is a decision. Machine-local values go through the
tool's own include mechanism — `~/.config/git/config.local`, generated by
`modules/git/apply.sh`, and `~/.config/zsh/local.zsh`, sourced if present and
never tracked. If a generator ever needs a conditional, the conditional belongs
in the tool's own config language, not in bash.

## Reading the code

Start at the `case` at the bottom of `bin/dot`: each verb is one `cmd_*`
function there. Everything else is `lib/`, which `lib/dot.sh` sources whole,
so a hook sees the same functions the driver does. Words like record, group
and tally are in the [glossary](glossary.md).

| File | Owns | Open it for |
|---|---|---|
| `lib/dot.sh` | the bash 5 refusal, `DOT_ROOT` and its path guard, the `DOT_CONFIG`, `DOT_STATE`, `DOT_DRY_RUN` and `DOT_RUN_ID` defaults, the ERR trap and the EXIT trap | a crash line, an exit status, a transcript that lost its end |
| `lib/ui.sh` | every byte of output: colour, glyphs, columns, `say`/`ok`/`info`/`warn`/`fail`/`die`, records, `ui_live_group` (an apply group), `ui_group` (a check group, in doctor and at the end of apply), `ui_verdict` (the verdict at the end of every verb but `config`), `fold_status`, the tallies | how a line looks, why a group collapsed, a count that is off |
| `lib/config.sh` | `config.toml`: `cfg_get`/`cfg_list` through dasel, `cfg_parse_problems` with taplo first, `config_generate`, and the one-line splices `cfg_module_add`/`cfg_module_remove` | a config that does not parse, or a refused `add`/`remove` |
| `lib/fs.sh` | the link engine: `fs_pairs`, `fs_classify`, `fs_link`, `fs_check_tree`, `fs_unlink`, `fs_discard`, the backup tree, and the orphan scan `fs_repo_links`/`fs_orphans` | a link, a backup, an orphan |
| `lib/brew.sh` | Homebrew: `brew_bundle` and its live progress, the three-state `brew_missing`, `brew_check`, `brew_unmanaged` | a package line in apply or doctor |
| `lib/modules.sh` | finding and running modules: `modules_all`, `modules_enabled`, `modules_preflight`, `module_setting`, `module_run_hook`, `module_apply`, `module_doctor`, `module_remove` | the order inside a module, how a hook is started |
| `lib/wizard.sh` | the first-run picker, `wizard_run`: profile, modules in `fzf`, the identity from a GitHub username (`wizard_github`), a git key for Claude Code, review, then `config_generate`; `wizard_github_key` answers doctor too | `dot config --init` |

What `bin/dot` does per verb, in order:

- **`apply`**: options; `__pull` if asked, which re-execs the pulled
  `bin/dot`; the transcript; `core/Brewfile`; `wizard_run` if there is no
  config; `cfg_parse_problems`, `modules_require_known`, `modules_preflight`;
  the core group, then one group per enabled module through `module_apply`;
  `run_checks` unless it is a dry run; the `Done` or `Plan` section.
- **`add`**: `__module_arg`; `__module_gate` (config exists and parses, the
  name is a module, every listed module exists, the `enabled` array is
  editable, the module's hooks parse); the transcript; `core/Brewfile`;
  `cfg_module_add`, announced first; one `module_apply` group.
- **`remove`**: the same gate and transcript, then one group running
  `module_remove` and an `fs_unlink` for each of the module's links (only a
  link to the module's own file goes), then `cfg_module_remove` if the
  module was enabled and nothing failed.
- **`config`**: `wizard_run` with `--init`, otherwise `$EDITOR`.
- **`doctor`**: `__fetch` if asked, then `run_checks`: `__core_checks`, one
  `module_doctor` group per enabled module, `__orphan_report` and
  `__unmanaged_report`. Then the `Result` section from `ui_verdict`.

One call chain, from `dot apply` to a single link:

```
bin/dot              cmd_apply
bin/dot                __apply_group <name> ... module_apply <name>
                         a FIFO, ui_live_group reading it in the background,
                         DOT_UI_RECORDS=1, then the module in this shell
lib/modules.sh           module_apply       brew_bundle, then fs_link_tree, then apply.sh
lib/fs.sh                  fs_link_tree     one fs_link per line of fs_pairs;
                                            ok files <n> links if none changed
lib/fs.sh                    fs_link        fs_classify: ok, missing, broken,
                                            wrong-target, clobbered or in-repo
                               ok           count it, print nothing
                               otherwise    info link|relink|backup, then,
                                            unless DOT_DRY_RUN: mv to the backup
                                            tree or rm the old link, ln -s
lib/ui.sh            ui_live_group          renders the info record, counts it
                                            as a change in the run's tally file
lib/ui.sh            __ui_line              an info line between groups (add's
                                            enable, remove's config edit) is
                                            counted there too
bin/dot              __run_end              ui_changes adds up the tally file;
                                            fs_report names the backup folder
```
