#!/usr/bin/env bash
# @file lang/git/commit/_helpers.sh
# @brief Private helpers of the commit group: helpers.

# @internal
# @description Read one line of text for a wizard step, with back support.
#   The prompt goes to stderr and the value to stdout, so the function can be
#   used in `$(...)`. Typing `:back` returns `RETURN_BACK`. An empty line keeps
#   `current` when there is one (it is shown in the prompt), otherwise the
#   question is asked again. End of input (Ctrl-D) is a cancel.
# @arg $1 string Prompt text.
# @arg $2 string Current value, kept on an empty line (optional).
# @stdout The entered (or kept) value.
# @exitcode 0 A value was entered or kept.
# @exitcode 9 End of input (Ctrl-D).
# @exitcode 11 The user typed `:back`.
# @example
#   value="$(_shell::git::commit::input "Issue number" "$issue")"
#
_shell::git::commit::input() {
	local prompt="${1-}" current="${2-}" value=""

	while true; do
		if [ -n "$current" ]; then
			printf '%s [Enter keeps: %s] (:back to go back): ' "$prompt" "$current" >&2
		else
			printf '%s (:back to go back): ' "$prompt" >&2
		fi

		if ! read -r value; then
			printf '\n' >&2
			return "$RETURN_CANCELLED"
		fi

		case "$value" in
		:back) return "$RETURN_BACK" ;;
		'')
			if [ -n "$current" ]; then
				printf '%s\n' "$current"
				return "$RETURN_SUCCESS"
			fi
			shell::logger::warn "This value cannot be empty — please try again"
			;;
		*)
			printf '%s\n' "$value"
			return "$RETURN_SUCCESS"
			;;
		esac
	done
}

# @description Lists the commit types (menu labels) of the interactive commit commands.
# @internal
# @stdout One label per line, in menu order (see SHELL_GIT_COMMIT_TYPES).
# @exitcode 0 Always.
_shell::git::commit::types() {
	printf '%s\n' "$SHELL_GIT_COMMIT_TYPES" | awk -F'|' '{ print $1 }'
}

# @description Prints the emoji code a commit type is committed with.
#   Only looks the emoji up: whether it ends up in the message is decided by
#   _shell::git::commit::emoji::enabled.
# @internal
# @arg $1 string Commit type (feat, fix, "initial source", ...).
# @stdout The emoji code (e.g. `:sparkles:`), or nothing for an unknown type.
# @exitcode 0 Always.
_shell::git::commit::emoji() {
	printf '%s\n' "$SHELL_GIT_COMMIT_TYPES" | awk -F'|' -v wanted="${1-}" '$1 == wanted { print $3; exit }'
}

# @description Sends the Telegram activity notification for the commit that was
#   just created, then pushes the current branch (interactive push picker).
#   Shared by shell::git::commit::create and shell::git::commit::predict.
# @internal
# @arg $1 string The commit message that was committed.
# @exitcode 0 Always (the notification and the push report their own errors).
_shell::git::commit::publish() {
	local commit_message="${1-}"

	local current_branch
	local commit_hash

	current_branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)
	commit_hash=$(git rev-parse HEAD 2>/dev/null)

	_shell::git::telegram::notify "Commit created" \
		Branch "${current_branch}" Hash "${commit_hash}" Message "${commit_message}"

	# Push current branch to origin via interactive push command picker.
	shell::git::branch::push "${current_branch}"

	return "$RETURN_SUCCESS"
}
