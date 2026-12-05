# Documentation plan

A working guide for improving this repo's README and `docs/`. Tick boxes as
work lands; delete this file when the last phase is done.

The reader is **me, months from now**, on a Mac that needs attention. That
reader needs four answers, in roughly this order:

1. What is this, and is it still the right tool? (*why*)
2. How do I get a machine right? (*runbook*)
3. How do I change one thing? (*recipes*)
4. Something is red. What does it mean? (*troubleshooting*)

## Where the docs stand

The *explanation* is strong. `docs/architecture.md`, `modules.md` and the
module READMEs already say why almost every rule exists, and `contract.bats`
keeps four doc claims honest. What is missing is the material for someone who
wants to *do* something:

| Diataxis type | What it is for | Today |
|---|---|---|
| Tutorial / runbook | getting a fresh machine right | Quick start, three steps; the manual steps after it are scattered across `architecture.md#installed-is-not-set-up` and the module READMEs |
| How-to | changing one thing | almost none; "Writing one" in `modules.md` is the nearest |
| Reference | looking a fact up | `configuration.md`, the command list, the module READMEs |
| Explanation | why it is built this way | `architecture.md`, `modules.md`, `development.md`, `uninstall.md`, plus the rules in `CLAUDE.md` |

Other gaps:

- **The "why not X" question has no answer.** Nothing says why this is bash
  rather than chezmoi, Stow, Nix/home-manager or Ansible. That is the first
  thing I will ask when it feels like a lot of bash.
- **The rationale lives in long prose.** It is good, but it is hard to find
  "why is there no state file?" quickly. The rules in `CLAUDE.md` are terse,
  and the reasons behind them are spread over five pages.
- **No troubleshooting keyed by the message you see.** `dot doctor` prints
  precise lines, and nothing maps them to a fix beyond the `-- run: ...` hints.
- **No glossary.** Words like orphan, claim, unmanaged, package set, record,
  group, tally, shim and phase carry exact meanings, and they are only defined
  in passing.
- **No code tour.** `lib/` is seven files and about 1,800 lines, and nothing
  says which file to open for which question.
- **The module READMEs have no shared shape.** They run from 30 to 305 lines
  and use different sections, so it is hard to see quickly what a module
  manages, what doctor checks and how to undo it.

## What similar repos do well

Taken from the research (sources at the bottom):

- **A design FAQ, separate from the how.** chezmoi's "Design" FAQ asks "Why
  doesn't chezmoi use symlinks like GNU Stow?" and answers in a few
  paragraphs. dotbot opens with a "Rationale". dustinlyons/nixos-config keeps
  "Why Nix Flakes" in an appendix. Some dotfiles repos keep ADRs in
  `docs/adr/`.
- **How-to titles that name the task.** chezmoi's "Daily operations" has
  headings like "Pull the latest changes from your repo and apply them".
- **A new-machine checklist that includes the manual steps.** driesvints
  lists "Backup your data" before wiping, then numbered setup steps including
  the SSH key and 1Password agent. minamarkham opens an issue per new machine
  from a `checklist.md`.
- **Troubleshooting that quotes the exact error.** nixos-config uses callouts
  holding the literal error text; chezmoi has a Troubleshooting FAQ.
- **Reference shaped like the thing itself.** chezmoi has "Application order"
  and "Special files". holman's README has one bullet per special filename.
  dotbot documents each directive in the same Format / Example / Options
  shape.
- **Diataxis's own advice:** don't restructure everything at once. Make one
  improvement, publish it, repeat. This plan follows that, phase by phase.

## Target structure

```
README.md                  front door: what, why, quick start, map of the docs
docs/
  new-mac.md          NEW  runbook: before wiping, install, manual steps, verify
  how-to.md           NEW  recipes, one heading per task, verb first
  troubleshooting.md  NEW  keyed by the exact line dot prints
  design.md           NEW  "why" as questions and short answers, plus "considered and rejected"
  glossary.md         NEW  the repo's words, one line each, linked
  architecture.md          explanation (exists), plus a "Reading the code" tour
  configuration.md         reference (exists)
  modules.md               reference + explanation (exists)
  development.md           working on the repo itself (exists)
  uninstall.md             (exists)
modules/<name>/README.md   one shared template
```

The README's Documentation table gets grouped by what you want to do:
**Set up a Mac** / **Change something** / **Fix something** / **Understand
it** / **Work on the repo**.

## Phases

Each phase is one PR, `docs(...)` in Conventional Commits, and runs
`make check`.

### Phase 1: Design FAQ (`docs/design.md`)

Highest value for future me, and mostly a matter of collecting what is
already written. Each answer is 2-6 sentences and links to the long version
rather than repeating it.

- [x] Why my own bash instead of chezmoi, Stow, yadm, dotbot, Nix/home-manager
      or Ansible? (what each would cost; what would make me switch)
- [x] Why bash at all, and why bash 5 specifically?
- [x] Why symlinks rather than copies, and why only leaf files?
- [x] Why is there no state file?
- [x] Why no templating?
- [x] Why exactly five verbs, and why is uninstall a script rather than a verb?
- [x] Why do modules run alphabetically and never depend on each other?
- [x] Why is `config.toml` generated once and then edited one line at a time?
- [x] Why does `doctor` never write, even through the tool it asks?
- [x] Why does every check this repo cannot fix get an off switch?
- [x] Why does `apply` never upgrade packages?
- [x] Why does `install.sh` share no code with the rest?
- [x] Why is `CLAUDE.md` the rulebook?
- [x] A short "Considered and rejected" list: one line per idea that came up
      and was dropped, with the reason. Seed it from `git log`.
- [x] A convention for later decisions: a new decision lands as a dated
      entry, in the same PR as the change.

### Phase 2: New-Mac runbook (`docs/new-mac.md`)

- [x] **Before wiping the old Mac:** `dot doctor` (the unmanaged list is what
      the next machine would not get), `git status` in the checkout, anything
      in `~/.config/zsh/local.zsh`, the backup tree.
- [x] **Install:** link to the README quick start rather than copying it.
- [x] **The manual steps, in order:** 1Password sign-in and SSH agent, the
      second `dot apply` that turns on commit signing, `gh auth login`,
      `gcloud auth login`, Claude Code login, opening the menu bar apps once,
      Xcode for `ios`. Generate the list from the "Installed is not set up"
      table so the two cannot drift, or link to it.
- [x] **Verify:** `dot doctor` ends on *Everything looks right*.
- [x] **Hand test** for steps 1-2 of `install.sh`, which CI cannot cover (see
      `development.md`).
- [ ] Date the page ("last walked through on a real Mac: ...").
      Note: the line is there, saying "not yet"; the date waits for a real walk-through.

### Phase 3: How-to recipes (`docs/how-to.md`)

One heading per task, verb first. Each is the commands, the file to touch, and
how to check it worked, and links to the explanation instead of repeating it.

- [x] Update this machine after months away
- [x] See what a change would do before making it
- [x] Upgrade packages (`brew upgrade`, and why `apply` doesn't)
- [x] Add a package to an existing module
- [x] Keep a package I installed by hand (from the unmanaged list)
- [x] Add a config file to an existing module
- [x] Add a new module (tool module or package set), with a minimal skeleton
- [x] Add a module setting (code, README, `configuration.md`, test)
- [x] Add a macOS default / a file handler (`data/*.tsv`)
- [x] Add an API key (`op://` reference, 1Password item first)
- [x] Turn a module on or off on one machine
- [x] Get back a file that `apply` moved to backups
- [x] Keep a machine-local override (`config.local`, `local.zsh`)
- [x] Make a change to the repo: branch, `make check`, PR, release

### Phase 4: Troubleshooting (`docs/troubleshooting.md`)

- [x] Collect every `fail` and `warn` message from `lib/`, `core/` and the
      modules' hooks (grep), and group them by module.
- [x] One entry per message: the exact line as `dot` prints it, what it
      means, the fix. Use real output, as `CLAUDE.md` requires.
- [x] General entries: the one-line crash report and `bash -x`, transcripts
      in `~/.local/state/dotfiles/logs/`, `--pull` refusing a dirty tree,
      `config.toml` that doesn't parse, the hand-formatted `enabled` array,
      exit statuses 0/1/3.
- [ ] Decide whether a test should check that each message in the code
      appears in the doc. That would follow the `contract.bats` habit, but
      it may be too rigid; decide once the page exists.
      Recommendation: no full test. Most messages carry a variable part
      (`<name>`, a path, a count), so a test would need a placeholder
      grammar, and the page would bend to fit it. A narrower one would pay:
      every `fail`/`warn` label in a hook appears in the page, which catches
      a new check without pinning its wording. Left for the owner to decide.

### Phase 5: Glossary and code tour

- [x] `docs/glossary.md`: phase, module, tool module, package set, hook,
      claim, orphan, unmanaged, drift, record, group, tally, shim, transcript,
      backup tree, dry run, `DOT_*` variables. One or two lines each, linking
      to where the term is explained.
- [x] "Reading the code" in `architecture.md`: one line per `lib/` file
      saying what it owns, what `bin/dot` does per verb, and one call chain
      traced from `dot apply` to a single `fs_link`.

### Phase 6: Module README template

- [ ] Fixed sections: **What it manages** / **Files** (`home/` paths →
      `$HOME`) / **Settings** (key, default, bad value) / **What doctor
      checks** / **Removing it** / **Gotchas**. Sections that don't apply are
      left out.
      Note: done with one addition, an optional **Using it** after Settings,
      for workflows that fit none of the six (`ios`, `zsh`, `containers`, `dotfiles-dev`).
- [x] Apply it to all 12 READMEs. Start with the short ones (`work-apps`,
      `ssh`, `cmux`) to test the template.
- [x] Put the template in `modules.md#writing-one`.

### Phase 7: README as front door

- [x] A short "Why this exists" (3-4 sentences) linking to `design.md`.
- [x] A "Coming back to this after a while?" callout: `dot apply --pull`,
      `dot doctor`, then `how-to.md`.
- [x] Regroup the Documentation table by task (see Target structure).
- [x] Keep the README public-facing; don't let it grow into the docs.

### Phase 8: Keep it true

- [x] Add the new pages to the "A change lands with its doc" table in
      `CLAUDE.md` (for example: a new `fail`/`warn` message → troubleshooting;
      a new decision → `design.md`).
- [x] A bats test that every relative Markdown link and `#anchor` in
      `README.md`, `docs/` and `modules/*/README.md` resolves. Pure bash,
      no new tool.
- [x] Re-generate the sample output blocks from a real run
      (`DOT_COLUMNS=76 dot doctor`) when a phase touches them.
      Nothing to do: no sample-output block changed since `129d9a7`.

## Open questions

1. **Design FAQ in one page, or an ADR folder?** I recommend one page of
   questions. The decisions are already made and explained, and the
   Status/Context/Consequences ADR ceremony mostly helps teams. A dated entry
   per new decision gives most of the benefit.
2. **One `how-to.md`, or one file per recipe?** One page until it passes
   about 15 recipes.
3. **A test that troubleshooting covers every message?** Decide after
   phase 4.
4. **Language:** English, as `CLAUDE.md` says for docs.

## Sources

- chezmoi: <https://www.chezmoi.io/>, the design FAQ
  <https://www.chezmoi.io/user-guide/frequently-asked-questions/design/>, and
  daily operations <https://www.chezmoi.io/user-guide/daily-operations/>
- Diataxis: <https://diataxis.fr/start-here/>
- holman/dotfiles: <https://github.com/holman/dotfiles>
- thoughtbot/dotfiles: <https://github.com/thoughtbot/dotfiles>
- dotbot: <https://github.com/anishathalye/dotbot>
- dustinlyons/nixos-config: <https://github.com/dustinlyons/nixos-config>
- ADRs in dotfiles: <https://github.com/suddenlyGiovanni/dotfiles/tree/main/docs/adr>
- driesvints/dotfiles: <https://github.com/driesvints/dotfiles>
- minamarkham/workspace: <https://github.com/minamarkham/workspace>
- yadm: <https://yadm.io/docs/overview>
