#!/usr/bin/env bash
# @file screen/backend_x11.sh
# @brief The X11 capture backends: maim (with slop, xdotool or xwininfo), scrot, and ImageMagick import.
# @description
#   maim is preferred: it takes a geometry or a window id, and slop gives it a mouse selection.
#   scrot and import are fallbacks with their own interactive selection. Every `argv` function prints one
#   word per line and runs nothing. `select` runs the interactive selector and prints the choice.

# --- maim --------------------------------------------------------------------

# @internal
# @description Tell whether maim supports a capability.
# @arg $1 string Capability.
# @exitcode 0 Supported.
# @exitcode 1 Not supported.
_shell::screen::backend::maim::supports() {
	case "${1-}" in
	full | region_select | region | window_select | window | monitor) return "$RETURN_SUCCESS" ;;
	*) return "$RETURN_FAILURE" ;;
	esac
}

# @internal
# @description Print the helper alternatives a maim capability needs, one requirement per line.
# @arg $1 string Capability.
# @stdout Requirements such as `slop` or `xdotool|xwininfo`.
# @exitcode 0 Always.
_shell::screen::backend::maim::needs() {
	case "${1-}" in
	region_select) printf '%s\n' slop ;;
	window_select) printf '%s\n' 'xdotool|xwininfo' ;;
	monitor) printf '%s\n' xrandr ;;
	esac
}

# @internal
# @description Tell whether maim selects region/window through an external program (slop, xdotool, xwininfo).
# @arg $1 string region or window.
# @exitcode 0 It does.
_shell::screen::backend::maim::selects() {
	return "$RETURN_SUCCESS"
}

# @internal
# @description Print the maim argv for one capture kind.
# @arg $1 string Kind: full, region, window, monitor (selection is done first by `select`).
# @arg $2 string Output file (absolute).
# @arg $3 string Cursor: on or off.
# @arg $4 string Geometry x,y,w,h (region, monitor) or window id (window).
# @stdout The argv, one word per line.
# @exitcode 0 The argv was printed.
# @exitcode 4 The kind is not supported.
_shell::screen::backend::maim::argv() {
	local kind="$1" out="$2" cursor="$3" a="${4-}" g
	local -a opt=(-f png)
	[ "$cursor" = "on" ] || opt+=(-u)
	case "$kind" in
	full) ;;
	region | monitor)
		g="$(_shell::screen::geometry::maim "$a")" || return "$RETURN_INVALID"
		opt+=(-g "$g")
		;;
	window) opt+=(-i "$a") ;;
	*) return "$RETURN_NOT_SUPPORTED" ;;
	esac
	printf '%s\n' maim "${opt[@]}" "$out"
}

# @internal
# @description Convert x,y,w,h into the WxH+X+Y form maim and ImageMagick use.
# @arg $1 string Geometry x,y,w,h.
# @stdout WxH+X+Y.
# @exitcode 0 Converted.
# @exitcode 2 Not a geometry.
_shell::screen::geometry::maim() {
	printf '%s\n' "${1-}" | awk -F, 'NF == 4 && $1 ~ /^[0-9]+$/ && $2 ~ /^[0-9]+$/ && $3 ~ /^[0-9]+$/ && $4 ~ /^[0-9]+$/ { printf "%sx%s+%s+%s\n", $3, $4, $1, $2; ok = 1 } END { exit ok ? 0 : 1 }'
}

# @internal
# @description Show the selector command for dry-run output.
# @arg $1 string region or window.
# @stdout The command text.
# @exitcode 0 Always.
_shell::screen::backend::maim::select_show() {
	if [ "${1-}" = "region" ]; then
		printf '%s\n' "slop -f %x,%y,%w,%h"
	elif command -v xdotool >/dev/null 2>&1; then
		printf '%s\n' "xdotool selectwindow"
	else
		printf '%s\n' "xwininfo"
	fi
}

# @internal
# @description Run the interactive selector and print what the user picked.
#   region: `x,y,w,h` from slop. window: a window id from xdotool (or xwininfo).
# @arg $1 string region or window.
# @stdout Geometry or window id.
# @exitcode 0 Something was selected.
# @exitcode 9 The user cancelled.
# @exitcode 3 No selector is installed.
_shell::screen::backend::maim::select() {
	local out
	if [ "${1-}" = "region" ]; then
		out="$(slop -f '%x,%y,%w,%h' 2>/dev/null)" || return "$RETURN_CANCELLED"
		[ -n "$out" ] || return "$RETURN_CANCELLED"
		printf '%s\n' "$out"
		return "$RETURN_SUCCESS"
	fi
	if command -v xdotool >/dev/null 2>&1; then
		out="$(xdotool selectwindow 2>/dev/null)" || return "$RETURN_CANCELLED"
	elif command -v xwininfo >/dev/null 2>&1; then
		out="$(xwininfo 2>/dev/null | awk '/Window id:/ { print $4; exit }')" || return "$RETURN_CANCELLED"
	else
		return "$RETURN_NOT_FOUND"
	fi
	[ -n "$out" ] || return "$RETURN_CANCELLED"
	printf '%s\n' "$out"
}

# @internal
# @description Find a window id by title or application class (X11, xdotool).
#   The text is matched literally: regular-expression characters are escaped first.
# @arg $1 string "title" or "app".
# @arg $2 string The text to look for.
# @stdout The first matching window id.
# @exitcode 0 Found.
# @exitcode 3 xdotool is missing or nothing matched.
_shell::screen::x11::find_window() {
	local by="$1" text="$2" pat id
	command -v xdotool >/dev/null 2>&1 || {
		shell::logger::error "Selecting a window by title or application needs xdotool. Run: shell::screen::doctor"
		return "$RETURN_NOT_FOUND"
	}
	pat="$(printf '%s' "$text" | sed 's/[][\.*^$+?(){}|\\]/\\&/g')"
	if [ "$by" = "app" ]; then
		id="$(xdotool search --onlyvisible --class "$pat" 2>/dev/null | head -n 1)"
	else
		id="$(xdotool search --onlyvisible --name "$pat" 2>/dev/null | head -n 1)"
	fi
	if [ -z "$id" ]; then
		shell::logger::error "No visible window matches $by '$text'"
		return "$RETURN_NOT_FOUND"
	fi
	printf '%s\n' "$id"
}

# --- scrot -------------------------------------------------------------------

# @internal
# @description Tell whether scrot supports a capability.
# @arg $1 string Capability.
# @exitcode 0 Supported.
# @exitcode 1 Not supported.
_shell::screen::backend::scrot::supports() {
	case "${1-}" in
	full | region_select | region | window_select) return "$RETURN_SUCCESS" ;;
	*) return "$RETURN_FAILURE" ;;
	esac
}

# @internal
# @description List the helper programs a scrot capability needs (none).
# @arg $1 string Capability.
# @exitcode 0 Always.
_shell::screen::backend::scrot::needs() {
	return "$RETURN_SUCCESS"
}

# @internal
# @description scrot selects by itself (`scrot -s`: drag a rectangle or click a window).
# @arg $1 string region or window.
# @exitcode 1 Always.
_shell::screen::backend::scrot::selects() {
	return "$RETURN_FAILURE"
}

# @internal
# @description Print the scrot argv for one capture kind.
# @arg $1 string Kind: full, region, region_select, window_select.
# @arg $2 string Output file (absolute).
# @arg $3 string Cursor: on or off.
# @arg $4 string Target 1: geometry x,y,w,h (region).
# @stdout The argv, one word per line.
# @exitcode 0 The argv was printed.
# @exitcode 4 The kind is not supported.
_shell::screen::backend::scrot::argv() {
	local kind="$1" out="$2" cursor="$3" a="${4-}"
	local -a opt=()
	[ "$cursor" = "on" ] && opt+=(-p)
	case "$kind" in
	full) ;;
	region) opt+=(-a "$a") ;;
	region_select | window_select) opt+=(-s) ;;
	*) return "$RETURN_NOT_SUPPORTED" ;;
	esac
	printf '%s\n' scrot ${opt[@]+"${opt[@]}"} "$out"
}

# --- import (ImageMagick) ----------------------------------------------------

# @internal
# @description Tell whether ImageMagick `import` supports a capability.
# @arg $1 string Capability.
# @exitcode 0 Supported.
# @exitcode 1 Not supported.
_shell::screen::backend::import::supports() {
	case "${1-}" in
	full | region_select | region | window_select | window) return "$RETURN_SUCCESS" ;;
	*) return "$RETURN_FAILURE" ;;
	esac
}

# @internal
# @description List the helper programs an import capability needs (none).
# @arg $1 string Capability.
# @exitcode 0 Always.
_shell::screen::backend::import::needs() {
	return "$RETURN_SUCCESS"
}

# @internal
# @description import selects by itself (click a window or drag a rectangle).
# @arg $1 string region or window.
# @exitcode 1 Always.
_shell::screen::backend::import::selects() {
	return "$RETURN_FAILURE"
}

# @internal
# @description Print the import argv for one capture kind. The output is written as `png:<path>`, so a path can
#   never be read as a coder prefix. import cannot draw the cursor.
# @arg $1 string Kind: full, region, region_select, window_select, window.
# @arg $2 string Output file (absolute).
# @arg $3 string Cursor (ignored).
# @arg $4 string Target 1: geometry x,y,w,h (region) / window id.
# @stdout The argv, one word per line.
# @exitcode 0 The argv was printed.
# @exitcode 4 The kind is not supported.
_shell::screen::backend::import::argv() {
	local kind="$1" out="$2" a="${4-}" g
	case "$kind" in
	full) printf '%s\n' import -window root "png:$out" ;;
	region)
		g="$(_shell::screen::geometry::maim "$a")" || return "$RETURN_INVALID"
		printf '%s\n' import -window root -crop "$g" +repage "png:$out"
		;;
	region_select | window_select) printf '%s\n' import "png:$out" ;;
	window) printf '%s\n' import -window "$a" "png:$out" ;;
	*) return "$RETURN_NOT_SUPPORTED" ;;
	esac
}
