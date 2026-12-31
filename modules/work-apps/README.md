# work-apps

Repo: [dotfiles](../../README.md) · The module contract:
[docs/modules.md](../../docs/modules.md)

The apps an employer expects on a work Mac, installed and nothing more.

**Installs** 4 apps · **Links** nothing · **By hand** enrol the Mac, and sign in
to each app · **Taste** my employer's list

## What you get

| Cask | What it is for |
| --- | --- |
| `intune-company-portal` | enrols the Mac in the employer's device management |
| `microsoft-office` | Word, Excel, PowerPoint, Outlook |
| `microsoft-teams` | meetings and chat |
| `slack` | chat, where the employer uses it |

## Set up

1. `dot add work-apps`. Of the profiles, only `work` includes it. macOS can ask
   for your password while the apps install.
2. Enrol the Mac in Company Portal, and sign in to each app, with your work
   account.

If your employer needs another app, add it to the [`Brewfile`](Brewfile), so the
next work Mac gets it too.

## Removing it

`dot remove work-apps` turns the module off, and the apps stay installed. Remove
one with `brew uninstall --cask <name>`. See
[configuration](../../docs/configuration.md#enabling-and-disabling).

## Details

### Why nothing is configured

On a managed Mac, the employer's device management owns these apps' settings. A
config file linked from here would fight it.
