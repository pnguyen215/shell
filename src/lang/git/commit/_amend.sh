#!/usr/bin/env bash
# @file lang/git/commit/_amend.sh
# @brief Private helpers of the commit group: amend.

# @internal
# @description Work out where an amended branch must be pushed.
#   The remote and branch the current branch tracks (the upstream branch name
#   may differ from the local one); without an upstream, `origin` (or the only
#   remote) and the local branch name.
# @arg $1 string The local branch name.
# @stdout Two lines: the remote name, then the branch name on that remote.
# @stderr The reason when no target can be chosen.
# @exitcode 0 A target was printed.
# @exitcode 1 No remote, several remotes and none is `origin`, or a name that looks like an option.
# @example
#   target="$(_shell::git::commit::amend::push_target "$branch")" || return $?
#
_shell::git::commit::amend::push_target() {
	local branch="${1-}" remote merge remotes

	remote="$(git config --get "branch.$branch.remote" 2>/dev/null)"
	merge="$(git config --get "branch.$branch.merge" 2>/dev/null)"

	if [ -n "$remote" ] && [ "$remote" != "." ] && [ -n "$merge" ]; then
		branch="${merge#refs/heads/}"
	else
		remotes="$(git remote 2>/dev/null)"
		if [ -z "$remotes" ]; then
			shell::logger::error "This repository has no remote to push to"
			return "$RETURN_FAILURE"
		fi
		if printf '%s\n' "$remotes" | grep -Fxq -- "origin"; then
			remote="origin"
		elif [ "$(printf '%s\n' "$remotes" | wc -l | tr -d ' ')" = "1" ]; then
			remote="$remotes"
		else
			shell::logger::error "Several remotes and none is named origin; set an upstream first (git branch -u <remote>/<branch>)"
			return "$RETURN_FAILURE"
		fi
	fi

	case "$remote$branch" in
	-* | *$'\n'*)
		shell::logger::error "Refusing to push to a remote or branch whose name looks like an option"
		return "$RETURN_FAILURE"
		;;
	esac
	case "$branch" in
	-*)
		shell::logger::error "Refusing to push to a branch whose name looks like an option"
		return "$RETURN_FAILURE"
		;;
	esac

	printf '%s\n%s\n' "$remote" "$branch"
}
