# apps

Repo: [dotfiles](../../README.md) · The module contract:
[docs/modules.md](../../docs/modules.md)

GUI apps and a font, as Homebrew casks. No `home/`: nothing is linked, and
`brew bundle` does the installing. `apply.sh` opens the menu bar apps
that were installed and never opened, once, and merges a few settings into the
Claude app's own file; `doctor.sh` reports what is missing of either.

## What it manages

The casks in `Brewfile`: Raycast, Claude, Bruno, ZenNotes, Google Chrome,
Spotify, Visual Studio Code, Stats, and the JetBrains Mono font. `jq` is there
for the Claude app's settings.

**The ZenNotes tap is trusted in the `Brewfile`.** Homebrew refuses a cask
from a third-party tap until someone trusts it, and on a fresh Mac nobody has.
`trusted: true` on that one line trusts that one cask, not the rest of
`zennotes/tap`.

### What belongs here

Things with a window or a menu bar item. CLIs go in `dev-cli`.

A cask whose absence would **break another module's shipped config** ships from
that module instead — `1password` from `ssh` and `git`, the Nerd Font from
`zsh` and `cmux`. Enabling `apps` must never be the undeclared requirement that
makes a different module work, and `module.toml` has no field to say so. A cask
another module merely *prefers* stays here: `git` and `zsh` both fall back in
the open when VS Code is absent.

## Files

| `data/` file | Read by | Holds |
| --- | --- | --- |
| `launch.tsv` | `apply.sh`, `doctor.sh` | one row per app that is useless until opened: the app's name, its cask, its preferences domain, and what is lost until it is opened |
| `claude-desktop.json` | all three hooks | the Claude app settings this module manages |

## The Claude app

`data/claude-desktop.json` is merged into
`~/Library/Application Support/Claude/claude_desktop_config.json`:

| Under `preferences` | Value | So |
|---|---|---|
| `keepAwakeEnabled` | `true` | the Mac does not idle-sleep while the app runs, for `claude` in a terminal too |
| `menuBarEnabled` | `true` | Claude stays in the menu bar, also with its window closed |
| `ccAutoArchiveInactiveDays` | `7` | idle Code sessions are archived after a week; archiving can delete a worktree and its ignored files |
| `notificationLevels` | `banner` for all three | a banner when Claude asks for permission, asks a question or is done |

- **Quit Claude first.** The app reads the file at launch and rewrites it from
  memory, so an edit made while it runs is lost. When something differs and
  the app runs, apply warns and writes nothing. Closing the window is not
  enough: use Quit.
- **The file is yours.** It can hold MCP servers and their secrets, so the hooks
  print key names, never values, and touch only the keys above. A change you
  make to one of them in the app is undone by the next `dot apply`.
- **The names are not a documented interface.** They were read out of version
  20.10192.1, and an update can rename one.
- **The app may turn `keepAwakeEnabled` off itself** when it schedules wake-ups
  for its own tasks. Doctor then reports it.

### Awake, and reachable from your phone

| The Mac | Sessions |
|---|---|
| screen locked or dark | go on, and can be reached |
| lid closed | paused, unless power and an external display are connected |
| Claude quit | cannot be reached |
| restarted | not until you unlock the disk and log in |

Starting with the Mac and Remote Control are switches in the app, not keys in
this file: see [a new Mac](../../docs/new-mac.md). `dot apply` lists them under
*Finish setting up* until Remote Control is turned on, or off. Behind a locked screen
1Password cannot approve anything; see
[a locked screen](../claude-code/README.md#a-locked-screen).

## What apply does

**It opens every app in `data/launch.tsv` that is installed and was never
opened**, with `open -a`, and announces each one first:

```
      → open         Raycast -- then turn on its own "launch at login"
```

Then it merges [the Claude app's settings](#the-claude-app). The first launch shows each app's own setup window,
and that window is where Raycast takes its hotkey and both apps take "launch
at login". `apply.sh` does not set the login item itself:

- **Neither app keeps it in `defaults`.** Both register through macOS's login
  item service, so there is no key to write.
- **A LaunchAgent that runs `open -a`** would start the app, but it shows up
  under "Allow in the Background" with a notification, a second launch if the
  app's own switch is on too, and a generated file to take back on removal.
  That is a lot of moving parts to save two clicks once per Mac.
- **AppleScript's `make login item`** asks for Automation permission, and
  doctor could not read the result without the same permission.

An app that was opened once is left alone, so a second `dot apply` opens
nothing, and the module's line says `2 apps opened once`. macOS can ask whether
to open an app downloaded from the internet, and `open` waits for the answer;
the run waits ten seconds (`DOT_OPEN_WAIT`), says so and goes on. On a dry run the
`→ open` lines print and nothing opens. Without anyone logged in at the screen,
over SSH for instance, `open` cannot start an app; that is a warning naming
the command, and the rest of the run carries on.

## What doctor checks

- **Every app in `data/launch.tsv` that is installed has been opened once.**
- **The Claude app's settings match `data/claude-desktop.json`**, when the app is
  installed.
- **Remote Control was turned on, or off, in the Claude app.** The answer is
  `serve` in `remote-control-state.json`, next to the settings file. On is green,
  and off is your choice and no warning. Never set up is a warning, and steps
  that also name the other switches: starting at login, appearance and
  trusted devices. Those are not checked themselves, so take every step at once:
  they all go once Remote Control is answered. Why they are yours to click:
  [design](../../docs/design.md#why-is-remote-control-in-the-claude-app-a-step-by-hand). Like the setting names,
  `serve` was read out of version 20.10192.1.

### The one check

`brew bundle` is satisfied the moment a cask lands in `/Applications`, and for
a menu bar app that is half an installation. Raycast that was never opened has
no hotkey; Stats that was never opened has no menu bar item. Nothing else in
the repo can see it — the cask is present, so `brew_missing` is green and the
orphan scan has nothing to say.

`data/launch.tsv` lists the apps that are useless until opened, `apply.sh`
opens them, and `doctor.sh` reports the ones that never were. After a
`dot apply` that means one it could not open, or a machine where the module
was enabled and not yet applied:

```
  ▲ Raycast      installed but never opened -- no launcher, and no hotkey to reach it
    open -a Raycast, then turn on its own "launch at login"
```

Four rules keep it from becoming a permanently yellow line:

- **Only apps that do nothing until running.** Chrome and VS Code are opened
  when you want them; they are not listed.
- **A row is silent when the app is not in `/Applications`.** That, and not
  the `Brewfile`, is what turns a row off: dropping a cask from the `Brewfile`
  leaves the app installed, and the row keeps speaking. To decline an app for
  good, drop its row and its cask together, then
  `brew uninstall --cask <name>`. Column 2 names that cask, and
  `tests/contract.bats` fails while a row names a cask the `Brewfile` does
  not.
- **Column 4 finishes the sentence, and carries no article.** `doctor.sh` owns
  the words around it; two files owning half a sentence each is how you get
  "no the launcher". `tests/apps.bats` holds every row to it.
- **First launch, not "running now".** macOS writes the preferences domain the
  first time an app opens and never takes it back, so quitting Stats for an
  afternoon changes nothing. It is weaker evidence than the login item, which
  is what you actually want set — but that lives in a database only root reads,
  and a check that needs `sudo` is a check nobody runs.

The default browser is **not** checked here. It is macOS system state rather
than anything this module installs, so it lives with FileVault and the firewall
in [`macos-defaults`](../macos-defaults/README.md).

## Removing it

`dot remove apps` disables the module, and the casks stay installed. `remove.sh`
takes back the Claude settings that still hold what apply wrote. Quit Claude
first: while it runs, the hook fails and `apps` stays listed, so you can run it
again.
Removing one is `brew uninstall --cask <name>`, see
[configuration](../../docs/configuration.md#enabling-and-disabling).
