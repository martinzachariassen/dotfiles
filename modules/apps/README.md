# apps

Repo: [dotfiles](../../README.md) · The module contract:
[docs/modules.md](../../docs/modules.md)

Everyday Mac apps, with the Claude app set to keep the Mac awake while it runs.

**Installs** 9 apps and 1 tool · **Links** nothing · **By hand** each
app's own setup · **Taste** my list of apps

## What you get

| App | For |
| --- | --- |
| Raycast | a launcher: open apps and run commands from the keyboard |
| Claude | the Claude desktop app |
| Bruno | send and save API requests |
| ZenNotes | notes |
| Google Chrome | a second browser |
| IntelliJ IDEA | debugging Kotlin, which [VS Code cannot](../vscode/README.md#kotlin); free without a subscription |
| Spotify | music |
| Visual Studio Code | code editor; its settings are the [`vscode`](../vscode/README.md) module |
| Stats | processor, memory and network use in the menu bar |

`jq` comes along to edit the Claude app's settings.

In a fork, edit the [`Brewfile`](Brewfile) to your own taste before you enable the
module.

## Set up

1. Quit the Claude app if it is running, so its settings can be written.
2. `dot add apps`. Raycast and Stats open once by themselves. Click **Open** if
   macOS asks.
3. Turn on "launch at login" in both. Raycast also asks for its hotkey.
4. Sign in to the Claude app and choose whether your phone may reach it:
   [a new Mac](../../docs/new-mac.md#the-manual-steps) has the steps.

## Files

| `data/` file | Read by | Holds |
| --- | --- | --- |
| `launch.tsv` | `apply.sh`, `doctor.sh` | the apps that do nothing until opened: name, cask, preferences domain, and what you miss |
| `claude-desktop.json` | all three hooks | the Claude app settings below |

`apply.sh` merges the second one into
`~/Library/Application Support/Claude/claude_desktop_config.json`.

## What doctor checks

- **Raycast and Stats have been opened once**, if installed.
- **The Claude app's settings** match `data/claude-desktop.json`, if the app is
  installed.
- **Remote Control was turned on, or off, in the Claude app.** Either answer is
  fine; never having answered is a warning, with the steps. Those steps also name
  start at login, appearance and trusted devices, which are not checked. Take
  them all at once: they disappear when Remote Control is answered.

## Removing it

Quit Claude, then `dot remove apps`. It takes back the Claude settings that still
hold what apply wrote. While Claude runs, the removal fails and `apps` stays
enabled, so you can run it again. The apps stay installed; remove one with
`brew uninstall --cask <name>`.

## Details

### The Claude app

| Under `preferences` | Value | So |
| --- | --- | --- |
| `keepAwakeEnabled` | `true` | the Mac does not go to sleep by itself while the app runs, which also helps `claude` in a terminal |
| `menuBarEnabled` | `true` | Claude stays in the menu bar with its window closed |
| `ccAutoArchiveInactiveDays` | `7` | Code sessions idle for a week are archived; **archiving can delete a worktree and its ignored files** |
| `notificationLevels` | `banner` | a banner when Claude needs permission, asks a question or is done |

- **Quit Claude before `dot apply`.** The app rewrites the file from memory, so
  when something differs and it is running, apply warns and writes nothing.
  Closing the window is not enough.
- **The file is yours.** It can hold MCP servers and their secrets, so the hooks
  touch only these keys and print names, never values. A change you make to one
  of them in the app is undone by the next `dot apply`; change
  `data/claude-desktop.json` instead.
- **The names are not documented by Anthropic.** They, and the Remote Control
  answer doctor reads from `remote-control-state.json`, come from version
  20.10192.1. An update can rename them.
- **The app may turn `keepAwakeEnabled` off itself** when it schedules wake-ups
  for its own tasks. Doctor then reports it.

Can you reach your sessions from your phone, with Remote Control on?

| The Mac | Sessions |
| --- | --- |
| screen locked or dark | go on, and can be reached |
| lid closed | paused, unless power and an external display are connected |
| Claude quit | cannot be reached |
| restarted | not until you unlock the disk and log in |

Behind a locked screen 1Password cannot approve anything: see
[a locked screen](../claude-code/README.md#a-locked-screen). Why Remote Control is
yours to click is in
[design](../../docs/design.md#why-is-remote-control-in-the-claude-app-a-step-by-hand).

### What apply does

It opens each app in `data/launch.tsv` that is installed and was never opened, and
says so first:

```
      → open         Raycast -- then turn on its own "launch at login"
```

An app opened before is left alone. If macOS asks whether to open it, the run
waits ten seconds (`DOT_OPEN_WAIT`) and goes on. With nobody logged in at the
screen, as over SSH, the app cannot open, and apply warns with the command to
run. Then it merges the Claude app's settings.

It does not turn on "launch at login" for you
([why](../../docs/design.md#considered-and-rejected)).

### The one check

Homebrew is satisfied once an app is in `/Applications`. But Raycast has no hotkey
and Stats shows nothing until they are opened, and no other check sees that:

```
  ▲ Raycast      installed but never opened -- no launcher, and no hotkey to reach it
    open -a Raycast, then turn on its own "launch at login"
```

- **It means opened once, not running now.** macOS writes an app's preferences
  file on first launch and keeps it. Whether it launches at login is not checked,
  since reading that needs `sudo`.
- **To decline an app for good**, drop its row in `launch.tsv` and its line in the
  `Brewfile`, then run `brew uninstall --cask <name>`. While the app is
  installed, its row keeps speaking.
- **When you add a row**, list only an app that does nothing until it runs. The
  last column finishes the sentence after "no", so it has no article.

### What belongs here

Things with a window or a menu bar item. Command-line tools go in
[`dev-cli`](../dev-cli/README.md).

An app another module cannot work without belongs to that module: `1password` is
in `ssh` and `git`, and the terminal's Nerd Font in `zsh` and `cmux`. An app
another module only prefers stays here: `git` and `zsh` both manage without VS
Code.

VS Code is in [`vscode`](../vscode/README.md) too, and has to stay here as well.
Modules run alphabetically, and `git` and `macos-defaults` look for the app before
`vscode` has run: without this line, a new Mac would need two applies before VS Code
is git's editor and opens your text files.

ZenNotes comes from a third-party Homebrew source, which Homebrew refuses until it
is trusted. `trusted: true` in the `Brewfile` trusts that one app, not the rest of
`zennotes/tap`.
