#!/usr/bin/env bash
# @file lang/git/commit/spec_history_fzf_current.sh
# @brief shell::git::commit::spec::history::fzf::current

# @description Convenience wrapper around shell::git::commit::spec::history::fzf that
#   automatically detects the currently checked-out branch and opens the
#   interactive commit history viewer for it.
# @option -n | --dry-run Optional. Print the commands instead of executing them.
# @option -h | --help Show this help message.
# @exitcode 0 Success.
# @exitcode 1 The operation failed.
# @exitcode 11 The user picked the "← Back" entry (SHELL_FZF_BACK_LABEL); nothing was changed.
# @example
#   shell::git::commit::spec::history::fzf::current
#   shell::git::commit::spec::history::fzf::current -n
#
shell::git::commit::spec::history::fzf::current() {
	if [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Open interactive commit history viewer for the currently checked-out branch"
		shell::logger::usage "shell::git::commit::spec::history::fzf::current [-n] [-h]"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::option "-n, --dry-run" "Print the commands instead of executing them"
		shell::logger::example "shell::git::commit::spec::history::fzf::current"
		shell::logger::example "shell::git::commit::spec::history::fzf::current -n"
		return $RETURN_SUCCESS
	fi

	local current_branch
	current_branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)

	if [ -z "$current_branch" ]; then
		shell::logger::error "Not inside a Git repository"
		return $RETURN_FAILURE
	fi

	if [ "$1" = "-n" ] || [ "$1" = "--dry-run" ]; then
		shell::git::commit::spec::history::fzf -n "${current_branch}"
	else
		shell::git::commit::spec::history::fzf "${current_branch}"
	fi
}
