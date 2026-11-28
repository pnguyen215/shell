#!/usr/bin/env bash
# @file lang/git/branch/merged.sh
# @brief Read-only branch review: which branches are merged into the base branch, which are stale.
# @description
#   Report-only helpers for tidying a repository. Nothing here deletes or changes anything.
#   Every list is built from ONE `git for-each-ref` call (plus one `git worktree list` where
#   needed), never one git call per branch, and parsed from machine formats only.
#
#   Settings (environment, all optional):
#     SHELL_GIT_BASE_BRANCH         the base branch (default: origin/HEAD, else main, master, develop)
#     SHELL_GIT_PROTECTED_BRANCHES  space separated names never listed as merged (default: "main master develop")
#     SHELL_GIT_STALE_DAYS          age in days after which a branch is stale (default: 90)

# @internal
# @description Resolve the base branch of the repository: the one other branches are compared with.
#   Order: `SHELL_GIT_BASE_BRANCH`, the branch `origin/HEAD` points at, then the first of
#   `main`, `master`, `develop` that exists locally. Never hardcodes a name that does not exist.
# @stdout The local branch name.
# @exitcode 0 A base branch was found.
# @exitcode 1 None was found.
# @example
#   base="$(_shell::git::branch::base)"
#
_shell::git::branch::base() {
	local cand
	if [ -n "${SHELL_GIT_BASE_BRANCH-}" ]; then
		if git rev-parse --verify --quiet "refs/heads/${SHELL_GIT_BASE_BRANCH}" >/dev/null 2>&1; then
			printf '%s\n' "$SHELL_GIT_BASE_BRANCH"
			return "$RETURN_SUCCESS"
		fi
		return "$RETURN_FAILURE"
	fi
	cand="$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null)"
	cand="${cand#origin/}"
	if [ -n "$cand" ] && git rev-parse --verify --quiet "refs/heads/${cand}" >/dev/null 2>&1; then
		printf '%s\n' "$cand"
		return "$RETURN_SUCCESS"
	fi
	for cand in main master develop; do
		if git rev-parse --verify --quiet "refs/heads/${cand}" >/dev/null 2>&1; then
			printf '%s\n' "$cand"
			return "$RETURN_SUCCESS"
		fi
	done
	return "$RETURN_FAILURE"
}

# @description List the local branches that are already merged into the base branch.
#   Candidates for clean-up: the base branch, the branch you are on, the protected names
#   and any branch checked out in a worktree are left out. Report only: nothing is deleted.
#   A branch that was squash-merged is NOT detected (its commits are not in the base's history).
# @option -b | --base Optional. Compare with this branch instead of the detected base.
# @option -h | --help Show this help message.
# @stdout One branch name per line.
# @exitcode 0 The list was printed (it may be empty).
# @exitcode 1 Not a repository, or no base branch could be determined.
# @exitcode 2 Invalid usage.
# @example
#   shell::git::branch::merged
#   shell::git::branch::merged --base develop
#
shell::git::branch::merged() {
	_shell::git::core::env
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "List local branches already merged into the base branch (report only)"
		shell::logger::usage "shell::git::branch::merged [-b <base>]"
		shell::logger::option "-b, --base <branch>" "Compare with this branch (default: detected base)"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::note "Squash-merged branches are not detected. Nothing is deleted."
		shell::logger::example "shell::git::branch::merged"
		return "$RETURN_SUCCESS"
	fi

	local base=""
	while [ "$#" -gt 0 ]; do
		case "$1" in
		-b | --base)
			if [ -z "${2-}" ]; then
				shell::logger::error "--base needs a branch name"
				return "$RETURN_INVALID"
			fi
			base="$2"
			shift
			;;
		*)
			shell::logger::error "Unknown argument: $1"
			return "$RETURN_INVALID"
			;;
		esac
		shift
	done

	if ! git rev-parse --git-dir >/dev/null 2>&1; then
		shell::logger::error "Not inside a Git repository"
		return "$RETURN_FAILURE"
	fi
	if [ -n "$base" ]; then
		if ! git rev-parse --verify --quiet "refs/heads/${base}" >/dev/null 2>&1; then
			shell::logger::error "Unknown base branch: $base"
			return "$RETURN_FAILURE"
		fi
	else
		base="$(_shell::git::branch::base)" || {
			shell::logger::error "Cannot determine the base branch (set SHELL_GIT_BASE_BRANCH or pass --base)"
			return "$RETURN_FAILURE"
		}
	fi

	local current worktrees
	current="$(git symbolic-ref --quiet --short HEAD 2>/dev/null)"
	# Branches checked out in any worktree (one call); `branch refs/heads/<name>` lines.
	worktrees="$(git worktree list --porcelain 2>/dev/null | awk '$1 == "branch" { sub("^refs/heads/", "", $2); printf "%s ", $2 }')"

	GIT_OPTIONAL_LOCKS=0 git for-each-ref "--merged=refs/heads/${base}" '--format=%(refname:short)' refs/heads 2>/dev/null |
		awk -v base="$base" -v cur="$current" -v prot="$SHELL_GIT_PROTECTED_BRANCHES" -v wt="$worktrees" '
			BEGIN {
				n = split(prot, p, " "); for (i = 1; i <= n; i++) skip[p[i]] = 1
				n = split(wt, w, " "); for (i = 1; i <= n; i++) if (w[i] != "") skip[w[i]] = 1
				skip[base] = 1; if (cur != "") skip[cur] = 1
			}
			!($0 in skip) { print }'
	return "$RETURN_SUCCESS"
}
