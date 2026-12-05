# A new Mac

The runbook for moving to a new machine: what to save from the old one, how
to install, the steps no script can take for you, and how to know you are
done. Each step links to the page that explains it in full.

Last walked through on a real Mac: not yet. This page was written from the
code; replace this line with the date of the first real walk-through.

**Steps**
[Before wiping the old Mac](#before-wiping-the-old-mac) ·
[Install](#install) ·
[The manual steps](#the-manual-steps) ·
[Verify](#verify) ·
[Hand-testing the installer](#hand-testing-the-installer)

## Before wiping the old Mac

Everything the repo manages comes back on its own. What follows is what it
does not manage.

1. **Run `dot doctor` and read the `unmanaged` line.** It lists packages
   installed by hand that no Brewfile names, so the next machine will not
   get them. Add the ones you want to a module Brewfile and commit. Why the
   list exists:
   [packages nothing names](architecture.md#looking-the-other-way-packages-nothing-names).
2. **Commit and push the checkout.**
   `git -C ~/Developer/personal/dotfiles status` should show a clean tree
   that is not ahead of its upstream. Anything else exists only on this disk.
3. **Copy `~/.config/zsh/local.zsh`** if it exists. It is sourced by
   `.zshrc` and never tracked, so it holds this machine's own shell lines.
   The same goes for `~/.ssh/config.local`, which ssh reads before the
   tracked config.
4. **Keep a copy of `~/.config/dotfiles/config.toml`.** The wizard writes a
   new one, and this one holds the module list and any `[settings.<module>]`
   values you chose here. See [configuration.md](configuration.md#the-file).
5. **Look through `~/.local/state/dotfiles/backups/`.** It holds every
   file `dot apply` moved out of the way of a link, one folder per run, and
   nothing ever removes it. If you never went back for one of them, now is
   the last chance.

## Install

Follow the [quick start](../README.md#quick-start): one `curl | bash`, the
wizard, then the first `dot apply` runs on its own. Then open a new terminal
window, so the shell picks up `~/.local/bin` and the `dot` shim.

## The manual steps

`dot apply` finishes green on a machine where several things still do not
work, because they need a password, a click or an Apple ID. Each of them is
reported by `dot doctor` until it is done; the full list of those checks is
[Installed is not set up](architecture.md#installed-is-not-set-up). Do them
in this order, since the later ones lean on the earlier ones.

1. **1Password.** Open the app and sign in. Then in
   **1Password > Settings > Developer**, tick **Use the SSH agent** and
   **Integrate with 1Password CLI**. The first makes the agent socket exist,
   which `ssh`, `git push` and commit signing all need; the second lets `op`
   resolve the API keys in `~/.config/op/env`. The SSH key has to be in the
   **Development** vault. See [ssh](../modules/ssh/README.md) and
   [zsh](../modules/zsh/README.md#prerequisites).
2. **Run `dot apply` a second time.** On the first run 1Password was still
   being installed, so `git` left commit signing off, and `dot doctor` says
   `signingkey is set but signing is off`. The second run turns it on. See
   [commit signing](../modules/git/README.md#commit-signing-all-three-keys-or-none).
3. **`gh auth login` and `gcloud auth login`**, for the `dev-cli` module.
   Both tools are installed and signed in to nothing. See
   [the sign-ins](../modules/dev-cli/README.md#the-sign-ins-a-fresh-machine-still-owes-you).
4. **`claude auth login`**, for the `claude-code` module. Every managed key
   is in place, and the CLI still has no credentials. See
   [the one thing no key can settle](../modules/claude-code/README.md#the-one-thing-no-key-can-settle).
5. **Open Raycast and Stats once**, for the `apps` module, and turn on each
   one's own "launch at login". Until then Raycast has no hotkey and Stats
   has no menu bar item. See [the one check](../modules/apps/README.md#the-one-check).
6. **Xcode, for the `ios` module only.** Run
   `xcodes install --latest --select --experimental-unxip` (it needs an
   Apple ID and `sudo`), then `dot apply` again to fetch the simulators and
   the `swiftlint` CLI. To build to a real device, also sign in once under
   **Xcode > Settings > Accounts**. See
   [first time on a machine](../modules/ios/README.md#first-time-on-a-machine).

`dot doctor` may ask for a few more things that depend on the machine rather
than the repo: a login shell that is not zsh, FileVault or the firewall
turned off, a default browser, or a colima VM not yet started. Each warning
prints the command or the System Settings path that fixes it.

## Verify

```sh
dot doctor
```

It should end on *Everything looks right.* Any warning left names the module
and the fix; `dot doctor --verbose` shows every check, including the ones
that passed.

## Hand-testing the installer

CI runs `install.sh` on a fresh runner, but that runner already has the
Command Line Tools and Homebrew, so steps 1 and 2 only ever take their
"already installed" branch there
([what CI does not run](development.md#what-ci-does-not-run)). A new Mac is
the one chance to test them, so watch for this:

- **Step 1** prints `Installing Xcode Command Line Tools (click Install in
  the dialog)`, a dialog opens, and dots appear until it finishes. Once you
  click Install the dots should stop by themselves and the run go on to
  step 2. It gives up after 30 minutes with `Timed out waiting for Command
  Line Tools.`
- **Step 2** prints `Installing Homebrew (it will ask for your password)`,
  asks for the password once, installs without further questions, and
  prints `Homebrew at /opt/homebrew`.

If either goes wrong, note what it printed and fix `install.sh`; it shares
no code with the rest of the repo, for the reason in
[design.md](design.md#why-does-installsh-share-no-code).
