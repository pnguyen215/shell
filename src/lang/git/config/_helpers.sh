#!/usr/bin/env bash
# @file lang/git/config/_helpers.sh
# @brief Private helpers of the config group: helpers.

# @internal
# @description Validate a value used by the `shell::git::config::*` functions.
#   Kinds:
#   - `key`: `section[.subsection].name`. The section is letters, digits and `-`;
#     the name starts with a letter; no leading `-` (it would be read as an
#     option) and no newline.
#   - `name`: not empty, no `<`, `>` or newline (git strips them from identities).
#   - `email`: `something@something.something`, no spaces, `<`, `>` or second `@`.
#   - `branch`: a valid branch name, as `git check-ref-format --branch` sees it.
#   - `autocrlf`: `true`, `input` or `false`.
# @arg $1 string Kind: key, name, email, branch or autocrlf.
# @arg $2 string The value to check.
# @exitcode 0 Valid.
# @exitcode 1 Invalid (or unknown kind).
# @example
#   _shell::git::config::validate key "user.email" && echo ok
#
_shell::git::config::validate() {
	local kind="${1-}" value="${2-}" section leaf

	case "$kind" in
	key)
		case "$value" in
		'' | -* | .* | *. | *$'\n'*) return 1 ;;
		*.*) ;;
		*) return 1 ;;
		esac
		section="${value%%.*}"
		leaf="${value##*.}"
		case "$section" in
		'' | *[!A-Za-z0-9-]*) return 1 ;;
		esac
		case "$leaf" in
		'' | [!A-Za-z]* | *[!A-Za-z0-9-]*) return 1 ;;
		esac
		;;
	name)
		case "$value" in
		'' | *'<'* | *'>'* | *$'\n'*) return 1 ;;
		esac
		;;
	email)
		case "$value" in
		'' | *[[:space:]]* | *'<'* | *'>'* | *@*@*) return 1 ;;
		?*@?*.?*) ;;
		*) return 1 ;;
		esac
		;;
	branch)
		case "$value" in
		'' | -*) return 1 ;;
		esac
		git check-ref-format --branch "$value" >/dev/null 2>&1 || return 1
		;;
	autocrlf)
		case "$value" in
		true | input | false) ;;
		*) return 1 ;;
		esac
		;;
	*) return 1 ;;
	esac
	return 0
}

# @internal
# @description Check that git exists and that the scope can be used.
#   `local` needs a repository; `global` works anywhere.
# @arg $1 string Scope: local or global.
# @stderr The reason when the scope cannot be used.
# @exitcode 0 Usable.
# @exitcode 1 git is missing, or `local` outside a repository.
# @example
#   _shell::git::config::preflight local || return $?
#
_shell::git::config::preflight() {
	local scope="${1-}"

	if ! command -v git >/dev/null 2>&1; then
		shell::logger::error "git is not installed"
		return "$RETURN_FAILURE"
	fi
	if [ "$scope" = "local" ] && ! git rev-parse --git-dir >/dev/null 2>&1; then
		shell::logger::error "Not inside a Git repository (use --global for the user configuration)"
		return "$RETURN_FAILURE"
	fi
	return "$RETURN_SUCCESS"
}

# @internal
# @description Count how many values a key has in one scope.
#   Uses the NUL-terminated form of `git config`, so a value that contains a
#   newline still counts once.
# @arg $1 string Scope: local or global.
# @arg $2 string Key.
# @stdout The number of values (0 when the key is absent).
# @exitcode 0 Always.
# @example
#   [ "$(_shell::git::config::count local remote.origin.fetch)" -gt 1 ]
#
_shell::git::config::count() {
	git config "--${1-}" --get-all -z -- "${2-}" 2>/dev/null | tr -cd '\000' | wc -c | tr -d ' '
}

# @internal
# @description Ask for one line of text, with a default and optional validation.
#   The prompt goes to stderr and the value to stdout (usable in `$(...)`).
#   Enter accepts the default; an invalid or empty answer asks again; end of
#   input (Ctrl-D) cancels.
# @arg $1 string Prompt label.
# @arg $2 string Default value (may be empty: the answer is then required).
# @arg $3 string Validation kind for _shell::git::config::validate (optional).
# @stdout The accepted value, trimmed.
# @exitcode 0 A value was accepted.
# @exitcode 9 End of input (Ctrl-D).
# @example
#   email="$(_shell::git::config::prompt "user.email" "$current" email)" || return $?
#
_shell::git::config::prompt() {
	local label="${1-}" default="${2-}" kind="${3-}" value=""

	while true; do
		if [ -n "$default" ]; then
			printf '%s [%s]: ' "$label" "$default" >&2
		else
			printf '%s: ' "$label" >&2
		fi

		if ! read -r value; then
			printf '\n' >&2
			return "$RETURN_CANCELLED"
		fi

		value="${value#"${value%%[![:space:]]*}"}"
		value="${value%"${value##*[![:space:]]}"}"
		if [ -z "$value" ]; then
			value="$default"
		fi

		if [ -z "$value" ]; then
			shell::logger::warn "A value is required"
			continue
		fi
		if [ -n "$kind" ] && ! _shell::git::config::validate "$kind" "$value"; then
			shell::logger::warn "'${value}' is not a valid ${kind}; try again"
			continue
		fi

		printf '%s\n' "$value"
		return "$RETURN_SUCCESS"
	done
}
