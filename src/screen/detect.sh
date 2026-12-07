#!/usr/bin/env bash
# @file screen/detect.sh
# @brief Detect the session (macOS, X11, Wayland) and choose a capture backend for a capability.
# @description
#   A *session* is `macos`, `x11`, `wayland` or `none` (no display: SSH without forwarding, a console).
#   A *tool* is the program that takes the picture (`screencapture`, `maim`, `grim`, ...). Each tool has a
#   backend file (backend_<session>.sh) with one small function per capability; this file only decides
#   which tool serves which capability. Nothing here runs a capture.

# @internal
# @description Print the display session: macos, x11, wayland or none.
#   Wayland wins over X11 when both are present (XWayland sets DISPLAY too), unless
#   XDG_SESSION_TYPE says x11.
# @noargs
# @stdout One of: macos, x11, wayland, none.
# @exitcode 0 A session was found.
# @exitcode 4 There is no display (headless, plain SSH, a text console).
# @example
#   session="$(_shell::screen::session)"
#
_shell::screen::session() {
	if shell::os::is_macos; then
		printf 'macos\n'
		return "$RETURN_SUCCESS"
	fi
	local kind="${XDG_SESSION_TYPE-}"
	if [ "$kind" = "wayland" ] || { [ "$kind" != "x11" ] && [ -n "${WAYLAND_DISPLAY-}" ]; }; then
		printf 'wayland\n'
		return "$RETURN_SUCCESS"
	fi
	if [ -n "${DISPLAY-}" ]; then
		printf 'x11\n'
		return "$RETURN_SUCCESS"
	fi
	printf 'none\n'
	return "$RETURN_NOT_SUPPORTED"
}

# @internal
# @description Fail early, with an actionable message, when there is nothing to capture.
#   macOS over SSH has no window server either; SHELL_SCREEN_ALLOW_SSH=1 skips that check.
# @arg $1 string The session from _shell::screen::session.
# @exitcode 0 A display is available.
# @exitcode 4 Headless or SSH session.
# @example
#   _shell::screen::require_display "$session" || return $?
#
_shell::screen::require_display() {
	local session="${1-}"
	if [ "$session" = "none" ]; then
		if [ -n "${SSH_CONNECTION-}${SSH_TTY-}" ]; then
			shell::logger::error "No display: this is an SSH session without X11/Wayland forwarding. Run the capture on the machine with the screen."
		else
			shell::logger::error "No display found (DISPLAY and WAYLAND_DISPLAY are empty). Start a graphical session first."
		fi
		return "$RETURN_NOT_SUPPORTED"
	fi
	if [ "$session" = "macos" ] && [ -n "${SSH_CONNECTION-}" ] && [ "${SHELL_SCREEN_ALLOW_SSH-0}" != "1" ]; then
		shell::logger::error "This is an SSH session: macOS cannot capture the screen without a window server session. Run it in Terminal on the Mac (or set SHELL_SCREEN_ALLOW_SSH=1)."
		return "$RETURN_NOT_SUPPORTED"
	fi
	return "$RETURN_SUCCESS"
}

# @internal
# @description Print the capture tools of a session, one per line, in order of preference.
# @arg $1 string Session: macos, x11 or wayland.
# @stdout Tool names.
# @exitcode 0 Always.
# @example
#   _shell::screen::tools_for x11   # maim scrot import
#
_shell::screen::tools_for() {
	case "${1-}" in
	macos) printf '%s\n' screencapture ;;
	x11) printf '%s\n' maim scrot import ;;
	wayland) printf '%s\n' grim gnome-screenshot spectacle ;;
	esac
}

# @internal
# @description Print the function-name key of a tool (gnome-screenshot has a hyphen, function names cannot).
# @arg $1 string Tool name.
# @stdout The key.
# @exitcode 0 Always.
_shell::screen::tool::key() {
	case "${1-}" in
	gnome-screenshot) printf 'gnomeshot\n' ;;
	*) printf '%s\n' "${1-}" ;;
	esac
}

# @internal
# @description Call one backend function: `_shell::screen::backend::<key>::<op>`.
#   Capability functions print an argv (one word per line) or a value; they never run the capture.
# @arg $1 string Tool key.
# @arg $2 string Operation: supports, needs, argv, select.
# @arg $@ string Operation arguments.
# @exitcode 0 The operation's own exit status.
# @example
#   _shell::screen::backend::call maim supports region_select
#
_shell::screen::backend::call() {
	local key="${1-}" op="${2-}"
	shift 2
	"_shell::screen::backend::${key}::${op}" "$@"
}

# @internal
# @description Choose the tool for a capability: the first of the session's tools that supports it and is installed.
#   With a forced backend only that tool is considered. In dry-run mode a tool that is not installed is
#   still chosen (the first one that supports the capability), so the command can be shown anywhere.
# @arg $1 string Session.
# @arg $2 string Capability: full, region_select, region, window_select, window, monitor.
# @arg $3 string Forced backend name, or empty.
# @arg $4 string "true" in dry-run mode.
# @stdout The tool name.
# @exitcode 0 A tool was chosen.
# @exitcode 2 The forced backend is not valid for this session.
# @exitcode 3 No installed tool supports the capability.
# @example
#   tool="$(_shell::screen::pick "$session" region "" false)" || return $?
#
_shell::screen::pick() {
	local session="$1" cap="$2" forced="${3-}" dry="${4-false}" tool key first=""
	if [ -n "$forced" ]; then
		if ! _shell::screen::tools_for "$session" | grep -qx -- "$forced"; then
			shell::logger::error "Backend '$forced' is not valid on $session (valid: $(_shell::screen::tools_for "$session" | tr '\n' ' '))"
			return "$RETURN_INVALID"
		fi
	fi
	while IFS= read -r tool; do
		[ -n "$tool" ] || continue
		[ -z "$forced" ] || [ "$forced" = "$tool" ] || continue
		key="$(_shell::screen::tool::key "$tool")"
		_shell::screen::backend::call "$key" supports "$cap" || continue
		if command -v "$tool" >/dev/null 2>&1; then
			printf '%s\n' "$tool"
			return "$RETURN_SUCCESS"
		fi
		[ -n "$first" ] || first="$tool"
	done < <(_shell::screen::tools_for "$session")
	if [ "$dry" = "true" ] && [ -n "$first" ]; then
		printf '%s\n' "$first"
		return "$RETURN_SUCCESS"
	fi
	shell::logger::error "No installed tool can do '$cap' on $session (looked for: $(_shell::screen::tools_for "$session" | tr '\n' ' ')). Run: shell::screen::doctor"
	return "$RETURN_NOT_FOUND"
}

# @internal
# @description Check the helper programs a tool needs for a capability (for example slop for maim's region).
#   Each line of `needs` is a list of alternatives separated by `|`; one of them must exist.
# @arg $1 string Tool name.
# @arg $2 string Capability.
# @arg $3 string "true" in dry-run mode (skips the check).
# @exitcode 0 Every helper is available.
# @exitcode 3 A helper is missing.
# @example
#   _shell::screen::helpers_ok maim region_select false || return $?
#
_shell::screen::helpers_ok() {
	local tool="$1" cap="$2" dry="${3-false}" key line alt found
	[ "$dry" = "true" ] && return "$RETURN_SUCCESS"
	key="$(_shell::screen::tool::key "$tool")"
	while IFS= read -r line; do
		[ -n "$line" ] || continue
		found=0
		while IFS= read -r alt; do
			if command -v "$alt" >/dev/null 2>&1; then
				found=1
				break
			fi
		done < <(printf '%s\n' "$line" | tr '|' '\n')
		if [ "$found" -eq 0 ]; then
			shell::logger::error "$tool needs $(printf '%s' "$line" | sed 's/|/ or /g') for '$cap'. Run: shell::screen::doctor"
			return "$RETURN_NOT_FOUND"
		fi
	done < <(_shell::screen::backend::call "$key" needs "$cap")
	return "$RETURN_SUCCESS"
}
