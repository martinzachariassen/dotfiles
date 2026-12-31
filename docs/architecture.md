# Architecture

How a run is put together, and the rules the design turns on. You do not need
this page to use the repo. Words like module, drift and record are in the
[glossary](glossary.md).

In short: `dot apply` reads your config, and then for each module you picked it
installs packages, links config files and runs a small script. It ends by
looking at the Mac with the same checks as `dot doctor`. Nothing is written
down about what was done, so the answer always comes from the machine itself.

[Three phases](#three-phases) · [Order of operations](#order-of-operations) ·
[The link engine](#the-link-engine) ·
[Derive, never record](#derive-never-record) ·
[Packages nothing names](#looking-the-other-way-packages-nothing-names) ·
[Installed is not set up](#installed-is-not-set-up) ·
[Your files stay yours](#your-files-stay-yours) ·
[When the network goes away](#when-the-network-goes-away) ·
[Dry runs](#dry-runs) ·
[What a run prints and returns](#what-a-run-prints-and-returns) ·
[Records](#records) · [Templating](#templating) ·
[Reading the code](#reading-the-code)

## Three phases

Each phase installs the tools the next one needs.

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

- **Phase 0** shares no code with the rest: `curl` fetches `install.sh` and it
  runs before the clone exists, so a `source` from `lib/` would fail on every new
  Mac.
- **Phase 1** gives every machine `fzf` for the first-run picker and real TOML
  tools for `config.toml`. `core/Brewfile` holds only what the machinery runs or
  every machine needs.
- **Phase 2** always goes **Brewfile → links → `apply.sh`**, so `apply.sh` can
  count on its packages and config files being there.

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

Above the thick arrow, only the core packages are installed, and the wizard
writes a config if there is none. The rest only reads. `modules_preflight` is the last gate, so a
syntax error in one module's `apply.sh` cannot stop a run that is half done.

The checks at the end are `dot doctor`'s own code. They are safe there because
`tests/contract.bats` proves that no `doctor.sh` writes to `$HOME`.

## The link engine

Each file under a module's `home/` is **symlinked** into `$HOME` at the same
relative path. Edit `~/.config/git/config`, and you edit the file in the repo.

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

Three rules, and a bug in any of them loses files:

- **Directories are never symlinked, only traversed.** If `~/.config` were a link
  into the repo, one module would own the whole tree.
- **A real file in the way is moved, never overwritten,** to
  `~/.local/state/dotfiles/backups/<run>/`. A real directory is moved whole, and
  the report says "directory". If the backup path is already taken, the file
  stays where it is.
- **Nothing is written through a link into the checkout.** If `~/.config/git`
  itself links into the repo, as GNU Stow does it, every write there would change
  the repo's own file. `apply` refuses it as `inside the repo` and skips that
  module's `apply.sh`.

`dot doctor` uses the same classifier. It reports `not linked`, `wrong target`,
`real file`, `real directory`, `broken link` or `inside the repo`, and changes
nothing.

## Derive, never record

There is no state file. What is installed is worked out by looking, so it cannot
go stale, and uninstall is the same scan with no module enabled:

```mermaid
flowchart TD
  R["fs_repo_links — every symlink under $HOME pointing into the repo<br/>all modules, enabled or not"]
  R --> O["fs_orphans — minus the paths ENABLED modules claim"]
  O --> DOC["dot doctor: group by the module that ships them, report, never delete"]
  R --> UN["uninstall.sh: nothing is enabled,<br/>so every link is unclaimed by definition"]
```

The scan does not walk your whole home directory. It looks in every directory
on the path to a file some module ships, and one level past each, which finds the
link left behind when the repo stops shipping a directory.
`tests/orphans.bats` holds that boundary.

The two kinds of orphan need opposite advice. For a file the repo no longer
ships, `rm` finishes the job. For a module you switched off it does not: its
generated files and settings are still there. So the report groups orphans by
module and names `dot remove <module>`, or says that the module leaves nothing
else behind.

A module needs a `remove.sh` only for what this scan cannot see:
[the four kinds](modules.md#removesh).

## Looking the other way: packages nothing names

The other checks ask whether the repo reached the machine. This one asks what
the machine has that no `Brewfile` names, and that a rebuild would lose:

```
  → unmanaged      4 packages no Brewfile names
        Formula fd
        Formula goreleaser
        Formula poppler
        Cask curseforge
        add one to a module Brewfile and the next machine gets it too.
```

- **It is `brew leaves --installed-on-request` and `brew list --cask`,** minus
  every package named by any `Brewfile` in the repo, also those of modules you
  have not enabled.
- **It is information, never a warning.** Installing something by hand is not a
  fault, and a line that is always yellow says nothing.
- **Names are compared whole.** `brew "acme/tap/tool"` does not vouch for a core
  `tool`. Only `homebrew/core/` and `homebrew/cask/` are dropped.
- **One blind spot:** a formula that later becomes a dependency of another falls
  out of the list.

## Installed is not set up

A tool can be installed and still not work: `gh` signed in to nothing, an SSH
agent with no keys, Raycast never opened. You would find out hours later. So each
module checks its own tools:

| Where | Asks |
|---|---|
| `core` | the Command Line Tools are there, and the developer directory exists |
| `dev-cli` | `gh` and `gcloud` have credentials on disk |
| `claude-code` | Claude Code can sign in; with `git_key`, GitHub has Claude's key |
| `cloud-k8s` | `az` is signed in, `kubelogin` is Azure's, the GKE plugin is on `PATH`, and no kubeconfig uses a sign-in kubectl removed |
| `ssh` | the 1Password agent is live **and** holds a key |
| `apps` | the menu bar apps have been opened once; the Claude app has its settings, and Remote Control has been answered |
| `ios` | Xcode is selected and has its components, the simulators match it, and the VS Code extensions and `swift-lsp` are in |
| `vscode` | the extensions are in, and Settings Sync is off |
| `zsh` | the login shell is zsh, and `~/.config/op` is `700` |
| `macos-defaults` | the settings, FileVault, the firewall, updates, the default browser and file types |

When only you can fix it, the check declares a step beside its warning:
`todo ORDER KIND LABEL WHY COMMAND...`. The step is a record, so `doctor.sh`
still changes nothing. `dot doctor` lists the steps as *Left for you*.
`dot apply`, in a terminal, goes through them as *Finish setting up*, and runs the
checks again if you took one. The order is a number on each step, since modules
cannot depend on each other.

| Kind | Enter means | Does |
|---|---|---|
| `run` | yes | runs the commands, stopping at the first that fails |
| `ask` | no | the same |
| `wait` | yes | runs a command if there is one, then waits for Enter |
| `apply` | no | runs the commands, then applies the module again |

A command gets the terminal itself, past the transcript, so a one-time code never
reaches the log. Ctrl-C stops that step, not the run.

Four rules keep these checks from becoming noise:

- **The evidence is on disk, never the tool's own answer.** `gcloud auth list`
  creates its config directory, and a check must not write. A credential file can
  outlive the sign-in, so each check looks for what a sign-in writes, not for the
  file.
- **A check is silent when the tool is not installed.** `dot apply` never
  uninstalls, so to decline a tool, drop its row and its Brewfile line, then
  `brew uninstall` it. `contract.bats` holds each table against its Brewfile.
- **A question that could not be asked is a warning, never green.**
  `defaults read` fails the same way for a key that was never written and a
  domain it cannot read, so the domain is asked too.
- **What the repo cannot fix has an off switch.** That is a setting, such as
  `macos_auto_update`, `browser`, `auth_check` or `sync_check`, or uninstalling the tool.

## Your files stay yours

**`dot` never deletes a real file.** It removes only symlinks and files it can
prove it generated, and never the backups. The exceptions are in `uninstall.sh`:
it removes the checkout, and with `--purge`
[a fixed list of paths](uninstall.md#what---purge-adds).

- **Files you own are edited key by key.** `jq` merges into
  `~/.claude/settings.json`, and only values that still hold exactly what was
  written are taken back. A list of strings is a set: our rules join yours, and
  only ours leave. The Claude app's `claude_desktop_config.json` is treated the
  same way, but only while the app is closed, since it writes the file back from
  memory.
- **`config.toml` changes by one line.** `dot add` and `dot remove` edit only the
  `enabled` array under `[modules]`. The new copy must parse, and must list the
  module or no longer list it, before it replaces the file. A linked config is
  edited at its target.
- **They edit only the shape they wrote,** one `"name",` per line. For
  `enabled = ["git", "zsh"]` they refuse and ask you to edit it, rather than
  reformat your file.
- **Generated files carry a header.** `config.local` and `allowed_signers` sit
  where you may have a file of your own, so `apply.sh` looks for the header
  before it writes, and `remove.sh` before it deletes. A file without it is
  yours and is left alone.

## When the network goes away

Under Homebrew, curl has no limit for a stalled transfer, so it could hang for
good. `brew bundle` therefore runs with `core/data/curlrc`, which cuts off a
transfer after 30 seconds near zero. A network failure is waited out and tried
again, three tries in all. Everything else, such as a held lock, a bad checksum
or a 404, fails at once.

Only one `apply`, `add` or `remove` runs at a time. The lock is `lockf` on an open
`$HOME`, so there is no lock file to go stale. Every process a run starts inherits
it, and a package may leave a daemon behind, so the EXIT trap unlocks it instead of
only closing it. After a `brew` cut short it does not, since that brew may still
be working. Bash starts brew with Ctrl-C ignored, so the EXIT trap also stops brew
and every process below it.

## Dry runs

`--dry-run` is the real code path with every write turned off, so both print the
same words. Packages are the one exception: a dry run lists what
`brew bundle check` says is missing. `tests/contract.bats` compares `$HOME` before
and after a dry run of every `apply.sh` and `remove.sh`.

## What a run prints and returns

**Exit status** comes from counting failures: `0` when nothing failed, `1` when
something did. A *hook* that only warned returns `3`, but a warning never changes
the status of `dot` itself, so `dot doctor && …` survives an orphaned link.

**Transcripts.** `apply`, `add` and `remove` save theirs, without colour, as
`~/.local/state/dotfiles/logs/<run>-<verb>.log`. The last twenty are kept. A dry
run, `doctor` and `config` save none.

**Groups.** Each module is one group. When there is nothing to do it is one
line. These are the first ones on a Mac that already matches:

```
── Applying ────────────────────────────────────────────── core + 10 modules
  ✓ core           shim current                                         0.0s
  ✓ apps           10 packages · 2 apps opened once · app settings in…  0.3s
  ✓ claude-code    2 packages · 13 links · 1 Claude Code plugin insta…  0.3s
  ✓ cmux           2 packages · 2 links                                 0.2s
```

The first change, problem or line from another program opens the group, and from
then on it streams. This is `dot add cloud-k8s --dry-run`:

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

The last section adds up the `→` lines by kind. A real run calls it `Done` and
shows the time, then runs the checks and shows only the groups that failed.

In `dot doctor`, a healthy module is one line that names its checks, and names that
do not fit are counted, as `+2`. An `info` line from its `doctor.sh` is still shown. A module with a problem shows only what needs
attention, and `Result` repeats it at the end. The README has
[an example](../README.md#what-it-looks-like). `--verbose` prints every check.
`--fetch` runs `git fetch` first; without it, the repo is compared with the last
fetch.

`brew bundle` hides each install's own output and names a whole batch before it
installs any of it. So a package gets its `installed` line only once brew has
exited, and after a failure only if `brew bundle check` finds it.

Colour, width and ASCII output are yours to set:
[Output](configuration.md#output).

### The progress line

Every step that takes time is one line, redrawn in place, with the same parts in
the same order:

```
      ⠧ downloading  slack (1/3)  ━━━━━╸━━━━━━━━━━━━━━   28%  43/153 MB  35 MB/s  ~4s
      ⠹ installing   3 packages  ━━━━━━╸━━━━━━━━━━━━━   33%  1/3  0:01
      ⠴ installing   Xcode's components  ━━━━━━━━━━━━━━━━━━━━  0:00
```

With no percentage to show, the bar moves back and forth.

- **Whoever does the work only says so.** `ui_busy VERB WHAT` starts a step, and
  `ui_at GOT TOTAL UNIT [WHAT]` says how far it is, in bytes, a count or percent.
  Any `ok`, `info` or other result ends it.
- **One place draws,** in `lib/ui.sh`: the group's renderer, or `ui_watch` outside
  a group. `ui_quote PARSER` reads another program's output, and turns the lines it
  knows into `ui_at`.
- **Homebrew says nothing while it downloads,** so the growth of its cache files is
  the progress, against the sizes the server gives.
- **Nothing is drawn while something asks for a password,** which is seen from the
  terminal's echo being off.
- **`install.sh` has its own copy, in ASCII.** It keeps a command's output back and
  shows it if the command fails.
- **A step that owns the terminal has no line:** the sign-ins, `colima start`,
  `xcodes install` and Homebrew's uninstaller.

Each frame is a whole line with an invisible tag, and the next one moves the cursor
up over it. The transcript's `sed` drops tagged lines, so no frame reaches the log.
A frame must fit the width, since the cursor cannot get back over a wrapped one:
the speed is dropped first, then the amount, then the time. Without a terminal there
are no frames, and a slow step is silent until its result.

The transcript is also why a question is a line of output followed by a bare
`read`, never `read -p`: `sed` works line by line, and would hold the prompt back.

## Records

A hook is a separate process, and one exit status cannot say which three things
went wrong. So with `DOT_UI_RECORDS` set, the printers in `lib/ui.sh` write a
record, with severity, label and message behind a marker, instead of a finished
line. The driver renders the module's records as one green line or as the list of
findings. A line without the marker is another program's output. It is always
shown, and it keeps the group open.

- **Counting happens in the renderer,** `ui_group` or `ui_live_group`, which alone
  sees both the findings and the exit status. `fold_status` brackets each hook with
  `foldopen` and `foldshut`. The findings inside are counted, and the failure added
  for the exit status is taken back only when **that same hook** named the problem.
  Otherwise a hook that died before it could print would vanish.
- **`ui_live_group` runs in the background,** so it leaves its corrections in a
  settle file, which `ui_settle` adds to the driver's tallies afterwards.
- **A record counts wherever it starts on a line.** A hook whose last `printf` had
  no newline would otherwise swallow the `foldshut`, and the group would be green
  over a failure.
- **The verdict counts the whole run,** and lists what the checks found at the end.
  When the two differ, a line says how many came up earlier. "In X of Y modules" is
  added only when the groups account for every finding.
- **A check not made, for a reason already reported, is `unasked`:** neither clean
  nor a finding. The Xcode licence is the one case.

The transcript is one line-buffered `sed` that writes a copy without colour and
passes the line on. The EXIT trap in `lib/dot.sh` waits for it, so even a `die`
reaches the log whole.

## Templating

There is none. Values that belong to one machine go through the tool's own include:
`~/.config/git/config.local`, which `modules/git/apply.sh` generates, and
`~/.config/zsh/local.zsh`, which is yours
([why](design.md#why-no-templating)).

## Reading the code

Start at the `case` at the bottom of `bin/dot`: each verb is one `cmd_*` function
there. The rest is `lib/`, which `lib/dot.sh` sources whole, so a hook sees the same
functions as the driver.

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
