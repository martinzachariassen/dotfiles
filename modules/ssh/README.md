# ssh

Repo: [dotfiles](../../README.md) · The module contract:
[docs/modules.md](../../docs/modules.md)

SSH keys that stay in 1Password: `ssh` and `git push` ask the app to sign, and no
private key of yours is stored on the Mac.

**Installs** 2 apps (1Password and its `op` command) · **Links** 2 files ·
**By hand** sign in to 1Password, turn on its SSH agent, put your key in the
right vault · **Taste** the vault name is mine

## What you get

- **Every host uses 1Password's SSH agent**, the part of the app that signs with
  your keys. The key never leaves the vault.
- **`~/.ssh/config.local`** for hosts and settings of your own. This repo never
  tracks it, and it wins over the linked config.
- **The agent that commit signing needs.** Signing itself is set up by
  [`git`](../git/README.md).

The one private key that can be on disk is Claude Code's own, if you
[gave it one](../claude-code/README.md#a-git-key-of-its-own).

## Set up

1. `dot add ssh`. A `~/.ssh/config` of your own is
   [moved to the backups](../../docs/how-to.md#get-back-a-file-that-apply-moved-to-backups);
   copy the lines you want to keep into `~/.ssh/config.local`.
2. Open 1Password and sign in. Then tick **1Password → Settings → Developer →
   Use the SSH agent**.
3. **Put your SSH key in the vault named `Development`.** The agent offers keys
   from that vault only. To use another one, change `vault` in
   [`agent.toml`](home/.config/1Password/ssh/agent.toml) in your fork.
4. `dot doctor` should say `1Password agent is live`.

Not using 1Password? Leave this module off: it points every host at an agent you
would not have.

## Files

| `home/` file | In `$HOME` | Holds |
| --- | --- | --- |
| `.ssh/config` | `~/.ssh/config` | the agent socket, for every host |
| `.config/1Password/ssh/agent.toml` | `~/.config/1Password/ssh/agent.toml` | which vault the agent offers keys from |

## What doctor checks

It looks for the app and the agent's socket, then lists the keys the agent
offers. Listing never signs, so no 1Password dialog appears.

| Line | Means |
| --- | --- |
| `1Password agent is live (N key(s))` | the agent answers and offers keys |
| `1Password SSH agent is not running` | the setting in step 2 is not ticked |
| `1Password agent holds no keys` | 1Password is locked, or the key is outside the vault `agent.toml` names |
| `1Password agent did not answer` | `ssh-add` could not reach the socket; 1Password is closed, or stuck |
| `1Password is not installed` | the app is not on this Mac; `dot apply` installs it |

## Removing it

`dot remove ssh` takes both links away. `~/.ssh/config.local` and the apps stay;
remove an app with `brew uninstall --cask <name>`. See
[configuration](../../docs/configuration.md#enabling-and-disabling).

## Details

### "Permission denied (publickey)"

`git push` says this both when the agent is off and when it offers no keys. It
reads like a problem with the key itself, but `~/.ssh` holds none on purpose. Run
`dot doctor`: it says which of the two it is. Moving the key to another vault has
the same effect, and every signed commit fails too.

### The config

`~/.ssh/config`, comments left out:

```
Include ~/.ssh/config.local

Host *
  IdentityAgent "~/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock"
```

`config.local` comes first because ssh keeps the first value it finds for each
setting. The path is the same on every Mac: `2BUA8C4S2C` is 1Password's Apple team
ID, not yours.

### The vault

```toml
[[ssh-keys]]
vault = "Development"
```

Without this file the agent offers only keys in the built-in Personal or Private
vault. Naming a vault **replaces** that default. To offer keys from both, add a
second `[[ssh-keys]]` block.
