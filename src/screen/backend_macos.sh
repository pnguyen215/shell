#!/usr/bin/env bash
# @file screen/backend_macos.sh
# @brief The macOS capture backend: screencapture.
# @description
#   `screencapture` ships with macOS. Every capability prints an argv, one word per line; the caller runs it.
#   The Screen Recording permission of the terminal app is required (System Settings, Privacy & Security,
#   Screen Recording); without it the picture is empty or shows only the wallpaper.

# @internal
# @description Tell whether screencapture supports a capability.
# @arg $1 string Capability: full, region_select, region, window_select, window, monitor.
# @exitcode 0 Supported.
# @exitcode 1 Not supported.
_shell::screen::backend::screencapture::supports() {
	case "${1-}" in
	full | region_select | region | window_select | window | monitor) return "$RETURN_SUCCESS" ;;
	*) return "$RETURN_FAILURE" ;;
	esac
}

# @internal
# @description List the helper programs a capability needs (none: screencapture does everything itself).
# @arg $1 string Capability.
# @exitcode 0 Always.
_shell::screen::backend::screencapture::needs() {
	return "$RETURN_SUCCESS"
}

# @internal
# @description Tell whether the tool has an external selector for region or window (it does not: selection is native).
# @arg $1 string region or window.
# @exitcode 1 Always: screencapture selects by itself.
_shell::screen::backend::screencapture::selects() {
	return "$RETURN_FAILURE"
}

# @internal
# @description Print the screencapture argv for one capture kind.
# @arg $1 string Kind: full, region, region_select, window, window_select, monitor.
# @arg $2 string Output file (absolute).
# @arg $3 string Cursor: on or off.
# @arg $4 string Target: geometry x,y,w,h (region) or window id (window).
# @arg $5 string Monitor name (unused).
# @arg $6 string Monitor index, 1-based (monitor).
# @stdout The argv, one word per line.
# @exitcode 0 The argv was printed.
# @exitcode 4 The kind is not supported.
_shell::screen::backend::screencapture::argv() {
	local kind="$1" out="$2" cursor="$3" a="${4-}" idx="${6-}"
	local -a opt=(-x)
	[ "$cursor" = "on" ] && opt+=(-C)
	case "$kind" in
	full) ;;
	region) opt+=(-R "$a") ;;
	region_select) opt+=(-i -s) ;;
	window) opt+=(-l "$a") ;;
	window_select) opt+=(-i -W) ;;
	monitor) opt+=(-D "$idx") ;;
	*) return "$RETURN_NOT_SUPPORTED" ;;
	esac
	printf '%s\n' screencapture "${opt[@]}" -t png "$out"
}
