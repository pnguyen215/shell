#!/usr/bin/env bash
# @file lang/git/commit/_type.sh
# @brief Private helpers of the commit group: type.

# @description Maps a menu label to the Conventional Commits `type[(scope)]` it is
#   committed with: `feat` stays `feat`, `WIP` becomes `chore(wip)`, `dependency`
#   becomes `build(deps)`. A label that is not in SHELL_GIT_COMMIT_TYPES (for
#   example a type the prediction engine produced) is returned unchanged.
# @internal
# @arg $1 string Menu label (feat, "initial source", ...).
# @stdout The header type, e.g. `chore(init)`.
# @exitcode 0 Always.
# @example
#   _shell::git::commit::type::resolve "initial source"   # → chore(init)
#
_shell::git::commit::type::resolve() {
	printf '%s\n' "$SHELL_GIT_COMMIT_TYPES" | awk -F'|' -v wanted="${1-}" '
		$1 == wanted { print $2; found = 1; exit }
		END { if (!found) print wanted }'
}
