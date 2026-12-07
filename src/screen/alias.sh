#!/usr/bin/env bash
# @file screen/alias.sh
# @brief Report which screenshot aliases are defined and which were skipped because the name was taken.

# @description Show the screenshot aliases: defined by this module, or skipped because something else owns the name.
# @option -h | --help Show help and return.
# @stdout One line per alias: `name  state  target`, state being ok, collision or missing.
# @exitcode 0 Every alias is defined.
# @exitcode 1 At least one alias collides with something else.
# @example
#   shell::screen::alias::check
#
shell::screen::alias::check() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Show the screenshot aliases and any name collision"
		shell::logger::usage "shell::screen::alias::check"
		shell::logger::option "-h, --help" "Display this help message"
		return "$RETURN_SUCCESS"
	fi
	local name target current state rc=0
	while IFS='=' read -r name target; do
		[ -n "$name" ] || continue
		current="$(alias "$name" 2>/dev/null)"
		case "$current" in
		*"$target"*) state="ok" ;;
		*)
			if command -v "$name" >/dev/null 2>&1; then
				state="collision"
				rc=1
			else
				state="missing"
			fi
			;;
		esac
		printf '%-10s %-10s %s\n' "$name" "$state" "$target"
	done <<EOF_NAMES
$SHELL_SCREEN_ALIASES
EOF_NAMES
	return "$rc"
}
