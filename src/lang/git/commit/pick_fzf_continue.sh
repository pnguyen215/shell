#!/usr/bin/env bash
# @file lang/git/commit/pick_fzf_continue.sh
# @brief shell::git::commit::pick::fzf::continue

# @description Shows the cherry-pick state and asks before continuing it.
#   Prints shell::git::commit::pick::status, then a menu: continue or cancel.
#   It does not stage anything; files still in conflict make the continue refuse.
# @option --no-edit Optional. Keep the commit message without opening the editor.
# @option -n | --dry-run Optional. Print the git command instead of executing it.
# @option -h | --help Show this help message.
# @exitcode 0 Continued and completed.
# @exitcode 1 Nothing in progress, cancelled, or it could not continue.
# @exitcode 2 Invalid usage.
# @see shell::git::commit::pick::continue
# @example
#   shell::git::commit::pick::fzf::continue
#
shell::git::commit::pick::fzf::continue() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Show the cherry-pick state, then ask before continuing"
		shell::logger::usage "shell::git::commit::pick::fzf::continue [-n] [--no-edit] [-h]"
		shell::logger::option "--no-edit" "Keep the commit message without opening the editor"
		shell::logger::option "-n, --dry-run" "Print the git command instead of executing it"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::commit::pick::fzf::continue"
		return "$RETURN_SUCCESS"
	fi

	local arg
	for arg in "$@"; do
		case "$arg" in
		-n | --dry-run | --no-edit) ;;
		*)
			shell::logger::error "Unknown option or argument: $arg"
			return "$RETURN_INVALID"
			;;
		esac
	done

	shell::git::commit::pick::status || return "$RETURN_FAILURE"
	local choice
	choice="$(shell::ask::option "Continue the cherry-pick" "Cancel")"
	if [ "$choice" != "Continue the cherry-pick" ]; then
		shell::logger::info "Cancelled — the cherry-pick was left as it is"
		return "$RETURN_FAILURE"
	fi
	shell::git::commit::pick::continue "$@"
}
