#!/usr/bin/env bash
# @file lang/git/patch/create.sh
# @brief shell::git::patch::create

# @description Writes every uncommitted change of the working tree into one `.patch` file:
#   staged changes, unstaged changes and untracked files (binary files included), so the
#   file can be applied to a clean checkout with `git apply`.
#
#   Once the patch is written and verified, the changes are removed from the working
#   tree and the index (`git reset --hard` + removal of the saved untracked files), so
#   the repository ends up clean. Ignored files are left alone. The removal only happens
#   after `git apply --reverse --check` proves the patch really holds every change.
#
#   Step 1 — Verify the git repository and that something is uncommitted.
#   Step 2 — Pick the file name (default `<repo>-<branch>-<YYYYmmdd-HHMMSS>.patch`).
#   Step 3 — Collect tracked changes (`git diff HEAD --binary`) and untracked files.
#   Step 4 — Write the patch; an existing file is never overwritten.
#   Step 5 — Verify the patch reverses cleanly, then discard the saved changes.
# @option -n | --dry-run Optional. Print what would be done instead of doing it.
# @option -h | --help Show this help message.
# @arg $1 string Optional. Output file; `.patch` is appended when missing.
# @stdout Messages about the written file.
# @exitcode 0 The patch was written and the changes removed (or dry-run printed, or nothing to save).
# @exitcode 1 Writing or verifying the patch failed (the changes are then left in place).
# @exitcode 2 Unknown option.
# @exitcode 7 The output file already exists.
# @example
#   shell::git::patch::create
#   shell::git::patch::create my-work
#   shell::git::patch::create -n
#
shell::git::patch::create() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Save all uncommitted changes (staged, unstaged, untracked) as a .patch file, then clean the working tree"
		shell::logger::usage "shell::git::patch::create [-n] [-h] [file]"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::option "-n, --dry-run" "Print what would be done instead of doing it"
		shell::logger::item "file" "Output file (default: <repo>-<branch>-<timestamp>.patch)"
		shell::logger::example "shell::git::patch::create"
		shell::logger::example "shell::git::patch::create my-work"
		return "$RETURN_SUCCESS"
	fi

	local dry_run="false"
	if [ "${1-}" = "-n" ] || [ "${1-}" = "--dry-run" ]; then
		dry_run="true"
		shift
	fi
	case "${1-}" in
	-*)
		shell::logger::error "Unknown option: $1"
		return "$RETURN_INVALID"
		;;
	esac

	# Step 1 — repository and content checks.
	if ! git rev-parse --git-dir >/dev/null 2>&1; then
		shell::logger::error "Not inside a Git repository"
		return "$RETURN_FAILURE"
	fi
	local root
	root="$(git rev-parse --show-toplevel)" || return "$RETURN_FAILURE"

	if [ -z "$(git -C "$root" status --porcelain 2>/dev/null)" ]; then
		shell::logger::warn "No uncommitted changes — nothing to save"
		return "$RETURN_SUCCESS"
	fi

	# Step 2 — output file name (a branch such as feat/x must not create a folder).
	local out="${1-}"
	if [ -z "$out" ]; then
		local branch
		branch="$(git rev-parse --abbrev-ref HEAD 2>/dev/null)" || branch=""
		[ -z "$branch" ] && branch="detached"
		out="$(basename "$root")-$(printf '%s' "$branch" | tr -c 'A-Za-z0-9._-' '-')-$(date +%Y%m%d-%H%M%S).patch"
	fi
	case "$out" in
	*.patch) ;;
	*) out="${out}.patch" ;;
	esac

	if [ -e "$out" ]; then
		shell::logger::error "File already exists: $out"
		return "$RETURN_EXISTS"
	fi

	# Step 3 — tracked changes against HEAD (the empty tree when there is no commit yet).
	local base="HEAD"
	git rev-parse --verify -q HEAD >/dev/null 2>&1 || base="4b825dc642cb6eb9a060e54bf8d69288fbee4904"

	local -a untracked=()
	local file
	while IFS= read -r -d '' file; do
		untracked+=("$file")
	done < <(git -C "$root" ls-files --others --exclude-standard -z)

	if [ "$dry_run" = "true" ]; then
		shell::logger::command_clip "git diff ${base} --binary > $(_shell::git::commit::spec::quote "$out")"
		for file in "${untracked[@]}"; do
			shell::logger::command_clip "git diff --no-index --binary -- /dev/null $(_shell::git::commit::spec::quote "$file") >> $(_shell::git::commit::spec::quote "$out")"
		done
		if [ "$base" = "HEAD" ]; then
			shell::logger::command_clip "git reset --hard HEAD"
			[ "${#untracked[@]}" -gt 0 ] && shell::logger::command_clip "git clean -fd -- <${#untracked[@]} untracked file(s)>"
		fi
		return "$RETURN_SUCCESS"
	fi

	# Step 4 — write to a temporary file first, so a failure leaves no half-written patch.
	local tmp
	tmp="$(mktemp "$(shell::os::temp_dir)/git-patch.XXXXXX")" || {
		shell::logger::error "Could not create a temporary file"
		return "$RETURN_FAILURE"
	}

	if ! git -C "$root" diff "$base" --binary >"$tmp"; then
		rm -f "$tmp"
		shell::logger::error "git diff failed"
		return "$RETURN_FAILURE"
	fi
	for file in "${untracked[@]}"; do
		# --no-index exits 1 when the files differ, which is the normal case here.
		git -C "$root" diff --no-index --binary -- /dev/null "$file" >>"$tmp"
		if [ "$?" -gt 1 ]; then
			rm -f "$tmp"
			shell::logger::error "Could not add untracked file: $file"
			return "$RETURN_FAILURE"
		fi
	done

	if [ ! -s "$tmp" ]; then
		rm -f "$tmp"
		shell::logger::warn "The changes produced an empty patch — nothing saved"
		return "$RETURN_SUCCESS"
	fi

	if ! mv "$tmp" "$out"; then
		rm -f "$tmp"
		shell::logger::error "Could not write: $out"
		return "$RETURN_FAILURE"
	fi

	shell::logger::info "Patch saved: $out ($(git apply --numstat -- "$out" 2>/dev/null | wc -l | tr -d ' ') file(s))"

	# Step 5 — discard what was saved. Without a first commit there is nothing to reset to.
	if [ "$base" != "HEAD" ]; then
		shell::logger::warn "No commit yet — the changes were saved but not removed"
		return "$RETURN_SUCCESS"
	fi

	# Safety net: the patch must undo exactly the current state, or nothing is deleted.
	local abs_out
	abs_out="$(cd "$(dirname "$out")" && pwd -P)/$(basename "$out")"
	if ! git -C "$root" apply --reverse --check -- "$abs_out" 2>/dev/null; then
		shell::logger::error "The saved patch does not match the working tree — changes were NOT removed"
		return "$RETURN_FAILURE"
	fi

	if ! git -C "$root" reset --hard HEAD >/dev/null; then
		shell::logger::error "git reset --hard failed — the patch is saved, but the changes remain"
		return "$RETURN_FAILURE"
	fi
	if [ "${#untracked[@]}" -gt 0 ]; then
		# Pathspec = only the files that went into the patch, so the patch itself
		# (when saved inside the repository) is never cleaned away.
		if ! git -C "$root" clean -fdq -- "${untracked[@]}"; then
			shell::logger::error "git clean failed — some untracked files remain"
			return "$RETURN_FAILURE"
		fi
	fi

	shell::logger::info "Working tree is clean — apply it again with shell::git::patch::apply::fzf"
	return "$RETURN_SUCCESS"
}
