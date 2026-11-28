#!/usr/bin/env bash
# @file lang/git/commit/pick_range.sh
# @brief shell::git::commit::pick::range

# @description Cherry-picks a range of commits, oldest first.
#
#   Takes a git range `A..B` (commits reachable from B but not from A; use `A^..B`
#   to include A itself). The commits are listed in dependency order, parents
#   before children, and applied in that order. A range containing merge commits
#   is refused unless `--no-merges` leaves them out. Commits already in HEAD and
#   empty commits are skipped with a warning, as in shell::git::commit::pick::apply,
#   which also takes care of the rest (conflicts, -x, -s, --no-commit, ...).
# @option -x | --reference Optional. Record each source commit in the message.
# @option -s | --signoff Optional. Add a Signed-off-by trailer.
# @option --no-commit Optional. Apply without committing.
# @option --allow-empty Optional. Keep commits that were empty to begin with.
# @option --no-merges Optional. Leave merge commits out of the range.
# @option -n | --dry-run Optional. Print the git command instead of executing it.
# @option -h | --help Show this help message.
# @arg $1 string range: `A..B`, e.g. `main..feature`, `v1.0..HEAD`, `a1b2c3d^..e4f5a6b`.
# @exitcode 0 Success.
# @exitcode 1 The operation failed, the range is empty, or it contains merges.
# @exitcode 2 Invalid usage.
# @see shell::git::commit::pick::apply
# @example
#   shell::git::commit::pick::range main..feature
#   shell::git::commit::pick::range -x --no-merges release/1.2..main
#
shell::git::commit::pick::range() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Cherry-pick a range of commits, oldest first"
		shell::logger::usage "shell::git::commit::pick::range [-n] [-x] [-s] [--no-commit] [--allow-empty] [--no-merges] <A..B>"
		shell::logger::item "A..B" "Commits reachable from B but not from A (A^..B includes A)"
		shell::logger::option "-x, --reference" "Record each source commit in the message"
		shell::logger::option "-s, --signoff" "Add a Signed-off-by trailer"
		shell::logger::option "--no-commit" "Apply without committing"
		shell::logger::option "--allow-empty" "Keep commits that were empty to begin with"
		shell::logger::option "--no-merges" "Leave merge commits out of the range"
		shell::logger::option "-n, --dry-run" "Print the git command instead of executing it"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::commit::pick::range main..feature"
		shell::logger::example "shell::git::commit::pick::range -x --no-merges release/1.2..main"
		return "$RETURN_SUCCESS"
	fi

	local no_merges="false" end_opts="false" range="" have_range="false"
	local -a pass=()
	while [ "$#" -gt 0 ]; do
		if [ "$end_opts" = "false" ]; then
			case "$1" in
			--no-merges)
				no_merges="true"
				shift
				continue
				;;
			-n | --dry-run | -x | --reference | -s | --signoff | --no-commit | --allow-empty)
				pass+=("$1")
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
		if [ "$have_range" = "true" ]; then
			shell::logger::error "Only one range is accepted (got '$range' and '$1')"
			return "$RETURN_INVALID"
		fi
		range="$1"
		have_range="true"
		shift
	done

	if [ "$have_range" = "false" ]; then
		shell::logger::error "A range is required, e.g. main..feature"
		return "$RETURN_INVALID"
	fi
	case "$range" in
	*...*)
		shell::logger::error "A three-dot range (A...B) has no order to replay; use A..B"
		return "$RETURN_INVALID"
		;;
	*..*) ;;
	*)
		shell::logger::error "Not a range: '${range}' (expected A..B)"
		return "$RETURN_INVALID"
		;;
	esac
	case "$range" in
	-*)
		shell::logger::error "Invalid range: '${range}'"
		return "$RETURN_INVALID"
		;;
	esac
	if ! git rev-parse --git-dir >/dev/null 2>&1; then
		shell::logger::error "Not inside a Git repository"
		return "$RETURN_FAILURE"
	fi

	local side
	for side in "${range%%..*}" "${range#*..}"; do
		if [ -n "$side" ] && ! git rev-parse --verify --quiet "${side}^{commit}" >/dev/null 2>&1; then
			shell::logger::error "Not a valid commit in the range: '${side}'"
			return "$RETURN_FAILURE"
		fi
	done

	local merges list hash
	local -a hashes=() list_args=(rev-list --reverse --topo-order)
	merges="$(git rev-list --merges --count "$range" 2>/dev/null)"
	if [ "${merges:-0}" -gt 0 ]; then
		if [ "$no_merges" = "true" ]; then
			list_args+=(--no-merges)
		else
			shell::logger::error "The range contains ${merges} merge commit(s); add --no-merges to leave them out, or pick them one by one with shell::git::commit::pick::merge"
			return "$RETURN_FAILURE"
		fi
	fi

	list="$(git "${list_args[@]}" "$range" 2>/dev/null)"
	while IFS= read -r hash; do
		if [ -n "$hash" ]; then hashes+=("$hash"); fi
	done <<EOF
$list
EOF
	if [ "${#hashes[@]}" -eq 0 ]; then
		shell::logger::warn "No commits in ${range}"
		return "$RETURN_FAILURE"
	fi

	shell::logger::info "Range ${range}: ${#hashes[@]} commit(s)"
	shell::git::commit::pick::apply ${pass[@]+"${pass[@]}"} -- "${hashes[@]}"
}
