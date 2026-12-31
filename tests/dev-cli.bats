#!/usr/bin/env bats

load helper

setup() { setup_sandbox; }
remove() {
  run env DOT_ROOT="$DOT_ROOT" HOME="$HOME" \
    XDG_DATA_HOME="$HOME/.local/share" \
    DOT_CONFIG="$DOT_CONFIG" DOT_STATE="$DOT_STATE" DOT_DRY_RUN="${1:-0}" \
    DOT_MODULE=dev-cli DOT_MODULE_DIR="$DOT_ROOT/modules/dev-cli" \
    "$BASH" "$DOT_ROOT/modules/dev-cli/remove.sh"
}

apply() {
  run env PATH="$BIN:$PATH" DOT_ROOT="$DOT_ROOT" HOME="$HOME" \
    DOT_CONFIG="$DOT_CONFIG" DOT_STATE="$DOT_STATE" DOT_DRY_RUN="${1:-0}" \
    DOT_MODULE=dev-cli DOT_MODULE_DIR="$DOT_ROOT/modules/dev-cli" \
    "$BASH" "$DOT_ROOT/modules/dev-cli/apply.sh"
}

with_mise() {
  BIN="$DOT_TMP/bin"
  mkdir -p "$BIN"
  printf '#!/usr/bin/env bash\n%s\n' "$1" >"$BIN/mise"
  chmod +x "$BIN/mise"
}

doctor() {
  run env PATH="${BIN:-$DOT_TMP/bin}:$PATH" DOT_ROOT="$DOT_ROOT" HOME="$HOME" \
    XDG_DATA_HOME="$HOME/.local/share" \
    DOT_CONFIG="$DOT_CONFIG" DOT_STATE="$DOT_STATE" \
    DOT_MODULE=dev-cli DOT_MODULE_DIR="${MODULE_DIR:-$DOT_ROOT/modules/dev-cli}" \
    "$BASH" "$DOT_ROOT/modules/dev-cli/doctor.sh"
}

stub() {
  BIN=${BIN:-$DOT_TMP/bin}
  mkdir -p "$BIN"
  local name
  for name in "$@"; do
    printf '#!/usr/bin/env bash\nexit 0\n' >"$BIN/$name"
    chmod +x "$BIN/$name"
  done
}

fixture_devcli() {
  MODULE_DIR="$DOT_TMP/dev-cli"
  mkdir -p "$MODULE_DIR/data"
  cp -R "$DOT_ROOT/modules/dev-cli/home" "$MODULE_DIR/home"
  cp "$DOT_ROOT/modules/dev-cli/data/npmrc" "$DOT_ROOT/modules/dev-cli/data/mise-lock.awk" "$MODULE_DIR/data/"
  {
    printf '# a fixture, not the shipped table\n\n'
    if (($#)); then printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$@"; fi
  } >"$MODULE_DIR/data/signin.tsv"
}

WIDGET_ROW=(widget widget .config/widget/creds '"token"' 'widget login' 'every widget you own' 35)

npmrc_set() { printf 'min-release-age=7\n' >"$HOME/.npmrc"; }

locked_runtimes() {
  awk -f "$DOT_ROOT/modules/dev-cli/data/mise-lock.awk" \
    "$DOT_ROOT/modules/dev-cli/home/.config/mise/mise.lock"
}

with_runtimes() {
  local tool version
  while read -r tool version; do
    mkdir -p "$HOME/.local/share/mise/installs/$tool/$version"
  done < <(locked_runtimes)
}

@test "apply: mise's own output is kept, and the run closes on its own line" {
  with_mise 'printf "installing node\ninstalling python\n"; exit 0'

  apply
  [ "$status" -eq 0 ]
  [[ $output == *"installing node"* ]]
  [[ $output == *"installing python"* ]]
  [[ $(grep 'installing node' <<<"$output") =~ ^[[:space:]]{4,} ]]
  says mise 'runtimes installed'
}

@test "apply: mise's count and the runtime under way become the progress line" {
  local fs=$'\037'
  export DOT_UI_RECORDS=1
  with_mise 'cat <<EOF
mise by @jdx – installing 11 tools
mise ████████░░░░░░░░ 5/11 · 9.0s
  gradle@9.7.1   downloading  3.2s  19.3/151.4 MB · 7.6 MB/s
  go@1.27.4      downloading  9.0s
  4 queued
mise ✓ just@1.59.0   1.2s  just-1.59.0.tar.gz
mise WARN something to read
EOF'
  apply
  [[ $output == *"at${fs}5${fs}11${fs}count${fs}gradle 9.7.1"* ]]
  [[ $output != *"count${fs}go "* && $output != *queued* ]]
  [[ $output == *'just 1.59.0 installed'* ]]
  [[ $output == *'WARN something to read'* ]]
}

@test "apply: mise installs from the lock, never resolving a version itself" {
  with_mise "printf '%s\\n' \"\$*\" >'$DOT_TMP/mise-args'; exit 0"

  apply
  [ "$status" -eq 0 ]
  [[ $(cat "$DOT_TMP/mise-args") == "-C $HOME install --locked "* ]]
}

@test "lock: every runtime config.toml asks for is in mise.lock" {
  local tool missing=()
  while IFS= read -r tool; do
    [[ -z $tool ]] && continue
    grep -qxF "[[tools.$tool]]" "$DOT_ROOT/modules/dev-cli/home/.config/mise/mise.lock" ||
      missing+=("$tool")
  done < <(toml_list "$DOT_ROOT/modules/dev-cli/home/.config/mise/config.toml" 'tools.keys()')
  [ ${#missing[@]} -eq 0 ] || {
    echo "not in mise.lock: ${missing[*]} -- run: mise lock --global (in the repo)"
    return 1
  }
}

@test "apply: a mise that fails takes the hook down with it" {
  with_mise 'echo "could not resolve node@20"; exit 1'

  apply
  [ "$status" -ne 0 ]
  [[ $output == *"could not resolve"* ]]
  [[ $output != *"runtimes installed"* ]]
}

@test "apply: a dry run names the file it would read and installs nothing" {
  with_mise 'printf "SHOULD NOT RUN\n"; exit 0'
  local before
  before=$(home_snapshot)

  apply 1
  [ "$status" -eq 0 ]
  says runtime 'node '
  [[ $output != *"SHOULD NOT RUN"* ]]
  [ "$(home_snapshot)" = "$before" ]
}

@test "apply: no mise at all is a failure that names the cause" {
  BIN="$DOT_TMP/empty-bin"
  mkdir -p "$BIN"
  run env PATH="$BIN" DOT_ROOT="$DOT_ROOT" HOME="$HOME" \
    DOT_CONFIG="$DOT_CONFIG" DOT_STATE="$DOT_STATE" DOT_DRY_RUN=0 \
    DOT_MODULE=dev-cli DOT_MODULE_DIR="$DOT_ROOT/modules/dev-cli" \
    "$BASH" "$DOT_ROOT/modules/dev-cli/apply.sh"
  [ "$status" -ne 0 ]
  [[ $output == *"Brewfile line did not apply"* ]]
}

@test "doctor: a credential store on disk is a CLI that is signed in" {
  npmrc_set
  with_mise 'exit 0'
  with_runtimes
  stub widget
  fixture_devcli "${WIDGET_ROW[@]}"
  mkdir -p "$HOME/.config/widget"
  printf '{"token": "abc"}\n' >"$HOME/.config/widget/creds"

  doctor
  [ "$status" -eq 0 ]
  says widget 'signed in'
}

@test "doctor: a store that survived a logout is not a sign-in" {
  npmrc_set
  with_mise 'exit 0'
  with_runtimes
  stub widget
  fixture_devcli "${WIDGET_ROW[@]}"
  mkdir -p "$HOME/.config/widget"
  printf '{"usage": 12, "clientId": "not-a-credential"}\n' >"$HOME/.config/widget/creds"

  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"widget login"* ]]
}

@test "doctor: the pattern is matched inside a store that is not text" {
  npmrc_set
  with_mise 'exit 0'
  with_runtimes
  stub widget
  fixture_devcli "${WIDGET_ROW[@]}"
  mkdir -p "$HOME/.config/widget"
  printf 'SQLite format 3\000\000\001{"token": "abc"}\000\000\n' \
    >"$HOME/.config/widget/creds"

  doctor
  [ "$status" -eq 0 ]
  says widget 'signed in'
}

@test "doctor: the table has seven columns on every row" {
  local line
  while IFS= read -r line; do
    [[ -n $line && $line != '#'* ]] || continue
    [ "$(awk -F'\t' '{ print NF }' <<<"$line")" -eq 7 ] || {
      echo "not seven columns: $line"
      return 1
    }
  done <"$DOT_ROOT/modules/dev-cli/data/signin.tsv"
}

@test "doctor: every shipped row's pattern is an ERE grep accepts" {
  local cmd pattern
  while IFS=$'\t' read -r cmd _ _ pattern _; do
    [[ -n $cmd && $cmd != '#'* ]] || continue
    printf '\n' | grep -qaE -- "$pattern" || [ "$?" -eq 1 ] || {
      echo "$cmd has a pattern grep will not compile: $pattern"
      return 1
    }
  done <"$DOT_ROOT/modules/dev-cli/data/signin.tsv"
}

@test "doctor: no mise still runs every sign-in check" {
  local dir f path='' nomise="$DOT_TMP/nomise" dirs
  mkdir -p "$nomise"
  IFS=: read -ra dirs <<<"$PATH"
  for dir in "${dirs[@]}"; do
    if [[ -x $dir/mise ]]; then
      for f in "$dir"/*; do
        if [[ ${f##*/} != mise ]]; then ln -sf "$f" "$nomise/"; fi
      done
    else
      path+=":$dir"
    fi
  done
  stub widget
  fixture_devcli "${WIDGET_ROW[@]}"

  run env PATH="$BIN:$nomise$path" DOT_ROOT="$DOT_ROOT" HOME="$HOME" \
    XDG_DATA_HOME="$HOME/.local/share" \
    DOT_CONFIG="$DOT_CONFIG" DOT_STATE="$DOT_STATE" \
    DOT_MODULE=dev-cli DOT_MODULE_DIR="$MODULE_DIR" \
    "$BASH" "$DOT_ROOT/modules/dev-cli/doctor.sh"
  [ "$status" -eq 1 ]
  [[ $output == *"mise"*"not installed"* ]]
  [[ $output == *"widget login"* ]]
}

@test "doctor: every runtime at the version mise.lock pins is green" {
  npmrc_set
  with_mise 'exit 0'
  with_runtimes

  doctor
  [[ $output =~ [0-9]+\ runtimes\ match\ mise.lock ]]
}

@test "doctor: a runtime installed at another version than the lock pins fails, naming both" {
  npmrc_set
  with_mise 'exit 0'
  with_runtimes
  local tool version
  read -r tool version < <(locked_runtimes)
  mv "$HOME/.local/share/mise/installs/$tool/$version" "$HOME/.local/share/mise/installs/$tool/0.0.0-older"

  doctor
  [ "$status" -ne 0 ]
  [ "$status" -ne "$DOT_STATUS_WARN" ]
  [[ $output == *"not installed at the version mise.lock pins: $tool $version"* ]]
}

@test "doctor: a lock it cannot read is a warning, never green" {
  npmrc_set
  with_mise 'exit 0'
  fixture_devcli
  : >"$MODULE_DIR/home/.config/mise/mise.lock"

  doctor
  [[ $output == *"runtimes"*"could not be checked"* ]]
  [[ $output != *"match mise.lock"* ]]
}

@test "doctor: a CLI with no credentials names the login command" {
  npmrc_set
  with_mise 'exit 0'
  with_runtimes
  stub widget
  fixture_devcli widget widget .config/widget/creds '"token"' 'widget login --scopes all' 'the widgets'

  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"widget login --scopes all"* ]]
}

@test "doctor: what the missing sign-in costs is printed, not just filed" {
  npmrc_set
  with_mise 'exit 0'
  with_runtimes
  stub widget
  fixture_devcli "${WIDGET_ROW[@]}"

  doctor
  [[ $output == *"every widget you own"* ]]
}

@test "doctor: every shipped row says what it costs" {
  local cmd costs
  while IFS=$'\t' read -r cmd _ _ _ _ costs; do
    [[ -n $cmd && $cmd != '#'* ]] || continue
    [ -n "$costs" ] || {
      echo "$cmd has no column 6"
      return 1
    }
  done <"$DOT_ROOT/modules/dev-cli/data/signin.tsv"
}

@test "doctor: the path it looked at is named, because that is the weak half" {
  npmrc_set
  with_mise 'exit 0'
  with_runtimes
  stub widget
  fixture_devcli "${WIDGET_ROW[@]}"

  doctor
  [[ $output == *".config/widget/creds"* ]]
}

@test "doctor: a CLI this machine does not have is not a row it must answer" {
  npmrc_set
  with_mise 'exit 0'
  with_runtimes
  fixture_devcli "${WIDGET_ROW[@]}"

  doctor
  [ "$status" -eq 0 ]
  [[ $output != *widget* ]]
}

@test "doctor: an empty credential file is not a sign-in" {
  npmrc_set
  with_mise 'exit 0'
  with_runtimes
  stub widget
  fixture_devcli "${WIDGET_ROW[@]}"
  mkdir -p "$HOME/.config/widget"
  : >"$HOME/.config/widget/creds"

  doctor
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *"widget login"* ]]
}

@test "doctor: comments and blank lines in the table are not CLIs" {
  npmrc_set
  with_mise 'exit 0'
  with_runtimes
  fixture_devcli

  doctor
  [ "$status" -eq 0 ]
}

@test "remove: says nothing on a machine that never enabled the module" {
  remove
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

linked_mise() {
  mkdir -p "$HOME/.config/mise"
  ln -s "$DOT_ROOT/modules/dev-cli/home/.config/mise/config.toml" "$HOME/.config/mise/config.toml"
}

@test "remove: a mise this module never set up is not mentioned" {
  mkdir -p "$HOME/.local/share/mise/installs/node/20.0.0" "$HOME/.config/mise"
  printf '[tools]\n' >"$HOME/.config/mise/config.toml"

  remove
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "remove: names the mise tree, and refuses to delete it" {
  linked_mise
  mkdir -p "$HOME/.local/share/mise/installs/node/20.0.0/bin"
  printf 'a real binary\n' >"$HOME/.local/share/mise/installs/node/20.0.0/bin/node"

  remove
  [ "$status" -eq "$DOT_STATUS_WARN" ]
  [[ $output == *".local/share/mise"* ]]
  [[ $output == *"mise implode"* ]]
  [ -f "$HOME/.local/share/mise/installs/node/20.0.0/bin/node" ]
}

@test "remove: honours MISE_DATA_DIR, which is where mise would have put it" {
  local elsewhere="$HOME/custom-mise"
  linked_mise
  mkdir -p "$elsewhere"
  run env DOT_ROOT="$DOT_ROOT" HOME="$HOME" MISE_DATA_DIR="$elsewhere" \
    XDG_DATA_HOME="$HOME/.local/share" DOT_DRY_RUN=0 \
    DOT_MODULE=dev-cli DOT_MODULE_DIR="$DOT_ROOT/modules/dev-cli" \
    "$BASH" "$DOT_ROOT/modules/dev-cli/remove.sh"
  [[ $output == *"custom-mise"* ]]
}

@test "remove: a dry run prints the same words and writes nothing" {
  mkdir -p "$HOME/.local/share/mise"
  linked_mise
  local before real
  before=$(home_snapshot)

  remove
  real=$output

  remove 1
  [ "$output" = "$real" ]
  [ "$(home_snapshot)" = "$before" ]
}

@test "apply: runtimes the lock names, already on disk, are not installed again" {
  with_mise "printf 'MISE-RAN\\n'; exit 0"
  with_runtimes

  XDG_DATA_HOME="$HOME/.local/share" apply
  [ "$status" -eq 0 ]
  [[ $output =~ [0-9]+\ runtimes\ match\ mise.lock ]]
  [[ $output != *MISE-RAN* ]]
}

@test "apply: mise's lines for runtimes already installed are dropped" {
  with_mise 'printf "mise node@26 already installed\nmise installing python\n"; exit 0'
  apply
  [ "$status" -eq 0 ]
  [[ $output == *"installing python"* ]]
  [[ $output != *"already installed"* ]]
}

@test "apply: what a tool says of its own version is dropped, and a warning is not" {
  with_mise 'printf "mise node@26.10.0 v26.10.0\nmise WARN  HTTP GET https://x@y failed\n"; exit 0'
  apply
  [ "$status" -eq 0 ]
  [[ $output != *"v26.10.0"* ]]
  [[ $output == *"HTTP GET"* ]]
}

@test "apply: a machine with no ~/.npmrc gets the release-age line, readable by its owner only" {
  with_mise 'exit 0'

  apply
  [ "$status" -eq 0 ]
  [ "$(cat "$HOME/.npmrc")" = "min-release-age=7" ]
  [ "$(stat -f '%Lp' "$HOME/.npmrc")" = 600 ]
  [ ! -L "$HOME/.npmrc" ]
}

@test "apply: the user's own ~/.npmrc lines and mode survive, and the new line starts on its own" {
  with_mise 'exit 0'
  printf '//registry.npmjs.org/:_authToken=${NPM_TOKEN}' >"$HOME/.npmrc"
  chmod 640 "$HOME/.npmrc"

  apply
  [ "$(sed -n 1p "$HOME/.npmrc")" = '//registry.npmjs.org/:_authToken=${NPM_TOKEN}' ]
  [ "$(sed -n 2p "$HOME/.npmrc")" = "min-release-age=7" ]
  [ "$(stat -f '%Lp' "$HOME/.npmrc")" = 640 ]
}

@test "apply: a value the user chose is theirs, named and never overwritten" {
  with_mise 'exit 0'
  printf 'min-release-age = 2\n' >"$HOME/.npmrc"

  apply
  [ "$status" -eq 0 ]
  [ "$(cat "$HOME/.npmrc")" = "min-release-age = 2" ]
  [[ $output == *"min-release-age=2, not 7"* ]]
}

@test "apply: a ~/.npmrc that already holds the line is not written again" {
  with_mise 'exit 0'
  printf 'min-release-age=7\n' >"$HOME/.npmrc"
  local before
  before=$(stat -f '%m %i' "$HOME/.npmrc")

  apply
  says npmrc '~/.npmrc holds 1 setting'
  [ "$(stat -f '%m %i' "$HOME/.npmrc")" = "$before" ]
}

@test "apply: a dry run prints the same npmrc words and writes nothing" {
  with_mise 'exit 0'
  apply 1
  local dry=$output
  [ ! -e "$HOME/.npmrc" ]

  apply
  [[ $dry == *"$(grep npmrc <<<"$output")"* ]]
}

@test "apply: a directory at ~/.npmrc fails, and nothing is written into it" {
  with_mise 'exit 0'
  mkdir "$HOME/.npmrc"

  apply 1
  local dry=$output
  apply
  [ "$status" -eq 1 ]
  says npmrc '~/.npmrc is not a file -- it was left as it was'
  [ -z "$(ls -A "$HOME/.npmrc")" ]
  [ -z "$(find "$HOME" -maxdepth 1 -name '.npmrc.*')" ]
  [ "$(grep npmrc <<<"$dry")" = "$(grep npmrc <<<"$output")" ]
}

@test "doctor: a ~/.npmrc without the release age is a failure that says how to fix it" {
  doctor
  [[ $output == *"does not set min-release-age -- run: dot apply"* ]]

  printf 'min-release-age=7\n' >"$HOME/.npmrc"
  doctor
  says npmrc 'min-release-age=7'
}

@test "doctor: a release age the user set is named, not failed" {
  printf 'min-release-age=3\n' >"$HOME/.npmrc"
  doctor
  [[ $output == *"min-release-age=3, not 7"* ]]
  [[ $output != *"does not set"* ]]
}

link_mise_config() {
  mkdir -p "$HOME/.config/mise"
  ln -s "$DOT_ROOT/modules/dev-cli/home/.config/mise/config.toml" "$HOME/.config/mise/config.toml"
}

@test "remove: takes back only the line it wrote, and keeps the user's" {
  link_mise_config
  printf 'save-exact=true\nmin-release-age=7\n' >"$HOME/.npmrc"

  remove
  [ "$(cat "$HOME/.npmrc")" = "save-exact=true" ]
}

@test "remove: a release age the user changed is theirs, and stays" {
  link_mise_config
  printf 'min-release-age=3\n' >"$HOME/.npmrc"

  remove
  [ "$(cat "$HOME/.npmrc")" = "min-release-age=3" ]
  [ -z "$output" ]
}

@test "remove: leaves ~/.npmrc alone where the module never ran" {
  printf 'min-release-age=7\n' >"$HOME/.npmrc"

  remove
  [ "$(cat "$HOME/.npmrc")" = "min-release-age=7" ]
  [ -z "$output" ]
}

@test "remove: a dry run names the npmrc write and leaves the file as it was" {
  link_mise_config
  printf 'min-release-age=7\n' >"$HOME/.npmrc"

  remove 1
  [[ $output == *"~/.npmrc"* ]]
  [ "$(cat "$HOME/.npmrc")" = "min-release-age=7" ]
}

@test "apply: a ~/.npmrc the user linked is written through, and stays a link" {
  with_mise 'exit 0'
  printf 'save-exact=true\n' >"$HOME/npmrc-real"
  chmod 600 "$HOME/npmrc-real"
  ln -s "$HOME/npmrc-real" "$HOME/.npmrc"

  apply
  [ "$status" -eq 0 ]
  [ -L "$HOME/.npmrc" ]
  [ "$(cat "$HOME/npmrc-real")" = $'save-exact=true\nmin-release-age=7' ]
  [ "$(stat -f '%Lp' "$HOME/npmrc-real")" = 600 ]
}

@test "apply: a home it cannot write to fails with the documented line, not a trace" {
  with_mise 'exit 0'
  chmod 500 "$HOME"

  apply
  chmod 700 "$HOME"
  says npmrc 'could not write ~/.npmrc -- it was left as it was'
  [[ $output != *mktemp* && $output != *denied* ]]
  [ ! -e "$HOME/.npmrc" ]
}

@test "apply: a ~/.npmrc with CRLF line ends already holds the line" {
  with_mise 'exit 0'
  printf 'min-release-age=7\r\n' >"$HOME/.npmrc"

  apply
  [ "$status" -eq 0 ]
  says npmrc '~/.npmrc holds 1 setting'
  [[ $output != *"not 7"* ]]
}

@test "doctor: an unreadable ~/.npmrc is a warning, not a missing setting" {
  npmrc_set
  chmod 000 "$HOME/.npmrc"

  doctor
  chmod 600 "$HOME/.npmrc"
  says npmrc 'could not read ~/.npmrc'
  [[ $output != *"does not set"* ]]
}

@test "remove: a line the user wrote with spaces is not ours, and stays" {
  link_mise_config
  printf 'min-release-age = 7\n' >"$HOME/.npmrc"

  remove
  [ "$(cat "$HOME/.npmrc")" = "min-release-age = 7" ]
  [ -z "$output" ]
}

@test "remove: takes the line out of the file a linked ~/.npmrc points to" {
  link_mise_config
  printf 'save-exact=true\nmin-release-age=7\n\n' >"$HOME/npmrc-real"
  ln -s "$HOME/npmrc-real" "$HOME/.npmrc"

  remove
  [ -L "$HOME/.npmrc" ]
  [ "$(cat "$HOME/npmrc-real"; printf .)" = $'save-exact=true\n\n.' ]
}

@test "remove: an unreadable ~/.npmrc is left alone, and fails so the link that proves the module ran stays" {
  link_mise_config
  npmrc_set
  chmod 000 "$HOME/.npmrc"

  remove
  chmod 600 "$HOME/.npmrc"
  [ "$status" -eq 1 ]
  says 'left alone' '~/.npmrc -- could not be read'
  [ "$(cat "$HOME/.npmrc")" = "min-release-age=7" ]
}

@test "release age: npm, pip, uv and bun all wait the same seven days" {
  local dir="$DOT_ROOT/modules/dev-cli"
  grep -qx 'min-release-age=7' "$dir/data/npmrc"
  [ "$(toml_list "$dir/home/.config/mise/config.toml" 'env.PIP_UPLOADED_PRIOR_TO')" = P7D ]
  grep -qx 'exclude-newer = "7 days"' "$dir/home/.config/uv/uv.toml"
  [ "$(toml_list "$dir/home/.bunfig.toml" 'install.minimumReleaseAge')" = $((7 * 24 * 3600)) ]
}

@test "runtimes: an install cut short is not a match, for doctor or apply" {
  with_mise "printf '%s\\n' \"\$*\" >'$DOT_TMP/mise-args'; exit 0"
  with_runtimes
  local tool version
  read -r tool version < <(locked_runtimes)
  mkdir -p "$HOME/.local/state/mise/incomplete-installs/$tool/$version"

  doctor
  [[ $output == *"not installed at the version mise.lock pins: $tool $version"* ]]
  apply
  [[ $(cat "$DOT_TMP/mise-args") == *"install --locked"* ]]
}

@test "doctor: a missing sign-in is a step that runs the row's own command" {
  fixture_devcli "${WIDGET_ROW[@]}"
  stub widget
  export DOT_UI_RECORDS=1
  doctor
  [ "$(todos)" = '35|run|widget|sign in: every widget you own|widget login' ]
}
