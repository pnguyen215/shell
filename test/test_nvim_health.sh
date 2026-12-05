#!/usr/bin/env bash
# shell::nvim::health::check / ::startup and shell::nvim::info : the :checkhealth parser, exit statuses, startup median,
# baseline and regression detection, and the report. A fake nvim answers :checkhealth and --startuptime.
. "${SHELL_TEST_ROOT:?run tests through test/run_tests.sh (make test), never directly}/test/lib.sh"
t_setup
. "$SHELL_TEST_ROOT/test/support/nvim_toolkit.sh"
unset NVIM_APPNAME XDG_CONFIG_HOME
nv_fake_nvim
nv_health_hook
export SHELL_NVIM_BIN="$HOME/fakebin/nvim"
shell::nvim::profile::create work >/dev/null 2>&1

export FAKE_HEALTH="$HOME/health.txt"
write_health() { printf '%s\n' "$@" >"$FAKE_HEALTH"; }

# --- check ----------------------------------------------------------------------------------
write_health "==============================================================================" "vim.lsp:  ✅" "" "vim.lsp: Active Clients ~" "- ✅ OK Nothing to see" "" "provider ~" "- ✅ OK clipboard found" "- ✅ OK python found"
t_rc "check: all ok" 0 shell::nvim::health::check --profile work
t_has "check: summary" "health [pass]: 3 ok, 0 warning(s), 0 error(s)" "$T_OUT"

write_health "- ✅ OK one" "- ⚠️ WARNING ripgrep not available" "  - ADVICE:" "    - install ripgrep" "- ✅ OK two"
t_rc "check: warnings pass" 0 shell::nvim::health::check --profile work
t_has "check: warn summary" "health [warn]: 2 ok, 1 warning(s), 0 error(s)" "$T_OUT"
t_has "check: lists the warning" "WARNING ripgrep not available" "$T_OUT"
t_lacks "check: advice lines are not items" "install ripgrep" "$T_OUT"
t_rc "check --strict: warnings fail" 1 shell::nvim::health::check --profile work --strict
t_rc "check -q: summary only" 0 shell::nvim::health::check --profile work -q
t_lacks "check -q: no details" "ripgrep" "$T_OUT"

write_health "- ✅ OK fine" "- ❌ ERROR Could not load treesitter" "- ⚠️ WARNING w" "- ❌ ERROR text mentioning WARNING and OK inside"
t_rc "check: errors fail" 1 shell::nvim::health::check --profile work
t_has "check: fail summary" "health [FAIL]: 1 ok, 1 warning(s), 2 error(s)" "$T_OUT"
t_has "check: lists errors" "ERROR Could not load treesitter" "$T_OUT"
t_rc "check --out" 1 shell::nvim::health::check --profile work --out "$HOME/full report.txt"
t_eq "check --out: the full report was saved" "$(cat "$FAKE_HEALTH")" "$(cat "$HOME/full report.txt")"

# many issues are capped, --verbose lists them all
{
	i=0
	while [ "$i" -lt 40 ]; do
		printf -- '- ⚠️ WARNING w%s\n' "$i"
		i=$((i + 1))
	done
} >"$FAKE_HEALTH"
t_rc "check: many warnings" 0 shell::nvim::health::check --profile work
t_eq "check: capped at 30 lines of detail" "30" "$(printf '%s\n' "$T_OUT" | grep -c 'WARNING w')"
t_rc "check -v: everything" 0 shell::nvim::health::check --profile work -v
t_eq "check -v: all 40" "40" "$(printf '%s\n' "$T_OUT" | grep -c 'WARNING w')"

: >"$FAKE_NVIM_LOG"
t_rc "check -n" 0 shell::nvim::health::check -n --profile work
t_has "check -n: the command" "NVIM_APPNAME=nvim-work" "$T_OUT"
t_has "check -n: checkhealth" "+checkhealth" "$T_OUT"
t_eq "check -n: nvim not started" "" "$(cat "$FAKE_NVIM_LOG")"
: >"$FAKE_HEALTH"
t_rc "check: no report produced" 1 shell::nvim::health::check --profile work
t_has "check: explains" "no :checkhealth report" "$T_OUT"
t_rc "check: missing profile" 3 shell::nvim::health::check --profile nope
t_rc "check: invalid profile" 2 shell::nvim::health::check --profile "a/b"
t_rc "check: unknown option" 2 shell::nvim::health::check --bogus
t_rc "check: help" 0 shell::nvim::health::check -h
t_eq "check: no temp files left" "0" "$(find "${TMPDIR:-/tmp}" -maxdepth 1 -name 'shell-nvim-health.*' 2>/dev/null | wc -l | tr -d ' ')"

# --- startup ----------------------------------------------------------------------------------
export FAKE_STARTUP_MS="80.0 90.0 100.0 70.0 85.0"
t_rc "startup: median of 5" 0 shell::nvim::health::startup --profile work
t_has "startup: median" "median 85.0 ms (min 70.000, max 100.000, 5 run(s)" "$T_OUT"
t_has "startup: no baseline yet" "No baseline yet" "$T_OUT"
: >"$FAKE_RUN_COUNT"
export FAKE_STARTUP_MS="50.0 60.0"
t_rc "startup: median of 2 is the mean" 0 shell::nvim::health::startup --profile work --runs 2
t_has "startup: even median" "median 55.0 ms" "$T_OUT"

: >"$FAKE_RUN_COUNT"
export FAKE_STARTUP_MS="100.0"
t_rc "startup --save-baseline" 0 shell::nvim::health::startup --profile work --runs 3 --save-baseline
t_eq "baseline: saved" "100.0" "$(cat "$SHELL_NVIM_STARTUP_DIR/nvim-work.ms")"
: >"$FAKE_RUN_COUNT"
export FAKE_STARTUP_MS="110.0"
t_rc "startup: within tolerance" 0 shell::nvim::health::startup --profile work --runs 3
t_has "startup: says within tolerance" "Within tolerance" "$T_OUT"
: >"$FAKE_RUN_COUNT"
export FAKE_STARTUP_MS="130.0"
t_rc "startup: regression" 1 shell::nvim::health::startup --profile work --runs 3
t_has "startup: flags the regression" "Startup regression: 30 % slower than the baseline of 100.0 ms" "$T_OUT"
: >"$FAKE_RUN_COUNT"
t_rc "startup: a wider tolerance accepts it" 0 shell::nvim::health::startup --profile work --runs 3 --tolerance 50
: >"$FAKE_RUN_COUNT"
export FAKE_STARTUP_MS="90.0"
t_rc "startup: faster is fine" 0 shell::nvim::health::startup --profile work --runs 3
: >"$FAKE_RUN_COUNT"
t_rc "startup: absolute threshold" 1 shell::nvim::health::startup --profile work --runs 3 --threshold 80
t_has "startup: names the limit" "above the limit of 80 ms" "$T_OUT"
: >"$FAKE_RUN_COUNT"
t_rc "startup: threshold met" 0 shell::nvim::health::startup --profile work --runs 3 --threshold 200
: >"$FAKE_NVIM_LOG"
t_rc "startup -n" 0 shell::nvim::health::startup -n --profile work
t_has "startup -n: the command" "--startuptime" "$T_OUT"
t_eq "startup -n: nvim not started" "" "$(cat "$FAKE_NVIM_LOG")"
t_rc "startup: runs not a number" 2 shell::nvim::health::startup --profile work --runs abc
t_rc "startup: zero runs" 2 shell::nvim::health::startup --profile work --runs 0
t_rc "startup: too many runs" 2 shell::nvim::health::startup --profile work --runs 1000
t_rc "startup: bad threshold" 2 shell::nvim::health::startup --profile work --threshold fast
t_rc "startup: bad tolerance" 2 shell::nvim::health::startup --profile work --tolerance -5
t_rc "startup: missing profile" 3 shell::nvim::health::startup --profile nope
t_rc "startup: unknown option" 2 shell::nvim::health::startup --bogus
FAKE_NVIM_RC=1 t_rc "startup: nvim fails to start" 1 shell::nvim::health::startup --profile work --runs 1
t_has "startup: tells how to see why" "to see why" "$T_OUT"
t_rc "startup: help" 0 shell::nvim::health::startup -h
t_eq "startup: no temp files left" "0" "$(find "${TMPDIR:-/tmp}" -maxdepth 1 -name 'shell-nvim-startup.*' 2>/dev/null | wc -l | tr -d ' ')"

# --- info -----------------------------------------------------------------------------------------
W="$HOME/.config/nvim-work"
mkdir -p "$HOME/.local/share/nvim-work/mason/packages/stylua"
printf '{"name":"stylua","source":{"id":"pkg:github/johnnymorganz/stylua@v2.6.0","type":"registry+v1"}}\n' >"$HOME/.local/share/nvim-work/mason/packages/stylua/mason-receipt.json"
mkdir -p "$HOME/.local/share/nvim-work/mason/packages/odd"
printf '{\n  "lazy.nvim": { "branch": "main", "commit": "85c7ff3711b730b4030d03144f6db6375044ae82" }\n}\n' >"$W/lazy-lock.json"
export FAKE_NVIM_VERSION="v0.11.4"
t_rc "info" 0 shell::nvim::info --profile work
t_has "info: nvim version" "v0.11.4" "$T_OUT"
t_has "info: profile and app name" "work (NVIM_APPNAME=nvim-work)" "$T_OUT"
t_has "info: config path" "Config:    $W" "$T_OUT"
t_has "info: data path" "Data:      $HOME/.local/share/nvim-work" "$T_OUT"
t_has "info: state path" "State:     $HOME/.local/state/nvim-work" "$T_OUT"
t_has "info: cache path" "Cache:     $HOME/.cache/nvim-work" "$T_OUT"
t_has "info: pinned plugin" "lazy.nvim  main  85c7ff3" "$T_OUT"
t_has "info: Mason package version" "stylua  v2.6.0" "$T_OUT"
t_has "info: a package without a readable receipt" "odd  unknown" "$T_OUT"
t_rc "info --short" 0 shell::nvim::info --profile work --short
t_lacks "info --short: no plugin list" "lazy.nvim" "$T_OUT"
t_rc "info: profile not created yet" 0 shell::nvim::info --profile ghost
t_has "info: says so" "not created yet" "$T_OUT"
SHELL_NVIM_BIN="$HOME/nothing" PATH="/usr/bin:/bin" t_rc "info: no nvim" 0 shell::nvim::info --profile work --short
t_has "info: reports a missing nvim" "not installed" "$T_OUT"
t_rc "info: invalid profile" 2 shell::nvim::info --profile "a/b"
t_rc "info: unknown option" 2 shell::nvim::info --bogus
t_rc "info: help" 0 shell::nvim::info -h

t_done
