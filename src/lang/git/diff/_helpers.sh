#!/usr/bin/env bash
# @file lang/git/diff/_helpers.sh
# @brief Private helpers of the diff group: helpers.

# @internal
# @description Resolve the target of shell::git::diff::fzf into `git diff` arguments, one per line.
#   A commit becomes `<parent> <commit>` (the empty tree stands in for a root commit,
#   because `<commit>^!` is not reliable there), a range is passed as it is.
# @arg $1 string Commit-ish or `<from>..<to>` / `<from>...<to>`.
# @stdout The arguments, one per line.
# @exitcode 0 The target was resolved.
# @exitcode 1 The target is not a commit or range.
# @example
#   _shell::git::diff::target "v1.0..HEAD"
#
_shell::git::diff::target() {
	local spec="${1-}" parent

	case "$spec" in
	*...* | *..*)
		git rev-parse "$spec" >/dev/null 2>&1 || return "$RETURN_FAILURE"
		printf '%s\n' "$spec"
		;;
	*)
		git rev-parse --verify -q "${spec}^{commit}" >/dev/null 2>&1 || return "$RETURN_FAILURE"
		parent="$(git rev-parse --verify -q "${spec}^" 2>/dev/null)" || parent="4b825dc642cb6eb9a060e54bf8d69288fbee4904"
		printf '%s\n%s\n' "$parent" "$(git rev-parse "${spec}^{commit}")"
		;;
	esac
}
