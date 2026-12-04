#!/usr/bin/env bash
# @file lang/git/tag/remove_fzf.sh
# @brief shell::git::tag::remove::fzf

# @description Presents a picker of all Git tags (local + remote) with origin markers,
#   then removes the selected tag via shell::git::tag::remove.
#
#   Step 1 — Verify the git repository.
#   Step 2 — Collect all local tags and remote tags from origin.
#   Step 3 — Build display lines with origin markers:
#   [LOCAL  ] : <tag>  — exists only locally
#   [REMOTE ] : <tag>  — exists only on origin
#   [BOTH   ] : <tag>  — exists on both local and origin
#   Step 4 — Present a single-select picker via shell::ask::option.
#   Step 5 — Extract the tag name from the selection using the ' : ' separator.
#   Step 6 — Confirm removal with the user.
#   Step 7 — Forward to shell::git::tag::remove with the extracted tag name.
# @option -n | --dry-run Optional. After selection, print the remove commands via shell::logger::command_clip instead of executing them.
# @option -h | --help Show this help message.
# @exitcode 0 Success.
# @exitcode 1 The operation failed.
# @exitcode 11 The user picked the "← Back" entry (SHELL_FZF_BACK_LABEL); nothing was changed.
# @example
#   shell::git::tag::remove::fzf
#   shell::git::tag::remove::fzf -n
#
shell::git::tag::remove::fzf() {
	if [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Select a tag via fzf and remove it from local and origin"
		shell::logger::usage "shell::git::tag::remove::fzf [-n] [-h]"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::option "-n, --dry-run" "Print the remove commands instead of executing them"
		shell::logger::example "shell::git::tag::remove::fzf"
		shell::logger::example "shell::git::tag::remove::fzf -n"
		return $RETURN_SUCCESS
	fi

	local dry_run="false"
	if [ "$1" = "-n" ] || [ "$1" = "--dry-run" ]; then
		dry_run="true"
		shift
	fi

	if ! git rev-parse --git-dir >/dev/null 2>&1; then
		shell::logger::error "Not inside a Git repository"
		return $RETURN_FAILURE
	fi

	# ---------------------------------------------------------------------------
	# Collect local and remote tags.
	# ---------------------------------------------------------------------------
	local -a local_tags
	while IFS= read -r t; do
		[ -n "$t" ] && local_tags+=("$t")
	done < <(git tag -l 2>/dev/null | sort -u)

	local -a remote_tags
	while IFS= read -r t; do
		[ -n "$t" ] && remote_tags+=("$t")
	done < <(git ls-remote --tags origin 2>/dev/null | awk '{print $2}' | sed 's|refs/tags/||' | sort -u)

	# ---------------------------------------------------------------------------
	# Build display lines with origin markers.
	# ---------------------------------------------------------------------------
	local -a tag_lines
	local t
	local label
	local is_local
	local is_remote
	local local_label="$(printf "[%-9s]" "LOCAL")"
	local remote_label="$(printf "[%-9s]" "REMOTE")"
	local both_label="$(printf "[%-9s]" "BOTH")"

	# Process local tags.
	for t in "${local_tags[@]}"; do
		is_remote="false"
		for rt in "${remote_tags[@]}"; do
			[ "$t" = "$rt" ] && {
				is_remote="true"
				break
			}
		done
		if [ "$is_remote" = "true" ]; then
			label="$both_label"
		else
			label="$local_label"
		fi
		tag_lines+=("${label} : ${t}")
	done

	# Add remote-only tags.
	for rt in "${remote_tags[@]}"; do
		is_local="false"
		for t in "${local_tags[@]}"; do
			[ "$t" = "$rt" ] && {
				is_local="true"
				break
			}
		done
		if [ "$is_local" = "false" ]; then
			tag_lines+=("${remote_label} : ${rt}")
		fi
	done

	if [ "${#tag_lines[@]}" -eq 0 ]; then
		shell::logger::warn "No tags found in this repository — aborting"
		return $RETURN_SUCCESS
	fi

	# ---------------------------------------------------------------------------
	# Step 4 — single-select tag picker.
	# ---------------------------------------------------------------------------
	local selected_output
	local rc
	selected_output=$(shell::ask::option::back "${tag_lines[@]}")
	rc=$? # CHANGED: back entry
	if [ "$rc" -eq "$RETURN_BACK" ]; then
		shell::logger::info "Back — nothing was removed"
		return $RETURN_BACK
	fi

	if [ -z "$selected_output" ]; then
		shell::logger::warn "No tag selected — aborting"
		return $RETURN_SUCCESS
	fi

	# ---------------------------------------------------------------------------
	# Step 5 — extract tag name from the selection.
	# ---------------------------------------------------------------------------
	local selected_tag
	selected_tag=$(printf '%s' "$selected_output" | grep -oE ': [^ ]+' | sed 's/: //')

	if [ -z "$selected_tag" ]; then
		shell::logger::warn "Could not extract tag name from selection — aborting"
		return $RETURN_SUCCESS
	fi

	shell::logger::warn "Selected tag for removal: ${selected_tag}"

	# Step 6 — confirm removal.
	if shell::ask::deny "Remove tag '${selected_tag}' from local and origin?"; then
		shell::logger::info "Tag removal aborted"
		return $RETURN_SUCCESS
	fi

	# Step 7 — forward to shell::git::tag::remove with the extracted tag.
	if [ "$dry_run" = "true" ]; then
		shell::git::tag::remove -n "$selected_tag"
	else
		shell::git::tag::remove "$selected_tag"
	fi

	return $RETURN_SUCCESS
}
