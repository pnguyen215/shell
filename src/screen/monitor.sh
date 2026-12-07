#!/usr/bin/env bash
# @file screen/monitor.sh
# @brief List the monitors and resolve one by index or name.
# @description
#   A monitor record is one tab-separated line: `index  name  WxH  x,y  primary`, index counted from 1 with
#   the primary monitor first where the platform says which one it is. Sources: `system_profiler` (macOS),
#   `xrandr` (X11), `swaymsg`, `hyprctl` or `wlr-randr` (Wayland). macOS does not report the position, shown as `-`.

# @internal
# @description Print the monitor records of the current session.
# @arg $1 string Session: macos, x11 or wayland.
# @stdout Records, one per line.
# @exitcode 0 At least one monitor was found.
# @exitcode 3 No tool can list monitors here, or none was found.
# @example
#   _shell::screen::monitor::records x11
#
_shell::screen::monitor::records() {
	local session="$1" out=""
	case "$session" in
	macos)
		command -v system_profiler >/dev/null 2>&1 || return "$RETURN_NOT_FOUND"
		out="$(system_profiler SPDisplaysDataType 2>/dev/null | awk '
			function flush() { if (name != "") { line = sprintf("%s\t%s\t-\t%s", name, res, main); if (main == "yes") first = line; else rest = rest line "\n"; name = ""; res = ""; main = "no" } }
			/^      Displays:$/ { ind = 1; next }
			/^    [^ ]/ { flush(); ind = 0 }
			ind && /^        [^ ].*:$/ { flush(); name = $0; sub(/^ +/, "", name); sub(/:$/, "", name); main = "no"; next }
			ind && /Resolution:/ { r = $0; sub(/.*Resolution: */, "", r); split(r, p, " "); res = p[1] "x" p[3] }
			ind && /Main Display: Yes/ { main = "yes" }
			END { flush(); if (first != "") print first; printf "%s", rest }')"
		;;
	x11)
		command -v xrandr >/dev/null 2>&1 || return "$RETURN_NOT_FOUND"
		out="$(xrandr --query 2>/dev/null | awk '
			/ connected/ {
				geom = ""
				for (i = 3; i <= NF; i++) if ($i ~ /^[0-9]+x[0-9]+\+[0-9]+\+[0-9]+$/) geom = $i
				if (geom == "") next
				split(geom, a, /[x+]/)
				prim = ($3 == "primary") ? "yes" : "no"
				line = sprintf("%s\t%sx%s\t%s,%s\t%s", $1, a[1], a[2], a[3], a[4], prim)
				if (prim == "yes") first = line; else rest = rest line "\n"
			}
			END { if (first != "") print first; printf "%s", rest }')"
		;;
	wayland)
		if command -v swaymsg >/dev/null 2>&1; then
			out="$(swaymsg -t get_outputs 2>/dev/null | awk '
				function flush() { if (name != "") { printf "%s\t%s\t%s\t%s\n", name, res, pos, foc; name = "" } }
				/^Output / { flush(); name = $2; foc = ($0 ~ /\(focused\)/) ? "yes" : "no"; res = "-"; pos = "-" }
				/Current mode:/ { res = $3 }
				/Position:/ { pos = $2 }
				END { flush() }')"
		elif command -v hyprctl >/dev/null 2>&1; then
			out="$(hyprctl monitors 2>/dev/null | awk '
				function flush() { if (name != "") { printf "%s\t%s\t%s\t%s\n", name, res, pos, foc; name = "" } }
				/^Monitor / { flush(); name = $2; foc = "no"; res = "-"; pos = "-" }
				/^[[:space:]]+[0-9]+x[0-9]+@/ { split($1, m, "@"); res = m[1]; pos = $3; sub(/x/, ",", pos) }
				/focused: yes/ { foc = "yes" }
				END { flush() }')"
		elif command -v wlr-randr >/dev/null 2>&1; then
			out="$(wlr-randr 2>/dev/null | awk '
				function flush() { if (name != "") { printf "%s\t%s\t%s\tno\n", name, res, pos; name = "" } }
				/^[^ ]/ { flush(); name = $1; res = "-"; pos = "-" }
				/Position:/ { pos = $2 }
				/current/ { res = $1 }
				END { flush() }')"
		else
			return "$RETURN_NOT_FOUND"
		fi
		;;
	*) return "$RETURN_NOT_FOUND" ;;
	esac
	[ -n "$out" ] || return "$RETURN_NOT_FOUND"
	printf '%s\n' "$out" | awk -F'\t' '{ printf "%d\t%s\n", NR, $0 }'
}

# @internal
# @description Find one monitor record by 1-based index or by name.
# @arg $1 string Session.
# @arg $2 string Index or name.
# @stdout The record.
# @exitcode 0 Found.
# @exitcode 2 The index is out of range, or the name is unknown.
# @exitcode 3 Monitors cannot be listed here.
_shell::screen::monitor::resolve() {
	local session="$1" sel="$2" records count rec
	records="$(_shell::screen::monitor::records "$session")" || {
		shell::logger::error "Cannot list the monitors on $session (macOS: system_profiler, X11: xrandr, Wayland: swaymsg, hyprctl or wlr-randr). Run: shell::screen::doctor"
		return "$RETURN_NOT_FOUND"
	}
	count="$(printf '%s\n' "$records" | wc -l | tr -d ' ')"
	if _shell::screen::valid::uint "$sel"; then
		if [ "$sel" -lt 1 ] || [ "$sel" -gt "$count" ]; then
			shell::logger::error "Monitor index $sel is out of range (1 to $count)"
			return "$RETURN_INVALID"
		fi
		rec="$(printf '%s\n' "$records" | awk -F'\t' -v i="$sel" '$1 == i')"
	else
		rec="$(printf '%s\n' "$records" | awk -F'\t' -v n="$sel" '$2 == n')"
		if [ -z "$rec" ]; then
			shell::logger::error "No monitor named '$sel' (known: $(printf '%s\n' "$records" | cut -f2 | tr '\n' ' '))"
			return "$RETURN_INVALID"
		fi
	fi
	printf '%s\n' "$rec"
}

# @internal
# @description Convert a record's resolution and position into the geometry `x,y,w,h`.
# @arg $1 string A monitor record.
# @stdout x,y,w,h, or nothing when the position is unknown.
# @exitcode 0 Always.
_shell::screen::monitor::geometry() {
	printf '%s\n' "$1" | awk -F'\t' '{ split($4, p, ","); split($3, s, "x"); if (p[1] ~ /^[0-9]+$/ && p[2] ~ /^[0-9]+$/ && s[1] ~ /^[0-9]+$/ && s[2] ~ /^[0-9]+$/) printf "%s,%s,%s,%s\n", p[1], p[2], s[1], s[2] }'
}

# @description List the monitors: index, name, resolution, position and which one is primary.
# @option -h | --help Show help and return.
# @option --tsv Print the raw tab-separated records (no header).
# @stdout A table, or TSV with --tsv.
# @exitcode 0 Listed.
# @exitcode 3 No tool can list the monitors, or none was found.
# @exitcode 4 No display.
# @example
#   shell::screen::monitor::list
#
shell::screen::monitor::list() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "List the monitors"
		shell::logger::usage "shell::screen::monitor::list [--tsv]"
		shell::logger::option "--tsv" "Raw tab-separated records: index, name, WxH, x,y, primary"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::screen::monitor::list"
		return "$RETURN_SUCCESS"
	fi
	local tsv="false"
	[ "${1-}" = "--tsv" ] && tsv="true"
	local session records
	session="$(_shell::screen::session)"
	_shell::screen::require_display "$session" || return $?
	records="$(_shell::screen::monitor::records "$session")" || {
		shell::logger::error "Cannot list the monitors on $session. Run: shell::screen::doctor"
		return "$RETURN_NOT_FOUND"
	}
	if [ "$tsv" = "true" ]; then
		printf '%s\n' "$records"
		return "$RETURN_SUCCESS"
	fi
	printf '%-3s %-20s %-12s %-10s %s\n' "#" "NAME" "SIZE" "POSITION" "PRIMARY"
	printf '%s\n' "$records" | awk -F'\t' '{ printf "%-3s %-20s %-12s %-10s %s\n", $1, $2, $3, $4, $5 }'
}

# @internal
# @description Let the user pick a monitor with fzf; print its record.
# @arg $1 string Session.
# @stdout The chosen record.
# @exitcode 0 Chosen.
# @exitcode 9 Cancelled.
# @exitcode 3 Monitors cannot be listed.
_shell::screen::monitor::pick() {
	local session="$1" records choice idx
	records="$(_shell::screen::monitor::records "$session")" || {
		shell::logger::error "Cannot list the monitors on $session. Run: shell::screen::doctor"
		return "$RETURN_NOT_FOUND"
	}
	choice="$(printf '%s\n' "$records" | awk -F'\t' '{ printf "%s  %s  %s  %s%s\n", $1, $2, $3, $4, ($5 == "yes" ? "  (primary)" : "") }' |
		shell::fzf::select --prompt="Monitor: ")" || return "$RETURN_CANCELLED"
	idx="${choice%% *}"
	printf '%s\n' "$records" | awk -F'\t' -v i="$idx" '$1 == i'
}
