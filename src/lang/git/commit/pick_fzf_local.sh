#!/usr/bin/env bash
# @file lang/git/commit/pick_fzf_local.sh
# @brief shell::git::commit::pick::fzf::local

# @description Picks commits from the local branches and cherry-picks them.
#   Like shell::git::commit::pick::fzf, but listing only commits that live on
#   local branches and are not in HEAD. An optional argument narrows the
#   branches: the exact name of one branch, or a glob such as `feature/*`.
# @option --include-head Optional. Also list commits already in HEAD.
# @option -c | --count Optional. Maximum number of commits listed (default 500).
# @option -n | --dry-run Optional. Print the git command instead of executing it.
# @option -h | --help Show this help message.
# @arg $1 string pattern: Optional. A branch name, or a glob selecting branches (e.g. `feature/*`).
# @exitcode 0 The commits were applied.
# @exitcode 1 Cancelled, nothing to pick, or the cherry-pick failed.
# @exitcode 2 Invalid usage.
# @see shell::git::commit::pick::fzf
# @example
#   shell::git::commit::pick::fzf::local
#   shell::git::commit::pick::fzf::local 'hotfix/*'
#
shell::git::commit::pick::fzf::local() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Pick commits from the local branches with fzf and cherry-pick them"
		shell::logger::usage "shell::git::commit::pick::fzf::local [-n] [-c <N>] [--include-head] [<branch-glob>]"
		shell::logger::item "branch-glob" "Only branches matching this glob (e.g. 'feature/*')"
		shell::logger::option "--include-head" "Also list commits already in HEAD"
		shell::logger::option "-c, --count <N>" "Maximum commits listed (default 500)"
		shell::logger::option "-n, --dry-run" "Print the git command instead of executing it"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::commit::pick::fzf::local"
		shell::logger::example "shell::git::commit::pick::fzf::local 'hotfix/*'"
		return "$RETURN_SUCCESS"
	fi

	local fzf_dry_run fzf_count fzf_rest include_head="false" pattern="" item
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
			if [ -n "$pattern" ]; then
				shell::logger::error "Only one branch pattern is accepted"
				return "$RETURN_INVALID"
			fi
			pattern="$item"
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
	if [ -z "$pattern" ]; then
		log_args+=(--branches)
	else
		case "$pattern" in
		*[\*\?\[]*) log_args+=("--branches=${pattern}") ;;
		*)
			# git reads a pattern without glob characters as "<pattern>/*", which
			# would miss the branch of that exact name; an existing branch is used as is.
			if git show-ref --verify --quiet "refs/heads/${pattern}"; then
				log_args+=("$pattern")
			else
				log_args+=("--branches=${pattern}")
			fi
			;;
		esac
	fi
	if [ "$include_head" = "false" ]; then log_args+=(--not HEAD); fi

	_shell::git::commit::pick::fzf::engine "$fzf_dry_run" "$fzf_count" "Cherry-pick from local branches: " "${log_args[@]}"
}
