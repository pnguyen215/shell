#!/usr/bin/env bash
# @file screen/backend_wayland.sh
# @brief The Wayland capture backends: grim (with slurp), gnome-screenshot and spectacle.
# @description
#   grim captures a geometry or an output; slurp draws the selection. Selecting a window needs the
#   compositor's window list: swaymsg (sway) or hyprctl (Hyprland), plus jq and slurp. GNOME and KDE have
#   no such list, so gnome-screenshot and spectacle do their own selection (spectacle: the active window).
#   Geometries are in logical pixels, as slurp reports them; on a scaled output grim writes the physical size.

# --- grim --------------------------------------------------------------------

# @internal
# @description Tell whether grim supports a capability.
# @arg $1 string Capability.
# @exitcode 0 Supported.
# @exitcode 1 Not supported.
_shell::screen::backend::grim::supports() {
	case "${1-}" in
	full | region_select | region | window_select | monitor) return "$RETURN_SUCCESS" ;;
	*) return "$RETURN_FAILURE" ;;
	esac
}

# @internal
# @description Print the helper alternatives a grim capability needs, one requirement per line.
# @arg $1 string Capability.
# @stdout Requirements.
# @exitcode 0 Always.
_shell::screen::backend::grim::needs() {
	case "${1-}" in
	region_select) printf '%s\n' slurp ;;
	window_select) printf '%s\n' slurp jq 'swaymsg|hyprctl' ;;
	esac
}

# @internal
# @description grim selects through slurp.
# @arg $1 string region or window.
# @exitcode 0 Always.
_shell::screen::backend::grim::selects() {
	return "$RETURN_SUCCESS"
}

# @internal
# @description Print the grim argv for one capture kind.
# @arg $1 string Kind: full, region, monitor.
# @arg $2 string Output file (absolute).
# @arg $3 string Cursor: on or off.
# @arg $4 string Geometry x,y,w,h (region).
# @arg $5 string Output name (monitor).
# @stdout The argv, one word per line.
# @exitcode 0 The argv was printed.
# @exitcode 4 The kind is not supported.
_shell::screen::backend::grim::argv() {
	local kind="$1" out="$2" cursor="$3" a="${4-}" b="${5-}" g
	local -a opt=(-t png)
	[ "$cursor" = "on" ] && opt+=(-c)
	case "$kind" in
	full) ;;
	region)
		g="$(printf '%s\n' "$a" | awk -F, 'NF == 4 { printf "%s,%s %sx%s\n", $1, $2, $3, $4 }')"
		[ -n "$g" ] || return "$RETURN_INVALID"
		opt+=(-g "$g")
		;;
	monitor) opt+=(-o "$b") ;;
	*) return "$RETURN_NOT_SUPPORTED" ;;
	esac
	printf '%s\n' grim "${opt[@]}" "$out"
}

# @internal
# @description Show the selector command for dry-run output.
# @arg $1 string region or window.
# @stdout The command text.
# @exitcode 0 Always.
_shell::screen::backend::grim::select_show() {
	if [ "${1-}" = "region" ]; then
		printf '%s\n' "slurp -f %x,%y,%w,%h"
	else
		printf '%s\n' "<compositor window list> | jq ... | slurp -r -f %x,%y,%w,%h"
	fi
}

# @internal
# @description Run the interactive selector and print the chosen geometry x,y,w,h.
#   region: slurp. window: slurp restricted to the compositor's windows (sway or Hyprland, needs jq).
# @arg $1 string region or window.
# @arg $2 string Optional title text (window: match by title instead of asking).
# @arg $3 string Optional application text (window: match by app id / class).
# @stdout Geometry.
# @exitcode 0 Selected.
# @exitcode 9 The user cancelled.
# @exitcode 3 A needed program is missing, or no window matched.
_shell::screen::backend::grim::select() {
	local what="$1" title="${2-}" app="${3-}" out boxes
	if [ "$what" = "region" ]; then
		out="$(slurp -f '%x,%y,%w,%h' 2>/dev/null)" || return "$RETURN_CANCELLED"
		[ -n "$out" ] || return "$RETURN_CANCELLED"
		printf '%s\n' "$out"
		return "$RETURN_SUCCESS"
	fi
	boxes="$(_shell::screen::wayland::window_boxes "$title" "$app")" || return $?
	if [ -n "$title$app" ]; then
		out="$(printf '%s\n' "$boxes" | head -n 1 | awk '{ split($1, p, ","); split($2, s, "x"); printf "%s,%s,%s,%s\n", p[1], p[2], s[1], s[2] }')"
		if [ -z "$out" ]; then
			shell::logger::error "No window matches the given title or application"
			return "$RETURN_NOT_FOUND"
		fi
		printf '%s\n' "$out"
		return "$RETURN_SUCCESS"
	fi
	out="$(printf '%s\n' "$boxes" | slurp -r -f '%x,%y,%w,%h' 2>/dev/null)" || return "$RETURN_CANCELLED"
	[ -n "$out" ] || return "$RETURN_CANCELLED"
	printf '%s\n' "$out"
}

# @internal
# @description Print the visible windows as slurp boxes (`x,y WxH`), from sway or Hyprland.
#   The title and application texts are handed to jq with --arg and matched literally (`contains`).
# @arg $1 string Optional title text.
# @arg $2 string Optional application text.
# @stdout One box per line.
# @exitcode 0 Boxes were printed.
# @exitcode 3 Neither swaymsg nor hyprctl (with jq) is available.
_shell::screen::wayland::window_boxes() {
	local title="${1-}" app="${2-}"
	command -v jq >/dev/null 2>&1 || {
		shell::logger::error "Selecting a window on Wayland needs jq. Run: shell::screen::doctor"
		return "$RETURN_NOT_FOUND"
	}
	if command -v swaymsg >/dev/null 2>&1; then
		swaymsg -t get_tree 2>/dev/null | jq -r --arg t "$title" --arg a "$app" '
			.. | select(type == "object" and .pid? and .visible?)
			| select(($t == "") or ((.name // "") | contains($t)))
			| select(($a == "") or ((.app_id // .window_properties.class // "") | contains($a)))
			| "\(.rect.x),\(.rect.y) \(.rect.width)x\(.rect.height)"'
	elif command -v hyprctl >/dev/null 2>&1; then
		hyprctl clients -j 2>/dev/null | jq -r --arg t "$title" --arg a "$app" '
			.[] | select(.mapped)
			| select(($t == "") or ((.title // "") | contains($t)))
			| select(($a == "") or ((.class // "") | contains($a)))
			| "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"'
	else
		shell::logger::error "Selecting a window on Wayland needs sway (swaymsg) or Hyprland (hyprctl)."
		return "$RETURN_NOT_FOUND"
	fi
}

# --- gnome-screenshot --------------------------------------------------------

# @internal
# @description Tell whether gnome-screenshot supports a capability.
# @arg $1 string Capability.
# @exitcode 0 Supported.
# @exitcode 1 Not supported.
_shell::screen::backend::gnomeshot::supports() {
	case "${1-}" in
	full | region_select | window_select) return "$RETURN_SUCCESS" ;;
	*) return "$RETURN_FAILURE" ;;
	esac
}

# @internal
# @description List the helper programs a gnome-screenshot capability needs (none).
# @arg $1 string Capability.
# @exitcode 0 Always.
_shell::screen::backend::gnomeshot::needs() {
	return "$RETURN_SUCCESS"
}

# @internal
# @description gnome-screenshot selects by itself.
# @arg $1 string region or window.
# @exitcode 1 Always.
_shell::screen::backend::gnomeshot::selects() {
	return "$RETURN_FAILURE"
}

# @internal
# @description Print the gnome-screenshot argv for one capture kind.
# @arg $1 string Kind: full, region_select, window_select.
# @arg $2 string Output file (absolute).
# @arg $3 string Cursor: on or off.
# @stdout The argv, one word per line.
# @exitcode 0 The argv was printed.
# @exitcode 4 The kind is not supported.
_shell::screen::backend::gnomeshot::argv() {
	local kind="$1" out="$2" cursor="$3"
	local -a opt=()
	[ "$cursor" = "on" ] && opt+=(-p)
	case "$kind" in
	full) ;;
	region_select) opt+=(-a) ;;
	window_select) opt+=(-w) ;;
	*) return "$RETURN_NOT_SUPPORTED" ;;
	esac
	printf '%s\n' gnome-screenshot ${opt[@]+"${opt[@]}"} -f "$out"
}

# --- spectacle ---------------------------------------------------------------

# @internal
# @description Tell whether spectacle supports a capability.
# @arg $1 string Capability.
# @exitcode 0 Supported.
# @exitcode 1 Not supported.
_shell::screen::backend::spectacle::supports() {
	case "${1-}" in
	full | region_select | window_select) return "$RETURN_SUCCESS" ;;
	*) return "$RETURN_FAILURE" ;;
	esac
}

# @internal
# @description List the helper programs a spectacle capability needs (none).
# @arg $1 string Capability.
# @exitcode 0 Always.
_shell::screen::backend::spectacle::needs() {
	return "$RETURN_SUCCESS"
}

# @internal
# @description spectacle selects by itself.
# @arg $1 string region or window.
# @exitcode 1 Always.
_shell::screen::backend::spectacle::selects() {
	return "$RETURN_FAILURE"
}

# @internal
# @description Print the spectacle argv for one capture kind. The window kind captures the active window.
# @arg $1 string Kind: full, region_select, window_select.
# @arg $2 string Output file (absolute).
# @arg $3 string Cursor: on or off.
# @stdout The argv, one word per line.
# @exitcode 0 The argv was printed.
# @exitcode 4 The kind is not supported.
_shell::screen::backend::spectacle::argv() {
	local kind="$1" out="$2" cursor="$3"
	local -a opt=(-b -n)
	[ "$cursor" = "on" ] && opt+=(-p)
	case "$kind" in
	full) opt+=(-f) ;;
	region_select) opt+=(-r) ;;
	window_select) opt+=(-a) ;;
	*) return "$RETURN_NOT_SUPPORTED" ;;
	esac
	printf '%s\n' spectacle "${opt[@]}" -o "$out"
}
