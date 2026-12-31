# zsh

Repo: [dotfiles](../../README.md) · The module contract:
[docs/modules.md](../../docs/modules.md)

The shell: XDG layout, aliases, PATH, prompt. Most of it is plain from the
files; the part that is not is how API keys reach a command.

## What it manages

The prompt (`starship`), `zsh-autosuggestions` and `zsh-syntax-highlighting`,
the tools the aliases call (`eza`, `bat`), `ripgrep`, and the Nerd Font the
prompt's icons need. `apply.sh` does one thing: it sets `~/.config/op` to mode
`700` (see [prerequisites](#prerequisites)).

## Files

| `home/` file | Linked to | Holds |
| --- | --- | --- |
| `.zshenv` | `~/.zshenv` | `ZDOTDIR`, `EDITOR`, and the Docker socket for the `containers` module |
| `.config/zsh/.zshrc` | `~/.config/zsh/.zshrc` | history, options, completion, key bindings, and the tools' init lines |
| `.config/zsh/path.zsh` | `~/.config/zsh/path.zsh` | Homebrew's environment and `~/.local/bin` |
| `.config/zsh/aliases.zsh` | `~/.config/zsh/aliases.zsh` | the aliases |
| `.config/zsh/completions/_dot` | `~/.config/zsh/completions/_dot` | Tab completion for `dot`: its verbs, each verb's options, and the module names |
| `.config/starship.toml` | `~/.config/starship.toml` | the prompt |
| `.config/op/env` | `~/.config/op/env` | `op://` references to API keys; see below |

`.zshenv` points `ZDOTDIR` at `~/.config/zsh`, so zsh never reads a
`~/.zshrc`. `~/.config/zsh/local.zsh` is the machine-local file: not tracked,
and sourced near the end of `.zshrc` when it exists.

`.zshrc` puts `~/.config/zsh/completions` on `fpath` before `compinit`. `_dot`
reads the module names from the checkout its link points into, so a new module
completes as soon as it exists, with no list to keep in step.

### Other modules' shell lines

`.zshrc` sources every `~/.config/zsh/conf.d/*.zsh`, after `compinit` and the
aliases and before `local.zsh`. A module that needs aliases or a `PATH` entry
links its own file there, so the lines exist only while that module is enabled
and this module never names a tool it does not install. `cloud-k8s` is the
first: its `kube.zsh` holds `k`, `kx`, `kn`, `aks-creds` and `gke-creds`.

### The Kubernetes segment

The prompt shows the current kubectl context and namespace whenever a
kubeconfig names one, and nothing on a machine without one. A context whose
name starts with `p-`, the prefix production clusters carry, is drawn in bold
red so a command aimed at production is hard to miss. GKE's contexts,
`gke_<project>_<location>_<cluster>`, are shown as `gke-<cluster>`, or as just
the cluster when it is a `p-` one, also in red. Starship matches a pattern
against the whole context name, so each one in `starship.toml` ends in `.*` or
spells out the rest. Rename a context that should match:
`kubectl config rename-context <old> p-<name>`.

## Using it

### API keys

Keys live in 1Password, never in this repo and never in a shell startup file.
`home/.config/op/env` lists **references** to them, and `op run` swaps each
reference for its value in the environment of one child process:

```mermaid
flowchart LR
  E["~/.config/op/env<br/>NAME=op://Development/Item/credential"] --> R["op run --env-file=..."]
  V[("1Password<br/>Development vault")] --> R
  R -->|"NAME=<value>, this process only"| C["claude · any CLI"]
```

```sh
op run --env-file="$HOME/.config/op/env" -- claude
```

The value exists in that process and its children, nowhere else: not in `env`
of the parent shell, not in a file, not in history.

The file ships with no references: nothing this repo installs needs a key
(Context7 is a Claude Code plugin and signs in on its own, see
[claude-code](../claude-code/README.md)). It is there for the keys you add.

### Adding a key

1. In the 1Password app, create an item in the **Development** vault: category
   *API Credential*, a title with no spaces (`Example`), the key in the
   `credential` field. The app, not `op item create credential=...`, which puts
   the key in shell history and the process list.
2. Check it resolves, without printing it: `op read "op://Development/Example/credential" | wc -c`
3. Add one line to `home/.config/op/env`, the variable name being what the tool
   reads:

   ```
   EXAMPLE_API_KEY=op://Development/Example/credential
   ```

One item per service, so a key can be rotated or shared on its own.

### The rules, and why

- **Every line must resolve.** One reference to a missing item makes `op run`
  abort before the command starts, so a line is added only once its item exists.
- **References only.** `contract.bats` fails on any line that is not
  `NAME=op://...`, so a pasted key cannot be committed by accident. What the
  file does reveal is the vault, item and field names.
- **No `export X="$(op read ...)"` in `.zshrc`.** That is a 1Password prompt on
  every shell start, and the key lands in the environment of every process the
  shell ever launches.
- **`ANTHROPIC_API_KEY` stays out.** With it set, Claude Code bills the API
  instead of using the subscription login.

### Prerequisites

`op` comes from the `1password-cli` cask in `modules/ssh/Brewfile`. It reads
the vault through the app once **1Password → Settings → Developer → Integrate
with 1Password CLI** is ticked; Touch ID then unlocks it. `op vault list` proves
the link.

`op` also refuses `~/.config/op` unless its mode is `700`, and the linker
creates that folder under your umask when it links `env` -- `755` on a new
Mac, and then every `op run` aborts with "permissions are too broad".
`apply.sh` sets `700`, and `doctor.sh` warns while it is anything else.

## What doctor checks

- **The login shell is zsh.** Read from the account's directory record with
  `dscl`, not from `$SHELL`, which describes the running shell rather than the
  account. Any other login shell reads none of this module.
- **`ZDOTDIR`**, when it is set, is `~/.config/zsh`.
- **No dead config in `~`.** A `~/.zshrc`, `.zprofile`, `.zlogin` or
  `.zlogout` has no effect, since zsh reads `~/.config/zsh`; the warning says
  to move what you want into `local.zsh`.
- **`~/.config/op` is mode `700`**, when it exists.

## Removing it

`dot remove zsh` disables the module and unlinks its files, and the packages
stay installed. Removing one is `brew uninstall <name>`, see
[configuration](../../docs/configuration.md#enabling-and-disabling). Your
login shell stays zsh. `ZDOTDIR` was set by the linked `~/.zshenv`, so a new
shell reads `~/.zshrc` again.

After `uninstall.sh`, the shells already open still call `starship` and `mise`
at every prompt. When both the linked `.zshrc` and Homebrew are gone, the first
prompt hook replaces the shell with a plain login `zsh` and says so. A
`dot remove zsh` alone does not trigger it, since Homebrew is still there.
