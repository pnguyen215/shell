#!/usr/bin/env bash
# @file lang/git/commit/pick_apply.sh
# @brief shell::git::commit::pick::apply

# @description Cherry-picks one or more commits onto the current branch.
#
#   The general entry point behind the other `shell::git::commit::pick::*`
#   functions, which only add one flag each. Revisions are validated and applied
#   in the order given (use shell::git::commit::pick::range for a range, which
#   orders them for you). Before git runs, commits that would leave it stuck
#   half-way are dropped with a warning: ones already in HEAD (by hash, or by
#   patch when they were cherry-picked before), and empty ones (unless
#   `--allow-empty`). A merge commit needs `-m`.
#
#   It refuses to start during another cherry-pick, merge or revert, or with
#   staged changes (unless `--no-commit`). On a conflict git stops and the
#   repository is left for you to continue with shell::git::commit::pick::status,
#   conflicts, resolve and continue (or skip / abort).
# @option -x | --reference Optional. Append "(cherry picked from commit ...)" to each message.
# @option -s | --signoff Optional. Add a Signed-off-by trailer.
# @option --no-commit Optional. Apply the changes to the index and working tree without committing.
# @option --ff Optional. Fast-forward when HEAD is the parent of the commit (not with -x, -s or --no-commit).
# @option --allow-empty Optional. Keep commits that were empty to begin with.
# @option -m | --mainline Optional. Parent number to follow when the commit is a merge.
# @option -n | --dry-run Optional. Print the git command instead of executing it.
# @option -h | --help Show this help message.
# @arg $@ string revision: One or more commits (hash, tag, HEAD~2, ...).
# @exitcode 0 Success (or the dry-run command was printed).
# @exitcode 1 The operation failed, stopped on a conflict, or there was nothing to apply.
# @exitcode 2 Invalid usage.
# @see shell::git::commit::pick::validate
# @see shell::git::commit::pick::range
# @example
#   shell::git::commit::pick::apply a1b2c3d
#   shell::git::commit::pick::apply -x a1b2c3d e4f5a6b
#   shell::git::commit::pick::apply -n --no-commit feature~2
#
shell::git::commit::pick::apply() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Cherry-pick one or more commits onto the current branch"
		shell::logger::usage "shell::git::commit::pick::apply [-n] [-x] [-s] [--no-commit] [--ff] [--allow-empty] [-m <N>] [--] <revision>..."
		shell::logger::item "revision" "Commits to apply, in the order given"
		shell::logger::option "-x, --reference" "Record the source commit in each message"
		shell::logger::option "-s, --signoff" "Add a Signed-off-by trailer"
		shell::logger::option "--no-commit" "Apply to the index/working tree without committing"
		shell::logger::option "--ff" "Fast-forward when possible (not with -x, -s, --no-commit)"
		shell::logger::option "--allow-empty" "Keep commits that were empty to begin with"
		shell::logger::option "-m, --mainline <N>" "Parent number to follow for a merge commit"
		shell::logger::option "-n, --dry-run" "Print the git command instead of executing it"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::commit::pick::apply a1b2c3d"
		shell::logger::example "shell::git::commit::pick::apply -x a1b2c3d e4f5a6b"
		shell::logger::example "shell::git::commit::pick::apply -n --no-commit feature~2"
		return "$RETURN_SUCCESS"
	fi

	local dry_run="false" reference="false" signoff="false" no_commit="false" ff="false"
	local allow_empty="false" mainline="" end_opts="false" opt val
	local -a revs=()
	while [ "$#" -gt 0 ]; do
		if [ "$end_opts" = "false" ]; then
			case "$1" in
			-n | --dry-run)
				dry_run="true"
				shift
				continue
				;;
			-x | --reference)
				reference="true"
				shift
				continue
				;;
			-s | --signoff)
				signoff="true"
				shift
				continue
				;;
			--no-commit)
				no_commit="true"
				shift
				continue
				;;
			--ff)
				ff="true"
				shift
				continue
				;;
			--allow-empty)
				allow_empty="true"
				shift
				continue
				;;
			--)
				end_opts="true"
				shift
				continue
				;;
			-m | --mainline | --mainline=*)
				opt="$1"
				case "$opt" in
				--mainline=*)
					val="${opt#*=}"
					shift
					;;
				*)
					if [ "$#" -lt 2 ]; then
						shell::logger::error "Option $opt requires a value"
						return "$RETURN_INVALID"
					fi
					val="$2"
					shift 2
					;;
				esac
				case "$val" in
				'' | *[!0-9]* | 0*)
					shell::logger::error "--mainline must be a positive whole number (got '$val')"
					return "$RETURN_INVALID"
					;;
				esac
				mainline="$val"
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
		shell::logger::error "At least one commit is required"
		return "$RETURN_INVALID"
	fi
	if [ "$ff" = "true" ] && { [ "$reference" = "true" ] || [ "$signoff" = "true" ] || [ "$no_commit" = "true" ]; }; then
		shell::logger::error "--ff cannot be combined with -x, -s or --no-commit (git refuses it)"
		return "$RETURN_INVALID"
	fi

	local guard_mode="commit"
	if [ "$no_commit" = "true" ]; then guard_mode="stage"; fi
	_shell::git::commit::pick::guard "$guard_mode" || return "$RETURN_FAILURE"

	# Resolve, then keep only what can really be applied.
	local resolved planned hash branch count=0
	local -a hashes=() pick_args=(cherry-pick)
	resolved="$(shell::git::commit::pick::validate -- "${revs[@]}")" || return "$RETURN_FAILURE"
	while IFS= read -r hash; do
		if [ -n "$hash" ]; then hashes+=("$hash"); fi
	done <<EOF
$resolved
EOF

	planned="$(_shell::git::commit::pick::plan "$mainline" "$allow_empty" HEAD "${hashes[@]}")" || return "$RETURN_FAILURE"
	hashes=()
	while IFS= read -r hash; do
		if [ -n "$hash" ]; then hashes+=("$hash"); fi
	done <<EOF
$planned
EOF
	count="${#hashes[@]}"

	if [ "$reference" = "true" ]; then pick_args+=(-x); fi
	if [ "$signoff" = "true" ]; then pick_args+=(-s); fi
	if [ "$no_commit" = "true" ]; then pick_args+=(--no-commit); fi
	if [ "$ff" = "true" ]; then pick_args+=(--ff); fi
	if [ "$allow_empty" = "true" ]; then pick_args+=(--allow-empty); fi
	if [ -n "$mainline" ]; then pick_args+=(-m "$mainline"); fi
	pick_args+=("${hashes[@]}")

	branch="$(git symbolic-ref --short -q HEAD 2>/dev/null)"
	shell::logger::info "Applying ${count} commit(s) onto '${branch:-detached HEAD}', oldest first:"
	for hash in "${hashes[@]}"; do
		shell::logger::info "  • $(git log -1 --format='%h %s' "$hash")"
	done

	if [ "$dry_run" = "true" ]; then
		shell::exec::command -n git "${pick_args[@]}"
		return "$RETURN_SUCCESS"
	fi

	if shell::exec::command git "${pick_args[@]}"; then
		if [ "$no_commit" = "true" ]; then
			shell::logger::success "Applied ${count} commit(s) to the index; review them and run git commit when ready"
		else
			shell::logger::success "Applied ${count} commit(s) onto '${branch:-detached HEAD}'"
		fi
		return "$RETURN_SUCCESS"
	fi

	if _shell::git::commit::pick::in_progress; then
		if [ -z "$(_shell::git::commit::pick::conflict_files)" ] && git diff --cached --quiet 2>/dev/null; then
			shell::logger::warn "The last commit became empty here (its changes are already in the branch); drop it with shell::git::commit::pick::skip, or stop with abort / quit"
		else
			shell::logger::warn "Stopped; resolve it with shell::git::commit::pick::status, conflicts, resolve, then continue (or skip / abort)"
		fi
	else
		shell::logger::error "git cherry-pick failed; nothing was left in progress"
	fi
	return "$RETURN_FAILURE"
}
