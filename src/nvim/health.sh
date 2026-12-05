#!/usr/bin/env bash
# @file nvim/health.sh
# @brief Health and diagnostics: :checkhealth summary, startup time with regression detection, and an environment report.
# @description
#   * `shell::nvim::health::check` runs `:checkhealth` headlessly in a profile and reduces it to pass / warn / fail
#     counts (items marked OK, WARNING and ERROR), listing the warnings and errors.
#   * `shell::nvim::health::startup` runs `nvim --startuptime` several times, reports the median and compares it
#     with a saved baseline (SHELL_NVIM_STARTUP_TOLERANCE percent) and an optional absolute limit.
#   * `shell::nvim::info` prints versions (Neovim, pinned plugins, Mason packages), the active profile and every path.

# @internal
# @description Reduce a `:checkhealth` report to counts. Item lines look like `- ✅ OK ...`, `- ⚠️ WARNING ...`, `- ❌ ERROR ...`.
# @arg $1 string The report file.
# @stdout `ok warn error` as three integers on one line.
# @exitcode 0 Always.
# @example
#   read -r ok warn err <<<"$(_shell::nvim::health_counts "$report")"
#
_shell::nvim::health_counts() {
	awk '
		/^[[:space:]]*- / {
			s = $0
			sub(/^[[:space:]]*- /, "", s)
			sub(/^[^A-Za-z]+/, "", s)
			if (s ~ /^ERROR/) e++
			else if (s ~ /^WARNING/) w++
			else if (s ~ /^OK/) o++
		}
		END { printf "%d %d %d\n", o, w, e }' "${1-/dev/null}"
}

# @internal
# @description Print the WARNING and ERROR items of a `:checkhealth` report, one per line, without the leading marks.
# @arg $1 string The report file.
# @arg $2 string Maximum lines to print (default 30).
# @stdout `ERROR ...` and `WARNING ...` lines.
# @exitcode 0 Always.
# @example
#   _shell::nvim::health_issues "$report" 20
#
_shell::nvim::health_issues() {
	awk -v max="${2:-30}" '
		/^[[:space:]]*- / {
			s = $0
			sub(/^[[:space:]]*- /, "", s)
			sub(/^[^A-Za-z]+/, "", s)
			if ((s ~ /^ERROR/ || s ~ /^WARNING/) && n < max) { print s; n++ }
		}' "${1-/dev/null}"
}

# @description Run `:checkhealth` headlessly in a profile and summarise it as pass / warn / fail.
#   Exit status 1 when any ERROR item exists (with `--strict`, also for warnings). `--out` keeps the full report.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print the Neovim command and run nothing.
# @option -q | --quiet Print only the summary line.
# @option -v | --verbose Also list every warning and error (default: up to 30).
# @option --profile Profile (default: the active one).
# @option --strict Treat warnings as failures.
# @option --out Save the full report to this file.
# @stdout The summary, then the warnings and errors.
# @exitcode 0 No errors (and no warnings with `--strict`).
# @exitcode 1 Errors found, or the report could not be produced.
# @exitcode 2 Invalid option.
# @exitcode 3 nvim or the profile is missing.
# @example
#   shell::nvim::health::check --profile work
#   shell::nvim::health::check --strict --out /tmp/health.txt
#
shell::nvim::health::check() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Run :checkhealth headlessly and summarise pass / warn / fail"
		shell::logger::usage "shell::nvim::health::check [-n] [-q] [-v] [--profile P] [--strict] [--out FILE]"
		shell::logger::option "-n, --dry-run" "Print the command and run nothing"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--strict" "Treat warnings as failures"
		shell::logger::option "--out" "Save the full report to FILE"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::health::check --profile work"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" strict="false" out=""
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--profile | --out)
			[ "$#" -ge 2 ] || {
				shell::logger::error "$1 needs a value"
				return "$RETURN_INVALID"
			}
			if [ "$1" = "--profile" ]; then profile="$2"; else out="$2"; fi
			shift
			;;
		--strict) strict="true" ;;
		*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		esac
		shift
	done
	profile="$(_shell::nvim::resolve_profile "$profile")"
	_shell::nvim::appname "$profile" >/dev/null || return "$RETURN_INVALID"
	_shell::nvim::profile_exists "$profile" || {
		shell::logger::error "Profile '$profile' does not exist."
		return "$RETURN_NOT_FOUND"
	}
	local report ok warn err rc
	local write_cmd='+lua vim.fn.writefile(vim.api.nvim_buf_get_lines(0, 0, -1, false), vim.env.SHELL_NVIM_HEALTH_OUT)'
	if [ "$dry_run" = "true" ]; then
		_shell::nvim::headless "$profile" +checkhealth "$write_cmd" +qa
		return "$RETURN_SUCCESS"
	fi
	report="$(mktemp "$(shell::os::temp_dir)/shell-nvim-health.XXXXXX")" || return "$RETURN_FAILURE"
	(
		export SHELL_NVIM_HEALTH_OUT="$report"
		_shell::nvim::headless "$profile" +checkhealth "$write_cmd" +qa >/dev/null 2>&1
	)
	rc=$?
	if [ "$rc" -eq 3 ] && ! _shell::nvim::bin >/dev/null 2>&1; then
		rm -f "$report"
		shell::logger::error "nvim was not found: install it with shell::nvim::install"
		return "$RETURN_NOT_FOUND"
	fi
	if [ ! -s "$report" ]; then
		rm -f "$report"
		shell::logger::error "Neovim produced no :checkhealth report (exit $rc): does the profile start? Try: NVIM_APPNAME=$(_shell::nvim::appname "$profile") nvim"
		return "$RETURN_FAILURE"
	fi
	read -r ok warn err <<EOF
$(_shell::nvim::health_counts "$report")
EOF
	if [ -n "$out" ]; then
		cp "$report" "$out" 2>/dev/null && _shell::nvim::info "Full report saved to $out"
	fi
	local state="pass"
	[ "$warn" -gt 0 ] && state="warn"
	[ "$err" -gt 0 ] && state="FAIL"
	printf 'health [%s]: %s ok, %s warning(s), %s error(s) (profile %s)\n' "$state" "$ok" "$warn" "$err" "$profile"
	if [ "$quiet" != "true" ] && [ $((warn + err)) -gt 0 ]; then
		local limit=30
		[ "$verbose" = "true" ] && limit=100000
		_shell::nvim::health_issues "$report" "$limit" | sed 's/^/  /'
	fi
	rm -f "$report"
	[ "$err" -gt 0 ] && return "$RETURN_FAILURE"
	[ "$strict" = "true" ] && [ "$warn" -gt 0 ] && return "$RETURN_FAILURE"
	return "$RETURN_SUCCESS"
}

# @internal
# @description Print the total startup time in milliseconds of one `nvim --startuptime` run.
# @arg $1 string Profile name.
# @stdout The milliseconds (for example `84.512`).
# @exitcode 0 Measured.
# @exitcode 1 The run failed or the log has no total.
# @example
#   ms="$(_shell::nvim::startup_once work)"
#
_shell::nvim::startup_once() {
	local log total
	log="$(mktemp "$(shell::os::temp_dir)/shell-nvim-startup.XXXXXX")" || return 1
	if ! _shell::nvim::headless "$1" --startuptime "$log" +qa >/dev/null 2>&1; then
		rm -f "$log"
		return 1
	fi
	total="$(awk '/NVIM STARTED|VIM STARTED/ { t = $1 } END { if (t != "") printf "%.3f\n", t + 0 }' "$log")"
	rm -f "$log"
	[ -n "$total" ] || return 1
	printf '%s\n' "$total"
}

# @description Measure startup time (median of several `--startuptime` runs) and flag regressions.
#   A regression is a median above the saved baseline by more than SHELL_NVIM_STARTUP_TOLERANCE percent
#   (`--tolerance`), or above an absolute `--threshold` in milliseconds. `--save-baseline` records the median
#   as the new baseline for the profile (SHELL_NVIM_STARTUP_DIR).
# @option -h | --help Show help and return.
# @option -n | --dry-run Print the Neovim command and run nothing.
# @option -q | --quiet Print only the result line.
# @option --profile Profile (default: the active one).
# @option --runs Number of runs (default SHELL_NVIM_STARTUP_RUNS, 5).
# @option --threshold Fail when the median exceeds this many milliseconds.
# @option --tolerance Allowed slowdown against the baseline, in percent (default SHELL_NVIM_STARTUP_TOLERANCE, 20).
# @option --save-baseline Record the median as the profile's baseline.
# @stdout `startup: median 84.5 ms (min .., max .., N runs)` and the comparison with the baseline.
# @exitcode 0 Measured; no regression.
# @exitcode 1 A regression, or Neovim failed to start.
# @exitcode 2 Invalid option or number.
# @exitcode 3 nvim or the profile is missing.
# @example
#   shell::nvim::health::startup --save-baseline
#   shell::nvim::health::startup --runs 10 --threshold 150
#
shell::nvim::health::startup() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Measure Neovim startup time and flag regressions against a baseline"
		shell::logger::usage "shell::nvim::health::startup [-n] [-q] [--profile P] [--runs N] [--threshold MS] [--tolerance PCT] [--save-baseline]"
		shell::logger::option "-n, --dry-run" "Print the command and run nothing"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--runs" "Number of runs (default 5)"
		shell::logger::option "--threshold" "Fail above this many milliseconds"
		shell::logger::option "--tolerance" "Allowed slowdown against the baseline, percent (default 20)"
		shell::logger::option "--save-baseline" "Record the median as the profile's baseline"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::health::startup --save-baseline"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" runs="$SHELL_NVIM_STARTUP_RUNS" threshold="" tol="$SHELL_NVIM_STARTUP_TOLERANCE" save="false"
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--profile | --runs | --threshold | --tolerance)
			[ "$#" -ge 2 ] || {
				shell::logger::error "$1 needs a value"
				return "$RETURN_INVALID"
			}
			case "$1" in
			--profile) profile="$2" ;;
			--runs) runs="$2" ;;
			--threshold) threshold="$2" ;;
			--tolerance) tol="$2" ;;
			esac
			shift
			;;
		--save-baseline) save="true" ;;
		*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		esac
		shift
	done
	case "$runs" in
	'' | *[!0-9]* | 0)
		shell::logger::error "--runs must be a positive integer"
		return "$RETURN_INVALID"
		;;
	esac
	[ "$runs" -le 100 ] || {
		shell::logger::error "--runs is limited to 100"
		return "$RETURN_INVALID"
	}
	case "$threshold" in *[!0-9.]*)
		shell::logger::error "--threshold must be a number of milliseconds"
		return "$RETURN_INVALID"
		;;
	esac
	case "$tol" in '' | *[!0-9.]*)
		shell::logger::error "--tolerance must be a percentage"
		return "$RETURN_INVALID"
		;;
	esac
	profile="$(_shell::nvim::resolve_profile "$profile")"
	local app
	app="$(_shell::nvim::appname "$profile")" || return "$RETURN_INVALID"
	_shell::nvim::profile_exists "$profile" || {
		shell::logger::error "Profile '$profile' does not exist."
		return "$RETURN_NOT_FOUND"
	}
	if [ "$dry_run" = "true" ]; then
		_shell::nvim::headless "$profile" --startuptime "<log>" +qa
		return "$RETURN_SUCCESS"
	fi
	_shell::nvim::bin >/dev/null 2>&1 || {
		shell::logger::error "nvim was not found: install it with shell::nvim::install"
		return "$RETURN_NOT_FOUND"
	}

	local i=0 ms all=""
	while [ "$i" -lt "$runs" ]; do
		ms="$(_shell::nvim::startup_once "$profile")" || {
			shell::logger::error "Neovim failed to start in profile '$profile' (run 'NVIM_APPNAME=$app nvim' to see why)."
			return "$RETURN_FAILURE"
		}
		all="$all$ms"$'\n'
		_shell::nvim::debug "run $((i + 1)): $ms ms"
		i=$((i + 1))
	done
	local median min max
	median="$(printf '%s' "$all" | sort -n | awk '{ a[NR] = $1 } END { if (NR % 2) printf "%.1f", a[(NR + 1) / 2]; else printf "%.1f", (a[NR / 2] + a[NR / 2 + 1]) / 2 }')"
	min="$(printf '%s' "$all" | sort -n | sed -n '1p')"
	max="$(printf '%s' "$all" | sort -n | tail -n 1)"
	printf 'startup: median %s ms (min %s, max %s, %s run(s), profile %s)\n' "$median" "$min" "$max" "$runs" "$profile"

	local file="$SHELL_NVIM_STARTUP_DIR/$app.ms" base="" regressed="false"
	[ -r "$file" ] && IFS= read -r base <"$file"
	if [ -n "$base" ]; then
		local verdict
		verdict="$(awk -v m="$median" -v b="$base" -v t="$tol" 'BEGIN { d = (b > 0) ? (m - b) * 100 / b : 0; printf "%s %.0f", (d > t) ? "regression" : "ok", d }')"
		case "$verdict" in
		regression*)
			shell::logger::warn "Startup regression: ${verdict#regression } % slower than the baseline of $base ms (tolerance $tol %)."
			regressed="true"
			;;
		*) _shell::nvim::info "Within tolerance of the baseline ($base ms, ${verdict#ok } %, tolerance $tol %)." ;;
		esac
	elif [ "$save" != "true" ]; then
		_shell::nvim::info "No baseline yet: run with --save-baseline to record this one."
	fi
	if [ -n "$threshold" ] && [ "$(awk -v m="$median" -v t="$threshold" 'BEGIN { print (m > t) ? 1 : 0 }')" = "1" ]; then
		shell::logger::warn "Startup of $median ms is above the limit of $threshold ms."
		regressed="true"
	fi
	if [ "$save" = "true" ]; then
		(umask 077 && mkdir -p "$SHELL_NVIM_STARTUP_DIR") && printf '%s\n' "$median" >"$file" || {
			shell::logger::error "Could not save the baseline to $file"
			return "$RETURN_FAILURE"
		}
		_shell::nvim::ok "Baseline saved: $median ms ($file)"
	fi
	[ "$regressed" = "true" ] && return "$RETURN_FAILURE"
	return "$RETURN_SUCCESS"
}

# @internal
# @description Print `name version` for every Mason package installed in a profile (version read from its receipt).
# @arg $1 string Profile name.
# @stdout One `name  version` line per package.
# @exitcode 0 Always.
# @example
#   _shell::nvim::mason_packages work
#
_shell::nvim::mason_packages() {
	local dir d name ver
	dir="$(_shell::nvim::profile_dir "$1" data)/mason/packages"
	[ -d "$dir" ] || return 0
	while IFS= read -r d; do
		[ -n "$d" ] || continue
		name="${d##*/}"
		ver="$(sed -n 's/.*"source":{"id":"pkg:[^"]*@\([^"?]*\).*/\1/p' "$d/mason-receipt.json" 2>/dev/null | sed -n '1p')"
		printf '%s  %s\n' "$name" "${ver:-unknown}"
	done <<EOF
$(find "$dir" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sort)
EOF
}

# @description Report Neovim and toolkit versions, the active profile and every path (config, data, state, cache).
#   Lists the plugins pinned in the lockfile and the Mason packages (language servers, formatters, ...) installed
#   in the profile, with versions.
# @option -h | --help Show help and return.
# @option --profile Profile (default: the active one).
# @option --short Only Neovim, the profile and the paths (no plugin or package lists).
# @stdout The report.
# @exitcode 0 Always (a missing Neovim is reported, not an error).
# @exitcode 2 Invalid option.
# @example
#   shell::nvim::info
#   shell::nvim::info --profile work --short
#
shell::nvim::info() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Report versions, the active profile and the config, data, state and cache paths"
		shell::logger::usage "shell::nvim::info [--profile P] [--short]"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--short" "Skip the plugin and package lists"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::info --profile work"
		return "$RETURN_SUCCESS"
	fi
	local profile="" short="false" nv_home nv_bin
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--profile)
			[ "$#" -ge 2 ] || {
				shell::logger::error "--profile needs a value"
				return "$RETURN_INVALID"
			}
			profile="$2"
			shift
			;;
		--short) short="true" ;;
		*)
			shell::logger::error "Unknown option: $1"
			return "$RETURN_INVALID"
			;;
		esac
		shift
	done
	profile="$(_shell::nvim::resolve_profile "$profile")"
	local app bin ver
	app="$(_shell::nvim::appname "$profile")" || return "$RETURN_INVALID"
	_shell::nvim::layout ""
	if bin="$(_shell::nvim::bin)"; then
		ver="$(_shell::nvim::version_of "$bin")"
		printf 'Neovim:    %s (%s)\n' "${ver:-unknown version}" "$bin"
	else
		printf 'Neovim:    not installed (shell::nvim::install)\n'
	fi
	local cur prev=""
	cur="$(_shell::nvim::current_tag "$nv_home")"
	[ -r "$nv_home/previous" ] && IFS= read -r prev <"$nv_home/previous"
	printf 'Toolkit:   active %s, previous %s (%s)\n' "${cur:-none}" "${prev:-none}" "$nv_home"
	printf 'Profile:   %s (NVIM_APPNAME=%s)%s\n' "$profile" "$app" "$([ -d "$(_shell::nvim::profile_dir "$profile" config)" ] || echo ' - not created yet')"
	printf 'Config:    %s\n' "$(_shell::nvim::profile_dir "$profile" config)"
	printf 'Data:      %s\n' "$(_shell::nvim::profile_dir "$profile" data)"
	printf 'State:     %s\n' "$(_shell::nvim::profile_dir "$profile" state)"
	printf 'Cache:     %s\n' "$(_shell::nvim::profile_dir "$profile" cache)"
	printf 'Backups:   %s\n' "$SHELL_NVIM_BACKUP_DIR"
	[ "$short" = "true" ] && return "$RETURN_SUCCESS"

	local lock plugins
	lock="$(_shell::nvim::lockfile "$profile")"
	if [ -r "$lock" ]; then
		plugins="$(shell::nvim::plugin::list --profile "$profile")"
		printf 'Plugins:   %s pinned in %s\n' "$(printf '%s\n' "$plugins" | sed '/^$/d' | wc -l | tr -d ' ')" "$lock"
		printf '%s\n' "$plugins" | sed 's/^/             /'
	else
		printf 'Plugins:   no lockfile yet (shell::nvim::plugin::sync)\n'
	fi
	local pkgs
	pkgs="$(_shell::nvim::mason_packages "$profile")"
	if [ -n "$pkgs" ]; then
		printf 'Tools:     %s Mason package(s)\n' "$(printf '%s\n' "$pkgs" | wc -l | tr -d ' ')"
		printf '%s\n' "$pkgs" | sed 's/^/             /'
	else
		printf 'Tools:     none installed (shell::nvim::tools::sync)\n'
	fi
	return "$RETURN_SUCCESS"
}
