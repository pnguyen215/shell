#!/usr/bin/env bash
# @file lang/git/commit/all.sh
# @brief shell::git::commit::all

# @description Displays a decorated commit graph across all refs in the current repository.
#
#   Runs git log --all with a coloured, decorated graph format, covering all
#   local branches, remote-tracking branches, and tags in the repository.
# @option -n | --dry-run Optional. Print the command via shell::logger::command_clip instead of executing it.
# @option -h | --help Show this help message.
# @exitcode 0 Success.
# @example
#   shell::git::commit::all
#   shell::git::commit::all -n
#
shell::git::commit::all() {
	if [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Show decorated commit graph history across all refs in the repository"
		shell::logger::usage "shell::git::commit::all [-n] [-h]"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::option "-n, --dry-run" "Print the command instead of executing it"
		shell::logger::example "shell::git::commit::all"
		shell::logger::example "shell::git::commit::all -n"
		return $RETURN_SUCCESS
	fi

	local dry_run="false"
	if [ "$1" = "-n" ] || [ "$1" = "--dry-run" ]; then
		dry_run="true"
		shift
	fi

	# ---------------------------------------------------------------------------
	# Log format — coloured graph: hash, relative time, absolute time, author, refs, subject.
	# ---------------------------------------------------------------------------
	local log_format="%C(bold blue)%H (%h)%C(reset) - %C(bold green)(%ar at %ad)%C(reset) %C(white)%an%C(reset)%C(bold yellow)%d%C(reset) %C(dim white)- %s%C(reset)"
	local cmd_log="git log --graph --decorate --all --date=format:'%Y-%m-%d %H:%M:%S' --format=format:\"${log_format}\""

	if [ "$dry_run" = "true" ]; then
		shell::logger::command_clip "$cmd_log"
		return $RETURN_SUCCESS
	fi

	shell::logger::assert "$cmd_log" \
		"Full repository commit history displayed" "Git log aborted" || return $?

	return $RETURN_SUCCESS
}
