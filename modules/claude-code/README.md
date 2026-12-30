# claude-code

Repo: [dotfiles](../../README.md) · The module contract:
[docs/modules.md](../../docs/modules.md)

The Claude Code CLI, the status line it renders, and a handful of settings
merged into a file you own.

Most of this module is ordinary: `home/.claude/` holds `statusline.sh`, a theme
and skills, and they are symlinked like any other config. The interesting part
is `~/.claude/settings.json`, which is **not** linked — Claude Code writes to it
itself.

## What it manages

The `claude-code@latest` cask and `jq`, which the status line and all three
hooks need. `apply.sh` merges the keys in `data/settings.json` into
`~/.claude/settings.json`, and installs the plugins in `data/claude-plugins`.

### Plugins

`data/claude-plugins` lists one plugin id per line, today only
`context7@claude-plugins-official`: the Context7 MCP server, which fetches
current library documentation, and the skill that tells Claude when to use it.
`apply.sh` runs `claude plugin install <id> --scope user` for each one
`~/.claude/plugins/installed_plugins.json` does not list at user scope.
Writing `enabledPlugins` into `settings.json` would not do: that only declares
a plugin, it never installs one. Disabling a plugin with `/plugin` is left
alone; only an uninstalled one is put back.

The official marketplace needs no step of its own: `claude plugin install`
registers it when it is missing. The plugin's server then shows as `plugin:context7:context7 ... Needs
authentication` in `claude mcp list`: sign in once through `/mcp` inside
`claude`. No key is involved, so nothing goes into `op/env`. The `ios`
module keeps its own list in the same shape for `swift-lsp`, and
`tests/contract.bats` pins that both modules read their lists the same way.

### Merging into a file you own

```mermaid
flowchart LR
  D["data/settings.json<br/>the keys this module manages"] --> J["jq merge<br/>recursive; string lists joined"]
  U["~/.claude/settings.json<br/>yours"] --> J
  J --> R["~/.claude/settings.json<br/>your keys + ours"]
```

A recursive merge, so every key this module does not name survives — including
`.permissions.allow`, where an "Always allow" click lands.

**A list of strings is a set.** `.permissions.ask` and `.permissions.deny` are
lists you add to as well, so apply adds the rules it is missing beside yours,
doctor asks only that every one of ours is there, and remove takes out ours
and leaves yours. A rule you wrote that is identical to one of ours goes with
them: without a state file the two cannot be told apart. Any other list, such
as `hooks.PreToolUse`, is one value and is replaced whole, so a changed hook is
not added twice. The cost: a hook of your own in `hooks.PreToolUse` is
overwritten by the next apply, and one added after it keeps the list from
matching, so remove leaves the whole list in place.

Two rules keep that honest:

- **Manage only keys nothing else writes.** `/model` and the effort picker write
  back into this file; managing those would fight you on every apply. No model
  is set at all — not `.model`, not `env.ANTHROPIC_MODEL` — so Claude Code's
  own current default applies until `/model` says otherwise, and no pinned
  version goes stale on the next release.
- **Take back only what is still ours.** `remove.sh` walks the managed *leaves*
  — `.permissions.defaultMode` is ours, `.permissions` as a whole is not —
  deletes each one still holding exactly what apply wrote, takes our rules out
  of each list of strings, then prunes only the objects this module itself
  emptied, deepest first. Anything you changed since
  stands. The file is never rewritten wholesale and never deleted. It does
  this only while `~/.claude/statusline.sh` still links into this module:
  `uninstall.sh` runs every `remove.sh`, and on a Mac that never ran this one
  a value equal to ours is yours.

`statusLine.command` has to be absolute, so each hook replaces the `~/` value in
`data/settings.json` with `$HOME/.claude/statusline.sh`. Editing that path in
the data file changes nothing.

### Managed keys

The current set lives in [`data/settings.json`](data/settings.json): the status
line, theme, output style, cleanup period, spinner tips, notification toggles,
`permissions.defaultMode`, Remote Control at startup, the `env` entry that
points git at [Claude's own key](#a-git-key-of-its-own), the `git-guard` and
`keep-awake` hooks, and the install guard below.
Add one there and all three hooks pick it up — there is no second list to
update, and no count here to go stale.

### Installs ask first

Most packages that turn up on a machine were installed in passing, and a
growing share by Claude Code itself. So `permissions.ask` names the common
install commands and the aliases they hide behind (`npm install`, `npx`,
`pip install`, `python -m pip install`, `uv tool install`, `uvx`,
`brew install`, `cargo install`, `code --install-extension`,
`claude mcp add` and the rest): Claude Code stops and asks before each one,
in auto mode too, and on a bare `npm install`, which runs install scripts as
well. A rule matches the command as written, so `npm -g install` or a full
path to `brew` gets past it. `permissions.disableBypassPermissionsMode` takes away
`--dangerously-skip-permissions`, which is how the 2025 nx worm turned
installed AI CLIs against their owners. `permissions.deny` keeps Claude's
`Read` tool out of `~/.npmrc`, and out of the shell commands Claude Code can
read, such as `cat`; a script that opens the file itself still gets in.
These rules are not a sandbox
([why](../../docs/design.md#why-do-installs-ask-instead-of-being-denied)).

### Three hooks, one data file

```mermaid
flowchart TD
  DATA["data/settings.json"] --> A["apply.sh — merge in"]
  DATA --> C["doctor.sh — compare every managed leaf"]
  DATA --> R["remove.sh — delete the leaves still matching, and our rules"]
```

`tests/contract.bats` pins that all three derive `$want` from the data file with
the same line, that `doctor.sh` and `remove.sh` share one definition of
"leaf", and that all three share one of "set". A drifted definition would let `doctor` call a machine clean that
`remove` would then not clean up.

All three hooks also ask `jq -r type` rather than `jq -e .` before touching the
file. `-e` reports a valid `null` or `false` as unparseable, and "is it an
object" is the real requirement anyway: apply must not merge into an array that
remove then cannot take its keys back out of.

## Files

Everything under `home/.claude/` is linked into `~/.claude/`.

The skills follow a change from the working tree to a release:

| Skill | Does |
|---|---|
| `ci-fix` | a red CI run back to green, fixing the cause rather than the check |
| `review-fix` | a pull request's review threads, each changed, answered or pushed back on |
| `tidy` | back on the default branch after a merge, merged branches deleted |
| `release` | commits since the last tag to a version, changelog and GitHub release |
| `readme` | a root README shaped to a private, public or work audience |

Each stops for approval before anything leaves the machine. A skill with more
detail than one page keeps it in a `references/` folder next to its
`SKILL.md`, read only when a step needs it.

Next to the skills, linked the same way:

| File | Does |
|---|---|
| `CLAUDE.md` | the global instructions every session reads: language, code style, verification, git; a project's own `CLAUDE.md` overrides it |
| `agents/check-runner.md` | runs a project's checks in its own context on a small model and returns only the failures; `ci-fix`, `review-fix` and `release` hand their check step to it |
| `hooks/git-guard.sh` | a `PreToolUse` hook that denies force-push, `--no-verify` (and `core.hooksPath` pointed away), a push to `main` or `master` (including `--mirror` and `--all`), `reset --hard` and `clean -f` |
| `hooks/keep-awake.sh` | a `SessionStart` hook that keeps the Mac awake while the session lives, and its display on until you lock the screen |
| `statusline.sh` | the status line; see below |
| `themes/catppuccin-latte.json` | the theme `data/settings.json` selects |

`data/settings.json` is not linked: it is the list of keys the hooks merge in.
`data/claude-plugins` is not linked either: it is the list of plugin ids
`apply.sh` installs and `doctor.sh` checks.

The skills only *say* they never force-push; the guard is what makes it true
for every session, skill or not. It splits the command the way the shell
does: quotes are removed rather than skipped, so `"git" push "--force"` is
still a force-push, while a commit message that names `--force` is one word
and not a flag. A here-document is data unless a shell reads it (`bash <<EOF`),
and `$(...)`, backticks, `bash -c` and `eval` are read as commands of their
own. Wrappers are looked through with their options (`env -i`, `sudo -u me`,
`command -p`), and a long option counts by any prefix git accepts, so
`--no-verif` is `--no-verify`. It reads the command a byte at a time but
linearly, so a long commit message stays well inside the hook's 10-second
timeout. It binds Claude, not you: a push the guard refuses is one you can
still run yourself. `tests/claude-code-git-guard.bats` pins both directions --
what it must deny, and the ordinary work it must let through.

### A git key of its own

1Password cannot approve anything while the screen is locked, so a session left
alone overnight stops at its first commit. With `git_key = true` it uses a key
at `~/.ssh/claude_github` instead. The wizard offers to make one on a new Mac;
on a Mac already set up, [make it yourself](../../docs/how-to.md#let-claude-code-commit-with-the-screen-locked):

```mermaid
flowchart LR
  E["settings.json env<br/>GIT_CONFIG_*: include.path"] --> C["~/.config/git/config.claude<br/>only with git_key and a key"]
  C --> S["commits: ssh-keygen + the key"]
  C --> P["push, fetch: ssh + the key"]
```

- **`git_key` is the switch.** With it on and a key in place, `apply.sh` copies
  `data/gitconfig` to `~/.config/git/config.claude`. Otherwise that file is
  removed, git skips the missing include, and Claude Code uses 1Password like
  your terminal does.
- **Apply never makes a key**, and nothing replaces one. Each Mac gets its own,
  so one can be revoked on GitHub without touching the rest.
- **Only Claude Code reads it.** The `env` entry reaches a session and what it
  starts, and overrides both your git config and a repo's own. Your terminal
  keeps signing and connecting through 1Password. Nothing enforces that: any
  program running as you can read the file.
- **GitHub always goes over SSH** in a session: an `https://github.com/` remote
  is rewritten as git runs, not in the repo. `gh` still uses its own login.
- **A host SSH has not met is accepted once**, since a session has no terminal to
  ask in and a new Mac has no `known_hosts`. A host key that changed is still
  refused.
- **It is the only key SSH offers from git** in a session, so a remote on
  another host needs it registered there too.
- **It has no passphrase**, since nobody is there to type one. A key with one is
  not used, and both apply and doctor say so.

The `git` module adds the public half to `allowed_signers`, so Claude's commits
verify locally too.

### Keeping the Mac awake

`hooks/keep-awake.sh` runs when a session starts, resumes, is cleared or is
compacted. It walks up from itself to the `claude` process and leaves a small
watcher on it, unless one is already there. The watcher holds macOS's own
`caffeinate`, and ends when that `claude` process does:

| It runs | While | So |
|---|---|---|
| `caffeinate -i` | the session lives | the system does not idle-sleep |
| `caffeinate -d` | the screen is unlocked | the display does not idle-sleep, and the screen does not lock by itself |

Every five seconds it asks `ioreg` whether the screen is locked. Lock it, and
the display turns off after the time set in System Settings > Lock Screen;
unlock it, and the display is held on again. If the answer cannot be read, the
screen counts as unlocked.

Claude Code runs a `caffeinate -i` of its own while it works. That keeps the
Mac running but lets the display sleep and the screen lock, and work that needs
an unlocked Mac then stops. Holding the display is what this hook adds.

It follows the session, not the work: an open session that does nothing still
keeps an unlocked display on, on battery too. What happens when:

| You | The Mac | Claude |
|---|---|---|
| leave a session open | stays awake, display on, unlocked | works on |
| lock the screen (Ctrl-Cmd-Q) | stays awake, locked, display off after its usual time | works on, with the limits below |
| close the lid, or pick Sleep in the Apple menu | sleeps | pauses until it wakes |
| log out | ends your programs | ends |
| end every session | follows your own Energy and Lock Screen settings again | |

A closed lid with a display and power connected does not sleep. How to let the
Mac sleep is in [how-to](../../docs/how-to.md#let-the-mac-sleep-with-claude-code-open).

**Locking the screen is fine, with limits.** They are the same whether you lock
it or it locks by itself:

- **1Password cannot ask you**, unless Claude has
  [a git key of its own](#a-git-key-of-its-own). A commit signature, an SSH connection or an
  `op` call that needs your approval or Touch ID fails until you unlock. Signing
  has failed this way with 1Password's own "lock when the device locks" off.
- **Some files cannot be written.** macOS refuses files with complete data
  protection while the screen is locked, so tests that write them fail.
- **Apps cannot be clicked.** Work that drives the screen needs it unlocked.

For a long run that commits or does any of this, leave the screen unlocked and
the lid open, somewhere you trust.

### The status line

`statusline.sh` draws two lines from the JSON Claude Code pipes to it. A
segment whose field is absent is left out, so an ordinary session shows none of
the optional ones.

| Line | Shows |
|---|---|
| 1 | model and effort, fast mode, worktree, agent, directory, session name, git, session diff, PR |
| 2 | context bar, tokens, 5h and 7d quota, prompt cache |

- **Git** shows the branch, or `@<sha>` on a detached `HEAD`, followed by an
  operation in progress (`REBASE 2/5`, `MERGE`, `CHERRY-PICK`, `REVERT`,
  `BISECT`). Without the SHA, the conflict count vanished mid-rebase, which is
  exactly when it matters.
- **Quota** is measured against the window's pace: `▲6` means six points more
  used than the elapsed share of the window, and `▼45` means well under. Within
  five points of pace there is no mark.
- **Prompt cache** shows the time left on a warm cache (`29m`), or `cold`.
  A countdown goes stale between renders, so `data/settings.json` sets
  `statusLine.refreshInterval` to 60 seconds.
- **Numbers** are checked in `jq` before bash sees them: only a JSON number
  passes, clamped to a sane range, and anything else is 0. Bash arithmetic
  evaluates a string as code, so a field such as `"x[$(cmd)]"` would run
  `cmd`. A record that is not JSON at all still draws a line.
- **Icons** are `\u` escapes. Editors drop private-use glyphs silently, and
  `tests/claude-code-statusline.bats` fails on an empty one.

## Settings

```toml
[settings.claude-code]
auth_check = true
git_key = false
```

| Key | Default | Notes |
|---|---|---|
| `auth_check` | `true` | anything but `true` turns the check off, silently |
| `git_key` | `false` | `true` makes Claude Code sign and push with `~/.ssh/claude_github`; anything else leaves it to 1Password |

`auth_check` is the last resort behind the sign-in check: a route nobody here thought of, or
the day Anthropic renames the keychain item. Everything this repo reports and
cannot fix has one — `browser` is the same shape — because a permanently
yellow line is a line nobody reads. Nothing is written for it; it only decides
whether the sign-in check speaks.

## What doctor checks

- **`jq` is installed.**
- **`~/.claude/settings.json` exists and is a JSON object.** Missing, or
  anything else, fails and names `dot apply`.
- **Every managed leaf matches `data/settings.json`.** Drift here is
  invisible — a broken `statusLine` renders nothing, a changed theme says
  nothing at all — so `doctor.sh` compares **every** managed leaf rather than
  sampling. That is only fair because `apply.sh` manages no key Claude Code
  writes back, and a permission rule you add yourself is never drift.
- **Claude's git key is in use**, when `git_key = true`: the key exists and opens
  without a passphrase, `config.claude` matches `data/gitconfig`, and GitHub
  lists the key both for authentication and for signing. That last part asks
  GitHub's public API, for the username in a noreply `[user] email`; with any
  other address, or no answer, it is not checked and not called green.
- **Claude Code can authenticate**, unless `auth_check = false`.
- **Every plugin in `data/claude-plugins` is installed at user scope.** Without
  the `claude` CLI it is not checked, and not called green either.

### The one thing no key can settle

Every managed key is merged whether or not Claude Code can reach Anthropic, so
a machine this module reports as perfect is still one `claude` run away from a
login prompt. `doctor.sh` says so instead, and names `claude auth login`.

The token is not a file. It is a **login keychain item**, which is why no
amount of comparing `~/.claude/settings.json` could have caught it — and why
the check reads item *attributes* and never `security find-generic-password
-w`. Decrypting the secret is what raises a keychain authorisation dialog, and
a read-only check may not block on a human.

**Logging in is only one of the ways.** Every one of these is a machine that
works, and a check that knew only the login flow would warn forever at each of
them — which says exactly as little as a line that is green on a broken
machine. They are asked before the keychain, because Claude Code prefers them
to it:

| | |
|---|---|
| `ANTHROPIC_API_KEY` | a key instead of an account |
| `ANTHROPIC_AUTH_TOKEN` | a bearer token, usually a gateway in front of the API |
| `CLAUDE_CODE_USE_BEDROCK` | AWS carries the credentials |
| `CLAUDE_CODE_USE_VERTEX` | GCP carries them |

The service name belongs to Anthropic, not to this repo, so it is the fragile
half — and the warning names it, rather than leaving a machine where it changed
warning forever with nothing on screen to say why. `DOT_CLAUDE_KEYCHAIN` is the
input that follows it: a machine where the name changed keeps its check instead
of waiting for this repo, and `tests/claude-code.bats` holds the override to
reaching `security` itself and not only the message.

## Removing it

`remove.sh` takes back the managed leaves still holding what apply wrote, as
[merging into a file you own](#merging-into-a-file-you-own) describes, and
only while `statusline.sh` is still linked from this module; without that link
it is silent and the file is untouched. When no leaf holds what apply wrote,
it says nothing either. A `settings.json` that is not a JSON object, or a
machine without `jq`, is left alone with a warning. The linked files are unlinked like any
module's.

`~/.config/git/config.claude` goes by its generated-by header. The key itself is
yours and stays, with a line saying so; delete it on GitHub too.

The plugins are left installed, and named with the `claude plugin uninstall`
command that removes each. That line appears only while `statusline.sh` is
still linked from this module, because `uninstall.sh` runs this hook on every
Mac, and a Mac that never enabled the module may have installed the same
plugin itself.

## Gotchas

- **`remove.sh` guards before it runs `jq`.** `uninstall.sh` calls every
  module's `remove.sh`, enabled or not, and `jq` comes from this module's own
  Brewfile. Computing `$want` first made the whole uninstall unrunnable on a
  machine that never enabled this module.
- **`chmod` before `mv`.** `mktemp` is `0600` and `mv` carries that onto the
  destination, so a `settings.json` you kept at `0644` came back private after
  every apply.
- **`.hooks.PreToolUse` and `.hooks.SessionStart` are one leaf each.** A leaf
  stops at the first non-object, and a list of objects is not a set, so apply
  owns the whole list. A hook of your own on either event goes in a
  project's `.claude/settings.json`; in this file `doctor` reports it as drift
  and the next apply overwrites it.
- **`if`, never `jq … && mv`.** `set -e` ignores a non-final member of an `&&`
  list, so a `jq` that died mid-merge printed the success line and exited `0`.
