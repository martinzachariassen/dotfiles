# claude-code

Repo: [dotfiles](../../README.md) · The module contract:
[docs/modules.md](../../docs/modules.md)

Claude Code in the terminal, with a status line, a guard against dangerous git
commands, five skills and a set of chosen settings.

**Installs** 2 tools · **Links** 13 files · **By hand** sign in to Claude ·
**Taste** much of it mine

> **In a fork, replace [`CLAUDE.md`](home/.claude/CLAUDE.md) first.** It holds
> the owner's personal working rules, down to the language Claude answers in,
> and every session on the Mac reads it.

## What you get

| Piece | What it does |
| --- | --- |
| Skill `ci-fix` | gets a failed CI run green by fixing the cause, not the check |
| Skill `review-fix` | works through a pull request's review comments: change, answer or push back |
| Skill `tidy` | after a merge: back to the default branch, merged branches deleted |
| Skill `release` | turns the commits since the last tag into a version, changelog and GitHub release |
| Skill `readme` | writes a README for a private, public or work audience |
| Agent `check-runner` | runs a project's tests and linters on a small model, and reports only what failed |
| [Git guard](#what-the-git-guard-stops) | refuses force-pushes, pushes to `main` and other git commands that lose work |
| [Status line](#the-status-line) | model, folder, git state, context and quota, on two lines |
| Theme | Catppuccin Latte in the terminal, and [a matching one](#catppuccin-in-the-desktop-app) in the desktop app |
| [Plugin](#plugins) | Context7, which looks up current library documentation |

The skills ask for your approval before anything leaves the machine.

These settings go into `~/.claude/settings.json`. The full list is
[`data/settings.json`](data/settings.json).

| Setting | Value | For you |
| --- | --- | --- |
| `permissions.defaultMode` | `auto` | a second model reviews most actions, instead of you approving each one |
| `permissions.ask` | install commands | Claude [asks before it installs](#installs-ask-first) anything, in auto mode too |
| `permissions.deny` | `~/.npmrc` | Claude may not read the file that holds your npm token |
| `permissions.disableBypassPermissionsMode` | `disable` | `--dangerously-skip-permissions` does nothing |
| `cleanupPeriodDays` | `7` | **terminal conversations unused for a week are deleted**, without a message; Claude Code's own default is 30 |
| `remoteControlAtStartup` | `true` | every interactive session can be followed and steered from your phone or claude.ai, by anyone signed in to your account |
| `inputNeededNotifEnabled`, `agentPushNotifEnabled` | `false` | no push notifications to your phone |
| `outputStyle` | `Concise` | short answers, result first |
| `spinnerTipsEnabled` | `false` | no tips while Claude works |

No model is set, so you get Claude Code's default until you pick one with
`/model`. To change a value for good, edit `data/settings.json`: `dot apply`
undoes a change made only in `~/.claude/settings.json`.

## Set up

1. `dot add claude-code`. A `~/.claude/CLAUDE.md` of your own is
   [moved to the backups](../../docs/how-to.md#get-back-a-file-that-apply-moved-to-backups).
2. Sign in with `claude auth login`.
3. Run `/mcp` inside `claude` and sign in to Context7. It needs no API key.
4. Optional: let Claude
   [commit while the screen is locked](../../docs/how-to.md#let-claude-code-commit-with-the-screen-locked).

## Settings

```toml
[settings.claude-code]
auth_check = true
git_key = false
```

| Key | Default | Notes |
| --- | --- | --- |
| `auth_check` | `true` | whether doctor checks that you are signed in; anything but `true` turns the check off, silently |
| `git_key` | `false` | `true` makes Claude Code sign and push with `~/.ssh/claude_github`; anything else leaves it to your own git setup |

## Files

Everything in `home/.claude/` is linked into `~/.claude/`: `CLAUDE.md`,
`statusline.sh`, `agents/`, `hooks/`, `skills/` and `themes/`.

| Written by `apply.sh` | What |
| --- | --- |
| `~/.claude/settings.json` | your file, with this module's keys [merged in](#merging-into-a-file-you-own) |
| `~/.config/git/config.claude` | a copy of `data/gitconfig`, only with [a git key](#a-git-key-of-its-own) |

| `data/` file | Read by | Holds |
| --- | --- | --- |
| `settings.json` | all three hooks | the keys to merge in |
| `retired.json` | all three hooks | an old hook entry that apply and remove take out |
| `claude-plugins` | all three hooks | one plugin id per line |
| `gitconfig` | `apply.sh`, `doctor.sh` | the git config for Claude's own key |
| `catppuccin/` | Claude Code itself | the desktop app's theme |

## What doctor checks

- **`jq` is installed.** The status line, the git guard and the hooks need it.
- **Every managed setting is in place** in `~/.claude/settings.json`. Rules you
  add to the permission lists are never a fault.
- **The retired hook is gone.**
- **Claude's git key works**, with `git_key = true`: it opens without a
  passphrase, `config.claude` is right, and GitHub has the key for both pushing
  and signing. GitHub is only asked when `[user] email` is a noreply address.
  Without an answer the line says not checked, never green.
- **Claude Code can sign in**, unless `auth_check = false`.
- **Every plugin is installed** for your user. Without the `claude` CLI a
  missing one is not checked.

## Removing it

`dot remove claude-code` takes the links away, and the settings that still hold
what apply wrote. `config.claude` goes too. These stay:

- **The plugins.** The run prints the `claude plugin uninstall` command for each.
- **The key `~/.ssh/claude_github`.** Delete it yourself, and both its entries on
  GitHub.
- **The packages**, and a `settings.json` that is not a JSON object.

[`uninstall.sh --purge`](../../docs/uninstall.md#what---purge-adds) also deletes
the key and all of `~/.claude`, conversations included.

## Details

### What the git guard stops

`git-guard.sh` runs before every shell command Claude starts. It refuses:

- a force-push: `--force`, `-f`, `--mirror` or a `+` refspec.
  `--force-with-lease` passes;
- any push to `main` or `master`, `--all` included. Pushing tags passes;
- `--no-verify` on a push or commit, and `core.hooksPath` set with
  `git -c` or `--config-env`;
- `reset --hard`, and `clean -f` unless it is a dry run.

**It binds Claude, not you.** You can still run a refused command yourself.
Without `jq` it cannot read the command, so it refuses every push, commit, reset
and clean.

It splits a command the way the shell does. Quotes, wrappers such as `sudo` and
`env`, `bash -c`, `eval`, `$(...)` and shortened options do not hide a git
command, while a commit message that mentions `--force` is only text.
`tests/claude-code-git-guard.bats` holds both sides.

### Installs ask first

`permissions.ask` names the common install commands, such as `npm install`,
`npx`, `pip install`, `uvx`, `brew install`, `cargo install` and
`claude mcp add`. Claude stops and asks before each one.

**These rules are not a sandbox**
([why](../../docs/design.md#why-do-installs-ask-instead-of-being-denied)). A rule
matches the command as written, so `npm -g install` or a full path to `brew`
gets past it. The `~/.npmrc` rule covers Claude's `Read` tool and commands such
as `cat`, but not a script that opens the file itself.

### Merging into a file you own

Claude Code writes to `~/.claude/settings.json` itself, so the file is not linked.
`jq` merges the module's keys in, and every other key is left alone.

- **A list of strings is a set.** In `permissions.ask` and `permissions.deny`,
  apply adds the missing rules beside yours, and remove takes out only ours. A
  rule of yours identical to one of ours goes with them.
- **Any other list is one value**, replaced whole. See [Gotchas](#gotchas).
- **Only keys nothing else writes are managed.** `/model` and the effort picker
  write to this file, so neither is set here.
- **Remove takes back only what is still ours.** A value you changed stays. It
  acts only while `~/.claude/statusline.sh` links to this module, which proves
  the module ran here.

The hooks work out two values themselves, so editing them in the data file does
nothing: the path in `statusLine.command`, and `env.CLAUDE_CODE_PLUGIN_DIRS`.

All three hooks read the same data file, so a key added there is applied,
checked and removed with no second list. `tests/contract.bats` keeps them alike.

### Plugins

`apply.sh` runs `claude plugin install <id> --scope user` for each id in
`data/claude-plugins` that is not installed for your user. Listing one under
`enabledPlugins` would only declare it, not install it. A plugin you turn off
with `/plugin` stays off; one you uninstall comes back. The official marketplace
is added by the install itself.

### A git key of its own

1Password cannot approve anything while the screen is locked, so a session left
alone stops at its first commit. With `git_key = true` and a key at
`~/.ssh/claude_github`, Claude Code uses that key instead.

- **Apply never makes a key.** The wizard offers to on a new Mac; otherwise
  [make it yourself](../../docs/how-to.md#let-claude-code-commit-with-the-screen-locked).
  Give each Mac its own, so one can be revoked alone.
- **It has no passphrase**, since nobody is there to type one. A key with one is
  not used, and both apply and doctor say so.
- **Your terminal is unchanged.** Only a Claude session reads `config.claude`,
  through `GIT_CONFIG_*` in its environment, where it overrides your git config
  and the repo's. Nothing protects the key itself: any program running as you can
  read it.
- **GitHub always goes over SSH** in a session, also for an `https://` remote.
  `gh` still uses its own login.
- **A new host is trusted on first contact**, since a session cannot ask. A host
  key that changed is still refused.
- **It is the only key git offers**, so a remote on another host needs it too.

A `config.claude` without the generated line is yours: it is neither overwritten
nor removed, and `git_key` does nothing until you move it. Doctor says so. The [`git`](../git/README.md#verifying-is-a-second-setting) module
lets Claude's commits verify locally.

### A locked screen

The [`apps`](../apps/README.md#the-claude-app) module has the Claude app keep the
Mac awake. The screen still locks, and work goes on behind it, except:

- **1Password cannot ask you.** A signature, SSH connection or `op` call that
  needs your approval fails until you unlock, even with 1Password's own "lock
  when the device locks" off. [A git key](#a-git-key-of-its-own) solves it for
  git.
- **Some files cannot be written.** macOS refuses files with complete data
  protection, so tests that write them fail.
- **Apps cannot be clicked.**

For a long run that needs any of these, leave the screen unlocked and the lid
open, somewhere you trust.

### The one thing no key can settle

Every setting can be right while `claude` still asks you to log in. The login is
an item in the macOS keychain, not a file, so doctor looks for that item. It
never reads the secret, which would open a dialog.

Any of these also counts as signed in, since Claude Code prefers them:

| Variable | Means |
| --- | --- |
| `ANTHROPIC_API_KEY` | an API key instead of an account |
| `ANTHROPIC_AUTH_TOKEN` | a token, usually for a gateway |
| `CLAUDE_CODE_USE_BEDROCK` | AWS holds the credentials |
| `CLAUDE_CODE_USE_VERTEX` | Google Cloud holds them |

If Anthropic renames the keychain item, set `DOT_CLAUDE_KEYCHAIN` to the new
name. If you sign in some other way, set `auth_check = false`.

### The status line

| Line | Shows |
| --- | --- |
| 1 | model and effort, fast mode, worktree, agent, folder, session name, git, lines changed, pull request |
| 2 | context bar, tokens, 5-hour and 7-day quota, prompt cache |

A part with nothing to say is left out.

- **Git** shows the branch, or `@<sha>` when detached, and an unfinished
  operation such as `REBASE 2/5`.
- **Quota** compares use with time passed: `▲6` is six points ahead of an even
  pace, `▼45` far behind it. Near the pace there is no mark.
- **Prompt cache** shows the time left (`29m`) or `cold`. It redraws every 60
  seconds.

When you edit the script, keep two things. Icons are written as `\u` escapes,
because editors drop the real glyphs silently. Numbers are checked in `jq` first,
because bash arithmetic would run a string such as `x[$(cmd)]` as code.

### Catppuccin in the desktop app

`data/catppuccin/` is a small Claude Code plugin that colours the app's Code tab:
Latte in light mode, Frappe in dark.

- **It is not linked.** Claude Code refuses a plugin whose code is a link out of
  its folder, so `env.CLAUDE_CODE_PLUGIN_DIRS` points at the checkout. A value of
  your own there is overwritten.
- **Every dark surface has the same colour**, because the app refuses the whole
  theme when its menus are much lighter than the base.
- **Never edit `hooks/make-colors.js`.** It is a copy from Claude Code's
  `plugin-authoring` skill. If the colours go wrong after an update, copy it
  again.

### Gotchas

- **Do not put your own hook in `hooks.PreToolUse` in `~/.claude/settings.json`.**
  This module owns that whole list: doctor reports the change, the next apply
  overwrites it, and remove leaves a changed list behind. Use a project's
  `.claude/settings.json`.
- **A `SessionStart` hook this repo no longer ships** is taken out by apply. One
  you edited stays, and doctor names it.
- **When you edit the hooks:** `remove.sh` must check for `jq` before using it,
  since `uninstall.sh` runs it on Macs without this module. The file mode is
  copied before `mv`, or `settings.json` turns private.
