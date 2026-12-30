#!/usr/bin/env bash
set -euo pipefail

REPO_URL="${DOTFILES_REPO:-https://github.com/martinzachariassen/dotfiles.git}"
REPO_DIR="${DOTFILES_DIR:-$HOME/Developer/personal/dotfiles}"

BREW_PREFIX="${DOTFILES_BREW_PREFIX:-/opt/homebrew}"

TOTAL_STEPS=5
step() {
  printf '==> [%s/%s] %s\n' "$1" "$TOTAL_STEPS" "$2"
}

# The path outlives a macOS upgrade that removed the tools it points at.
clt_ready() {
  clt=$(xcode-select -p 2>/dev/null) && [ -x "$clt/usr/bin/git" ]
}

# One spelling for the https, ssh and scp forms of a remote, without credentials.
repo_name() {
  printf '%s\n' "$1" | sed -E -e 's#^[a-z+]+://##' -e 's#^[^/@]*@##' \
    -e 's#^([^/:]+):#\1/#' -e 's#/+$##' -e 's#\.git$##'
}

# Called on the last line, so a download cut short runs nothing.
main() {
  if [ "$#" -gt 0 ]; then
    echo "install.sh takes no arguments, and got: $*" >&2
    echo "  It always installs. On a Mac that already has Homebrew, a config and" >&2
    echo "  a clone, bin/dot apply --dry-run shows what dot apply would do." >&2
    exit 1
  fi

  case $REPO_DIR in
    /*) ;;
    *) REPO_DIR=$PWD/$REPO_DIR ;;
  esac
  REPO_DIR=${REPO_DIR%/}
  # The same characters the library refuses, asked before anything is installed.
  case $REPO_DIR in
    *[\"\`\$\\]* | *$'\t'* | *$'\n'*)
      echo "The repo cannot live at a path with \" \` \$ \\ tab or newline in it:" >&2
      echo "  $REPO_DIR" >&2
      echo "  Set DOTFILES_DIR to another path, then re-run this script." >&2
      exit 1
      ;;
  esac
  # As they have to be typed, since a path may hold spaces.
  repo_q=$(printf '%q' "$REPO_DIR")
  dot_q=$(printf '%q' "$REPO_DIR/bin/dot")

  echo "==> dotfiles bootstrap"
  echo "    repo: $REPO_URL"
  echo "    into: $REPO_DIR"
  echo "    plan: 1 Xcode tools  2 Homebrew  3 bash 5  4 clone  5 dot apply"
  echo

  [ "$(uname -s)" = "Darwin" ] || {
    echo "This is macOS only." >&2
    exit 1
  }
  [ "$(id -u)" -ne 0 ] || {
    echo "Do not run this as root." >&2
    exit 1
  }
  [ "$(uname -m)" = "arm64" ] || {
    if [ "$(sysctl -n hw.optional.arm64 2>/dev/null)" = 1 ]; then
      echo "This terminal runs under Rosetta, so this Mac looks like an Intel one." >&2
      echo "  Turn off \"Open using Rosetta\" for it, or run: arch -arm64 /bin/bash" >&2
      echo "  Then re-run this script." >&2
      exit 1
    fi
    echo "This is Apple Silicon only; this Mac reports $(uname -m)." >&2
    exit 1
  }

  MACOS_FLOOR=15
  if macos=$(sw_vers -productVersion 2>/dev/null); then
    case "${macos%%.*}" in
      '' | *[!0-9]*) ;;
      *)
        if [ "${macos%%.*}" -lt "$MACOS_FLOOR" ]; then
          echo "Warning: macOS $macos is older than $MACOS_FLOOR." >&2
          echo "  Homebrew has no prebuilt bottles for it, so every package compiles" >&2
          echo "  from source. Expect hours, and expect some of it to fail." >&2
          echo "  Ctrl-C now to stop; continuing in 10 seconds." >&2
          sleep 10
        fi
        ;;
    esac
  fi

  if clt_ready; then
    step 1 "Xcode Command Line Tools already installed"
  else
    step 1 "Installing Xcode Command Line Tools (click Install in the dialog)"
    if ! reason=$(xcode-select --install 2>&1); then
      echo "Could not start the Command Line Tools installer:" >&2
      echo "  $reason" >&2
      echo "  Look in System Settings > General > Software Update, or point back to" >&2
      echo "  the default tools with: sudo xcode-select --reset" >&2
      echo "  Then re-run this script." >&2
      exit 1
    fi
    echo "    Waiting for it to finish. Ctrl-C is safe; re-run this script to go on."

    attempts=0
    max_attempts=180
    until clt_ready; do
      attempts=$((attempts + 1))
      if [ "$attempts" -ge "$max_attempts" ]; then
        echo
        echo "Timed out waiting for Command Line Tools." >&2
        echo "  Finish the dialog, then re-run this script. If it has finished, run" >&2
        echo "  this first: sudo xcode-select --reset" >&2
        exit 1
      fi
      printf '.'
      sleep 10
    done
    echo
  fi
  if ! reason=$(git --version 2>&1); then
    echo "The Command Line Tools are installed, but git does not run:" >&2
    echo "  $reason" >&2
    echo "  If it is the licence, accept it with: sudo xcodebuild -license" >&2
    echo "  Then re-run this script." >&2
    exit 1
  fi

  if [ -x "$BREW_PREFIX/bin/brew" ]; then
    step 2 "Homebrew already installed"
  else
    step 2 "Installing Homebrew (it will ask for your password)"

    if ! installer=$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh); then
      echo "Could not download the Homebrew installer." >&2
      echo "  Check the network, then re-run this script." >&2
      exit 1
    fi

    if ! sudo -v; then
      echo "Homebrew needs your password, and an administrator account." >&2
      echo "  Nothing was installed by this step; re-run this script to try again." >&2
      exit 1
    fi
    # Killing the loop orphans its sleep, which would hold a piped run's stdout.
    while sudo -n true; do sleep 50; done >/dev/null 2>&1 &
    keepalive=$!
    # Or bash 3.2 reports the kill below as if something had crashed.
    disown "$keepalive"
    trap 'kill "$keepalive" 2>/dev/null || true' EXIT

    if ! NONINTERACTIVE=1 /bin/bash -c "$installer"; then
      echo "Homebrew's installer failed." >&2
      echo "  Read its output above, then re-run this script." >&2
      exit 1
    fi

    # Before the `exec` below, which runs no EXIT trap.
    kill "$keepalive" 2>/dev/null || true
    trap - EXIT

    if [ ! -x "$BREW_PREFIX/bin/brew" ]; then
      echo "Homebrew's installer finished, but $BREW_PREFIX/bin/brew is not there." >&2
      echo "  Read its output above, then re-run this script." >&2
      exit 1
    fi
  fi
  if ! shellenv=$("$BREW_PREFIX/bin/brew" shellenv); then
    echo "$BREW_PREFIX/bin/brew is there, but does not run." >&2
    echo "  Fix what it says above, then re-run this script." >&2
    exit 1
  fi
  eval "$shellenv"
  echo "    Homebrew at $BREW_PREFIX"

  if brew list --versions bash >/dev/null 2>&1; then
    step 3 "bash 5 already installed"
  else
    step 3 "Installing bash 5 (macOS ships 3.2, from 2007)"
    # Homebrew 6 asks before pulling in a dependency, and under `curl | bash` there
    # is no stdin left to answer with.
    if ! HOMEBREW_NO_ASK=1 brew install bash; then
      echo "Homebrew could not install bash." >&2
      echo "  Read its output above, then re-run this script." >&2
      exit 1
    fi
  fi
  if [ ! -x "$BREW_PREFIX/bin/bash" ]; then
    echo "bash 5 is installed, but $BREW_PREFIX/bin/bash is not there." >&2
    echo "  Link it with: brew link bash" >&2
    echo "  Then re-run this script." >&2
    exit 1
  fi

  if [ -e "$REPO_DIR/.git" ]; then
    step 4 "Updating existing checkout"

    if [ ! -f "$REPO_DIR/bin/dot" ]; then
      echo "$REPO_DIR is a git repo, but not a complete checkout of this one." >&2
      echo "  Move it aside, or set DOTFILES_DIR to another path, then re-run" >&2
      echo "  this script." >&2
      exit 1
    fi
    if ! dirty=$(git -C "$REPO_DIR" status --porcelain --untracked-files=no); then
      echo "git cannot read $REPO_DIR; its reason is above." >&2
      echo "  Fix that, then re-run this script." >&2
      exit 1
    fi
    if [ -n "$dirty" ]; then
      echo "$REPO_DIR has uncommitted changes, so it cannot be updated." >&2
      echo "  See them:      git -C $repo_q status" >&2
      echo "  Then re-run this, or install from what you have:" >&2
      echo "    $dot_q apply" >&2
      exit 1
    fi
    origin=$(repo_name "$(git -C "$REPO_DIR" remote get-url origin 2>/dev/null || true)")
    if [ -n "$origin" ] && [ "$origin" != "$(repo_name "$REPO_URL")" ]; then
      echo "    Note: this checkout follows $origin, and is used as it is." >&2
    fi
    if ! git -C "$REPO_DIR" pull --ff-only; then
      echo "git could not update $REPO_DIR; its reason is above." >&2
      if ! ahead=$(git -C "$REPO_DIR" rev-list --count '@{upstream}..HEAD' 2>/dev/null); then
        echo "  It is not on a branch that follows the remote. To go back to one:" >&2
        echo "    git -C $repo_q switch main" >&2
      elif [ "${ahead:-0}" -gt 0 ]; then
        echo "  It has commits the remote does not:" >&2
        echo "    git -C $repo_q log --oneline --graph -20" >&2
      fi
      echo "  Then re-run this, or install from what you have:" >&2
      echo "    $dot_q apply" >&2
      exit 1
    fi
  # rmdir takes only an empty directory, which is as good as none.
  elif [ -L "$REPO_DIR" ] || { [ -e "$REPO_DIR" ] && ! rmdir "$REPO_DIR" 2>/dev/null; }; then
    echo "$REPO_DIR exists and is not a git checkout. Move it aside first." >&2
    exit 1
  else
    step 4 "Cloning"
    mkdir -p "$(dirname "$REPO_DIR")"
    # Moved into place whole: a clone killed halfway would pass for a checkout.
    partial=$REPO_DIR.partial.$$
    if ! git clone "$REPO_URL" "$partial" || ! mv "$partial" "$REPO_DIR"; then
      echo "Could not clone $REPO_URL." >&2
      echo "  Read the output above, then re-run this script." >&2
      exit 1
    fi
  fi

  step 5 "Handing off to dot apply"
  echo "    It installs the core packages, asks what you want on this machine,"
  echo "    then links your files. It writes a log and tells you where."
  echo

  # Under `curl | bash` stdin is the pipe, so the wizard is handed the terminal.
  # Open it rather than test it: with no controlling terminal macOS still
  # reports /dev/tty readable.
  if ! { : </dev/tty; } 2>/dev/null; then
    echo "No terminal available, so the setup wizard cannot ask anything." >&2
    echo "Run this instead, from a terminal:" >&2
    echo "  $dot_q apply" >&2
    exit 1
  fi

  exec "$BREW_PREFIX/bin/bash" "$REPO_DIR/bin/dot" apply </dev/tty
}

main "$@"
