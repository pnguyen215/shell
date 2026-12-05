#!/usr/bin/env bash
# shell::nvim::plugin::* : headless lazy.nvim commands (fake nvim), output handling, lockfile listing, snapshots
# and restore. Snapshots are real files under the isolated HOME.
. "${SHELL_TEST_ROOT:?run tests through test/run_tests.sh (make test), never directly}/test/lib.sh"
t_setup
. "$SHELL_TEST_ROOT/test/support/nvim_toolkit.sh"
unset NVIM_APPNAME XDG_CONFIG_HOME
nv_fake_nvim
export SHELL_NVIM_BIN="$HOME/fakebin/nvim"
shell::nvim::profile::create work >/dev/null 2>&1
W="$HOME/.config/nvim-work"
LOCK="$W/lazy-lock.json"
SNAP="$SHELL_NVIM_SNAPSHOT_DIR/nvim-work"
logged() { cat "$FAKE_NVIM_LOG"; }
snaps() { find "$SNAP" -name '*.json' 2>/dev/null | wc -l | tr -d ' '; }

# --- headless commands ------------------------------------------------------------------
t_rc "sync: no lockfile yet is fine" 0 shell::nvim::plugin::sync --profile work
t_has "sync: ran for the profile" "APP=nvim-work" "$(logged)"
t_has "sync: lazy command, waiting form" "+Lazy! sync +qa" "$(logged)"
t_has "sync: headless" "--headless" "$(logged)"
t_eq "sync: no lockfile, no snapshot" "0" "$(snaps)"

cat >"$LOCK" <<'JSON'
{
  "lazy.nvim": { "branch": "main", "commit": "85c7ff3711b730b4030d03144f6db6375044ae82" },
  "nvim-lspconfig": { "branch": "master", "commit": "306a055aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" },
  "blink.cmp": { "branch": "main", "commit": "073727e0000000000000000000000000000000000" }
}
JSON
: >"$FAKE_NVIM_LOG"
t_rc "update" 0 shell::nvim::plugin::update --profile work
t_has "update: lazy update" "+Lazy! update +qa" "$(logged)"
t_eq "update: the lockfile was snapshotted first" "1" "$(snaps)"
t_has "update: the snapshot is labelled" "before-update" "$(find "$SNAP" -name '*.json')"
t_rc "update --no-snapshot" 0 shell::nvim::plugin::update --profile work --no-snapshot
t_eq "no-snapshot: nothing more saved" "1" "$(snaps)"
t_rc "sync takes a snapshot" 0 shell::nvim::plugin::sync --profile work
t_eq "sync: two snapshots now" "2" "$(snaps)"

: >"$FAKE_NVIM_LOG"
t_rc "restore" 0 shell::nvim::plugin::restore --profile work
t_eq "restore: install first, then restore" "+Lazy! install +qa
+Lazy! restore +qa" "$(logged | sed 's/.*ARGS=--headless //')"
t_eq "restore: no snapshot" "2" "$(snaps)"
: >"$FAKE_NVIM_LOG"
t_rc "clean" 0 shell::nvim::plugin::clean --profile work
t_has "clean: lazy clean" "+Lazy! clean +qa" "$(logged)"

: >"$FAKE_NVIM_LOG"
t_rc "sync -n" 0 shell::nvim::plugin::sync -n --profile work
t_has "sync -n: prints the command" "--headless +Lazy! sync +qa" "$T_OUT"
t_eq "sync -n: nvim not started" "" "$(logged)"
t_eq "sync -n: no snapshot taken" "2" "$(snaps)"
t_rc "restore -n" 0 shell::nvim::plugin::restore -n --profile work
t_has "restore -n: both commands" "Lazy! restore" "$T_OUT"

# --- output and failure -------------------------------------------------------------------
FAKE_NVIM_OUT="noisy lazy output" t_rc "sync: output hidden" 0 shell::nvim::plugin::sync --profile work --no-snapshot
t_lacks "quiet run: lazy's output is not shown" "noisy lazy output" "$T_OUT"
FAKE_NVIM_OUT="noisy lazy output" t_rc "sync -v: output streamed" 0 shell::nvim::plugin::sync -v --profile work --no-snapshot
t_has "verbose: lazy's output is shown" "noisy lazy output" "$T_OUT"
FAKE_NVIM_RC=1 FAKE_NVIM_OUT="$(printf '\033[31merror in plugin x\033[0m')" t_rc "sync: failure" 1 shell::nvim::plugin::sync --profile work --no-snapshot
t_has "failure: shows the end of the output without colour codes" "error in plugin x" "$T_OUT"
t_lacks "failure: escape codes removed" "$(printf '\033')" "$T_OUT"
t_has "failure: says what failed" "lazy.nvim sync failed" "$T_OUT"
t_rc "sync: missing profile" 3 shell::nvim::plugin::sync --profile nope
t_rc "sync: invalid profile" 2 shell::nvim::plugin::sync --profile "../x"
t_rc "sync: unknown option" 2 shell::nvim::plugin::sync --bogus
t_rc "sync: --profile without value" 2 shell::nvim::plugin::sync --profile
SHELL_NVIM_BIN="$HOME/nothing" PATH="/usr/bin:/bin" t_rc "sync: nvim missing" 3 shell::nvim::plugin::sync --profile work --no-snapshot
t_rc "help" 0 shell::nvim::plugin::sync -h

# --- list --------------------------------------------------------------------------------------
t_rc "list" 0 shell::nvim::plugin::list --profile work
t_eq "list: name, branch, short commit" "lazy.nvim  main  85c7ff3
nvim-lspconfig  master  306a055
blink.cmp  main  073727e" "$T_OUT"
t_rc "list: no lockfile" 3 shell::nvim::plugin::list --profile nope
t_rc "list: unknown option" 2 shell::nvim::plugin::list --bogus

# --- snapshots ---------------------------------------------------------------------------------------
rm -rf "$SNAP"
t_rc "snapshot: label with a slash" 2 shell::nvim::plugin::snapshot --profile work --label "a/b"
t_rc "snapshot: label with a space" 2 shell::nvim::plugin::snapshot --profile work --label "a b"
t_rc "snapshot: no lockfile" 3 shell::nvim::plugin::snapshot --profile nope
t_rc "snapshot -n" 0 shell::nvim::plugin::snapshot -n --profile work --label base
t_has "snapshot -n: prints the copy" "cp $LOCK $SNAP/" "$T_OUT"
t_eq "snapshot -n: nothing written" "0" "$(snaps)"
t_rc "snapshot" 0 shell::nvim::plugin::snapshot --profile work --label base
snap1="$T_OUT"
t_has "snapshot: path is under the state dir" "$SNAP/" "$snap1"
t_eq "snapshot: same content" "$(cat "$LOCK")" "$(cat "$snap1")"
t_eq "snapshot directory is private" "700" "$(stat -f %Lp "$SNAP" 2>/dev/null || stat -c %a "$SNAP")"
t_rc "snapshot again in the same second" 0 shell::nvim::plugin::snapshot --profile work --label base
t_eq "snapshots never overwrite each other" "2" "$(snaps)"
t_rc "snapshot::list" 0 shell::nvim::plugin::snapshot::list --profile work
t_eq "list: two ids" "2" "$(printf '%s\n' "$T_OUT" | wc -l | tr -d ' ')"
t_has "list: ids carry the label" "-base" "$T_OUT"
t_eq "list: nothing for another profile" "" "$(shell::nvim::plugin::snapshot::list --profile other)"

# --- snapshot restore -----------------------------------------------------------------------------------
cp "$LOCK" "$HOME/lock.orig"
printf '{ "lazy.nvim": { "branch": "main", "commit": "ffffffffffffffffffffffffffffffffffffffff" } }\n' >"$LOCK"
t_rc "restore: unknown id" 3 shell::nvim::plugin::snapshot::restore --profile work 20200101T000000Z
t_rc "restore: invalid id" 2 shell::nvim::plugin::snapshot::restore --profile work "../x"
t_rc "restore: no snapshots for the profile" 3 shell::nvim::plugin::snapshot::restore --profile other
t_rc "restore -n" 0 shell::nvim::plugin::snapshot::restore -n --profile work latest
t_has "restore -n: prints the copy" "cp " "$T_OUT"
t_has "restore: the lockfile is still the edited one" "ffffffff" "$(cat "$LOCK")"
n=$(snaps)
t_rc "restore latest" 0 shell::nvim::plugin::snapshot::restore --profile work latest
t_eq "restore: lockfile is back" "$(cat "$HOME/lock.orig")" "$(cat "$LOCK")"
t_eq "restore: the edited lockfile was snapshotted first" "$((n + 1))" "$(snaps)"
t_has "restore: labelled before-restore" "before-restore" "$(find "$SNAP" -name '*.json')"
t_eq "restore: no temp file left" "0" "$(find "$W" -name 'lazy-lock.json.*' | wc -l | tr -d ' ')"
: >"$FAKE_NVIM_LOG"
printf '{ }\n' >"$LOCK"
# "latest" is now the before-restore copy of the edited lockfile: name the first snapshot explicitly.
t_rc "restore --apply" 0 shell::nvim::plugin::snapshot::restore --profile work --apply "$(basename "$snap1" .json)"
t_has "apply: lazy restore ran" "+Lazy! restore +qa" "$(logged)"
t_eq "apply: lockfile restored" "$(cat "$HOME/lock.orig")" "$(cat "$LOCK")"

t_done
