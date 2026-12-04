#!/usr/bin/env bash
# @file lang/git/commit/_emoji.sh
# @brief Private helpers of the commit group: emoji.

# @description Tells whether commit messages carry an emoji.
#   The setting is SHELL_GIT_COMMIT_EMOJI (default `false`); `true`, `1`, `yes`
#   and `on` (any case) turn it on. An explicit value in $1 (what `--emoji` and
#   `--no-emoji` pass) wins over the setting.
# @internal
# @arg $1 string Optional. `true` or `false` to override the setting; empty uses the setting.
# @exitcode 0 Emoji are on.
# @exitcode 1 Emoji are off.
# @example
#   if _shell::git::commit::emoji::enabled "$use_emoji"; then ...; fi
#
_shell::git::commit::emoji::enabled() {
	local value="${1:-${SHELL_GIT_COMMIT_EMOJI:-false}}"
	value="$(printf '%s' "$value" | tr '[:upper:]' '[:lower:]')"
	case "$value" in
	true | 1 | yes | on) return 0 ;;
	*) return 1 ;;
	esac
}
