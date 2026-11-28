#!/usr/bin/env bash
# @file lang/git/commit/_predict.sh
# @brief Private helpers of the commit group: predict.

# @description Builds the message of `sgcf` and `predict` as a Conventional Commits 1.0.0
#   header: `<type>[(scope)]: [<emoji> ]<description>[ <issue>]`. The type is always
#   the prefix (see _shell::git::commit::type::resolve); the emoji, when it is on,
#   sits after the colon, as part of the description, so the header stays valid.
#   The issue part is optional.
# @internal
# @arg $1 string Commit type (a menu label or a Conventional Commits type), optionally with a scope: `fix(auth)`. The type is resolved, the scope added (unless the mapped type has one already, as `build(deps)`).
# @arg $2 string Description.
# @arg $3 string Optional issue reference.
# @arg $4 string Optional. `true` / `false` overrides SHELL_GIT_COMMIT_EMOJI (see _shell::git::commit::emoji::enabled).
# @stdout The formatted message.
# @exitcode 0 Always.
# @example
#   _shell::git::commit::predict::format feat "add login" "#12"          # feat: add login #12
#   _shell::git::commit::predict::format feat "add login" "#12" true     # feat: :sparkles: add login #12
#   _shell::git::commit::predict::format "fix(auth)" "handle expired tokens" "#7"   # fix(auth): handle expired tokens #7
#
_shell::git::commit::predict::format() {
	local label base scope header emoji out
	label="${1-}"
	base="$label"
	scope=""
	# The engine may hand over `type(scope)`: the type is resolved, the scope kept.
	case "$label" in
	*\(*\))
		base="${label%%\(*}"
		scope="${label#*\(}"
		scope="${scope%\)}"
		;;
	esac
	header="$(_shell::git::commit::type::resolve "$base")"
	if [ -n "$scope" ]; then
		case "$header" in
		*\(*) ;; # the mapped type has a scope already (build(deps), chore(wip)): keep it
		*) header="${header}(${scope})" ;;
		esac
	fi
	out="${header}: "
	if _shell::git::commit::emoji::enabled "${4-}"; then
		emoji="$(_shell::git::commit::emoji "$base")"
		if [ -n "$emoji" ]; then
			out="${out}${emoji} "
		fi
	fi
	out="${out}${2-}"
	if [ -n "${3-}" ]; then
		out="${out} ${3}"
	fi
	printf '%s\n' "$out"
}
