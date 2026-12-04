#!/usr/bin/env bash
# @file lang/git/commit/pick_preview.sh
# @brief shell::git::commit::pick::preview

# @description Shows what a commit contains before it is applied.
#
#   For each commit: its metadata (author, committer, dates, full message), the
#   files it changes, and the patch. Notes warn when the commit is a merge,
#   is already in HEAD, or is empty, since those would not apply as expected.
#   Read-only.
# @option -S | --stat Optional. Show only the metadata and the file summary, not the patch.
# @option -h | --help Show this help message.
# @arg $@ string revision: One or more commits.
# @exitcode 0 Success.
# @exitcode 1 A revision is not a valid commit, or not in a repository.
# @exitcode 2 Invalid usage.
# @see shell::git::commit::pick::validate
# @example
#   shell::git::commit::pick::preview a1b2c3d
#   shell::git::commit::pick::preview --stat feature~2 feature~1
#
shell::git::commit::pick::preview() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Show a commit's metadata, file summary and patch before applying it"
		shell::logger::usage "shell::git::commit::pick::preview [-S] [-h] <revision>..."
		shell::logger::option "-S, --stat" "Metadata and file summary only (no patch)"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::commit::pick::preview a1b2c3d"
		shell::logger::example "shell::git::commit::pick::preview --stat feature~2"
		return "$RETURN_SUCCESS"
	fi

	local stat_only="false" end_opts="false" resolved hash parents
	local -a revs=() show_args=()
	while [ "$#" -gt 0 ]; do
		if [ "$end_opts" = "false" ]; then
			case "$1" in
			-S | --stat)
				stat_only="true"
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
		shell::logger::error "At least one commit is required"
		return "$RETURN_INVALID"
	fi
	resolved="$(shell::git::commit::pick::validate -- "${revs[@]}")" || return "$RETURN_FAILURE"

	# --stat alone prints the summary without the patch; --patch adds the patch.
	show_args=(show --format=fuller --stat)
	if [ "$stat_only" = "false" ]; then
		show_args+=(--patch)
	fi

	while IFS= read -r hash; do
		if [ -z "$hash" ]; then continue; fi
		parents="$(git rev-list --parents -n 1 "$hash" 2>/dev/null | wc -w | tr -d ' ')"
		if [ "$((parents - 1))" -gt 1 ]; then
			shell::logger::warn "$(git log -1 --format='%h' "$hash") is a merge commit; applying it needs -m (shell::git::commit::pick::merge)"
		fi
		if git merge-base --is-ancestor "$hash" HEAD 2>/dev/null; then
			shell::logger::warn "$(git log -1 --format='%h' "$hash") is already contained in HEAD"
		fi
		if [ "$((parents - 1))" -le 1 ] && [ -z "$(git diff-tree --no-commit-id --name-only -r --root "$hash" 2>/dev/null)" ]; then
			shell::logger::warn "$(git log -1 --format='%h' "$hash") is an empty commit; applying it needs --allow-empty"
		fi
		git "${show_args[@]}" "$hash"
	done <<EOF
$resolved
EOF
	return "$RETURN_SUCCESS"
}
