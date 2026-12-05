#!/usr/bin/env bash
# shell::nvim::manage and shell::nvim::feature::fzf : the registry-driven menu (groups, entries, descriptions, preview
# files, header state), the non-interactive --list and --run, dry-run, cancel handling, drop-in entries and refused
# ones, and the fzf-missing fallback. fzf is a fake that answers from FAKE_FZF_PICKS; the entries' functions are recorders.
. "${SHELL_TEST_ROOT:?run tests through test/run_tests.sh (make test), never directly}/test/lib.sh"
t_setup
. "$SHELL_TEST_ROOT/test/support/nvim_toolkit.sh"
unset NVIM_APPNAME XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME
nv_fake_fzf

CALLS="$HOME/calls.log"
: >"$CALLS"
shell::nvim::upgrade() { printf 'upgrade %s\n' "$*" >>"$CALLS"; }
shell::nvim::profile::switch() { printf 'switch %s\n' "$*" >>"$CALLS"; }
shell::nvim::profile::create() { printf 'create %s\n' "$*" >>"$CALLS"; }
shell::nvim::feature::sync() { printf 'fsync %s\n' "$*" >>"$CALLS"; }
shell::nvim::plugin::sync() { printf 'psync %s\n' "$*" >>"$CALLS"; }
calls() { cat "$CALLS"; }
fz() { cat "$FAKE_FZF_DIR/$1.$2" 2>/dev/null; }
reset() {
	: >"$CALLS"
	find "$FAKE_FZF_DIR" -type f -delete
	FAKE_FZF_PICKS=""
}

shell::nvim::profile::list() { [ "${1-}" = "--names" ] && printf 'default\nwork\n'; }

# --- list and run, no fzf involved ----------------------------------------------------------
t_rc "manage: help" 0 shell::nvim::manage -h
t_rc "manage: unknown option" 2 shell::nvim::manage --bogus
t_rc "manage: --run without id" 2 shell::nvim::manage --run
t_rc "manage: --profile without value" 2 shell::nvim::manage --profile
t_rc "manage --list" 0 shell::nvim::manage --list
t_has "list: install group" "Install and Upgrade" "$T_OUT"
t_has "list: an entry id" "20-profiles/switch" "$T_OUT"
t_has "list: a description" "Download the stable release" "$T_OUT"
t_has "list: feature toggles" "Feature Toggles" "$T_OUT"
t_has "list: uninstall group" "Uninstall and Cleanup" "$T_OUT"
t_eq "list: no fzf call" "" "$(fz count 1)"
t_rc "run: unknown entry" 3 shell::nvim::manage --run nope/nothing
t_rc "run: upgrade" 0 shell::nvim::manage --run 10-install/upgrade
t_eq "run: the function ran" "upgrade " "$(calls)"
reset
t_rc "run: extra arguments reach the function" 0 shell::nvim::manage --run 20-profiles/switch work
t_eq "run: argument passed" "switch work" "$(calls)"
reset
t_rc "run: fixed arguments come first" 0 shell::nvim::manage --run 20-profiles/create work
t_eq "run: fixed then given" "create --preset standard work" "$(calls)"
reset
t_rc "run -n: prints, does not run" 0 shell::nvim::manage -n --run 10-install/upgrade
t_has "run -n: says what it would run" "would run: shell::nvim::upgrade" "$T_OUT"
t_eq "run -n: nothing ran" "" "$(calls)"
reset
t_rc "run: entry with fixed arguments" 0 shell::nvim::manage --run 40-features/sync
t_eq "run: fixed --plugins" "fsync --plugins" "$(calls)"

# --- the menu --------------------------------------------------------------------------------------
mkdir -p "$HOME/.config/nvim-work"
printf -- '-- init\n' >"$HOME/.config/nvim-work/init.lua"
reset
FAKE_FZF_PICKS=""
t_rc "menu: Esc at the top leaves cleanly" 0 shell::nvim::manage --profile work
t_has "menu: groups listed" "Install and Upgrade" "$(fz stdin 1)"
t_has "menu: every Phase 1 group but the unit-specific ones" "Profiles" "$(fz stdin 1)"
t_has "menu: back entry last" "$SHELL_FZF_BACK_LABEL" "$(fz stdin 1)"
t_has "menu: header shows the profile" "profile: work" "$(fz args 1)"
t_has "menu: header shows the features" "features: " "$(fz args 1)"
t_has "menu: header shows the backup state" "last backup: never" "$(fz args 1)"
t_has "menu: preview is configured" "--preview=sh " "$(fz args 1)"

reset
FAKE_FZF_PICKS="g:20-profiles
---
e:20-profiles/switch
---
work"
t_rc "menu: pick a group, an entry, a target" 0 shell::nvim::manage --profile work </dev/null
t_has "menu: entries show label and description" "Switch profile  -  Make another profile the active one" "$(fz stdin 2)"
t_has "menu: the target picker lists the candidates" "work" "$(fz stdin 3)"
t_eq "menu: the entry ran with the chosen target" "switch work" "$(calls)"

reset
FAKE_FZF_PICKS="g:40-features
---
e:40-features/sync
---
---"
t_rc "menu: dry-run prints and does not run" 0 shell::nvim::manage -n --profile work </dev/null
t_eq "menu -n: nothing ran" "" "$(calls)"

reset
FAKE_FZF_PICKS="g:10-install
---
e:10-install/upgrade"
t_rc "menu: entry runs and Enter returns to the group" 0 shell::nvim::manage --profile work </dev/null
t_has "menu: upgrade ran" "upgrade" "$(calls)"

# preview files
reset
FAKE_FZF_PICKS=""
shell::nvim::manage --profile work >/dev/null 2>&1
script="$(sed -n 's/^--preview=sh //p' "$FAKE_FZF_DIR/args.1" | sed "s/ {1}\$//; s/^'//; s/'\$//")"
t_eq "preview: script written" "yes" "$([ -n "$script" ] && echo yes || echo no)"

# --- drop-in entries ----------------------------------------------------------------------------------
RD="$SHELL_NVIM_REGISTRY_USER_DIR"
mkdir -p "$RD"
cat >"$RD/extra.conf" <<'REG'
[menu 80-langs/pick]
group = Languages
label = Add a language
desc  = Install the tools of a language
run   = shell::nvim::tools::sync
args  = --lang

[menu 80-langs/evil]
group = Languages
label = Run something else
desc  = Must be refused
run   = rm

[menu 80-langs/evil2]
group = Languages
label = Injection through args
desc  = Must be refused
run   = shell::nvim::upgrade
args  = ;touch /tmp/x

[menu 80-langs/missing]
group = Languages
label = Function that does not exist
desc  = Must be refused
run   = shell::nvim::does::not::exist
REG
reset
t_rc "drop-in: listed" 0 shell::nvim::manage --list
t_has "drop-in: a new group" "Languages" "$T_OUT"
t_rc "drop-in: a command that is not shell::nvim:: is refused" 3 shell::nvim::manage --run 80-langs/evil
t_has "drop-in: refusal explains" "not an available shell::nvim:: function" "$T_OUT"
t_rc "drop-in: shell metacharacters in args are refused" 2 shell::nvim::manage --run 80-langs/evil2
t_eq "drop-in: nothing ran" "" "$(calls)"
t_rc "drop-in: a missing function is refused" 3 shell::nvim::manage --run 80-langs/missing
reset
FAKE_FZF_PICKS=""
shell::nvim::manage --profile work >/dev/null 2>&1
t_has "drop-in: the group is in the menu" "Languages" "$(fz stdin 1)"
rm -f "$RD/extra.conf"

# --- fzf missing ----------------------------------------------------------------------------------------
NO_FZF=1
shell::command::exists() {
	[ "$1" = "fzf" ] && [ -n "${NO_FZF-}" ] && return 1
	command -v "$1" >/dev/null 2>&1
}
shell::dependency::fzf::ensure() { return 3; }
reset
t_rc "no fzf: falls back to the list" 3 shell::nvim::manage
t_has "no fzf: says why" "fzf is not installed" "$T_OUT"
t_has "no fzf: shows how to run an entry" "shell::nvim::manage --run 10-install/upgrade" "$T_OUT"
t_rc "no fzf: --run still works" 0 shell::nvim::manage --run 10-install/upgrade
t_rc "no fzf: --list still works" 0 shell::nvim::manage --list
NO_FZF=""
shell::dependency::fzf::ensure() { return 0; }

# --- feature::fzf -------------------------------------------------------------------------------------------
shell::nvim::profile::create() { return 0; }
unset -f shell::nvim::feature::sync
t_rc "feature::fzf: help" 0 shell::nvim::feature::fzf -h
t_rc "feature::fzf: unknown option" 2 shell::nvim::feature::fzf --bogus
t_rc "feature::fzf: --group without value" 2 shell::nvim::feature::fzf --group
reset
t_rc "feature::fzf: Esc leaves" 0 shell::nvim::feature::fzf --profile work
t_has "feature::fzf: lists features with state" "tools.git" "$(fz stdin 1)"
t_has "feature::fzf: multi-select" "--multi" "$(fz args 1)"
reset
FAKE_FZF_PICKS="tools.lint
---"
t_rc "feature::fzf: flips the pick" 0 shell::nvim::feature::fzf --profile work
t_has "feature::fzf: lint flipped on (it was off: no lint.lua)" "tools.lint=on" "$(cat "$SHELL_NVIM_PROFILES_DIR/work/features.conf")"
t_has "feature::fzf: the list is shown again" "tools.lint" "$(fz stdin 2)"
reset
FAKE_FZF_PICKS="tools.format"
before="$(cat "$SHELL_NVIM_PROFILES_DIR/work/features.conf")"
t_rc "feature::fzf -n: only prints" 0 shell::nvim::feature::fzf --profile work -n
t_has "feature::fzf -n: says what it would do" "would set tools.format=on" "$T_OUT"
t_eq "feature::fzf -n: flag file unchanged" "$before" "$(cat "$SHELL_NVIM_PROFILES_DIR/work/features.conf")"
reset
FAKE_FZF_PICKS="@all
---"
t_rc "feature::fzf: group filter" 0 shell::nvim::feature::fzf --profile work --group zzz
t_eq "feature::fzf: empty group never opens fzf" "" "$(fz count 1)"

t_done
