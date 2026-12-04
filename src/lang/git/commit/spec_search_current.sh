#!/usr/bin/env bash
# @file lang/git/commit/spec_search_current.sh
# @brief shell::git::commit::spec::search::current

# @description Presents a multi-select picker of all commits on the currently active branch,
#   then prints each selected commit's info to the console and copies it to the clipboard.
#
#   Detects the currently active branch and forwards it to shell::git::commit::spec::search
#   to present the commit multi-select for that branch. If not inside a Git repository, an error is logged and the function returns with failure.
# @option -h | --help Show this help message.
# @exitcode 1 The operation failed.
# @exitcode 11 The user picked the "← Back" entry (SHELL_FZF_BACK_LABEL); nothing was changed.
# @example
#   shell::git::commit::spec::search::current
#
shell::git::commit::spec::search::current() {
	local current_branch
	current_branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)
	if [ -z "$current_branch" ]; then
		shell::logger::error "Not inside a Git repository"
		return $RETURN_FAILURE
	fi
	shell::git::commit::spec::search "$current_branch"
}
