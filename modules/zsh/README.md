# zsh

Repo: [dotfiles](../../README.md) · The module contract:
[docs/modules.md](../../docs/modules.md)

A ready-made shell: a prompt that shows where you are, short aliases, shared
history and better completion.

**Installs** 6 tools and 1 font · **Links** 7 files · **By hand** move the lines
you want from your own `~/.zshrc` · **Taste** the aliases and the prompt are mine

> [!NOTE]
> Your own `~/.zshrc` stays on disk, but zsh no longer reads it. Your lines go in
> `~/.config/zsh/local.zsh`, which this repo never tracks.

## What you get

The prompt shows the folder, the git branch and its changes, and the version of
the language a project uses.

| Alias | Runs |
| --- | --- |
| `ls`, `ll`, `la` | `eza`: folders first; `ll` adds details and git status, `la` hidden files too |
| `tree` | `eza --tree` |
| `cat` | `bat`, which adds colour, without paging |
| `g`, `gs`, `gd` | `git`, `git status --short --branch`, `git diff` |
| `gl` | the last 20 commits as a graph |
| `..`, `...` | up one folder, up two |
| `reload` | a fresh shell, with every config file read again |

If `eza` or `bat` is missing, `ls` and `cat` stay the normal commands.

| Key or behaviour | What it does |
| --- | --- |
| Up and Down | search history for lines that start with what you have typed |
| Tab | complete in a menu; lower case also matches upper case |
| Tab after `dot` | complete its commands, options and module names |
| A folder name alone | goes there, no `cd` needed |
| A space before a command | keeps it out of the saved history |
| Grey text while typing | a suggestion from history; Right arrow takes it |

History holds 50,000 lines, shared between open windows.

These load only when installed:

| Tool | Gives you | Comes with |
| --- | --- | --- |
| `fzf` | Ctrl-R to search history, Ctrl-T to pick a file | core, on every machine |
| `zoxide` | `z <part of a name>` to jump to a folder you use | [`dev-cli`](../dev-cli/README.md) |
| `mise` | the language versions a project asks for | [`dev-cli`](../dev-cli/README.md) |

`EDITOR` and `VISUAL` become `code --wait` when Homebrew's `code` is installed,
by [`apps`](../apps/README.md) or [`ios`](../ios/README.md). `ripgrep` (`rg`, a
fast text search) is installed too.

## Set up

1. Preview with `dot add zsh --dry-run`, then run `dot add zsh`. If `dot` is not
   found yet, use `~/.local/bin/dot`. A `~/.zshenv` of your own is
   [moved to the backups](../../docs/how-to.md#get-back-a-file-that-apply-moved-to-backups).
2. Copy the lines you want to keep from `~/.zshrc`, `~/.zprofile` and the old
   `~/.zshenv` into `~/.config/zsh/local.zsh`. Create that file if it is not there.
3. In your terminal's settings, choose the font **JetBrainsMono Nerd Font**, or
   the prompt's icons show as boxes. [`cmux`](../cmux/README.md) already does.
4. Open a new terminal.

If your login shell is not zsh, `dot doctor` prints the command that changes it.

## Using it

### API keys

Only for a command that wants an API key. Keys stay in 1Password.
`~/.config/op/env` lists **references** to them, and `op run` gives the real
values to one command and what it starts:

```sh
op run --env-file="$HOME/.config/op/env" -- <command>
```

No value reaches a file, your history or the rest of your shell. The list ships
empty: nothing this repo installs needs a key.

### Prerequisites

- **`op`** comes with the [`ssh`](../ssh/README.md) module (`1password-cli`).
- **The app must let it in:** tick **1Password → Settings → Developer → Integrate
  with 1Password CLI**. `op vault list` proves it works.
- **`~/.config/op` must be mode `700`**, or every `op run` stops with
  "permissions are too broad". `apply.sh` sets it.

### Adding a key

1. In the 1Password app, create an item in the **Development** vault: category
   *API Credential*, a title with no spaces (`Example`), the key in the
   `credential` field. Do not use `op item create credential=...`: it puts the key
   in shell history and the process list.
2. Check it, without printing it:
   `op read "op://Development/Example/credential" | wc -c`
3. Add one line to `home/.config/op/env`, named as the tool expects:

   ```
   EXAMPLE_API_KEY=op://Development/Example/credential
   ```

## Files

| `home/` file | In `$HOME` | Holds |
| --- | --- | --- |
| `.zshenv` | `~/.zshenv` | `ZDOTDIR`, `EDITOR`, and the Docker socket for [`containers`](../containers/README.md) |
| `.config/zsh/.zshrc` | `~/.config/zsh/.zshrc` | history, completion, keys, and the tools above |
| `.config/zsh/path.zsh` | `~/.config/zsh/path.zsh` | `PATH`: Homebrew and `~/.local/bin` |
| `.config/zsh/aliases.zsh` | `~/.config/zsh/aliases.zsh` | the aliases |
| `.config/zsh/completions/_dot` | `~/.config/zsh/completions/_dot` | Tab completion for `dot` |
| `.config/starship.toml` | `~/.config/starship.toml` | the prompt |
| `.config/op/env` | `~/.config/op/env` | references to API keys |

## What doctor checks

- **The login shell is zsh**, read from your account, not from `$SHELL`.
- **`ZDOTDIR`**, when set, is `~/.config/zsh`.
- **No dead config in `~`:** it warns about a `.zshrc`, `.zprofile`, `.zlogin` or
  `.zlogout` there until you move your lines and delete the file.
- **`~/.config/op` is mode `700`**, when it exists.

## Removing it

`dot remove zsh` takes the links away. A new shell reads your `~/.zshrc` again,
if you kept it. `local.zsh`, your login shell and
[the packages](../../docs/configuration.md#enabling-and-disabling) stay, and a
backed-up `~/.zshenv` is not put back for you.

After `uninstall.sh`, a shell that is still open replaces itself with a plain
`zsh` at its next prompt, and says so.

## Details

### Why your .zshrc is not read

`~/.zshenv` sets `ZDOTDIR` to `~/.config/zsh`, where zsh then looks for its other
files. `local.zsh` is read near the end, so your lines win.

### Other modules' shell lines

`.zshrc` reads every `~/.config/zsh/conf.d/*.zsh`, after the aliases and before
`local.zsh`. A module that needs shell lines links a file there, so they exist
only while it is enabled. [`cloud-k8s`](../cloud-k8s/README.md) does this for `k`,
`kx` and `kn`.

### The prompt's colours

The prompt always uses Catppuccin Latte, a palette for light backgrounds, also in
dark mode. To change it, add a palette to `starship.toml` in your fork and name it
in `palette`.

### The Kubernetes segment

The prompt shows the current kubectl context and namespace when a kubeconfig
names one. A context that starts with `p-`, for production, is **bold red**.
GKE's `gke_<project>_<location>_<cluster>` is shortened to `gke-<cluster>`, or to
the cluster alone, in red, when that starts with `p-`.

To mark one as production: `kubectl config rename-context <old> p-<name>`.
Starship matches the whole name, so a pattern in `starship.toml` needs `.*` at
the end.

### Rules for API keys

- **Every line must resolve.** One missing item stops `op run` before the command
  starts, so create the item first.
- **References only.** `make check` fails on a line that is not `NAME=op://...`.
  Anyone who reads the repo still sees the vault, item and field names.
- **No `export X="$(op read ...)"` in a startup file.** It asks 1Password at every
  new shell, and gives the key to every program you start.
- **Leave `ANTHROPIC_API_KEY` out.** With it set, Claude Code bills the API
  instead of your subscription.
- **One item per service**, so a key can be replaced or shared on its own.
