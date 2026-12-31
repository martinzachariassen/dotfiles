# cmux

Repo: [dotfiles](../../README.md) · The module contract:
[docs/modules.md](../../docs/modules.md)

The cmux terminal, set up with a font, a theme that follows light and dark mode,
and quieter alerts from coding agents.

**Installs** 1 app and 1 font · **Links** 2 files · **By hand** nothing ·
**Taste** the theme, font and folder colours are mine

## What you get

cmux is built on Ghostty, and reads Ghostty's config file for what the terminal
draws.

| Choice in `ghostty/config` | Means |
| --- | --- |
| `font-family`, `font-size` | JetBrainsMono Nerd Font Mono, size 14; it has the icons the [`zsh`](../zsh/README.md) prompt uses |
| `theme` | Catppuccin: Latte in light mode, Frappe in dark |
| `macos-option-as-alt = false` | [Option types characters](#the-option-key), such as å, ø and æ |

| Choice in `cmux.json` | Means |
| --- | --- |
| `confirmQuit` | asks before quitting only when something would be lost |
| `sendAnonymousTelemetry` | off |
| `accentColor` | follows the macOS accent colour |
| `equalizeSplitsOnCreate` | a new split makes the panes equal in size |
| `defaultWorkspacePath` | the Open Folder panel starts in `~/Developer` |
| `textEditingGestures` | Option and Command with the arrows or Delete work by word and line |
| `copyOnSelect` | selected text is copied at once |
| `confirmUnsafePaste` | asks before a paste that could run commands |
| `agentHibernation` | idle agents in the background are stopped to free memory, and resume when you open their tab |
| `runawayMemoryGuardrail` | watches each pane for runaway memory use |
| `showAgentUsage` | the sidebar shows an agent's model and context use |
| `workspaceGroups` | [a colour and icon per folder](#workspace-colours) |
| `defaultSearchEngine` | DuckDuckGo, in cmux's own browser |
| `agentTurnComplete`, `agentIdleReminder` | off: no alert when an agent finishes or sits idle; you still get one when it waits for your permission |

## Set up

`dot add cmux`, then open cmux.

`cmux.json` cannot turn off cmux's built-in browser. The
[`macos-defaults`](../macos-defaults/README.md) module does, so links open in your
default browser. Without that module, use **Settings > Browser > Enable cmux
Browser**.

## Files

| `home/` file | In `$HOME` | Reloads |
| --- | --- | --- |
| `.config/cmux/cmux.json` | `~/.config/cmux/cmux.json` | on save |
| `.config/ghostty/config` | `~/.config/ghostty/config` | on save, or `cmux reload-config` |

## Removing it

`dot remove cmux` takes both links away. The app and the font stay; remove one
with `brew uninstall --cask <name>`. See
[configuration](../../docs/configuration.md#enabling-and-disabling).

## Details

### A file that overrides this one

cmux also reads `~/Library/Application Support/com.cmuxterm.app/config.ghostty`,
and that file wins. `cmux themes` and the font size in Settings write there, so a
theme or font picked in the app stays on this machine only. To keep a change, put
it in `home/.config/ghostty/config` and delete the line from the other file.

### The Option key

On a US layout, Option types å, ø and æ (Option-A, -O, -'). On a Norwegian one it
types brackets and braces. `macos-option-as-alt = false` keeps that, but Option
then sends no Esc, which the shell needs to move by word. `textEditingGestures`
brings the word movement back. Change only one of the two and you lose either the
characters or the movement.

### Workspace colours

Workspace groups get a colour and an icon from their folder:
`~/Developer/personal`, `~/Developer/learning` or `~/Developer/work`. A project
somewhere else gets no colour. Change the folders under `workspaceGroups.byCwd`.

### Why there is no ghostty module

cmux is what reads the Ghostty file, and a module owns both a tool and its config.
Ghostty itself is not installed; it would read the same file if it were.
