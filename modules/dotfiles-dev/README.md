# dotfiles-dev

Repo: [dotfiles](../../README.md) · The module contract:
[docs/modules.md](../../docs/modules.md)

The tools `make check` runs, for a Mac you develop this repo on. If you only use
the dotfiles, you do not need it.

**Installs** 4 tools · **Links** nothing · **By hand** nothing · **Taste** generic

## What you get

| Formula | Used by |
| --- | --- |
| `shellcheck` | `make lint`: finds mistakes in the shell scripts |
| `shfmt` | `make fmt` and `make fmt-check`: one format for all of them |
| `bats-core` | `make test`: runs the tests |
| `jq` | the tests that read JSON, such as the Claude Code status line |

The tests also need `bash`, `dasel`, `fzf`, `git` and `taplo`. They come from
`core/Brewfile`, which every machine set up with `dot` has.

## Set up

`dot add dotfiles-dev`, then `make check` in the checkout. The `personal` and
`work` profiles include it.

To run the checks in a clone without setting up `dot`, install both lists by hand:

```sh
brew bundle --file core/Brewfile
brew bundle --file modules/dotfiles-dev/Brewfile
make check
```

What each check does is in [development](../../docs/development.md).

## Removing it

`dot remove dotfiles-dev` turns the module off, and the tools stay installed.
Remove one with `brew uninstall <name>`. See
[configuration](../../docs/configuration.md#enabling-and-disabling).

## Details

### Why not core

`core/Brewfile` holds what `dot` itself runs. A linter there would land on every
machine, including one that never opens this repo.
