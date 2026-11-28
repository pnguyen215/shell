#!/usr/bin/env bash
# @file lang/git/commit/pick_fzf_remote.sh
# @brief shell::git::commit::pick::fzf::remote

# @description Picks commits from the remote-tracking branches and cherry-picks them.
#   Like shell::git::commit::pick::fzf, but listing only commits reachable from
#   remote-tracking refs (what the last fetch brought) and not in HEAD. An
#   optional remote name narrows it, e.g. `origin`.
# @option --include-head Optional. Also list commits already in HEAD.
# @option -c | --count Optional. Maximum number of commits listed (default 500).
# @option -n | --dry-run Optional. Print the git command instead of executing it.
# @option -h | --help Show this help message.
# @arg $1 string remote: Optional. Only this remote (e.g. `origin`).
# @exitcode 0 The commits were applied.
# @exitcode 1 Cancelled, nothing to pick, or the cherry-pick failed.
# @exitcode 2 Invalid usage.
# @see shell::git::commit::pick::fzf
# @example
#   shell::git::commit::pick::fzf::remote
#   shell::git::commit::pick::fzf::remote origin
#
shell::git::commit::pick::fzf::remote() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Pick commits from the remote-tracking branches with fzf and cherry-pick them"
		shell::logger::usage "shell::git::commit::pick::fzf::remote [-n] [-c <N>] [--include-head] [<remote>]"
		shell::logger::item "remote" "Only this remote (e.g. origin)"
		shell::logger::option "--include-head" "Also list commits already in HEAD"
		shell::logger::option "-c, --count <N>" "Maximum commits listed (default 500)"
		shell::logger::option "-n, --dry-run" "Print the git command instead of executing it"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::note "Run git fetch first: only what is already fetched can be listed."
		shell::logger::example "shell::git::commit::pick::fzf::remote origin"
		return "$RETURN_SUCCESS"
	fi

	local fzf_dry_run fzf_count fzf_rest include_head="false" remote="" item
	local fzf_extra_ok="true"
	_shell::git::commit::pick::fzf::parse "$@" || return $?
	while IFS= read -r item; do
		case "$item" in
		'') ;;
		--include-head) include_head="true" ;;
		-*)
			shell::logger::error "Unknown option: $item"
			return "$RETURN_INVALID"
			;;
		*)
			if [ -n "$remote" ]; then
				shell::logger::error "Only one remote is accepted"
				return "$RETURN_INVALID"
			fi
			remote="$item"
			;;
		esac
	done <<EOF
$fzf_rest
EOF

	if ! git rev-parse --git-dir >/dev/null 2>&1; then
		shell::logger::error "Not inside a Git repository"
		return "$RETURN_FAILURE"
	fi
	local -a log_args=()
	if [ -n "$remote" ]; then
		log_args+=("--remotes=${remote}")
	else
		log_args+=(--remotes)
	fi
	if [ "$include_head" = "false" ]; then log_args+=(--not HEAD); fi

	_shell::git::commit::pick::fzf::engine "$fzf_dry_run" "$fzf_count" "Cherry-pick from remote branches: " "${log_args[@]}"
}
