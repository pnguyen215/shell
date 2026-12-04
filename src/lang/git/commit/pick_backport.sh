#!/usr/bin/env bash
# @file lang/git/commit/pick_backport.sh
# @brief shell::git::commit::pick::backport

# @description Applies commits onto a release or maintenance branch (a backport).
#
#   Step 1 — Check the state: a clean working tree (the branch is switched), no
#   cherry-pick in progress, a valid target and valid commits.
#   Step 2 — Work out what is really missing from the target: commits already in
#   it, and empty ones, are left out with a warning.
#   Step 3 — Create a new branch `backport/<target>/<short hash>` from the target
#   (or, with `--in-place`, switch to the target branch itself).
#   Step 4 — Cherry-pick the commits in the order given, with `-x` so each message
#   records its source (`--no-reference` turns that off).
#   Step 5 — Report the branch and the next step (push it, open a pull request).
#
#   A conflict leaves you on the backport branch, mid-cherry-pick, with the same
#   recovery as any cherry-pick (status, conflicts, resolve, continue / skip / abort).
#   If nothing could be applied, the new branch is removed and you are back where
#   you started. Nothing is ever pushed.
# @option -b | --branch Optional. Name of the new branch (an existing name is refused).
# @option --in-place Optional. Apply directly on the local target branch instead of a new branch.
# @option --no-reference Optional. Do not add the "(cherry picked from commit ...)" line.
# @option -s | --signoff Optional. Add a Signed-off-by trailer.
# @option --allow-empty Optional. Keep commits that were empty to begin with.
# @option -n | --dry-run Optional. Print the git commands instead of executing them.
# @option -h | --help Show this help message.
# @arg $1 string target: The release/maintenance branch (local or remote-tracking, e.g. `release/1.2`, `origin/release/1.2`).
# @arg $@ string revision: One or more commits to backport, oldest first.
# @exitcode 0 Success (or the dry-run commands were printed).
# @exitcode 1 The operation failed, stopped on a conflict, or there was nothing to apply.
# @exitcode 2 Invalid usage.
# @see shell::git::commit::pick::equivalent
# @see shell::git::commit::pick::fzf::backport
# @example
#   shell::git::commit::pick::backport release/1.2 a1b2c3d
#   shell::git::commit::pick::backport -n --in-place maintenance/2.x a1b2c3d e4f5a6b
#
shell::git::commit::pick::backport() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Backport commits onto a release or maintenance branch"
		shell::logger::usage "shell::git::commit::pick::backport [-n] [-b <name>] [--in-place] [--no-reference] [-s] [--allow-empty] <target> <revision>..."
		shell::logger::item "target" "Release branch (local or remote-tracking)"
		shell::logger::item "revision" "Commits to backport, oldest first"
		shell::logger::option "-b, --branch <name>" "Name of the new branch (default: backport/<target>/<hash>)"
		shell::logger::option "--in-place" "Apply on the local target branch itself"
		shell::logger::option "--no-reference" "Do not add the '(cherry picked from commit ...)' line"
		shell::logger::option "-s, --signoff" "Add a Signed-off-by trailer"
		shell::logger::option "--allow-empty" "Keep commits that were empty to begin with"
		shell::logger::option "-n, --dry-run" "Print the git commands instead of executing them"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::commit::pick::backport release/1.2 a1b2c3d"
		shell::logger::example "shell::git::commit::pick::backport -n --in-place maintenance/2.x a1b2c3d e4f5a6b"
		return "$RETURN_SUCCESS"
	fi

	local dry_run="false" custom="" in_place="false" reference="true" signoff="false" allow_empty="false"
	local end_opts="false" target="" have_target="false" opt val
	local -a revs=()
	while [ "$#" -gt 0 ]; do
		if [ "$end_opts" = "false" ]; then
			case "$1" in
			-n | --dry-run)
				dry_run="true"
				shift
				continue
				;;
			--in-place)
				in_place="true"
				shift
				continue
				;;
			--no-reference)
				reference="false"
				shift
				continue
				;;
			-s | --signoff)
				signoff="true"
				shift
				continue
				;;
			--allow-empty)
				allow_empty="true"
				shift
				continue
				;;
			-b | --branch | --branch=*)
				opt="$1"
				case "$opt" in
				--branch=*)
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
				custom="$val"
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
		if [ "$have_target" = "false" ]; then
			target="$1"
			have_target="true"
		else
			revs+=("$1")
		fi
		shift
	done

	if [ "$have_target" = "false" ] || [ -z "$target" ]; then
		shell::logger::error "A target branch is required"
		return "$RETURN_INVALID"
	fi
	if [ "${#revs[@]}" -eq 0 ]; then
		shell::logger::error "At least one commit to backport is required"
		return "$RETURN_INVALID"
	fi
	if [ "$in_place" = "true" ] && [ -n "$custom" ]; then
		shell::logger::error "--branch and --in-place cannot be combined"
		return "$RETURN_INVALID"
	fi
	if [ -n "$custom" ] && ! git check-ref-format --branch "$custom" >/dev/null 2>&1; then
		shell::logger::error "Invalid branch name: '${custom}'"
		return "$RETURN_INVALID"
	fi

	# Step 1 — state.
	_shell::git::commit::pick::guard commit || return "$RETURN_FAILURE"
	local dirty
	dirty="$(git status --porcelain --untracked-files=no 2>/dev/null | wc -l | tr -d ' ')"
	if [ "${dirty:-0}" -gt 0 ]; then
		shell::logger::error "The working tree has ${dirty} uncommitted change(s); commit or stash them first (the branch is switched)"
		return "$RETURN_FAILURE"
	fi

	local target_hash resolved planned hash orig_branch orig_hash name short n=2 base_name count
	local -a hashes=() flags=()
	target_hash="$(shell::git::commit::pick::validate -- "$target")" || return "$RETURN_FAILURE"
	if [ "$in_place" = "true" ] && ! git show-ref --verify --quiet "refs/heads/${target}"; then
		shell::logger::error "--in-place needs a local branch; '${target}' is not one"
		return "$RETURN_FAILURE"
	fi
	resolved="$(shell::git::commit::pick::validate -- "${revs[@]}")" || return "$RETURN_FAILURE"
	while IFS= read -r hash; do
		if [ -n "$hash" ]; then hashes+=("$hash"); fi
	done <<EOF
$resolved
EOF

	# Step 2 — what is really missing from the target.
	planned="$(_shell::git::commit::pick::plan "" "$allow_empty" "$target_hash" "${hashes[@]}")" || return "$RETURN_FAILURE"
	hashes=()
	while IFS= read -r hash; do
		if [ -n "$hash" ]; then hashes+=("$hash"); fi
	done <<EOF
$planned
EOF
	count="${#hashes[@]}"

	orig_branch="$(git symbolic-ref --short -q HEAD 2>/dev/null)"
	orig_hash="$(git rev-parse HEAD 2>/dev/null)"

	# Step 3 — the branch to work on.
	if [ "$in_place" = "true" ]; then
		name="$target"
	else
		if [ -n "$custom" ]; then
			name="$custom"
			if git show-ref --verify --quiet "refs/heads/${name}"; then
				shell::logger::error "A branch named '${name}' already exists"
				return "$RETURN_FAILURE"
			fi
		else
			short="$(git rev-parse --short "$(printf '%s\n' "${hashes[@]}" | head -n 1)" 2>/dev/null)"
			base_name="backport/$(printf '%s' "$target" | sed 's#[^A-Za-z0-9._-]#-#g')/${short}"
			name="$base_name"
			while git show-ref --verify --quiet "refs/heads/${name}"; do
				name="${base_name}-${n}"
				n=$((n + 1))
			done
		fi
	fi

	if [ "$reference" = "true" ]; then flags+=(-x); fi
	if [ "$signoff" = "true" ]; then flags+=(-s); fi
	if [ "$allow_empty" = "true" ]; then flags+=(--allow-empty); fi

	shell::logger::info "Backport ${count} commit(s) to '${name}' (target ${target}):"
	for hash in "${hashes[@]}"; do
		shell::logger::info "  • $(git log -1 --format='%h %s' "$hash")"
	done

	if [ "$dry_run" = "true" ]; then
		if [ "$in_place" = "true" ]; then
			shell::exec::command -n git checkout "$target"
		else
			shell::exec::command -n git checkout -b "$name" --no-track "$target"
		fi
		shell::exec::command -n git cherry-pick ${flags[@]+"${flags[@]}"} "${hashes[@]}"
		return "$RETURN_SUCCESS"
	fi

	# Step 3 — switch.
	if [ "$in_place" = "true" ]; then
		shell::exec::command git checkout "$target" || {
			shell::logger::error "Could not switch to '${target}'"
			return "$RETURN_FAILURE"
		}
	else
		shell::exec::command git checkout -b "$name" --no-track "$target" || {
			shell::logger::error "Could not create '${name}' from '${target}'"
			return "$RETURN_FAILURE"
		}
	fi
	local start_hash
	start_hash="$(git rev-parse HEAD 2>/dev/null)"

	# Step 4 — apply.
	if shell::git::commit::pick::apply ${flags[@]+"${flags[@]}"} -- "${hashes[@]}"; then
		shell::logger::success "Backported ${count} commit(s) to '${name}'"
		shell::logger::info "You were on '${orig_branch:-${orig_hash}}'. Next: git push -u <remote> ${name}, then open a pull request"
		return "$RETURN_SUCCESS"
	fi

	if _shell::git::commit::pick::in_progress; then
		shell::logger::warn "Stopped on '${name}'. Resolve and continue, or cancel everything: shell::git::commit::pick::abort, then git checkout ${orig_branch:-${orig_hash}}$([ "$in_place" = "false" ] && printf ' and git branch -D %s' "$name")"
		return "$RETURN_FAILURE"
	fi

	# Nothing was applied: undo the switch so no empty branch is left behind.
	if [ "$in_place" = "false" ] && [ "$(git rev-parse HEAD 2>/dev/null)" = "$start_hash" ]; then
		if [ -n "$orig_branch" ]; then
			git checkout --quiet "$orig_branch" 2>/dev/null
		else
			git checkout --quiet --detach "$orig_hash" 2>/dev/null
		fi
		git branch -D "$name" >/dev/null 2>&1
		shell::logger::warn "Nothing was applied; '${name}' was removed and you are back on '${orig_branch:-${orig_hash}}'"
	fi
	return "$RETURN_FAILURE"
}
