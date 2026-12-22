# cmux

Repo: [dotfiles](../../README.md) · The module contract:
[docs/modules.md](../../docs/modules.md)

The terminal. cmux is built on Ghostty and reads Ghostty's own config file for
everything the terminal draws, so this module links two files.

## What it manages

The `cmux` cask, and `font-jetbrains-mono-nerd-font`, the font the Ghostty
config names. Without it the terminal falls back to a font that lacks the
prompt's icons. No hooks.

The Ghostty file lives here rather than in a `ghostty` module because cmux is
what reads it. A module that owns a tool's config owns its package too, so
splitting them would let one be enabled without the other. Standalone Ghostty
is not installed, and would read the same file if it were.

## Files

| `home/` file | Linked to | Controls | Reloads |
| --- | --- | --- | --- |
| `.config/cmux/cmux.json` | `~/.config/cmux/cmux.json` | the app: sidebar, notifications, workspace colours, browser | on save |
| `.config/ghostty/config` | `~/.config/ghostty/config` | the terminal: font, theme, the Option key | on save, or `cmux reload-config` |

### The Option key

`macos-option-as-alt = false` keeps Option as macOS input: it is how the US
layout types å, ø and æ (Option-A, -O, -'), and how the Norwegian one types
brackets and braces. The cost is that Option no longer sends Esc, so
Option-arrow word movement stops working in the shell.
`"textEditingGestures": true` in `cmux.json` brings it back from the cmux side.
Flip either one alone and you lose either those characters or word movement.

### Workspace colours

`workspaceGroups.byCwd` colours a workspace by the directory it opens in:
`~/Developer/personal`, `~/Developer/learning` and `~/Developer/work`. A
project somewhere else gets no colour.

## The built-in browser

`cmux.json` has no key for Settings > Browser > "Enable cmux Browser", so the
[macos-defaults](../macos-defaults/README.md) module turns it off with
`defaults write`. Without that module, turn it off in Settings.

## Removing it

`dot remove cmux` disables the module and unlinks both files, and the casks
stay installed. Removing one is `brew uninstall --cask <name>`, see
[configuration](../../docs/configuration.md#enabling-and-disabling).

## Gotchas

### A file that overrides this one

cmux also reads `~/Library/Application Support/com.cmuxterm.app/config.ghostty`,
its cmux-only overrides. `cmux themes` and the font-size controls in Settings
write there, not to the linked file. A theme or font picked in the app
therefore wins over the repo on this machine only, and the next machine never
gets it. To keep a change, put it in `home/.config/ghostty/config` and delete
the line from the override file.
