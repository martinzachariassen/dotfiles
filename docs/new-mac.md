# A new Mac

How to move to a new machine: what to save from the old one, how to install, the
steps only you can take, and how to know you are done.

Not yet walked through on a real Mac: this page was written from the code. Replace
this line with the date of the first real walk-through.

[Before wiping the old Mac](#before-wiping-the-old-mac) · [Install](#install) ·
[The manual steps](#the-manual-steps) · [Verify](#verify) ·
[Hand-testing the installer](#hand-testing-the-installer)

## Before wiping the old Mac

What the repo manages comes back on its own. This is the rest.

1. **Check that you can sign in to 1Password without this Mac**: with the password
   and the Secret Key from the Emergency Kit, or on another device. The SSH key that
   reaches GitHub and signs commits is only there. Check your Apple ID and GitHub's
   second factor too.
2. **Read the `unmanaged` line in `dot doctor`.** It lists packages you installed by
   hand, which the next Mac will not get. Add the ones you want to a module's
   Brewfile. See
   [packages nothing names](architecture.md#looking-the-other-way-packages-nothing-names).
3. **Commit and push this checkout, and every other repo.** In each:

   ```sh
   git status --short                              # not committed
   git stash list                                  # stashed
   git log --branches --not --remotes --oneline    # not pushed
   ```

   A squash-merged branch shows up in the last one too, though its work is safe. A
   repo with no remote exists only on this disk.
4. **Copy what is in no repo:**
   - folders without a `.git`, files a `.gitignore` hides, and your home folders if
     iCloud does not hold them;
   - private keys, such as App Store Connect's `.p8`, which Apple lets you download
     once;
   - `~/.claude/projects`, with Claude Code's sessions and memory, and settings of your
     own in `~/.claude/settings.json`;
   - `~/.config/zsh/local.zsh` and `~/.ssh/config.local`, this machine's own lines;
   - `~/.config/dotfiles/config.toml`, with your modules and settings.
5. **Look through `~/.local/state/dotfiles/backups/`**, the files `dot apply` once
   moved out of the way. This is the last chance to get one back.
6. **Take this Mac off GitHub.** Delete both entries for `~/.ssh/claude_github` under
   <https://github.com/settings/keys>, since that key has no passphrase, and remove
   any self-hosted runner from its repo's settings.

## Install

To reuse your old `config.toml`, put it at `~/.config/dotfiles/config.toml` first; the
wizard is then skipped. Put `local.zsh` and `config.local` back too. Then:

```sh
curl -fsSL https://raw.githubusercontent.com/martinzachariassen/dotfiles/main/install.sh | bash
```

That is this repo's own address; from a fork, use
[the fork's command](adopting.md#fork-and-install). It installs the Command Line Tools,
Homebrew and bash 5, clones the repo, starts the wizard and runs the first
`dot apply`.

- **Keep the Mac awake:** run `caffeinate -dims` in a second window.
- **The signing key:** if the wizard lists several, pick the one in 1Password, never
  one made for Claude Code. See [identity](configuration.md#identity).
- **File types:** macOS asks which app should open each type VS Code takes over, up to
  16 dialogs. Click *Use "Code"* in each; the run does not wait.
- **With `work-apps`, stay near the keyboard:** macOS can ask for your password. If your
  employer already installed one of the apps, the run can end with
  `cask <name> did not install`; move that app out of `/Applications` and run
  `dot apply` again.

Open a new terminal window afterwards, so the shell finds `dot`.

## The manual steps

The first run ends with warnings, because some things need a password, a click or an
Apple ID. With the `ios` module it also ends with exit status 1, since no Xcode is
selected yet. That is expected.

`dot apply` offers to go through most of them under *Finish setting up*. A step you skip
comes back on the next run. Below are the same steps by hand, plus those the run cannot
do. Take them in order, and only for modules you have.

1. **1Password** (`ssh`, `git`). Sign in. Under **1Password > Settings > Developer**, tick
   **Use the SSH agent**, which `git push` and commit signing need, and **Integrate with
   1Password CLI**, which [API keys](../modules/zsh/README.md#prerequisites) need. The
   key must be in the vault named **Development**; see [ssh](../modules/ssh/README.md).

   The installer cloned this repo over HTTPS. To push with your key, use your own address
   if this is a fork:

   ```sh
   git -C ~/Developer/personal/dotfiles remote set-url origin git@github.com:martinzachariassen/dotfiles.git
   ```
2. **GitHub and Google Cloud** (`dev-cli`). Keep the options: with HTTPS, `gh` would write
   to a git config that is a link into this repo.

   ```sh
   gh auth login --git-protocol ssh --skip-ssh-key
   gcloud auth login --update-adc
   ```
3. **Claude Code** (`claude-code`). Run `claude auth login`, then `/mcp` inside `claude` to
   sign in to Context7. With `git_key = true`, add `~/.ssh/claude_github.pub` on GitHub as
   both an Authentication Key and a Signing Key. If you put back an old config, there is
   no key yet: [make it](how-to.md#let-claude-code-commit-with-the-screen-locked).
4. **Raycast and Stats** (`apps`). `dot apply` opens both once; click **Open** if macOS
   asks. Turn on "launch at login" in each, and choose Raycast's hotkey.
5. **The Claude app** (`apps`). Quit it before `dot apply`, so its settings can be written.
   Then, in its Settings:
   - sign in, and turn on starting at login;
   - Remote Control: choose **Continue and start** and add each repo, not `~/Developer`:
     a session starts in the folder you pick. Leave Worktree and **Allow sessions with no
     folder** off;
   - appearance: System, so the theme follows light and dark.

   Anyone with your account or phone can then run commands in those folders, so turn on
   **Require trusted devices** for the account too. You can also turn Remote Control off;
   `dot doctor` warns until you choose. See
   [the Claude app](../modules/apps/README.md#the-claude-app).
6. **Docker** (`containers`). Run `colima start`.
7. **VS Code** (`vscode`). Leave Settings Sync off when VS Code offers it. If it is on,
   turn it off: gear > **Settings Sync is On** > **Turn Off**. Leave the box about cloud
   data unticked until every Mac of yours has the module. See
   [Settings Sync](../modules/vscode/README.md#settings-sync).
8. **Kubernetes** (`cloud-k8s`). Run `az login`, then `aks-creds <resource-group> <cluster>`
   or `gke-creds <project> <location> <cluster>` for each cluster. See
   [setting it up](../modules/cloud-k8s/README.md#setting-it-up).
9. **Xcode** (`ios`). Say yes to it in `dot apply`, or run
   `xcodes install --latest --select --experimental-unxip`, then `dot apply` again for the
   simulators. One from the App Store works too. To build to a real device, sign in under
   **Xcode > Settings > Accounts**. See
   [first time on a machine](../modules/ios/README.md#first-time-on-a-machine).

## Verify

```sh
dot doctor
```

It should end on *Everything looks right.* Any warning left names the module and the
fix. Some depend on the Mac and not on the repo: the login shell, FileVault, the
firewall, the default browser or automatic macOS updates.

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
