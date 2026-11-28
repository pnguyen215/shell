#!/usr/bin/env bash
# @file lang/git/patch/apply_fzf.sh
# @brief shell::git::patch::apply::fzf

# @description Presents an fzf picker of `.patch` files and applies the chosen one with
#   `git apply <name>.patch`. The preview pane shows the diffstat and the patch itself.
#
#   Step 1 — Verify the git repository.
#   Step 2 — Find `*.patch` files (up to 3 levels deep, `.git` and `node_modules` skipped).
#   Step 3 — Pick one via shell::fzf::select.
#   Step 4 — Check that it applies cleanly (`git apply --check`), then apply it.
#   Step 5 — With `-r`, delete the patch file once it was applied (never when it failed).
# @option -n | --dry-run Optional. Print the commands instead of running them.
# @option -r | --remove Optional. Delete the patch file after it was applied. Default: keep it.
# @option -h | --help Show this help message.
# @arg $1 string Optional. Directory to search (default: the current directory).
# @exitcode 0 The patch was applied, or the user cancelled, or none was found.
# @exitcode 1 The patch does not apply cleanly or git apply failed.
# @exitcode 2 Unknown option.
# @exitcode 3 The directory does not exist.
# @exitcode 11 The user picked "← Back" in the list; nothing was changed.
# @example
#   shell::git::patch::apply::fzf
#   shell::git::patch::apply::fzf ~/patches
#   shell::git::patch::apply::fzf -n
#   shell::git::patch::apply::fzf -r
#
shell::git::patch::apply::fzf() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Pick a .patch file via fzf and apply it with git apply"
		shell::logger::usage "shell::git::patch::apply::fzf [-n] [-r] [-h] [dir]"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::option "-n, --dry-run" "Print the commands instead of running them"
		shell::logger::option "-r, --remove" "Delete the patch file after it was applied (default: keep it)"
		shell::logger::item "dir" "Directory to search (default: current directory)"
		shell::logger::example "shell::git::patch::apply::fzf"
		shell::logger::example "shell::git::patch::apply::fzf -n"
		shell::logger::example "shell::git::patch::apply::fzf -r"
		return "$RETURN_SUCCESS"
	fi

	local dry_run="false" remove="false"
	while [ "$#" -gt 0 ]; do
		case "$1" in
		-n | --dry-run) dry_run="true" ;;
		-r | --remove) remove="true" ;;
		-*)
			shell::logger::error "Unknown option: $1"
			return "$RETURN_INVALID"
			;;
		*) break ;;
		esac
		shift
	done

	# Step 1 — repository check.
	if ! git rev-parse --git-dir >/dev/null 2>&1; then
		shell::logger::error "Not inside a Git repository"
		return "$RETURN_FAILURE"
	fi

	local dir="${1:-.}"
	if [ ! -d "$dir" ]; then
		shell::logger::error "Directory not found: $dir"
		return "$RETURN_NOT_FOUND"
	fi

	# Step 2 — candidates, newest first would need stat; a sorted list is enough for fzf.
	local candidates
	candidates="$(find "$dir" -maxdepth 3 -type f -name '*.patch' \
		-not -path '*/.git/*' -not -path '*/node_modules/*' 2>/dev/null | sort)"

	if [ -z "$candidates" ]; then
		shell::logger::warn "No .patch files found under '$dir'"
		return "$RETURN_SUCCESS"
	fi

	# Step 3 — picker.
	local picked
	# CHANGED: back entry, last so Enter never lands on it by accident.
	picked="$(printf '%s\n%s\n' "$candidates" "$SHELL_FZF_BACK_LABEL" | shell::fzf::select \
		--prompt="Select patch to apply: " \
		--preview="git apply --stat -- {} 2>&1; echo; cat {}" \
		--preview-window="right:60%:wrap")" || {
		shell::logger::warn "No patch selected — aborting"
		return "$RETURN_SUCCESS"
	}

	if [ -z "$picked" ]; then
		shell::logger::warn "No patch selected — aborting"
		return "$RETURN_SUCCESS"
	fi
	if [ "$picked" = "$SHELL_FZF_BACK_LABEL" ]; then
		shell::logger::info "Back — no patch was applied"
		return "$RETURN_BACK"
	fi

	if [ "$dry_run" = "true" ]; then
		shell::exec::command -n git apply -- "$picked"
		[ "$remove" = "true" ] && shell::exec::command -n rm -f -- "$picked"
		return "$RETURN_SUCCESS"
	fi

	# Step 4 — verify first: git apply is all-or-nothing, but the message is clearer up front.
	if ! git apply --check -- "$picked" 2>/dev/null; then
		shell::logger::error "'$picked' does not apply cleanly to the working tree"
		git apply --check -- "$picked" 2>&1 | sed 's/^/    /' >&2
		return "$RETURN_FAILURE"
	fi

	if shell::exec::command git apply -- "$picked"; then
		shell::logger::info "Applied: $picked"
		# Step 5 — only after a successful apply, and only when asked for.
		if [ "$remove" = "true" ]; then
			if shell::exec::command rm -f -- "$picked"; then
				shell::logger::info "Removed patch file: $picked"
			else
				shell::logger::warn "Applied, but could not remove: $picked"
			fi
		fi
		return "$RETURN_SUCCESS"
	fi

	shell::logger::error "git apply failed for '$picked'"
	return "$RETURN_FAILURE"
}
