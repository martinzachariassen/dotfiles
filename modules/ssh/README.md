# ssh

Repo: [dotfiles](../../README.md) · The module contract:
[docs/modules.md](../../docs/modules.md)

No private key of yours is on this machine; the one exception is Claude Code's
own, if you [gave it one](../claude-code/README.md). 1Password holds them and exposes an
agent socket; `ssh` asks that agent to sign, and the key never leaves the
vault. This module is the config that points at it. Commit signing rides on
the same agent and is set up by [`modules/git`](../git/README.md).

## What it manages

The `1password` and `1password-cli` casks, and two config files. No hooks
write anything.

One step cannot be automated: **1Password → Settings → Developer → "Use the SSH
agent"**. Until it is ticked the socket does not exist.

## Files

| `home/` file | Linked to | Holds |
| --- | --- | --- |
| `.ssh/config` | `~/.ssh/config` | the agent socket, for every host |
| `.config/1Password/ssh/agent.toml` | `~/.config/1Password/ssh/agent.toml` | which vault the agent offers keys from |

`~/.ssh/config`, comments left out:

```
Include ~/.ssh/config.local

Host *
  IdentityAgent "~/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock"
```

That path is the same on every Mac — `2BUA8C4S2C` is AgileBits' Apple team ID,
not something per-user — which is why it can be tracked rather than generated.
The machine-local override `~/.ssh/config.local` is `Include`d **first**, so
anything in it wins: ssh takes the first value it obtains for each keyword.

`agent.toml` names the vault:

```toml
[[ssh-keys]]
vault = "Development"
```

Without it the agent offers only keys in the built-in Personal/Private vault.
Naming a vault **replaces** that default, so the key has to live in the vault
the file names.

## What doctor checks

`doctor.sh` checks the agent socket, then lists the keys the agent offers.
Listing never signs, so it raises no 1Password dialog.

| Line | Means |
| --- | --- |
| `1Password agent is live (N key(s))` | the socket answers and offers keys |
| `1Password SSH agent is not running` | the setting above is not ticked |
| `1Password agent holds no keys` | 1Password is locked, or the key is outside the vault `agent.toml` names |
| `1Password agent did not answer` | the socket is there and `ssh-add` could not reach it; 1Password is closed, or stuck |
| `1Password is not installed` | the app is not on this Mac; `dot apply` installs it |

## Removing it

`dot remove ssh` disables the module and unlinks both files, and the casks
stay installed. Removing one is `brew uninstall --cask <name>`, see
[configuration](../../docs/configuration.md#enabling-and-disabling).

## Gotchas

- **Neither the agent being off nor an empty vault mentions SSH config.** With the agent off, `git push`
  reports `Permission denied (publickey)`, which reads as a key problem and
  sends you hunting through a key directory that holds none on purpose.
- **Move the key to another vault and the agent still answers, with no
  keys.** Pushes fail with `Permission denied (publickey)` and every commit
  signature fails, while nothing else looks wrong. `dot doctor` reports it as
  "holds no keys".
