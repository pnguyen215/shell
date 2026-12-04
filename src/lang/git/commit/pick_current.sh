#!/usr/bin/env bash
# @file lang/git/commit/pick_current.sh
# @brief shell::git::commit::pick::current

# @description Shows the commit git is currently trying to apply.
#   That is the commit `CHERRY_PICK_HEAD` points to, the one that stopped with a
#   conflict. Exit status 1 when there is none.
# @option --hash Optional. Print only the full hash, for scripts.
# @option -h | --help Show this help message.
# @stdout The commit (hash, author, dates, message) or, with --hash, its full hash.
# @exitcode 0 A commit is being picked.
# @exitcode 1 No commit is being picked, or not in a repository.
# @exitcode 2 Invalid usage.
# @see shell::git::commit::pick::status
# @example
#   shell::git::commit::pick::current
#   hash="$(shell::git::commit::pick::current --hash)"
#
shell::git::commit::pick::current() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Show the commit currently being cherry-picked (CHERRY_PICK_HEAD)"
		shell::logger::usage "shell::git::commit::pick::current [--hash] [-h]"
		shell::logger::option "--hash" "Print only the full hash"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::commit::pick::current"
		shell::logger::example "shell::git::commit::pick::current --hash"
		return "$RETURN_SUCCESS"
	fi

	local hash_only="false" hash
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--hash)
			hash_only="true"
			shift
			;;
		*)
			shell::logger::error "Unknown option or argument: $1"
			return "$RETURN_INVALID"
			;;
		esac
	done

	if ! git rev-parse --git-dir >/dev/null 2>&1; then
		shell::logger::error "Not inside a Git repository"
		return "$RETURN_FAILURE"
	fi
	if ! hash="$(_shell::git::commit::pick::head_hash)"; then
		shell::logger::warn "No commit is being cherry-picked (CHERRY_PICK_HEAD not found)"
		return "$RETURN_FAILURE"
	fi

	if [ "$hash_only" = "true" ]; then
		printf '%s\n' "$hash"
		return "$RETURN_SUCCESS"
	fi
	git show --format=fuller --stat "$hash"
}
