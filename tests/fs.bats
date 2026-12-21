#!/usr/bin/env bats

load helper

setup() { setup_sandbox; }
@test "classify: missing when nothing is there" {
  run fs_classify /some/src "$HOME/.gitconfig"
  [ "$output" = "missing" ]
}

@test "classify: ok when the link already points at src" {
  local src="$DOT_TMP/src"
  echo hi >"$src"
  ln -s "$src" "$HOME/f"
  run fs_classify "$src" "$HOME/f"
  [ "$output" = "ok" ]
}

@test "classify: clobbered when a real file is in the way" {
  echo mine >"$HOME/f"
  run fs_classify "$DOT_TMP/src" "$HOME/f"
  [ "$output" = "clobbered" ]
}

@test "classify: wrong-target when the link points elsewhere" {
  echo a >"$DOT_TMP/a"
  echo b >"$DOT_TMP/b"
  ln -s "$DOT_TMP/b" "$HOME/f"
  run fs_classify "$DOT_TMP/a" "$HOME/f"
  [ "$output" = "wrong-target" ]
}

@test "classify: broken beats ok for a dangling link to src" {
  local src="$DOT_TMP/gone"
  echo x >"$src"
  ln -s "$src" "$HOME/f"
  rm "$src"
  run fs_classify "$src" "$HOME/f"
  [ "$output" = "broken" ]
}

@test "link: creates the link and any missing parent directories" {
  local m
  m=$(fixture_module git)
  fixture_file "$m" ".config/git/config" "tracked"

  fs_link_tree "$m"

  [ -L "$HOME/.config/git/config" ]
  [ "$(cat "$HOME/.config/git/config")" = "tracked" ]
  [ "$DOT_N_LINKED" -eq 1 ]
}

@test "link: parent directories are real directories, never symlinks" {
  local m
  m=$(fixture_module git)
  fixture_file "$m" ".config/git/config"

  fs_link_tree "$m"

  [ -d "$HOME/.config" ]
  [ ! -L "$HOME/.config" ]
  [ ! -L "$HOME/.config/git" ]
}

@test "link: touches nothing on the second run, and says it did nothing" {
  local m
  m=$(fixture_module git)
  fixture_file "$m" ".config/git/config"

  fs_link_tree "$m"
  DOT_N_LINKED=0 DOT_N_UNCHANGED=0
  run fs_link_tree "$m"

  says files "1 link"

  DOT_N_LINKED=0 DOT_N_UNCHANGED=0
  fs_link_tree "$m"
  [ "$DOT_N_LINKED" -eq 0 ]
  [ "$DOT_N_UNCHANGED" -eq 1 ]
}

@test "link: a tree that changed something does not also claim it did not" {
  local m
  m=$(fixture_module git)
  fixture_file "$m" ".config/git/config"
  fixture_file "$m" ".gitconfig"

  fs_link_tree "$m"
  rm "$HOME/.gitconfig"
  run fs_link_tree "$m"

  says link "~/.gitconfig"
  [[ $output != *files* ]]
}

@test "link: a real file is moved to the backup tree, not overwritten" {
  local m
  m=$(fixture_module git)
  fixture_file "$m" ".gitconfig" "from-repo"
  echo "precious" >"$HOME/.gitconfig"

  fs_link_tree "$m"

  [ -L "$HOME/.gitconfig" ]
  [ "$(cat "$HOME/.gitconfig")" = "from-repo" ]
  [ "$DOT_N_BACKED_UP" -eq 1 ]

  run bash -c "grep -rl precious '$DOT_STATE/backups' | wc -l | tr -d ' '"
  [ "$output" = "1" ]
}

@test "link: a directory in the way is called a directory, and still moved aside" {
  local m
  m=$(fixture_module git)
  fixture_file "$m" ".gitconfig" "from-repo"
  mkdir -p "$HOME/.gitconfig"
  printf 'mine\n' >"$HOME/.gitconfig/inside.txt"

  run fs_link_tree "$m"
  [[ $output == *"real directory in the way"* ]]
  [[ $output != *"real file in the way"* ]]

  [ -L "$HOME/.gitconfig" ]
  [ "$(cat "$HOME/.gitconfig")" = "from-repo" ]

  run bash -c "grep -rl mine '$DOT_STATE/backups' | wc -l | tr -d ' '"
  [ "$output" = "1" ]
}

@test "backup: the run remembers where it put things" {
  local m
  m=$(fixture_module git)
  fixture_file "$m" ".gitconfig" "from-repo"
  echo "precious" >"$HOME/.gitconfig"

  fs_link_tree "$m"

  fs_backup_used
  [ "$(cat "$DOT_STATE/backups/$DOT_RUN_ID/.gitconfig")" = "precious" ]
}

@test "backup: a hook's backup is reported by the driver that ran it" {
  local m
  m=$(fixture_module hooked)
  fixture_file "$m" "target.txt" "from-repo"
  echo precious >"$HOME/target.txt"

  cat >"$DOT_TMP/hook.sh" <<EOF
#!/usr/bin/env bash
set -euo pipefail
source "$DOT_ROOT/lib/dot.sh"
fs_link "$m/home/target.txt" "\$HOME/target.txt"
EOF
  "$BASH" "$DOT_TMP/hook.sh"

  [ "$DOT_N_BACKED_UP" -eq 0 ]
  fs_backup_used
  run fs_report
  [[ $output == *"$DOT_STATE/backups/$DOT_RUN_ID"* ]]
  [ "$(cat "$DOT_STATE/backups/$DOT_RUN_ID/target.txt")" = "precious" ]
}

@test "backup: a dry run names the directory it would have used" {
  local m
  m=$(fixture_module git)
  fixture_file "$m" ".gitconfig" "from-repo"
  echo precious >"$HOME/.gitconfig"
  export DOT_DRY_RUN=1

  fs_link_tree "$m"
  run fs_report

  [[ $output == *"$DOT_STATE/backups/$DOT_RUN_ID"* ]]
  [ ! -d "$DOT_STATE/backups" ]
}

@test "report: says where the replaced files went" {
  local m
  m=$(fixture_module git)
  fixture_file "$m" ".gitconfig" "from-repo"
  echo "precious" >"$HOME/.gitconfig"

  fs_link_tree "$m"
  run fs_report

  says backups "${DOT_STATE/#$HOME/\~}/backups/$DOT_RUN_ID"
}

@test "backup: one run uses one directory, even across a second boundary" {
  local m
  m=$(fixture_module git)
  fixture_file "$m" ".gitconfig" "from-repo"
  fixture_file "$m" ".gitignore" "from-repo"
  echo "precious-one" >"$HOME/.gitconfig"
  echo "precious-two" >"$HOME/.gitignore"

  mkdir "$DOT_TMP/clock"
  printf '#!/bin/sh\necho tick >>"%s"\nwc -l <"%s" | tr -d " "\n' \
    "$DOT_TMP/ticks" "$DOT_TMP/ticks" >"$DOT_TMP/clock/date"
  chmod +x "$DOT_TMP/clock/date"

  run env -u DOT_RUN_ID PATH="$DOT_TMP/clock:$PATH" M="$m" bash -c \
    'source "$DOT_ROOT/lib/dot.sh"
     fs_link "$M/home/.gitconfig" "$HOME/.gitconfig"
     fs_link "$M/home/.gitignore" "$HOME/.gitignore"
     echo "backed up $DOT_N_BACKED_UP"'
  [[ $output == *"backed up 2"* ]]
  [ -s "$DOT_TMP/ticks" ]
  run bash -c "find '$DOT_STATE/backups' -mindepth 1 -maxdepth 1 -type d | wc -l | tr -d ' '"
  [ "$output" = "1" ]
}

@test "link: replaces a wrong-target link without making a backup" {
  local m
  m=$(fixture_module git)
  fixture_file "$m" ".gitconfig" "from-repo"
  echo other >"$DOT_TMP/other"
  ln -s "$DOT_TMP/other" "$HOME/.gitconfig"

  fs_link_tree "$m"

  [ "$(readlink "$HOME/.gitconfig")" = "$m/home/.gitconfig" ]
  [ "$DOT_N_RELINKED" -eq 1 ]
  [ "$DOT_N_BACKED_UP" -eq 0 ]
  [ ! -d "$DOT_STATE/backups" ]
}

@test "link: repairs a broken link" {
  local m
  m=$(fixture_module git)
  fixture_file "$m" ".gitconfig" "from-repo"
  ln -s "$DOT_TMP/never-existed" "$HOME/.gitconfig"

  fs_link_tree "$m"

  [ -e "$HOME/.gitconfig" ]
  [ "$DOT_N_RELINKED" -eq 1 ]
}

@test "link: a clean run leaves no backup directory behind" {
  local m
  m=$(fixture_module git)
  fixture_file "$m" ".gitconfig"

  fs_link_tree "$m"

  [ ! -d "$DOT_STATE/backups" ]
}

@test "link: handles spaces in filenames" {
  local m
  m=$(fixture_module app)
  fixture_file "$m" ".config/some app/my config.toml" "ok"

  fs_link_tree "$m"

  [ -L "$HOME/.config/some app/my config.toml" ]
}

@test "dry run: reports the same intent a real run would, and changes nothing" {
  local m
  m=$(fixture_module git)
  fixture_file "$m" ".gitconfig"
  export DOT_DRY_RUN=1

  run fs_link_tree "$m"
  says link "~/.gitconfig"

  fs_link_tree "$m"
  [ ! -e "$HOME/.gitconfig" ]
  [ "$DOT_N_LINKED" -eq 1 ]
}

@test "dry run: the words are identical to the real run's" {
  local m
  m=$(fixture_module git)
  fixture_file "$m" ".gitconfig" "from-repo"
  echo precious >"$HOME/.gitconfig"

  DOT_DRY_RUN=1 run fs_link_tree "$m"
  local dry=$output
  DOT_DRY_RUN=0 run fs_link_tree "$m"

  [ "$dry" = "$output" ]
}

@test "dry run: does not move a real file aside" {
  local m
  m=$(fixture_module git)
  fixture_file "$m" ".gitconfig" "from-repo"
  echo precious >"$HOME/.gitconfig"
  export DOT_DRY_RUN=1

  fs_link_tree "$m"

  [ ! -L "$HOME/.gitconfig" ]
  [ "$(cat "$HOME/.gitconfig")" = "precious" ]
  [ ! -d "$DOT_STATE/backups" ]
}

@test "check: clean tree reports no drift" {
  local m
  m=$(fixture_module git)
  fixture_file "$m" ".gitconfig"
  fs_link_tree "$m"

  run fs_check_tree "$m"
  [ "$status" -eq 0 ]
}

@test "check: detects a clobbered file and never repairs it" {
  local m
  m=$(fixture_module git)
  fixture_file "$m" ".gitconfig" "from-repo"
  fs_link_tree "$m"
  rm "$HOME/.gitconfig"
  echo replaced >"$HOME/.gitconfig"

  run fs_check_tree "$m"
  [ "$status" -eq 1 ]
  [ "$(cat "$HOME/.gitconfig")" = "replaced" ]
}

@test "check: a directory in the way is reported as a directory" {
  local m
  m=$(fixture_module git)
  fixture_file "$m" ".gitconfig" "from-repo"
  mkdir -p "$HOME/.gitconfig"

  run fs_check_tree "$m"
  [ "$status" -eq 1 ]
  [[ $output == *"real directory"* ]]
  [[ $output != *"real file"* ]]
}

@test "check: an empty module is not drift" {
  local m
  m=$(fixture_module empty)
  run fs_check_tree "$m"
  [ "$status" -eq 0 ]
}

@test "check: every classify state has a report line of its own" {
  local m
  m=$(fixture_module many)
  fixture_file "$m" "gone.conf"
  fixture_file "$m" "dangling.conf"
  fixture_file "$m" "absent.conf"

  echo elsewhere >"$DOT_TMP/elsewhere"
  ln -s "$DOT_TMP/elsewhere" "$HOME/gone.conf"
  ln -s "$DOT_TMP/never-existed" "$HOME/dangling.conf"

  run fs_check_tree "$m"
  [ "$status" -eq 1 ]
  says "wrong target" "~/gone.conf"
  says "broken link" "~/dangling.conf"
  says "not linked" "~/absent.conf"
}

@test "check: drift in one file is drift, even with clean files around it" {
  local m
  m=$(fixture_module mixed)
  fixture_file "$m" "a.conf"
  fixture_file "$m" "b.conf"
  fixture_file "$m" "c.conf"
  fs_link_tree "$m"
  rm "$HOME/b.conf"

  run fs_check_tree "$m"
  [ "$status" -eq 1 ]
  [[ $output == *"b.conf"* ]]
}

@test "check: warnings from a doctor pass reach the tally" {
  local m before
  m=$(fixture_module git)
  fixture_file "$m" ".gitconfig"
  before=$DOT_WARNINGS

  fs_check_tree "$m" >/dev/null || true

  [ "$DOT_WARNINGS" -gt "$before" ]
}

@test "pairs: maps home/ onto \$HOME literally" {
  local m
  m=$(fixture_module git)
  fixture_file "$m" ".config/git/config"

  run fs_pairs "$m"
  [ "$output" = "$m/home/.config/git/config	$HOME/.config/git/config" ]
}

@test "pairs: a module with no home/ yields nothing" {
  local dir="$DOT_TMP/modules/macos"
  mkdir -p "$dir"
  run fs_pairs "$dir"
  [ -z "$output" ]
}

@test "report: a run that moved nothing aside says nothing" {
  run fs_report
  [ -z "$output" ]
}

@test "pairs: Finder's metadata is not a file this repo links" {
  local dir
  dir=$(fixture_module one)
  fixture_file "$dir" '.config/real.conf'
  fixture_file "$dir" '.config/.DS_Store' 'finder'
  fixture_file "$dir" '.config/._real.conf' 'appledouble'

  run fs_pairs "$dir"
  [ "${#lines[@]}" -eq 1 ]
  [[ ${lines[0]} == *"/.config/real.conf" ]]

  fs_link_tree "$dir"
  [ -L "$HOME/.config/real.conf" ]
  [ ! -e "$HOME/.config/.DS_Store" ]
  [ ! -e "$HOME/.config/._real.conf" ]
}

in_repo_fixture() {
  REPO="$DOT_TMP/repo"
  MODULE="$REPO/modules/demo"
  mkdir -p "$MODULE/home/.config/demo" "$HOME/.config"
  printf 'repo content\n' >"$MODULE/home/.config/demo/app.conf"
  ln -s "$MODULE/home/.config/demo" "$HOME/.config/demo"
  DOT_ROOT="$REPO"
}

@test "classify: a destination that resolves into the checkout is in-repo" {
  in_repo_fixture
  run fs_classify "$MODULE/home/.config/demo/app.conf" "$HOME/.config/demo/app.conf"
  [ "$output" = "in-repo" ]
}

@test "link: never writes into the checkout through a linked parent" {
  in_repo_fixture
  fs_link "$MODULE/home/.config/demo/app.conf" "$HOME/.config/demo/app.conf" 2>&1

  [ -f "$MODULE/home/.config/demo/app.conf" ]
  [ ! -L "$MODULE/home/.config/demo/app.conf" ]
  [ "$(cat "$MODULE/home/.config/demo/app.conf")" = "repo content" ]
  [ "$DOT_FAILURES" -eq 1 ]
  [ $((DOT_N_LINKED + DOT_N_RELINKED + DOT_N_BACKED_UP)) -eq 0 ]
  [ ! -d "$DOT_STATE/backups" ]
}

@test "check: a destination inside the checkout is drift, named as such" {
  in_repo_fixture
  run fs_check_tree "$MODULE"
  [ "$status" -eq 1 ]
  [[ $output == *"inside the repo"* ]]
}

@test "link: a write that fails is a failure, never a change" {
  local dir
  dir=$(fixture_module one)
  fixture_file "$dir" '.config/locked/a.conf'
  mkdir -p "$HOME/.config/locked"
  chmod 500 "$HOME/.config/locked"

  fs_link "$dir/home/.config/locked/a.conf" "$HOME/.config/locked/a.conf" 2>&1
  chmod 700 "$HOME/.config/locked"

  [ "$DOT_FAILURES" -eq 1 ]
  [ "$DOT_N_LINKED" -eq 0 ]
  [ ! -e "$HOME/.config/locked/a.conf" ]
}

@test "link: a file that could not be moved aside is left in place, not linked over" {
  local dir
  dir=$(fixture_module one)
  fixture_file "$dir" '.config/a.conf'
  mkdir -p "$HOME/.config" "$DOT_STATE/backups/$DOT_RUN_ID"
  printf 'mine\n' >"$HOME/.config/a.conf"
  chmod 500 "$DOT_STATE/backups/$DOT_RUN_ID"

  fs_link "$dir/home/.config/a.conf" "$HOME/.config/a.conf" 2>&1
  chmod 700 "$DOT_STATE/backups/$DOT_RUN_ID"

  [ "$DOT_FAILURES" -eq 1 ]
  [ "$DOT_N_BACKED_UP" -eq 0 ]
  [ ! -L "$HOME/.config/a.conf" ]
  [ "$(cat "$HOME/.config/a.conf")" = "mine" ]
}

@test "backup: an earlier backup at the same path is never overwritten" {
  local dir
  dir=$(fixture_module one)
  fixture_file "$dir" '.config/a.conf'
  mkdir -p "$HOME/.config"
  printf 'first\n' >"$HOME/.config/a.conf"
  fs_link "$dir/home/.config/a.conf" "$HOME/.config/a.conf"
  rm "$HOME/.config/a.conf"
  printf 'second\n' >"$HOME/.config/a.conf"

  fs_link "$dir/home/.config/a.conf" "$HOME/.config/a.conf" 2>&1

  [ "$(cat "$DOT_STATE/backups/$DOT_RUN_ID/.config/a.conf")" = "first" ]
  [ "$(cat "$HOME/.config/a.conf")" = "second" ]
  [ "$DOT_FAILURES" -eq 1 ]
}

@test "unlink: a link to anything but the given source is left alone" {
  printf 'theirs\n' >"$DOT_TMP/theirs"
  ln -s "$DOT_TMP/theirs" "$HOME/.zshenv"

  run fs_unlink "$HOME/.zshenv" "$DOT_TMP/ours"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ -L "$HOME/.zshenv" ]
}

@test "unlink: a link to the given source goes" {
  ln -s "$DOT_TMP/ours" "$HOME/.zshenv"
  run fs_unlink "$HOME/.zshenv" "$DOT_TMP/ours"
  [ "$status" -eq 0 ]
  [ ! -L "$HOME/.zshenv" ]
}

@test "unlink and discard: a removal that fails is a failure" {
  mkdir -p "$HOME/locked"
  ln -s "$DOT_TMP/ours" "$HOME/locked/link"
  printf 'generated\n' >"$HOME/locked/file"
  chmod 500 "$HOME/locked"

  fs_unlink "$HOME/locked/link" 2>&1
  fs_discard "$HOME/locked/file" 2>&1
  chmod 700 "$HOME/locked"

  [ "$DOT_FAILURES" -eq 2 ]
  [ -L "$HOME/locked/link" ]
  [ -f "$HOME/locked/file" ]
}

@test "pairs: a name holding a tab or newline is never paired" {
  local dir
  dir=$(fixture_module one)
  fixture_file "$dir" $'.config/a\tb'
  fixture_file "$dir" $'.config/c\nd'
  fixture_file "$dir" '.config/kept.conf'

  run fs_pairs "$dir"
  [ "${#lines[@]}" -eq 1 ]
  [[ ${lines[0]} == *"/.config/kept.conf" ]]
}

@test "link: one made by a second apply in the meantime is no failure" {
  local dir
  dir=$(fixture_module one)
  fixture_file "$dir" '.config/a.conf'
  ln() { command ln "$@" && command ln "$@"; }
  fs_link "$dir/home/.config/a.conf" "$HOME/.config/a.conf" >"$DOT_TMP/out" 2>&1
  [ "$DOT_FAILURES" -eq 0 ]
  [ "$(readlink "$HOME/.config/a.conf")" = "$dir/home/.config/a.conf" ]
  ! grep -q 'File exists' "$DOT_TMP/out"
}
