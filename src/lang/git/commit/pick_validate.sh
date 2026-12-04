#!/usr/bin/env bash
# @file lang/git/commit/pick_validate.sh
# @brief shell::git::commit::pick::validate

# @description Validates that revisions resolve to commits.
#
#   Each argument may be anything git accepts: a hash (full or short), a branch,
#   a tag, `HEAD~2`, `origin/main^`. Tags are peeled to the commit they point
#   at. When every argument is valid, the full 40-character hashes are printed,
#   one per line, in the order given; when any is not, nothing is printed on
#   stdout and each bad argument is reported on stderr. Handy before an
#   automatic cherry-pick and in scripts: `hash="$(shell::git::commit::pick::validate v1.2)"`.
# @option -q | --quiet Optional. Print nothing at all; only the exit status tells.
# @option -h | --help Show this help message.
# @arg $@ string revision: One or more revisions.
# @stdout The full hash of each revision, one per line (only when all are valid).
# @exitcode 0 Every revision is a valid commit.
# @exitcode 1 At least one revision is not a valid commit, or not in a repository.
# @exitcode 2 No revision given, or invalid usage.
# @example
#   shell::git::commit::pick::validate HEAD~2
#   shell::git::commit::pick::validate -q a1b2c3d || echo "not a commit"
#
shell::git::commit::pick::validate() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Check that revisions resolve to commits and print their full hashes"
		shell::logger::usage "shell::git::commit::pick::validate [-q] [-h] <revision>..."
		shell::logger::item "revision" "A hash, branch, tag, HEAD~2, ..."
		shell::logger::option "-q, --quiet" "Print nothing; only the exit status tells"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::commit::pick::validate HEAD~2"
		shell::logger::example "shell::git::commit::pick::validate -q a1b2c3d"
		return "$RETURN_SUCCESS"
	fi

	local quiet="false" end_opts="false" rev hash bad=0 out=""
	local -a revs=()
	while [ "$#" -gt 0 ]; do
		if [ "$end_opts" = "false" ]; then
			case "$1" in
			-q | --quiet)
				quiet="true"
				shift
				continue
				;;
			--)
				end_opts="true"
				shift
				continue
				;;
			-?*)
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
				;;
			esac
		fi
		revs+=("$1")
		shift
	done

	if [ "${#revs[@]}" -eq 0 ]; then
		shell::logger::error "At least one revision is required"
		return "$RETURN_INVALID"
	fi
	if ! git rev-parse --git-dir >/dev/null 2>&1; then
		if [ "$quiet" = "false" ]; then shell::logger::error "Not inside a Git repository"; fi
		return "$RETURN_FAILURE"
	fi

	for rev in "${revs[@]}"; do
		hash=""
		case "$rev" in
		'' | -*) ;;
		*) hash="$(git rev-parse --verify --quiet "${rev}^{commit}" 2>/dev/null)" ;;
		esac
		if [ -z "$hash" ]; then
			bad=$((bad + 1))
			if [ "$quiet" = "false" ]; then
				shell::logger::error "Not a valid commit: '${rev}'"
			fi
			continue
		fi
		out="$out$hash"$'\n'
	done

	if [ "$bad" -gt 0 ]; then
		return "$RETURN_FAILURE"
	fi
	if [ "$quiet" = "false" ]; then
		printf '%s' "$out"
	fi
	return "$RETURN_SUCCESS"
}
