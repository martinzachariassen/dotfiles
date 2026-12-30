# dotfiles-dev

Repo: [dotfiles](../../README.md) · The module contract:
[docs/modules.md](../../docs/modules.md)

A package set: the tools `make check` runs, for a machine you develop this repo
on. A machine that only uses the dotfiles does not need it.

## What it manages

| Formula | Used by |
| --- | --- |
| `shellcheck` | `make lint` |
| `shfmt` | `make fmt` and `make fmt-check` |
| `bats-core` | `make test` |
| `jq` | the tests that read JSON, such as the Claude Code status line |

The rest of what the tests need (`bash`, `dasel`, `fzf`, `git`, `taplo`) comes
from `core/Brewfile`, which every machine has.

### Why not core

`core/Brewfile` is the machinery `dot` itself runs. A linter there would land
on every machine, including one that never opens this repo.

### CI

`.github/workflows/ci.yml` installs the same set with one `brew install` line,
for the run on `main`.
`tests/contract.bats` compares that line with the Brewfiles, so a tool added
here and not there, or the other way round, fails `make check`. See
[development](../../docs/development.md).

## Using it

### Without enabling it

The Brewfile stands alone, so a fresh clone can run the checks before `dot` has
ever run:

```sh
brew bundle --file modules/dotfiles-dev/Brewfile
make check
```

## Removing it

`dot remove dotfiles-dev` disables the module, and the formulae stay
installed. Removing one is `brew uninstall <name>`, see
[configuration](../../docs/configuration.md#enabling-and-disabling).
