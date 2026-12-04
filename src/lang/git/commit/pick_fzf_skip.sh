#!/usr/bin/env bash
# @file lang/git/commit/pick_fzf_skip.sh
# @brief shell::git::commit::pick::fzf::skip

# @description Shows the commit that is blocking the cherry-pick and asks before skipping it.
#   Prints the commit being picked, then a menu: skip it or cancel. Skipping
#   discards that commit's changes and carries on with the rest.
# @option -n | --dry-run Optional. Print the git command instead of executing it.
# @option -h | --help Show this help message.
# @exitcode 0 Skipped; the cherry-pick completed.
# @exitcode 1 Nothing in progress, cancelled, or it stopped again.
# @exitcode 2 Invalid usage.
# @see shell::git::commit::pick::skip
# @example
#   shell::git::commit::pick::fzf::skip
#
shell::git::commit::pick::fzf::skip() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Show the commit being picked, then ask before skipping it"
		shell::logger::usage "shell::git::commit::pick::fzf::skip [-n] [-h]"
		shell::logger::option "-n, --dry-run" "Print the git command instead of executing it"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::commit::pick::fzf::skip"
		return "$RETURN_SUCCESS"
	fi

	local arg
	for arg in "$@"; do
		case "$arg" in
		-n | --dry-run) ;;
		*)
			shell::logger::error "Unknown option or argument: $arg"
			return "$RETURN_INVALID"
			;;
		esac
	done

	if ! _shell::git::commit::pick::in_progress; then
		shell::logger::warn "No cherry-pick in progress; nothing to skip"
		return "$RETURN_FAILURE"
	fi
	local hash choice
	if hash="$(_shell::git::commit::pick::head_hash)"; then
		shell::logger::info "Commit that will be skipped:"
		git show --format=fuller --stat "$hash"
	fi
	choice="$(shell::ask::option "Skip this commit" "Cancel")"
	if [ "$choice" != "Skip this commit" ]; then
		shell::logger::info "Cancelled — the cherry-pick was left as it is"
		return "$RETURN_FAILURE"
	fi
	shell::git::commit::pick::skip "$@"
}
