#!/usr/bin/env bash
# @file lang/git/commit/_squash.sh
# @brief Private helpers of the commit group: squash.

# @internal
# @description Check that the repository is in a state where squashing is safe.
#   Squashing is `git reset --soft` followed by `git commit`, so it refuses to
#   start when that could lose or mix up work:
#   - not inside a repository, or the repository has no commit;
#   - detached HEAD (the new commit would belong to no branch);
#   - a merge, cherry-pick, revert, bisect or rebase is in progress;
#   - there are staged changes (they would be silently folded into the squash).
#   Unstaged edits and untracked files are fine: the soft reset leaves them alone.
# @stderr The reason when the state is not safe.
# @exitcode 0 Safe to squash.
# @exitcode 1 Not safe (the reason is printed).
# @example
#   _shell::git::commit::squash::preflight || return $?
#
_shell::git::commit::squash::preflight() {
	if ! git rev-parse --git-dir >/dev/null 2>&1; then
		shell::logger::error "Not inside a Git repository"
		return "$RETURN_FAILURE"
	fi
	if ! git rev-parse --verify --quiet HEAD >/dev/null 2>&1; then
		shell::logger::error "This repository has no commits yet"
		return "$RETURN_FAILURE"
	fi
	if ! git symbolic-ref -q HEAD >/dev/null 2>&1; then
		shell::logger::error "HEAD is detached; check out a branch before squashing"
		return "$RETURN_FAILURE"
	fi

	local marker
	for marker in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD BISECT_LOG rebase-merge rebase-apply; do
		if [ -e "$(git rev-parse --git-path "$marker")" ]; then
			shell::logger::error "A ${marker} operation is in progress; finish or abort it first"
			return "$RETURN_FAILURE"
		fi
	done

	if ! git diff --cached --quiet 2>/dev/null; then
		shell::logger::error "There are staged changes; commit or unstage them first (they would be folded into the squash)"
		return "$RETURN_FAILURE"
	fi
	return "$RETURN_SUCCESS"
}

# @internal
# @description Build the "combined" message for a squash.
#   The full message of the base commit (the one the others are squashed into),
#   then a blank line and one `- <subject>` line per commit folded into it,
#   oldest first. The base message keeps its own type and scope, so a
#   Conventional Commits header stays valid.
# @arg $1 string Hash of the base (oldest) commit.
# @stdout The message (ends with a newline).
# @exitcode 0 Always.
# @example
#   _shell::git::commit::squash::message "$base_hash"
#
_shell::git::commit::squash::message() {
	local base="${1-}" body folded
	body="$(git log -1 --format=%B "$base" 2>/dev/null)"
	folded="$(git log --first-parent --reverse --format='- %s' "$base..HEAD" 2>/dev/null)"

	if [ -n "$folded" ]; then
		printf '%s\n\n%s\n' "$body" "$folded"
	else
		printf '%s\n' "$body"
	fi
}

# @internal
# @description Put the branch back where it was after a failed squash commit.
#   A soft reset to the old HEAD keeps the index and the working tree as they
#   are. When the squash started from the root commit (no parent), the branch
#   reference was deleted, so it is recreated instead.
# @arg $1 string The HEAD hash before the squash.
# @arg $2 string The base commit's parent (empty for a root commit).
# @stderr A warning, or an error when restoring fails.
# @exitcode 0 History restored.
# @exitcode 1 Restoring failed (the hash is printed so it can be done by hand).
# @example
#   _shell::git::commit::squash::restore "$old_head" "$parent_hash"
#
_shell::git::commit::squash::restore() {
	local old_head="${1-}" parent="${2-}"

	if [ -n "$parent" ]; then
		git reset --soft "$old_head" >/dev/null 2>&1
	else
		git update-ref HEAD "$old_head" >/dev/null 2>&1
	fi

	if [ "$(git rev-parse HEAD 2>/dev/null)" = "$old_head" ]; then
		shell::logger::warn "The original history was restored (HEAD is back at ${old_head})"
		return "$RETURN_SUCCESS"
	fi
	shell::logger::error "Could not restore automatically; run: git reset --soft ${old_head}"
	return "$RETURN_FAILURE"
}
