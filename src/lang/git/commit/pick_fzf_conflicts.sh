#!/usr/bin/env bash
# @file lang/git/commit/pick_fzf_conflicts.sh
# @brief shell::git::commit::pick::fzf::conflicts

# @description Chooses a conflicted file with fzf and resolves it.
#   Lists the files still in conflict, with a preview of their conflict diff.
#   For the one you choose, a menu offers: open it in your editor (`$VISUAL` or
#   `$EDITOR`), show its diff, take our version (the branch you are on) or their
#   version (the commit being picked) and stage it, or mark it resolved. Taking
#   a side overwrites the file, so it asks first. The list is shown again after
#   each action until no conflict is left; leave with ESC or the back entry.
#   The list keeps the cursor on the item chosen last when it is shown again (shell::fzf::select --initial).
# @option -n | --dry-run Optional. Print the git commands instead of executing them.
# @option -h | --help Show this help message.
# @exitcode 0 At least one file was handled.
# @exitcode 1 There are no conflicts, you left without doing anything, or an action failed.
# @exitcode 2 Invalid usage.
# @see shell::git::commit::pick::resolve
# @see shell::git::commit::pick::conflicts
# @example
#   shell::git::commit::pick::fzf::conflicts
#
shell::git::commit::pick::fzf::conflicts() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Choose a conflicted file with fzf: open, diff, take ours/theirs, or mark resolved"
		shell::logger::usage "shell::git::commit::pick::fzf::conflicts [-n] [-h]"
		shell::logger::option "-n, --dry-run" "Print the git commands instead of executing them"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::note "Ours = the branch you are on; theirs = the commit being picked."
		shell::logger::example "shell::git::commit::pick::fzf::conflicts"
		return "$RETURN_SUCCESS"
	fi

	local dry_run="false"
	while [ "$#" -gt 0 ]; do
		case "$1" in
		-n | --dry-run)
			dry_run="true"
			shift
			;;
		*)
			shell::logger::error "Unknown option or argument: $1"
			return "$RETURN_INVALID"
			;;
		esac
	done
	if ! git rev-parse --git-dir >/dev/null 2>&1; then
		shell::logger::error "Not inside a Git repository"
		return "$RETURN_FAILURE"
	fi

	local files choice file action sure side rc editor handled=0 failed=0
	local -a initial_args=() # CHANGED: last opened file, so the list returns to it
	local -a res_flags=()
	if [ "$dry_run" = "true" ]; then res_flags+=(-n); fi

	while true; do
		files="$(_shell::git::commit::pick::conflict_files)"
		if [ -z "$files" ]; then
			shell::logger::info "No conflicted files"
			break
		fi

		choice="$(printf '%s\n%s\n' "$files" "$SHELL_FZF_BACK_LABEL" | shell::fzf::select ${initial_args[@]+"${initial_args[@]}"} --height=60% \
			--prompt="Conflicted file: " '--preview=git diff --color=always -- {} | head -n 200' \
			--preview-window='right:60%:wrap')" || break
		if [ -z "$choice" ] || [ "$choice" = "$SHELL_FZF_BACK_LABEL" ]; then
			break
		fi
		file="$choice"
		initial_args=(--initial "$file") # CHANGED: remember the cursor

		action="$(shell::ask::option::back --prompt "${file}: " \
			"Open in editor" "Show diff" "Take ours (current branch) and mark resolved" \
			"Take theirs (picked commit) and mark resolved" "Mark as resolved")"
		rc=$?
		if [ "$rc" -ne 0 ]; then
			continue
		fi

		case "$action" in
		"Open in editor")
			editor="${VISUAL:-${EDITOR:-vi}}"
			if [ "$dry_run" = "true" ]; then
				shell::logger::command_clip "${editor} $(_shell::git::commit::spec::quote "$file")"
				handled=$((handled + 1))
			elif sh -c "${editor} \"\$1\"" _ "$file"; then
				handled=$((handled + 1))
			else
				failed=$((failed + 1))
			fi
			;;
		"Show diff")
			git diff -- "$file"
			;;
		"Take ours"* | "Take theirs"*)
			case "$action" in
			"Take ours"*) side="ours" ;;
			*) side="theirs" ;;
			esac
			sure="$(shell::ask::option "Overwrite ${file} with the ${side} version" "Cancel")"
			if [ "$sure" != "Overwrite ${file} with the ${side} version" ]; then
				shell::logger::info "Cancelled"
				continue
			fi
			if [ "$dry_run" = "true" ]; then
				shell::exec::command -n git checkout "--${side}" -- "$file"
				shell::exec::command -n git add -- "$file"
				handled=$((handled + 1))
			elif shell::exec::command git checkout "--${side}" -- "$file" && shell::exec::command git add -- "$file"; then
				handled=$((handled + 1))
			else
				shell::logger::error "Could not take the ${side} version of ${file}"
				failed=$((failed + 1))
			fi
			;;
		"Mark as resolved")
			if shell::git::commit::pick::resolve ${res_flags[@]+"${res_flags[@]}"} -- "$file"; then
				handled=$((handled + 1))
			else
				failed=$((failed + 1))
			fi
			;;
		esac
	done

	if [ "$handled" -gt 0 ] && [ "$failed" -eq 0 ]; then
		return "$RETURN_SUCCESS"
	fi
	return "$RETURN_FAILURE"
}
