# vscode

Repo: [dotfiles](../../README.md) · The module contract:
[docs/modules.md](../../docs/modules.md)

VS Code, set up the same on every Mac from this repo instead of Settings Sync.

**Installs** VS Code, 26 extensions (about 2 GB), 2 fonts and 2 tools · **Links** 1 file · **By hand** turning
Settings Sync off · **Taste** all of it: theme, fonts and formatters

## What you get

| Part | What |
| --- | --- |
| `settings.json` | theme, fonts, format on save, git and one block per language, with comments on why |
| Extensions | below; [`data/vscode-extensions`](data/vscode-extensions) is the list |
| JetBrains Mono | the editor's font, and its Nerd Font build for the terminal |

| For | Extensions |
| --- | --- |
| Every project | Claude Code, Catppuccin theme and icons, EditorConfig, Error Lens, GitHub pull requests, YAML, TOML |
| Shell and `just` | Bash IDE, ShellCheck, Bats, Just |
| Web | Biome, Astro |
| Go | Go |
| Terraform | HashiCorp Terraform |
| Java and Kotlin | Red Hat Java with debugger, tests, Maven and Gradle; JetBrains' Kotlin server, still an alpha |
| Python | Ruff, ty |
| Databases | PostgreSQL |
| Formatting on save with a command | Run on Save, for Kotlin |

Swift and SweetPad belong to [`ios`](../ios/README.md).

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

### Extensions for one project

These are useful in some projects and noise in the rest, so no list here has them.
Name them in the project's `.vscode/extensions.json`, and VS Code offers them to
whoever opens it:

```json
{ "recommendations": ["dbaeumer.vscode-eslint", "esbenp.prettier-vscode"] }
```

| For | Id |
| --- | --- |
| ESLint and Prettier, where Biome is not used | `dbaeumer.vscode-eslint`, `esbenp.prettier-vscode` |
| Tailwind | `bradlc.vscode-tailwindcss` |
| Tests | `ms-playwright.playwright`, `vitest.explorer` |
| Debugging Python | `ms-python.python` |
| Markdown rules | `davidanson.vscode-markdownlint` |
| GitHub Actions | `github.vscode-github-actions` |
| Containers and Kubernetes | `ms-azuretools.vscode-containers`, `ms-kubernetes-tools.vscode-kubernetes-tools` |
| SonarQube | `sonarsource.sonarlint-vscode` |
| Spring Boot | `vmware.vscode-spring-boot` |

One you install this way shows up as `unlisted` in `dot doctor`. That is information,
not a warning.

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
| `data/vscode-extensions` | not linked; read by all three hooks |

## What doctor checks

- **Every extension in the list is installed.** Doctor reads VS Code's own list and
  never starts VS Code.
- **What is installed that no module lists**, as information. An extension that a
  listed one brings along is not named, nor one from a module you have turned off.
- **Settings Sync is off.**

What each message means is in
[troubleshooting](../../docs/troubleshooting.md#vscode).

## Removing it

`dot remove vscode` takes the link away, and VS Code starts with its defaults. The
extensions stay, and the command to remove one is printed. Your old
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

### Choosing extensions

- **One module lists an extension.** `ios` has its own two, so a Mac without it does not
  get them.
- **No packs.** The Java pack is left out and its members are listed, so the list says
  what is installed.
- **ShellCheck and Bash IDE are both here** because only the first one reads `.bats`.
- **Error Lens' repo was archived in December 2026.** It works, and nothing in VS Code
  replaces it yet. Look again when it breaks.
- **A dropped line uninstalls nothing.** The extension becomes `unlisted`; remove it with
  `code --uninstall-extension <id>`.

### What is not here

- `mcp.json` can hold tokens, and this repo is public.
- `~/.vscode/argv.json` holds an id made for one Mac.
- `globalStorage` and `workspaceStorage` are VS Code's own state.

### Paths in the settings

`~` and `$HOME` instead of a user name, so the file works on any Mac. Not every
extension expands them; check before you add one.
