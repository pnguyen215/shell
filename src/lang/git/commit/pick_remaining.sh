#!/usr/bin/env bash
# @file lang/git/commit/pick_remaining.sh
# @brief shell::git::commit::pick::remaining

# @description Lists the commits still waiting in a cherry-pick sequence.
#   Read from git's sequencer: the commits that come after the one it is
#   handling (stopped on, or already committed by hand), as
#   `<short hash> <subject>`, in the order they will be applied.
#   Exit status 0 means at least one is waiting and 1 that none is.
# @option -h | --help Show this help message.
# @stdout One `<short hash> <subject>` line per waiting commit.
# @exitcode 0 At least one commit is waiting.
# @exitcode 1 None is waiting, no cherry-pick is in progress, or not in a repository.
# @exitcode 2 Invalid usage.
# @see shell::git::commit::pick::status
# @example
#   shell::git::commit::pick::remaining
#
shell::git::commit::pick::remaining() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "List the commits still waiting in a cherry-pick sequence"
		shell::logger::usage "shell::git::commit::pick::remaining [-h]"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::commit::pick::remaining"
		return "$RETURN_SUCCESS"
	fi
	if [ "$#" -gt 0 ]; then
		shell::logger::error "Unknown option or argument: $1"
		return "$RETURN_INVALID"
	fi
	if ! git rev-parse --git-dir >/dev/null 2>&1; then
		shell::logger::error "Not inside a Git repository"
		return "$RETURN_FAILURE"
	fi
	if ! _shell::git::commit::pick::in_progress; then
		shell::logger::info "No cherry-pick in progress" >&2
		return "$RETURN_FAILURE"
	fi

	local hash subject first="true" count=0

	# The first to-do entry is the commit being handled; the ones after it wait.
	while IFS="$(printf '\t')" read -r hash subject; do
		if [ -z "$hash" ]; then continue; fi
		if [ "$first" = "true" ]; then
			first="false"
			continue
		fi
		printf '%s %s\n' "$hash" "$subject"
		count=$((count + 1))
	done <<EOF
$(_shell::git::commit::pick::todo)
EOF

	if [ "$count" -eq 0 ]; then
		shell::logger::info "No commits are waiting after the current one" >&2
		return "$RETURN_FAILURE"
	fi
	return "$RETURN_SUCCESS"
}
