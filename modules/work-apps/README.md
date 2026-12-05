# work-apps

Repo: [dotfiles](../../README.md) · The module contract:
[docs/modules.md](../../docs/modules.md)

A package set: the GUI apps an employer's machine is expected to have,
installed as Homebrew casks and configured by nobody here. Only the `work`
profile in `profiles.toml` enables it. On a personal Mac `dot add work-apps`
installs the lot.

## What it manages

| Cask | Why |
| --- | --- |
| `intune-company-portal` | enrols the Mac in the employer's device management |
| `microsoft-office` | Word, Excel, PowerPoint, Outlook |
| `microsoft-teams` | meetings and chat |
| `slack` | chat, where the employer uses it |

An app the employer requires that is not listed belongs in the `Brewfile`, so
the next work machine gets it too.

What it does not do:

- **Sign in or enrol.** Company Portal enrolment and every app's sign-in are
  done by hand, once, with the employer's account.
- **Configure anything.** On a managed Mac the device management owns these
  apps' settings. A config file linked from here would fight it.

## Removing it

`dot remove work-apps` disables the module, and the apps stay installed.
Removing them is `brew uninstall --cask <name>`, see
[configuration](../../docs/configuration.md#enabling-and-disabling).
