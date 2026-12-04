#!/usr/bin/env bash
# @file lang/git/commit/_spec.sh
# @brief Private helpers of the commit group: spec.

# @internal
# @description Quote one argument so a printed command can be pasted back into a shell.
#   Safe words are left as they are; anything else is wrapped in single quotes
#   (an embedded `'` becomes `'\''`). Used for display only: the command itself
#   is never built as a string.
# @arg $1 string The argument.
# @stdout The quoted argument.
# @exitcode 0 Always.
# @example
#   _shell::git::commit::spec::quote "John Doe"   # 'John Doe'
#
_shell::git::commit::spec::quote() {
	local value="${1-}"

	case "$value" in
	'') printf "''" ;;
	*[!A-Za-z0-9_./:=@%+,-]*) printf "'%s'" "$(printf '%s' "$value" | sed "s/'/'\\\\''/g")" ;;
	*) printf '%s' "$value" ;;
	esac
}
