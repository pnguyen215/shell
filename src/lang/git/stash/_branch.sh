#!/usr/bin/env bash
# @file lang/git/stash/_branch.sh
# @brief Private helpers of the stash group: branch.

# @internal
# @description Emit one display line per stash (every branch), each carrying the branch the
#   stash was made on and that branch's state relative to origin.
#
#   Format: "M stash@{N} : [LABEL              ] : branch : message"
#   M     — '*' when the stash belongs to the checked-out branch, ' ' otherwise
#   LABEL — [LOCAL | synced] / [LOCAL | +A/-B] / [LOCAL | no-remote] (branch exists locally),
#           [REMOTE] (only on origin), [DELETED] (branch no longer exists); padded to 20 chars.
#   ' : ' is the field anchor — ':' is not allowed in branch names.
# @stdout The display lines, newest stash first. Nothing when there are no stashes.
# @exitcode 0 Always.
#
_shell::git::branch::all::stash::lines() {
	local current_branch
	current_branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)

	local ref subject branch msg marker status_str label la ra
	while IFS=$'\t' read -r ref subject; do
		[ -n "$ref" ] || continue
		# Subject: "WIP on <branch>: <sha> <msg>" or "On <branch>: <msg>".
		case "$subject" in
		"WIP on "*) branch="${subject#WIP on }" ;;
		"On "*) branch="${subject#On }" ;;
		*) branch="" ;;
		esac
		if [ -n "$branch" ]; then
			msg="${branch#*: }"
			branch="${branch%%:*}"
		else
			msg="$subject"
			branch="(unknown)"
		fi

		if git rev-parse --verify --quiet "refs/heads/${branch}" >/dev/null 2>&1; then
			if git rev-parse --verify --quiet "refs/remotes/origin/${branch}" >/dev/null 2>&1; then
				la=$(git rev-list "origin/${branch}..refs/heads/${branch}" --count 2>/dev/null || echo 0)
				ra=$(git rev-list "refs/heads/${branch}..origin/${branch}" --count 2>/dev/null || echo 0)
				if [ "$la" -eq 0 ] && [ "$ra" -eq 0 ]; then status_str="synced"; else status_str="+${la}/-${ra}"; fi
			else
				status_str="no-remote"
			fi
			label=$(printf "[LOCAL | %-10s]" "$status_str")
		elif git rev-parse --verify --quiet "refs/remotes/origin/${branch}" >/dev/null 2>&1; then
			label=$(printf "[%-18s]" "REMOTE")
		else
			label=$(printf "[%-18s]" "DELETED")
		fi

		marker=" "
		[ "$branch" = "$current_branch" ] && marker="*"
		printf '%s %s : %s : %s : %s\n' "$marker" "$ref" "$label" "$branch" "$msg"
	done < <(git stash list --format='%gd%x09%gs' 2>/dev/null)
}
