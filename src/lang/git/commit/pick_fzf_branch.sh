#!/usr/bin/env bash
# @file lang/git/commit/pick_fzf_branch.sh
# @brief shell::git::commit::pick::fzf::branch

# @description Picks a local branch first, then the commits to cherry-pick from it.
#   Two steps: choose the source branch (most recently updated first, with a
#   preview of its latest commits), then mark commits from it that are not in
#   HEAD. Narrowing to one branch keeps the commit list short.
# @option -c | --count Optional. Maximum number of commits listed (default 500).
# @option -n | --dry-run Optional. Print the git command instead of executing it.
# @option -h | --help Show this help message.
# @exitcode 0 The commits were applied.
# @exitcode 1 Cancelled, nothing to pick, or the cherry-pick failed.
# @exitcode 2 Invalid usage.
# @exitcode 11 The user picked "← Back" in the list; nothing was changed.
# @see shell::git::commit::pick::fzf
# @example
#   shell::git::commit::pick::fzf::branch
#
shell::git::commit::pick::fzf::branch() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Choose a local branch with fzf, then pick its commits to cherry-pick"
		shell::logger::usage "shell::git::commit::pick::fzf::branch [-n] [-c <N>] [-h]"
		shell::logger::option "-c, --count <N>" "Maximum commits listed (default 500)"
		shell::logger::option "-n, --dry-run" "Print the git command instead of executing it"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::commit::pick::fzf::branch"
		return "$RETURN_SUCCESS"
	fi

	local fzf_dry_run fzf_count fzf_rest
	local fzf_extra_ok="false"
	_shell::git::commit::pick::fzf::parse "$@" || return $?
	if [ -n "$fzf_rest" ]; then
		shell::logger::error "Unexpected argument: ${fzf_rest%%$'\n'*}"
		return "$RETURN_INVALID"
	fi
	_shell::git::commit::pick::guard stage || return "$RETURN_FAILURE"

	local branches picked
	branches="$(_shell::git::commit::pick::branches false)"
	if [ -z "$branches" ]; then
		shell::logger::warn "There is no other local branch"
		return "$RETURN_FAILURE"
	fi

	# CHANGED: back entry, last so Enter never lands on it by accident.
	picked="$(printf '%s\n%s\n' "$branches" "$SHELL_FZF_BACK_LABEL" | shell::fzf::select --height=60% --prompt="Source branch: " \
		'--preview=git log --oneline --color=always -n 15 {}' --preview-window='right:55%:wrap')" || {
		shell::logger::info "Cancelled — nothing was applied"
		return "$RETURN_FAILURE"
	}
	if [ -z "$picked" ]; then
		return "$RETURN_FAILURE"
	fi
	if [ "$picked" = "$SHELL_FZF_BACK_LABEL" ]; then
		shell::logger::info "Back — nothing was applied"
		return "$RETURN_BACK"
	fi

	_shell::git::commit::pick::fzf::engine "$fzf_dry_run" "$fzf_count" "Cherry-pick from ${picked}: " "$picked" --not HEAD
}
