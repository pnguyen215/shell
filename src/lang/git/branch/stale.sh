#!/usr/bin/env bash
# @file lang/git/branch/stale.sh
# @brief shell::git::branch::stale

# @description Report the local branches whose last commit is older than a number of days.
#   Report only: nothing is deleted. Oldest first. On a terminal the branch names are
#   cyan and the columns are aligned; elsewhere (or with `-q`) each line is
#   `name<TAB>days<TAB>date<TAB>hash`, ready for scripts.
# @option -d | --days Optional. Age threshold in days (default `SHELL_GIT_STALE_DAYS`, 90).
# @option -q | --plain Optional. Tab separated, no colour, no alignment.
# @option -h | --help Show this help message.
# @stdout One line per stale branch.
# @exitcode 0 The report was printed (it may be empty).
# @exitcode 1 Not inside a Git repository.
# @exitcode 2 Invalid usage.
# @example
#   shell::git::branch::stale
#   shell::git::branch::stale --days 30 --plain
#
shell::git::branch::stale() {
	_shell::git::core::env
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Report local branches with no commit for N days (report only)"
		shell::logger::usage "shell::git::branch::stale [-d <days>] [-q]"
		shell::logger::option "-d, --days <n>" "Age threshold in days (default: SHELL_GIT_STALE_DAYS, 90)"
		shell::logger::option "-q, --plain" "Tab separated, no colour"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::branch::stale --days 30"
		return "$RETURN_SUCCESS"
	fi

	local days="$SHELL_GIT_STALE_DAYS" plain="false"
	while [ "$#" -gt 0 ]; do
		case "$1" in
		-d | --days)
			days="${2-}"
			shift
			;;
		-q | --plain) plain="true" ;;
		*)
			shell::logger::error "Unknown argument: $1"
			return "$RETURN_INVALID"
			;;
		esac
		shift
	done
	case "$days" in
	'' | *[!0-9]*)
		shell::logger::error "--days must be a whole number (got '${days}')"
		return "$RETURN_INVALID"
		;;
	esac
	if ! git rev-parse --git-dir >/dev/null 2>&1; then
		shell::logger::error "Not inside a Git repository"
		return "$RETURN_FAILURE"
	fi

	local current now color="0"
	current="$(git symbolic-ref --quiet --short HEAD 2>/dev/null)"
	now="$(date +%s)"
	if [ "$plain" = "false" ] && [ -t 1 ] && [ -z "${NO_COLOR-}" ]; then color="1"; fi

	GIT_OPTIONAL_LOCKS=0 git for-each-ref --sort=committerdate \
		'--format=%(refname:short)%09%(committerdate:unix)%09%(committerdate:format:%Y-%m-%d %H:%M)%09%(objectname:short)' \
		refs/heads 2>/dev/null |
		awk -F'\t' -v now="$now" -v days="$days" -v cur="$current" -v color="$color" '
			$1 == cur { next }
			{ age = int((now - $2) / 86400)
			  if (age < days) next
			  n++; nm[n] = $1; ag[n] = age; dt[n] = $3; hs[n] = $4
			  if (length($1) > w) w = length($1) }
			END {
				esc = sprintf("%c", 27)
				for (i = 1; i <= n; i++) {
					if (color == "1")
						printf "%s[36m%s%s[0m%s  %s[2m%5dd  %s  %s%s[0m\n", esc, nm[i], esc, sprintf("%" (w - length(nm[i])) "s", ""), esc, ag[i], dt[i], hs[i], esc
					else
						printf "%s\t%d\t%s\t%s\n", nm[i], ag[i], dt[i], hs[i]
				}
			}'
	return "$RETURN_SUCCESS"
}
