#!/usr/bin/env bash
# @file lang/git/commit/pick_merge.sh
# @brief shell::git::commit::pick::merge

# @description Cherry-picks a merge commit, following the parent you name.
#   `-m` says which parent is the mainline: `1` is the branch the merge was made
#   on (the usual choice), `2` the branch that was merged in. It is required, and
#   every revision must really be a merge with at least that many parents.
#   `git cherry-pick -m <N>`.
# @option -m | --mainline Required. Parent number to follow (1 = the branch merged into).
# @option -n | --dry-run Optional. Print the git command instead of executing it.
# @option -h | --help Show this help message.
# @arg $@ string revision: One or more merge commits.
# @exitcode 0 Success.
# @exitcode 1 The operation failed (not a merge, mainline too large, conflict).
# @exitcode 2 Invalid usage, or -m missing.
# @see shell::git::commit::pick::apply
# @example
#   shell::git::commit::pick::merge -m 1 a1b2c3d
#
shell::git::commit::pick::merge() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Cherry-pick a merge commit, following the parent given with -m"
		shell::logger::usage "shell::git::commit::pick::merge [-n] -m <parent-number> [-h] <revision>..."
		shell::logger::option "-m, --mainline <N>" "Parent to follow: 1 = branch merged into, 2 = branch merged in"
		shell::logger::option "-n, --dry-run" "Print the git command instead of executing it"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::commit::pick::merge -m 1 a1b2c3d"
		return "$RETURN_SUCCESS"
	fi

	local arg has_mainline="false"
	for arg in "$@"; do
		case "$arg" in
		--) break ;;
		-m | --mainline | --mainline=*) has_mainline="true" ;;
		esac
	done
	if [ "$has_mainline" = "false" ]; then
		shell::logger::error "-m <parent-number> is required (1 = the branch the merge was made on)"
		return "$RETURN_INVALID"
	fi
	shell::git::commit::pick::apply "$@"
}
