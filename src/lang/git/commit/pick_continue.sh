#!/usr/bin/env bash
# @file lang/git/commit/pick_continue.sh
# @brief shell::git::commit::pick::continue

# @description Continues a cherry-pick after the conflicts are resolved.
#   Refuses while any file is still in conflict (stage them with
#   shell::git::commit::pick::resolve first). It commits the commit git stopped
#   on and goes on with the rest of the sequence; if another conflict comes up
#   it stops there again.
# @option --no-edit Optional. Keep the commit message as it is instead of opening the editor.
# @option -n | --dry-run Optional. Print the git command instead of executing it.
# @option -h | --help Show this help message.
# @exitcode 0 The cherry-pick completed.
# @exitcode 1 Nothing in progress, conflicts remain, or it stopped again.
# @exitcode 2 Invalid usage.
# @see shell::git::commit::pick::resolve
# @example
#   shell::git::commit::pick::continue
#   shell::git::commit::pick::continue --no-edit
#
shell::git::commit::pick::continue() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Continue a cherry-pick after the conflicts are resolved"
		shell::logger::usage "shell::git::commit::pick::continue [-n] [--no-edit] [-h]"
		shell::logger::option "--no-edit" "Keep the commit message without opening the editor"
		shell::logger::option "-n, --dry-run" "Print the git command instead of executing it"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::commit::pick::continue --no-edit"
		return "$RETURN_SUCCESS"
	fi
	_shell::git::commit::pick::control continue "$@"
}
