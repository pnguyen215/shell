#!/usr/bin/env bash
# @file lang/git/commit/pick_fzf_current.sh
# @brief shell::git::commit::pick::fzf::current

# @description Picks commits from the current branch's own history.
#   Lists the history of the current branch, lets you mark commits, then asks
#   which other local branch should receive them and applies them there (the
#   branch is switched, with `-x`). The commits are already in HEAD, so applying
#   them onto the same branch would do nothing; this is for moving or copying
#   commits made on the wrong branch. Needs a clean working tree.
# @option -c | --count Optional. Maximum number of commits listed (default 500).
# @option -n | --dry-run Optional. Print the git commands instead of executing them.
# @option -h | --help Show this help message.
# @exitcode 0 The commits were applied on the other branch.
# @exitcode 1 Cancelled, nothing to pick, or the backport failed or stopped on a conflict.
# @exitcode 2 Invalid usage.
# @see shell::git::commit::pick::backport
# @example
#   shell::git::commit::pick::fzf::current
#
shell::git::commit::pick::fzf::current() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Pick commits from this branch's history and apply them onto another branch"
		shell::logger::usage "shell::git::commit::pick::fzf::current [-n] [-c <N>] [-h]"
		shell::logger::option "-c, --count <N>" "Maximum commits listed (default 500)"
		shell::logger::option "-n, --dry-run" "Print the git commands instead of executing them"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::note "These commits are already in HEAD, so they are applied onto a branch you choose next."
		shell::logger::example "shell::git::commit::pick::fzf::current"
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

	local current candidates branches step choice rc hash target
	local -a hashes=() backport_args=() branch_list=()
	current="$(git symbolic-ref --short -q HEAD 2>/dev/null)"
	candidates="$(_shell::git::commit::pick::fzf::candidates "$fzf_count" HEAD)"
	if [ -z "$candidates" ]; then
		shell::logger::warn "No commits to pick from"
		return "$RETURN_FAILURE"
	fi
	branches="$(_shell::git::commit::pick::branches false)"
	if [ -z "$branches" ]; then
		shell::logger::warn "There is no other local branch to apply the commits onto"
		return "$RETURN_FAILURE"
	fi
	while IFS= read -r hash; do
		if [ -n "$hash" ]; then branch_list+=("$hash"); fi
	done <<EOF
$branches
EOF

	step="pick"
	while true; do
		case "$step" in
		pick)
			choice="$(_shell::git::commit::pick::fzf::choose "$candidates" "Commits of ${current:-HEAD} (Tab to mark): ")"
			rc=$?
			if [ "$rc" -ne 0 ] || [ -z "$choice" ]; then
				shell::logger::info "Cancelled — nothing was applied"
				return "$RETURN_FAILURE"
			fi
			hashes=()
			while IFS= read -r hash; do
				if [ -n "$hash" ]; then hashes+=("$hash"); fi
			done <<EOF
$choice
EOF
			step="target"
			;;
		target)
			choice="$(shell::ask::option::back --prompt "Apply onto branch: " "${branch_list[@]}")"
			rc=$?
			case "$rc" in
			0) target="$choice" ;;
			"$RETURN_BACK")
				step="pick"
				continue
				;;
			*)
				shell::logger::info "Cancelled — nothing was applied"
				return "$RETURN_FAILURE"
				;;
			esac
			step="confirm"
			;;
		confirm)
			shell::logger::info "${#hashes[@]} commit(s) from '${current}' will be applied onto '${target}' (the branch is switched):"
			for hash in "${hashes[@]}"; do
				shell::logger::info "  • $(git log -1 --format='%h %s' "$hash")"
			done
			choice="$(shell::ask::option::back --prompt "Proceed? " "Apply onto ${target}" "Abort")"
			rc=$?
			case "$rc" in
			0) ;;
			"$RETURN_BACK")
				step="target"
				continue
				;;
			*)
				shell::logger::info "Cancelled — nothing was applied"
				return "$RETURN_FAILURE"
				;;
			esac
			if [ "$choice" != "Apply onto ${target}" ]; then
				shell::logger::info "Cancelled — nothing was applied"
				return "$RETURN_FAILURE"
			fi
			backport_args=(--in-place)
			if [ "$fzf_dry_run" = "true" ]; then backport_args+=(-n); fi
			shell::git::commit::pick::backport "${backport_args[@]}" "$target" "${hashes[@]}"
			return $?
			;;
		esac
	done
}
