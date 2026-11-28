#!/usr/bin/env bash
# @file lang/git/commit/pick_fzf_range.sh
# @brief shell::git::commit::pick::fzf::range

# @description Picks the commits of a range one by one and cherry-picks the chosen ones.
#   Where shell::git::commit::pick::range applies the whole range, this lists the
#   commits of `A..B` so you can mark only some of them. They are applied oldest
#   first.
# @option -c | --count Optional. Maximum number of commits listed (default 500).
# @option -n | --dry-run Optional. Print the git command instead of executing it.
# @option -h | --help Show this help message.
# @arg $1 string range: `A..B`, e.g. `main..feature`.
# @exitcode 0 The chosen commits were applied.
# @exitcode 1 Cancelled, the range is empty, or the cherry-pick failed.
# @exitcode 2 Invalid usage.
# @see shell::git::commit::pick::range
# @example
#   shell::git::commit::pick::fzf::range main..feature
#
shell::git::commit::pick::fzf::range() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Choose some of the commits of a range with fzf and cherry-pick them"
		shell::logger::usage "shell::git::commit::pick::fzf::range [-n] [-c <N>] [-h] <A..B>"
		shell::logger::item "A..B" "Commits reachable from B but not from A"
		shell::logger::option "-c, --count <N>" "Maximum commits listed (default 500)"
		shell::logger::option "-n, --dry-run" "Print the git command instead of executing it"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::commit::pick::fzf::range main..feature"
		return "$RETURN_SUCCESS"
	fi

	local fzf_dry_run fzf_count fzf_rest range side
	local fzf_extra_ok="false"
	_shell::git::commit::pick::fzf::parse "$@" || return $?
	range="${fzf_rest%%$'\n'*}"
	if [ -z "$range" ]; then
		shell::logger::error "A range is required, e.g. main..feature"
		return "$RETURN_INVALID"
	fi
	if [ "$(printf '%s' "$fzf_rest" | grep -c .)" -gt 1 ]; then
		shell::logger::error "Only one range is accepted"
		return "$RETURN_INVALID"
	fi
	case "$range" in
	*...*)
		shell::logger::error "A three-dot range (A...B) has no order to replay; use A..B"
		return "$RETURN_INVALID"
		;;
	*..*) ;;
	*)
		shell::logger::error "Not a range: '${range}' (expected A..B)"
		return "$RETURN_INVALID"
		;;
	esac
	if ! git rev-parse --git-dir >/dev/null 2>&1; then
		shell::logger::error "Not inside a Git repository"
		return "$RETURN_FAILURE"
	fi
	for side in "${range%%..*}" "${range#*..}"; do
		if [ -n "$side" ] && ! git rev-parse --verify --quiet "${side}^{commit}" >/dev/null 2>&1; then
			shell::logger::error "Not a valid commit in the range: '${side}'"
			return "$RETURN_FAILURE"
		fi
	done

	_shell::git::commit::pick::fzf::engine "$fzf_dry_run" "$fzf_count" "Cherry-pick from ${range}: " "$range"
}
