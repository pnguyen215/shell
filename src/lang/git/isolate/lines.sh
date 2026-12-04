#!/usr/bin/env bash
# @file lang/git/isolate/lines.sh
# @brief shell::git::isolate::lines

# @description Retrieves only chosen lines of a file of another branch into a new branch, as a patch.
#
#   The new branch starts at the current HEAD, in an isolated worktree. The lines are NUMBERED IN THE
#   SOURCE file. The tool diffs HEAD against the source, keeps only what the selected lines touch and
#   applies that as a zero-context patch (`git apply --unidiff-zero --index`), so the rest of the file
#   is never replaced:
#   - a changed block whose added lines are ALL selected is applied whole (the lines it replaces go too);
#   - a block selected only in part inserts just the selected lines and keeps the old lines (reported);
#   - a block with no selected line, and a pure deletion, are skipped.
#   Ranges that are empty, invalid, outside the file or overlapping are rejected; so is a selection
#   that changes nothing at HEAD. The patch is checked with `git apply --check` in the worktree before
#   it is applied, and the resulting diff is shown. A file that does not exist at HEAD is created
#   with the selected lines.
# @option -b | --branch <name> Optional. Name of the new branch (an existing name is an error).
# @option -d | --dir <path> Optional. Worktree directory (must not exist and must be outside the working tree).
# @option -p | --preview Optional. Show the resulting diff and create nothing.
# @option -n | --dry-run Optional. Print the git commands (and the diff) instead of running them.
# @option -h | --help Show this help message.
# @arg $1 string source: Branch, tag or commit to read from.
# @arg $2 string path: Repository-relative file path.
# @arg $3 string lines: Source line numbers, e.g. "5", "10-20", "3,10-20 40".
# @exitcode 0 Success (or preview / dry-run).
# @exitcode 1 Not a repository, or the patch did not apply (everything created was rolled back).
# @exitcode 2 Invalid arguments, path, binary file, or invalid / overlapping / out-of-range lines.
# @exitcode 3 The source or the file does not exist in the source.
# @exitcode 7 The branch or directory already exists.
# @exitcode 8 The selected lines change nothing at HEAD.
# @see shell::git::isolate::file
# @see shell::git::isolate::fzf
# @example
#   shell::git::isolate::lines origin/feature src/a.sh "10-20,42"
#   shell::git::isolate::lines -p release src/a.sh 5-9
#
shell::git::isolate::lines() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Retrieve only chosen lines of a file of another branch into a new branch, as a patch, in an isolated worktree"
		shell::logger::usage "shell::git::isolate::lines [-n] [-p] [-b <name>] [-d <dir>] [-h] <source> <path> <lines>"
		shell::logger::option "-b, --branch <name>" "Name of the new branch (default: isolate/lines/<source>-<id>-<file>)"
		shell::logger::option "-d, --dir <path>" "Worktree directory (default under SHELL_GIT_ISOLATE_DIR)"
		shell::logger::option "-p, --preview" "Show the resulting diff and create nothing"
		shell::logger::option "-n, --dry-run" "Print the git commands instead of running them"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::item "source" "Branch, tag or commit to read from"
		shell::logger::item "path" "Repository-relative file path"
		shell::logger::item "lines" "Source line numbers: 5, 10-20, \"3,10-20 40\""
		shell::logger::example "shell::git::isolate::lines origin/feature src/a.sh \"10-20,42\""
		return "$RETURN_SUCCESS"
	fi

	local dry_run="false" preview="false" branch_opt="" dir_opt=""
	local -a pos=()
	while [ "$#" -gt 0 ]; do
		case "$1" in
		-n | --dry-run) dry_run="true" ;;
		-p | --preview) preview="true" ;;
		-b | --branch | -d | --dir)
			if [ "$#" -lt 2 ]; then
				shell::logger::error "Option $1 requires a value"
				return "$RETURN_INVALID"
			fi
			case "$1" in -b | --branch) branch_opt="$2" ;; *) dir_opt="$2" ;; esac
			shift
			;;
		-*)
			shell::logger::error "Unknown option: $1"
			return "$RETURN_INVALID"
			;;
		*) pos+=("$1") ;;
		esac
		shift
	done
	if [ "${#pos[@]}" -ne 3 ]; then
		shell::logger::error "Exactly a source, a file path and the lines are required"
		return "$RETURN_INVALID"
	fi
	# bash arrays start at 0 and zsh arrays at 1: read the three words as positional parameters.
	set -- "${pos[@]}"
	local source_ref="$1" rel="$2" spec="$3"

	_shell::git::isolate::guard || return $?
	local sha base short kind_of total ranges base_id before rc label empty_tree
	if ! sha="$(_shell::git::isolate::resolve "$source_ref")"; then
		shell::logger::error "Source '$source_ref' does not exist"
		return "$RETURN_NOT_FOUND"
	fi
	if ! _shell::git::isolate::valid_path "$rel"; then
		shell::logger::error "Invalid path '$rel' (use a repository-relative path without '..')"
		return "$RETURN_INVALID"
	fi
	kind_of="$(git cat-file -t "$sha:$rel" 2>/dev/null)"
	if [ -z "$kind_of" ]; then
		shell::logger::error "'$rel' does not exist in '$source_ref'"
		return "$RETURN_NOT_FOUND"
	fi
	if [ "$kind_of" != "blob" ]; then
		shell::logger::error "'$rel' is a $kind_of in '$source_ref', not a file"
		return "$RETURN_INVALID"
	fi
	base="$(git rev-parse HEAD)"
	short="$(git rev-parse --short=7 "$sha")"
	empty_tree="$(git hash-object -t tree /dev/null)"
	if git --literal-pathspecs diff --numstat "$empty_tree" "$sha" -- "$rel" | grep -q "$(printf '^-\t-\t')"; then
		shell::logger::error "'$rel' is a binary file; line selection needs text"
		return "$RETURN_INVALID"
	fi

	total="$(git cat-file blob "$sha:$rel" | awk 'END { print NR }')"
	if ! ranges="$(_shell::git::isolate::ranges "$spec" "$total")"; then
		shell::logger::error "$ranges"
		return "$RETURN_INVALID"
	fi

	local stats patch content_file out
	stats="$(mktemp "${TMPDIR:-/tmp}/shell-isolate-stats.XXXXXX")" || return "$RETURN_FAILURE"
	patch="$(mktemp "${TMPDIR:-/tmp}/shell-isolate-patch.XXXXXX")" || {
		rm -f "$stats"
		return "$RETURN_FAILURE"
	}
	content_file="$(mktemp "${TMPDIR:-/tmp}/shell-isolate-lines.XXXXXX")" || {
		rm -f "$stats" "$patch"
		return "$RETURN_FAILURE"
	}

	local new_file="false" full=0 partial=0 skipped=0
	base_id="$(git rev-parse --verify --quiet "$base:$rel" 2>/dev/null)"
	if [ -z "$base_id" ]; then
		new_file="true"
		git cat-file blob "$sha:$rel" | awk -v ranges="$ranges" '
			BEGIN { n = split(ranges, rr, ","); for (i = 1; i <= n; i++) { split(rr[i], p, "-"); for (l = p[1] + 0; l <= p[2] + 0; l++) sel[l] = 1 } }
			NR in sel' >"$content_file"
	else
		_shell::git::isolate::patch "$base" "$sha" "$rel" "$ranges" "$stats" >"$patch"
		read -r full partial skipped <"$stats"
		if [ ! -s "$patch" ]; then
			rm -f "$stats" "$patch" "$content_file"
			shell::logger::warn "The selected lines (${ranges}) change nothing at HEAD; nothing was created"
			return "$RETURN_EMPTY"
		fi
		if [ "${partial:-0}" -gt 0 ]; then
			shell::logger::warn "${partial} changed block(s) are selected only in part: just the selected lines are inserted and the lines they replace are kept"
		fi
		if [ "${skipped:-0}" -gt 0 ]; then
			shell::logger::info "${skipped} changed block(s) outside the selection (or pure deletions) are skipped"
		fi
	fi
	if [ -n "$(GIT_OPTIONAL_LOCKS=0 git --literal-pathspecs status --porcelain -- "$rel" 2>/dev/null)" ]; then
		shell::logger::warn "$rel has uncommitted changes in your checkout; they stay there and are NOT part of the new branch"
	fi
	if ! git symbolic-ref -q HEAD >/dev/null 2>&1; then
		shell::logger::warn "HEAD is detached; the new branch starts at ${base:0:7}"
	fi

	shell::logger::info "Lines ${ranges} of ${rel} from '${source_ref}' (${short}), as a patch on HEAD:"
	if [ "$new_file" = "true" ]; then
		shell::logger::info "$rel does not exist at HEAD; it would be created with the selected lines"
		sed 's/^/+/' "$content_file"
	else
		cat "$patch"
	fi

	if [ "$preview" = "true" ]; then
		rm -f "$stats" "$patch" "$content_file"
		return "$RETURN_SUCCESS"
	fi

	label="${short}-$(_shell::git::isolate::slug "$(basename "$rel")")"
	before="$(_shell::git::isolate::fingerprint)"
	_shell::git::isolate::open lines "$label" "$branch_opt" "$dir_opt" "$dry_run" "$base"
	rc=$?
	if [ "$rc" -ne 0 ]; then
		rm -f "$stats" "$patch" "$content_file"
		return "$rc"
	fi
	if [ "$dry_run" = "true" ]; then
		if [ "$new_file" = "true" ]; then
			_shell::git::isolate::show git -C "$_SHELL_GIT_ISOLATE_WT_DIR" add -- "$rel"
		else
			_shell::git::isolate::show git -C "$_SHELL_GIT_ISOLATE_WT_DIR" apply --unidiff-zero --index "<patch above>"
		fi
		rm -f "$stats" "$patch" "$content_file"
		return "$RETURN_SUCCESS"
	fi

	if [ "$new_file" = "true" ]; then
		if ! { mkdir -p "$(dirname "$_SHELL_GIT_ISOLATE_WT_DIR/$rel")" && cp "$content_file" "$_SHELL_GIT_ISOLATE_WT_DIR/$rel" &&
			git --literal-pathspecs -C "$_SHELL_GIT_ISOLATE_WT_DIR" add -- "$rel"; } >/dev/null 2>&1; then
			shell::logger::error "Could not create '$rel' in the worktree"
			_shell::git::isolate::rollback "$_SHELL_GIT_ISOLATE_WT_BRANCH" "$_SHELL_GIT_ISOLATE_WT_DIR"
			rm -f "$stats" "$patch" "$content_file"
			return "$RETURN_FAILURE"
		fi
	else
		if ! out="$(git -C "$_SHELL_GIT_ISOLATE_WT_DIR" apply --unidiff-zero --index --check "$patch" 2>&1)" ||
			! out="$(git -C "$_SHELL_GIT_ISOLATE_WT_DIR" apply --unidiff-zero --index "$patch" 2>&1)"; then
			shell::logger::error "The selected lines do not apply cleanly (conflict): $out"
			_shell::git::isolate::rollback "$_SHELL_GIT_ISOLATE_WT_BRANCH" "$_SHELL_GIT_ISOLATE_WT_DIR"
			rm -f "$stats" "$patch" "$content_file"
			return "$RETURN_FAILURE"
		fi
	fi
	rm -f "$stats" "$patch" "$content_file"
	git -C "$_SHELL_GIT_ISOLATE_WT_DIR" --no-pager diff --cached --stat --no-color
	_shell::git::isolate::finish "$before"
	rc=$?
	return "$rc"
}
