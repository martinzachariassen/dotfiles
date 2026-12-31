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

1. **Check that you can sign in to 1Password without this Mac**: the password
   and the Secret Key from the Emergency Kit, or another device that is signed
   in. The SSH key that reaches GitHub and signs commits is only there. Check
   the same for your Apple ID and for GitHub's second factor.
2. **Run `dot doctor` and read the `unmanaged` line.** It lists packages
   installed by hand that no Brewfile names, so the next machine will not
   get them. Add the ones you want to a module Brewfile and commit. Why the
   list exists:
   [packages nothing names](architecture.md#looking-the-other-way-packages-nothing-names).
3. **Commit and push the checkout.**
   `git -C ~/Developer/personal/dotfiles status` should show a clean tree
   that is not ahead of its upstream. Anything else exists only on this disk.
4. **Do the same for every other repo.** `dot doctor` looks only at this one.
   In each of the others:

   ```sh
   git status --short                              # not committed
   git stash list                                  # stashed
   git log --branches --not --remotes --oneline    # not pushed
   ```

   A squash-merged branch shows up in the last one too, though its work is
   safe. A repo with no remote exists only on this disk.
5. **Copy what is in no repo**: folders without a `.git`, files a `.gitignore`
   hides, private keys such as App Store Connect's `.p8` (Apple lets you
   download it once), and your home folders if iCloud does not hold them.
   Claude Code's sessions and memory are in `~/.claude/projects`, and settings
   of your own in `~/.claude/settings.json`.
6. **Copy `~/.config/zsh/local.zsh`** if it exists. It is sourced by
   `.zshrc` and never tracked, so it holds this machine's own shell lines.
   The same goes for `~/.ssh/config.local`, which ssh reads before the
   tracked config.
7. **Keep a copy of `~/.config/dotfiles/config.toml`.** It holds the module
   list and any `[settings.<module>]` values you chose here. To reuse it, put
   it back at `~/.config/dotfiles/config.toml` on the new Mac before running
   the installer, and the wizard is skipped. See
   [configuration.md](configuration.md#the-file).
8. **Look through `~/.local/state/dotfiles/backups/`.** It holds every
   file `dot apply` moved out of the way of a link, one folder per run, and
   nothing ever removes it. If you never went back for one of them, now is
   the last chance.
9. **Take this Mac off GitHub.** Delete both entries for `~/.ssh/claude_github`
   under <https://github.com/settings/keys>, since that key has no passphrase,
   and remove any self-hosted runner from its repo's settings.

## Install

```sh
curl -fsSL https://raw.githubusercontent.com/martinzachariassen/dotfiles/main/install.sh | bash
```

That is this repo's own address; from a fork, use [the fork's
command](adopting.md#fork-and-install). It installs the Command Line Tools,
Homebrew and bash 5, clones the repo and starts the wizard (unless a config is
already in place), then the first `dot apply` runs on its own. The wizard asks
for your GitHub username and takes the signing key from the keys registered
there as *signing* keys. If it lists several, pick the one in 1Password, never
one made for Claude Code: commits are signed through 1Password, and fail with a
key it does not hold. Answer yes when it asks whether the key is in 1Password;
see [identity](configuration.md#identity). Then open a new terminal window, so
the shell picks up `~/.local/bin` and the `dot` shim.

With the `work-apps` module, stay near the keyboard: Office, Teams and Company
Portal are installer packages, and macOS can ask for your password while they
install. If the employer already put another version of one of the apps on the Mac, the
run ends with `cask <name> did not install`; move that app out of
`/Applications`, then run `dot apply` again.

## The manual steps

It takes a while, and a Mac that goes to sleep stalls it: run `caffeinate -dims`
in a second window. While it runs, macOS asks which app should open each file type VS Code takes
over, up to 16 dialogs. Click *Use "Code"* in each; the run does not wait for
them.

The first `dot apply` installs every package and links every file, then ends
with warnings: several things still do not work, because they need a
password, a click or an Apple ID. With the `ios` module it also ends with a
problem and exit status 1, because no Xcode is selected yet. Each of them is reported by `dot doctor`
until it is done; the full list of those checks is
[Installed is not set up](architecture.md#installed-is-not-set-up).

Before it ends, `dot apply` goes through most of them with you under *Finish
setting up*: 1Password, `gh`, Claude's key on GitHub, `claude`, the
Claude app, `gcloud`, `az`, the firewall, `colima` and Xcode. Answer yes or skip; a
skipped step comes back on the next `dot apply`. The list below is the same
steps by hand, plus what the run cannot do for you. Do them in this order, since the later ones lean on the
earlier ones.

With a config you put back, copy `~/.config/zsh/local.zsh` and
`~/.ssh/config.local` back too.

1. **1Password.** Open the app and sign in. Then in
   **1Password > Settings > Developer**, tick **Use the SSH agent** and
   **Integrate with 1Password CLI**. The first makes the agent socket exist,
   which `ssh`, `git push` and commit signing all need; the second lets `op`
   resolve any API key you add to `~/.config/op/env`. The SSH key has to be in the
   **Development** vault. See [ssh](../modules/ssh/README.md) and
   [zsh](../modules/zsh/README.md#prerequisites).

   Commit signing is already on: the `git` module installs 1Password before
   it writes its config. If `dot doctor` reports signing off or
   `config.local` missing, the 1Password install failed; run `dot apply`
   again. See
   [commit signing](../modules/git/README.md#commit-signing-all-three-keys-or-none).
   The installer cloned this repo over HTTPS, which does not use that key. To
   push from it, with your own address if this is a fork:

   ```sh
   git -C ~/Developer/personal/dotfiles remote set-url origin git@github.com:martinzachariassen/dotfiles.git
   ```
2. **`gh auth login --git-protocol ssh --skip-ssh-key` and `gcloud auth login --update-adc`**,
   for the `dev-cli` module. With HTTPS, `gh` offers to write a credential
   helper to the global git config, which is a link into this repo.
   Both tools are installed and signed in to nothing. See
   [the sign-ins](../modules/dev-cli/README.md#the-sign-ins-a-fresh-machine-still-owes-you).
3. **`claude auth login`**, for the `claude-code` module. Every managed key
   is in place, and the CLI still has no credentials. See
   [the one thing no key can settle](../modules/claude-code/README.md#the-one-thing-no-key-can-settle).
   Then sign the Context7 plugin's server in through `/mcp` inside `claude`. See
   [plugins](../modules/claude-code/README.md#plugins).
   If you put back a config with `git_key = true`, the wizard never ran and
   there is no key yet: [make it](how-to.md#let-claude-code-commit-with-the-screen-locked)
   and run `dot apply` again. With a key from there or from the wizard, add
   `~/.ssh/claude_github.pub` on GitHub as both an Authentication Key and a
   Signing Key; `dot doctor` warns until it has both. See
   [how-to](how-to.md#let-claude-code-commit-with-the-screen-locked).
4. **Turn on "launch at login" for Raycast and Stats**, for the `apps`
   module. `dot apply` opens both once; click **Open** if macOS asks. The
   switch is in each one's own setup window; Raycast also asks for its hotkey
   there. Until then Raycast has no hotkey and Stats has no menu bar item after
   a restart. See [what apply does](../modules/apps/README.md#what-apply-does).
5. **Set up the Claude app**, for the `apps` module. Its other settings come from
   `dot apply`, once the app is quit. These are yours to give, in its Settings:
   - sign in, and turn on starting at login;
   - Remote Control: choose **Continue and start** and pin `~/Developer`. Leave
     Worktree and **Allow sessions with no folder** off;
   - appearance: System, so the theme follows light and dark.

   Anyone with your account or phone can then run commands in that folder, so
   turn on **Require trusted devices** for the account too. `dot doctor` warns
   until Remote Control is on, or turned off in the app. See
   [the Claude app](../modules/apps/README.md#the-claude-app).
6. **`colima start`**, for the `containers` module. Until the VM exists,
   `docker` has nothing to talk to. See
   [containers](../modules/containers/README.md).
7. **`az login`, then fetch the clusters, for the `cloud-k8s` module.**
   `aks-creds <resource-group> <cluster>` for each AKS cluster, and
   `gke-creds <project> <location> <cluster>` for each GKE one.
   The names are not in the repo. See
   [using it](../modules/cloud-k8s/README.md#using-it).
8. **Xcode, for the `ios` module only.** Say yes to it in `dot apply`, or run
   `xcodes install --latest --select --experimental-unxip` (it needs an
   Apple ID and `sudo`), then `dot apply` again to fetch the simulators and
   the `swiftlint` CLI. One from the App Store works too: `dot apply` asks
   about its licence and your password, and does the rest. To build to a real device, also sign in once under
   **Xcode > Settings > Accounts**. See
   [first time on a machine](../modules/ios/README.md#first-time-on-a-machine).

`dot doctor` may ask for a few more things that depend on the machine rather
than the repo: a login shell that is not zsh, FileVault or the firewall
turned off, a browser other than Safari holding links, or macOS set to hold
new versions back. Each warning prints the command or the System Settings path that
fixes it.

## Verify

```sh
dot doctor
```

It should end on *Everything looks right.* Any warning left names the module
and the fix; `dot doctor --verbose` shows every check, including the ones
that passed.

## Hand-testing the installer

A weekly workflow runs `install.sh` on a fresh runner, but that runner already
has the Command Line Tools and Homebrew, so steps 1 and 2 only ever take their
"already installed" branch there
([what make check does not run](development.md#what-make-check-does-not-run)).
A new Mac is the one chance to test them, so watch for this:

- **Step 1** prints `Installing Xcode Command Line Tools (click Install in the
  dialog)`, a dialog opens, and a progress line runs until it finishes (dots,
  where no line can be drawn). Once you click Install it should stop by itself
  and the run go on to step 2. It gives up after 30 minutes with `Timed out
  waiting for Command Line Tools.`
- **Step 2** prints `Installing Homebrew (it will ask for your password)`,
  asks for the password once, installs without further questions, and
  prints `Homebrew at /opt/homebrew`.

If either goes wrong, note what it printed and fix `install.sh`; it shares
no code with the rest of the repo, for the reason in
[design.md](design.md#why-does-installsh-share-no-code).
