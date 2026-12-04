#!/usr/bin/env bash
# @file lang/git/isolate/file.sh
# @brief shell::git::isolate::file

# @description Retrieves whole files from another branch into a new branch, in an isolated worktree.
#
#   The new branch starts at the current HEAD (a detached HEAD is fine); the files are copied from
#   the source with their directory structure and staged in the worktree. Nothing else changes.
#   Before anything is created the files are checked: a file missing from the source, a path that is
#   not a regular file, and a file that already exists with different content at HEAD (it would be
#   overwritten in the new branch; allowed only with `--overwrite`). Uncommitted changes to the same
#   paths in your checkout stay where they are and are reported, because the new branch starts at
#   the committed HEAD.
# @option -o | --overwrite Optional. Replace files that exist at HEAD with different content (in the new branch only).
# @option -b | --branch <name> Optional. Name of the new branch (an existing name is an error).
# @option -d | --dir <path> Optional. Worktree directory (must not exist and must be outside the working tree).
# @option -p | --preview Optional. Show the diff that would be retrieved and create nothing.
# @option -n | --dry-run Optional. Print the git commands instead of running them.
# @option -h | --help Show this help message.
# @arg $1 string source: Branch, tag or commit to read the files from.
# @arg $@ string path: One or more repository-relative file paths.
# @exitcode 0 Success (or preview / dry-run).
# @exitcode 1 Not a repository, or the retrieval failed (everything created was rolled back).
# @exitcode 2 Invalid arguments or paths.
# @exitcode 3 The source or a file does not exist in the source.
# @exitcode 7 Overwrite needed but not allowed, or the branch / directory exists.
# @exitcode 8 Every file is already identical at HEAD; nothing was created.
# @see shell::git::isolate::lines
# @see shell::git::isolate::fzf
# @example
#   shell::git::isolate::file origin/feature src/lib/a.sh docs/a.md
#   shell::git::isolate::file -p release src/a.sh
#
shell::git::isolate::file() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Retrieve files of another branch into a new branch, in an isolated worktree"
		shell::logger::usage "shell::git::isolate::file [-n] [-p] [-o] [-b <name>] [-d <dir>] [-h] <source> <path>..."
		shell::logger::option "-o, --overwrite" "Replace files that exist at HEAD with different content (new branch only)"
		shell::logger::option "-b, --branch <name>" "Name of the new branch (default: isolate/file/<source>-<id>-<file>)"
		shell::logger::option "-d, --dir <path>" "Worktree directory (default under SHELL_GIT_ISOLATE_DIR)"
		shell::logger::option "-p, --preview" "Show the diff and create nothing"
		shell::logger::option "-n, --dry-run" "Print the git commands instead of running them"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::item "source" "Branch, tag or commit to read from"
		shell::logger::item "path" "Repository-relative file path (one or more)"
		shell::logger::example "shell::git::isolate::file origin/feature src/a.sh"
		return "$RETURN_SUCCESS"
	fi

	local dry_run="false" preview="false" overwrite="false" branch_opt="" dir_opt="" source_ref=""
	local -a paths=()
	while [ "$#" -gt 0 ]; do
		case "$1" in
		-n | --dry-run) dry_run="true" ;;
		-p | --preview) preview="true" ;;
		-o | --overwrite) overwrite="true" ;;
		-b | --branch | -d | --dir)
			if [ "$#" -lt 2 ]; then
				shell::logger::error "Option $1 requires a value"
				return "$RETURN_INVALID"
			fi
			case "$1" in -b | --branch) branch_opt="$2" ;; *) dir_opt="$2" ;; esac
			shift
			;;
		--)
			shift
			break
			;;
		-*)
			shell::logger::error "Unknown option: $1"
			return "$RETURN_INVALID"
			;;
		*)
			if [ -z "$source_ref" ]; then source_ref="$1"; else paths+=("$1"); fi
			;;
		esac
		shift
	done
	while [ "$#" -gt 0 ]; do
		if [ -z "$source_ref" ]; then source_ref="$1"; else paths+=("$1"); fi
		shift
	done
	if [ -z "$source_ref" ] || [ "${#paths[@]}" -eq 0 ]; then
		shell::logger::error "A source and at least one file path are required"
		return "$RETURN_INVALID"
	fi

	_shell::git::isolate::guard || return $?
	local sha base short p kind_of src_id base_id before rc label first
	local -a todo=() overwrites=() dirty=()
	if ! sha="$(_shell::git::isolate::resolve "$source_ref")"; then
		shell::logger::error "Source '$source_ref' does not exist"
		return "$RETURN_NOT_FOUND"
	fi
	base="$(git rev-parse HEAD)"
	short="$(git rev-parse --short=7 "$sha")"

	local identical=0
	for p in ${paths[@]+"${paths[@]}"}; do
		if ! _shell::git::isolate::valid_path "$p"; then
			shell::logger::error "Invalid path '$p' (use a repository-relative path without '..')"
			return "$RETURN_INVALID"
		fi
		kind_of="$(git cat-file -t "$sha:$p" 2>/dev/null)"
		if [ -z "$kind_of" ]; then
			shell::logger::error "'$p' does not exist in '$source_ref'"
			return "$RETURN_NOT_FOUND"
		fi
		if [ "$kind_of" != "blob" ]; then
			shell::logger::error "'$p' is a $kind_of in '$source_ref', not a file; list its files instead"
			return "$RETURN_INVALID"
		fi
		src_id="$(git rev-parse "$sha:$p")"
		base_id="$(git rev-parse --verify --quiet "$base:$p" 2>/dev/null)"
		if [ -n "$base_id" ] && [ "$base_id" = "$src_id" ]; then
			identical=$((identical + 1))
			shell::logger::info "$p is already identical at HEAD — skipped"
			continue
		fi
		[ -n "$base_id" ] && overwrites+=("$p")
		todo+=("$p")
		if [ -n "$(GIT_OPTIONAL_LOCKS=0 git --literal-pathspecs status --porcelain -- "$p" 2>/dev/null)" ]; then
			dirty+=("$p")
		fi
	done
	if [ "${#todo[@]}" -eq 0 ]; then
		shell::logger::warn "Nothing to retrieve: every file is already identical at HEAD"
		return "$RETURN_EMPTY"
	fi
	for p in ${dirty[@]+"${dirty[@]}"}; do
		shell::logger::warn "$p has uncommitted changes in your checkout; they stay there and are NOT part of the new branch"
	done
	if ! git symbolic-ref -q HEAD >/dev/null 2>&1; then
		shell::logger::warn "HEAD is detached; the new branch starts at ${base:0:7}"
	fi

	shell::logger::info "From '$source_ref' (${short}) into a new branch based on HEAD:"
	git --literal-pathspecs --no-pager diff --stat --no-color "$base" "$sha" -- "${todo[@]}"
	if [ "${#overwrites[@]}" -gt 0 ]; then
		for p in "${overwrites[@]}"; do
			shell::logger::warn "Conflict: $p exists at HEAD with different content; the new branch would get the version from '$source_ref'"
		done
		if [ "$overwrite" != "true" ] && [ "$preview" != "true" ]; then
			shell::logger::error "Nothing was created. Re-run with --overwrite to replace them in the new branch."
			return "$RETURN_EXISTS"
		fi
	fi
	if [ "$preview" = "true" ]; then
		git --literal-pathspecs --no-pager diff --no-color "$base" "$sha" -- "${todo[@]}"
		return "$RETURN_SUCCESS"
	fi

	first="$(printf '%s\n' "${todo[@]}" | head -n 1)"
	label="${short}-$(_shell::git::isolate::slug "$(basename "$first")")"
	before="$(_shell::git::isolate::fingerprint)"
	_shell::git::isolate::open file "$label" "$branch_opt" "$dir_opt" "$dry_run" "$base" || return $?
	if [ "$dry_run" = "true" ]; then
		_shell::git::isolate::show git --literal-pathspecs -C "$_SHELL_GIT_ISOLATE_WT_DIR" checkout "$sha" -- "${todo[@]}"
		return "$RETURN_SUCCESS"
	fi

	local out
	if ! out="$(git --literal-pathspecs -C "$_SHELL_GIT_ISOLATE_WT_DIR" checkout "$sha" -- "${todo[@]}" 2>&1)"; then
		shell::logger::error "Could not retrieve the files: $out"
		_shell::git::isolate::rollback "$_SHELL_GIT_ISOLATE_WT_BRANCH" "$_SHELL_GIT_ISOLATE_WT_DIR"
		return "$RETURN_FAILURE"
	fi
	git -C "$_SHELL_GIT_ISOLATE_WT_DIR" --no-pager diff --cached --stat --no-color
	_shell::git::isolate::finish "$before"
	rc=$?
	return "$rc"
}
