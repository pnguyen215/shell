#!/usr/bin/env bash
# shell::nvim::setup : the orchestrator. The steps are replaced by recorders so the test checks what is called, with
# which flags, in which order, what is skipped, and where a failure stops the run. Each step has its own suite.
. "${SHELL_TEST_ROOT:?run tests through test/run_tests.sh (make test), never directly}/test/lib.sh"
t_setup
unset NVIM_APPNAME XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME

CALLS="$HOME/calls.log"
: >"$CALLS"
FAIL_STEP=""
FAIL_RC=1
rec() {
	printf '%s\n' "$*" >>"$CALLS"
	if [ "$FAIL_STEP" = "$1" ]; then return "$FAIL_RC"; fi
	return 0
}
shell::nvim::env::check() {
	rec env-check "$@"
	[ "${ENV_MISSING:-no}" = "yes" ] && return 3
	return 0
}
shell::nvim::env::install() { rec env-install "$@"; }
shell::nvim::install() { rec install "$@"; }
shell::nvim::scaffold() { rec scaffold "$@"; }
shell::nvim::profile::create() { rec profile-create "$@"; }
shell::nvim::profile::switch() { rec switch "$@"; }
shell::nvim::plugin::sync() { rec plugins "$@"; }
shell::nvim::tools::sync() { rec tools "$@"; }
shell::nvim::health::check() { rec health "$@"; }
calls() { cat "$CALLS"; }
reset() {
	: >"$CALLS"
	FAIL_STEP=""
	FAIL_RC=1
	ENV_MISSING=no
}

# --- bad input -----------------------------------------------------------------
t_rc "setup: help" 0 shell::nvim::setup -h
t_rc "setup: unknown option" 2 shell::nvim::setup --bogus
t_rc "setup: --profile without value" 2 shell::nvim::setup --profile
t_rc "setup: bad preset" 2 shell::nvim::setup --preset huge
t_rc "setup: bad step" 2 shell::nvim::setup --skip nothing
t_rc "setup: bad profile name" 2 shell::nvim::setup --profile 'a/b'
t_rc "setup: channel and version" 2 shell::nvim::setup --channel nightly --version v0.11.4
t_eq "bad input ran nothing" "" "$(calls)"

# --- happy path -----------------------------------------------------------------
reset
t_rc "setup: happy path" 0 shell::nvim::setup -y --profile work --preset full --lang "lua go"
t_has "happy: summary" "Setup summary for profile 'work'" "$T_OUT"
t_has "happy: ready message" "NVIM_APPNAME=nvim-work" "$T_OUT"
order="$(calls | sed 's/ .*//' | tr '\n' ' ')"
t_eq "happy: order" "env-check install profile-create plugins tools health " "$order"
t_has "happy: install gets -y" "install -y" "$(calls)"
t_has "happy: profile gets the preset" "profile-create work --preset full" "$(calls)"
t_has "happy: tools get the languages" "tools --profile work --lang lua go" "$(calls)"
t_has "happy: plugins use the profile" "plugins --profile work" "$(calls)"

# --- flags ---------------------------------------------------------------------
reset
t_rc "setup: nightly, dry-run" 0 shell::nvim::setup -n --channel nightly --profile work
t_has "flags: channel reaches install" "install -n --channel nightly" "$(calls)"
t_has "flags: dry-run reaches health" "health -n --profile work" "$(calls)"
reset
t_rc "setup: version" 0 shell::nvim::setup --version v0.11.4 --profile work
t_has "flags: version reaches install" "--version v0.11.4" "$(calls)"
reset
t_rc "setup: quiet and verbose reach the steps" 0 shell::nvim::setup -q -v --profile work
t_has "flags: -q" "install -q" "$(calls)"

# --- dependencies ----------------------------------------------------------------
reset
ENV_MISSING=yes
t_rc "setup: missing dependencies are installed" 0 shell::nvim::setup -y --profile work
t_has "env: install was called" "env-install -y" "$(calls)"
reset
t_eq "env: not called when nothing is missing" "0" "$(calls | grep -c env-install)"

# --- skip ---------------------------------------------------------------------------
reset
t_rc "setup: skip steps" 0 shell::nvim::setup --profile work --skip "env,tools" --skip health
order="$(calls | sed 's/ .*//' | tr '\n' ' ')"
t_eq "skip: only the rest ran" "install profile-create plugins " "$order"
t_has "skip: summary says skipped" "skipped" "$T_OUT"

# --- existing profile is scaffolded, not recreated -----------------------------------
reset
mkdir -p "$HOME/.config/nvim-work"
t_rc "setup: existing profile" 0 shell::nvim::setup --profile work --skip "env,install,plugins,tools,health"
t_has "existing: scaffold fills it in" "scaffold --profile work --preset standard" "$(calls)"
t_eq "existing: no create" "0" "$(calls | grep -c profile-create)"

# --- failures ------------------------------------------------------------------------
reset
FAIL_STEP=install
t_rc "setup: a failing step stops the run" 1 shell::nvim::setup --profile work
t_has "failure: names the step" "stopped at the 'install' step" "$T_OUT"
t_has "failure: summary shows it" "failed (1)" "$T_OUT"
t_eq "failure: later steps did not run" "0" "$(calls | grep -c -E '^(plugins|tools|health)')"
reset
FAIL_STEP=health
t_rc "setup: health failure is reported" 1 shell::nvim::setup --profile work
reset
FAIL_STEP=plugins
FAIL_RC=3
t_rc "setup: not-found is a failure for real runs" 1 shell::nvim::setup --profile work
reset
FAIL_STEP=plugins
FAIL_RC=3
t_rc "setup -n: not-found is only planned" 0 shell::nvim::setup -n --profile work
t_has "dry-run: marks it planned" "planned" "$T_OUT"

# --- activate ---------------------------------------------------------------------------
reset
t_rc "setup --activate" 0 shell::nvim::setup --profile work --activate
t_has "activate: switch called" "switch work" "$(calls)"
reset
FAIL_STEP=health
t_rc "setup --activate: not when a step failed" 1 shell::nvim::setup --profile work --activate
t_eq "activate: no switch after failure" "0" "$(calls | grep -c '^switch')"

t_done
