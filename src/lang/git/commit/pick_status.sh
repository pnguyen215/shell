#!/usr/bin/env bash
# @file lang/git/commit/pick_status.sh
# @brief shell::git::commit::pick::status

# @description Shows the state of a cherry-pick in progress.
#
#   Reports the commit git is stopped on, how many commits are still waiting,
#   the files in conflict, and what is already staged, followed by the next step.
#   Exit status 0 means a cherry-pick is in progress and 1 that there is none,
#   so it can be used in a condition (`if shell::git::commit::pick::status -q`).
# @option -q | --quiet Optional. Print nothing; only the exit status tells.
# @option -h | --help Show this help message.
# @stdout The report (nothing with --quiet).
# @exitcode 0 A cherry-pick is in progress.
# @exitcode 1 No cherry-pick is in progress, or not in a repository.
# @exitcode 2 Invalid usage.
# @see shell::git::commit::pick::conflicts
# @see shell::git::commit::pick::continue
# @example
#   shell::git::commit::pick::status
#   shell::git::commit::pick::status -q && echo "busy"
#
shell::git::commit::pick::status() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Show the state of a cherry-pick in progress"
		shell::logger::usage "shell::git::commit::pick::status [-q] [-h]"
		shell::logger::option "-q, --quiet" "Print nothing; exit 0 when a cherry-pick is in progress, 1 otherwise"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::commit::pick::status"
		shell::logger::example "shell::git::commit::pick::status -q && echo busy"
		return "$RETURN_SUCCESS"
	fi

	local quiet="false"
	while [ "$#" -gt 0 ]; do
		case "$1" in
		-q | --quiet)
			quiet="true"
			shift
			;;
		*)
			shell::logger::error "Unknown option or argument: $1"
			return "$RETURN_INVALID"
			;;
		esac
	done

	if ! git rev-parse --git-dir >/dev/null 2>&1; then
		if [ "$quiet" = "false" ]; then shell::logger::error "Not inside a Git repository"; fi
		return "$RETURN_FAILURE"
	fi
	if ! _shell::git::commit::pick::in_progress; then
		if [ "$quiet" = "false" ]; then shell::logger::info "No cherry-pick in progress"; fi
		return "$RETURN_FAILURE"
	fi
	if [ "$quiet" = "true" ]; then
		return "$RETURN_SUCCESS"
	fi

	local current="" current_line="" branch conflicts staged hash subject remaining=0 conflict_count=0 file
	local first="true"

	branch="$(git symbolic-ref --short -q HEAD 2>/dev/null)"
	current="$(_shell::git::commit::pick::head_hash)" || current=""
	if [ -n "$current" ]; then
		current_line="$(git log -1 --format='%h %s' "$current" 2>/dev/null)"
	fi

	# The first to-do entry is the commit being handled (git drops it on --continue,
	# whether it stopped on it or you already committed it by hand); the rest wait.
	while IFS="$(printf '\t')" read -r hash subject; do
		if [ -z "$hash" ]; then continue; fi
		if [ "$first" = "true" ]; then
			first="false"
			continue
		fi
		remaining=$((remaining + 1))
	done <<EOF
$(_shell::git::commit::pick::todo)
EOF

	conflicts="$(_shell::git::commit::pick::conflict_files)"
	if [ -n "$conflicts" ]; then
		conflict_count="$(printf '%s\n' "$conflicts" | wc -l | tr -d ' ')"
	fi
	# Unmerged paths show up in --cached too; they are counted as conflicts, not as staged.
	staged="$(git diff --cached --name-only --diff-filter=ACDMRT 2>/dev/null | wc -l | tr -d ' ')"

	shell::logger::info "Cherry-pick in progress on '${branch:-detached HEAD}'"
	if [ -n "$current_line" ]; then
		shell::logger::info "  Stopped on : ${current_line}"
	else
		shell::logger::info "  Stopped between commits (you committed by hand; git carries on with the next one)"
	fi
	shell::logger::info "  Remaining  : ${remaining} commit(s) after it"
	shell::logger::info "  Staged     : ${staged} file(s)"
	shell::logger::info "  Conflicts  : ${conflict_count} file(s)"
	if [ -n "$conflicts" ]; then
		while IFS= read -r file; do
			shell::logger::info "    ✗ ${file}"
		done <<EOF
$conflicts
EOF
		shell::logger::info "Next: fix the files, then shell::git::commit::pick::resolve and shell::git::commit::pick::continue (or skip / abort)"
	else
		shell::logger::info "Next: shell::git::commit::pick::continue (or skip / abort)"
	fi
	return "$RETURN_SUCCESS"
}
