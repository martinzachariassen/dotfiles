# vscode

Repo: [dotfiles](../../README.md) · The module contract:
[docs/modules.md](../../docs/modules.md)

VS Code, set up the same on every Mac from this repo instead of Settings Sync.

**Installs** VS Code, 2 fonts and 2 tools · **Links** 1 file · **By hand** turning
Settings Sync off · **Taste** all of it: theme, fonts and formatters

## What you get

| Part | What |
| --- | --- |
| `settings.json` | theme, fonts, format on save, git and one block per language, with comments on why |
| JetBrains Mono | the editor's font, and its Nerd Font build for the terminal |

## Set up

1. If VS Code has settings you want to keep, compare first; yours are moved to the
   backups, not merged:

   ```sh
   diff ~/Library/Application\ Support/Code/User/settings.json \
     "modules/vscode/home/Library/Application Support/Code/User/settings.json"
   ```

2. Quit VS Code, then `dot add vscode`.
3. Turn [Settings Sync](#settings-sync) off, if it is on.

## Using it

Change settings in VS Code as usual. The file is a link, so the change shows up in
`git diff`, and [committing it](../../docs/how-to.md#change-a-vs-code-setting) brings
it to your other Macs. What only one project needs goes in its
`.vscode/settings.json`.

## Settings

```toml
[settings.vscode]
sync_check = true
```

| Key | Default | Notes |
| --- | --- | --- |
| `sync_check` | `true` | `false` stops doctor from warning about Settings Sync. Anything but `true` counts as `false` |

## Files

| File | In `$HOME` |
| --- | --- |
| `home/.../User/settings.json` | `~/Library/Application Support/Code/User/settings.json` |

## What doctor checks

- **Settings Sync is off.**

What each message means is in
[troubleshooting](../../docs/troubleshooting.md#vscode).

## Removing it

`dot remove vscode` takes the link away, and VS Code starts with its defaults. Your old
`settings.json` is [in the backups](../../docs/how-to.md#get-back-a-file-that-apply-moved-to-backups).
[`uninstall.sh --purge`](../../docs/uninstall.md#what---purge-adds) takes the rest of
VS Code's data.

## Details

### Settings Sync

Sync writes to the same file, through the link, so what another Mac synced would land
in this repo. Turn it off: gear > **Settings Sync is On** > **Turn Off**. The box there
also deletes the copy in the cloud. Leave it unticked until every Mac you have uses this
module.

VS Code has no setting that keeps Sync off, so doctor reads the answer from
`state.vscdb`, VS Code's own database: one row, read-only. A VS Code update could rename
that row, and it would then read as off.

### What is not here

- `mcp.json` can hold tokens, and this repo is public.
- `~/.vscode/argv.json` holds an id made for one Mac.
- `globalStorage` and `workspaceStorage` are VS Code's own state.

### Paths in the settings

`~` and `$HOME` instead of a user name, so the file works on any Mac. Not every
extension expands them; check before you add one.
