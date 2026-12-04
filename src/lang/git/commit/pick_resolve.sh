#!/usr/bin/env bash
# @file lang/git/commit/pick_resolve.sh
# @brief shell::git::commit::pick::resolve

# @description Marks conflicted files as resolved (`git add`).
#
#   With no file names, every conflicted file is staged; otherwise only the
#   files you name, which must be in conflict. A file that still contains
#   conflict markers (`<<<<<<<` and `>>>>>>>` lines) is refused, because staging
#   it would commit the markers; `--force` overrides that. A file you deleted
#   to resolve a modify/delete conflict is staged as a deletion.
# @option -f | --force Optional. Stage files even if they still contain conflict markers.
# @option -n | --dry-run Optional. Print the git command instead of executing it.
# @option -h | --help Show this help message.
# @arg $@ string file: Optional. Conflicted files to mark resolved (default: all of them).
# @exitcode 0 Success.
# @exitcode 1 No conflicts, a file still has markers, or git failed.
# @exitcode 2 A named file is not in conflict, or invalid usage.
# @see shell::git::commit::pick::conflicts
# @see shell::git::commit::pick::continue
# @example
#   shell::git::commit::pick::resolve
#   shell::git::commit::pick::resolve src/main.c docs/README.md
#
shell::git::commit::pick::resolve() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Mark conflicted files as resolved (git add)"
		shell::logger::usage "shell::git::commit::pick::resolve [-n] [-f] [--] [<file>...]"
		shell::logger::item "file" "Conflicted files to stage (default: all of them)"
		shell::logger::option "-f, --force" "Stage files even if conflict markers remain"
		shell::logger::option "-n, --dry-run" "Print the git command instead of executing it"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::commit::pick::resolve"
		shell::logger::example "shell::git::commit::pick::resolve src/main.c"
		return "$RETURN_SUCCESS"
	fi

	local dry_run="false" force="false" end_opts="false" conflicts file left marked=0
	local -a files=() with_markers=()
	while [ "$#" -gt 0 ]; do
		if [ "$end_opts" = "false" ]; then
			case "$1" in
			-n | --dry-run)
				dry_run="true"
				shift
				continue
				;;
			-f | --force)
				force="true"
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
		files+=("$1")
		shift
	done

	if ! git rev-parse --git-dir >/dev/null 2>&1; then
		shell::logger::error "Not inside a Git repository"
		return "$RETURN_FAILURE"
	fi
	conflicts="$(_shell::git::commit::pick::conflict_files)"
	if [ -z "$conflicts" ]; then
		shell::logger::warn "There are no conflicted files"
		return "$RETURN_FAILURE"
	fi

	if [ "${#files[@]}" -eq 0 ]; then
		while IFS= read -r file; do
			if [ -n "$file" ]; then files+=("$file"); fi
		done <<EOF
$conflicts
EOF
	else
		for file in "${files[@]}"; do
			if ! printf '%s\n' "$conflicts" | grep -Fxq -- "$file"; then
				shell::logger::error "Not a conflicted file: ${file}"
				return "$RETURN_INVALID"
			fi
		done
	fi

	if [ "$force" = "false" ]; then
		for file in "${files[@]}"; do
			if [ -f "$file" ] && grep -Eq '^<<<<<<<( |$)' -- "$file" 2>/dev/null &&
				grep -Eq '^>>>>>>>( |$)' -- "$file" 2>/dev/null; then
				with_markers+=("$file")
			fi
		done
		if [ "${#with_markers[@]}" -gt 0 ]; then
			shell::logger::error "Conflict markers are still in ${#with_markers[@]} file(s); fix them first (or use --force):"
			for file in "${with_markers[@]}"; do
				shell::logger::error "  ✗ ${file}"
			done
			return "$RETURN_FAILURE"
		fi
	fi

	if [ "$dry_run" = "true" ]; then
		shell::exec::command -n git add -- "${files[@]}"
		return "$RETURN_SUCCESS"
	fi
	if ! shell::exec::command git add -- "${files[@]}"; then
		shell::logger::error "git add failed"
		return "$RETURN_FAILURE"
	fi

	left="$(_shell::git::commit::pick::conflict_files)"
	if [ -n "$left" ]; then
		marked="$(printf '%s\n' "$left" | wc -l | tr -d ' ')"
		shell::logger::success "Marked ${#files[@]} file(s) as resolved; ${marked} still in conflict"
	else
		shell::logger::success "Marked ${#files[@]} file(s) as resolved; no conflicts left"
	fi
	return "$RETURN_SUCCESS"
}
