#!/usr/bin/env bash
# @file lang/git/commit/pick_fzf_abort.sh
# @brief shell::git::commit::pick::fzf::abort

# @description Shows the cherry-pick state and asks before aborting it.
#   Prints shell::git::commit::pick::status and a reminder of what an abort
#   discards, then a menu: abort or cancel. Cancel is the first-line safety net
#   against aborting a long sequence by mistake.
# @option -n | --dry-run Optional. Print the git command instead of executing it.
# @option -h | --help Show this help message.
# @exitcode 0 Aborted.
# @exitcode 1 Nothing in progress, cancelled, or git failed.
# @exitcode 2 Invalid usage.
# @see shell::git::commit::pick::abort
# @example
#   shell::git::commit::pick::fzf::abort
#
shell::git::commit::pick::fzf::abort() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Show the cherry-pick state, then ask before aborting it"
		shell::logger::usage "shell::git::commit::pick::fzf::abort [-n] [-h]"
		shell::logger::option "-n, --dry-run" "Print the git command instead of executing it"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::commit::pick::fzf::abort"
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

	shell::git::commit::pick::status || return "$RETURN_FAILURE"
	shell::logger::warn "Aborting drops everything the cherry-pick changed, your conflict resolution included"
	local choice
	choice="$(shell::ask::option "Abort the cherry-pick" "Cancel")"
	if [ "$choice" != "Abort the cherry-pick" ]; then
		shell::logger::info "Cancelled — the cherry-pick was left as it is"
		return "$RETURN_FAILURE"
	fi
	shell::git::commit::pick::abort "$@"
}
