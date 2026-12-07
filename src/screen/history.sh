#!/usr/bin/env bash
# @file screen/history.sh
# @brief Index of screenshots: add, list, show, open, copy, delete, prune, clear.
# @description
#   Every capture saved to a file is recorded in `~/.shell-config/screen/history.tsv` (when the `history` setting is on).
#   One record per line, nine tab-separated fields, no jq or database needed:
#
#       v1 <TAB> epoch <TAB> iso-time <TAB> mode <TAB> backend <TAB> format <TAB> WxH <TAB> bytes <TAB> absolute-path
#
#   The index is a list of POINTERS: it never holds image data. A record whose file was moved or deleted is shown as
#   `missing`; a line that is not a valid record is skipped (and counted by `prune --invalid`). All changes are written to a
#   temporary file and moved into place, under a lock directory (`history.lock.d`, created with `mkdir`, which is atomic);
#   a lock older than SHELL_SCREEN_LOCK_STALE seconds, or whose process is gone, is taken over.
#
#   Files are only ever deleted by `delete`, `prune` and `clear`, and only after a confirmation or `--yes`; `--keep-files`
#   removes index entries without touching any file. Recording a capture also trims the INDEX (never files) to
#   `history.keep` entries. Selectors accepted by the commands: `last`, a position as shown by `list` (1 = newest), or a path.

# @internal
# @description Seconds since a file or directory was last modified.
# @arg $1 string Path.
# @stdout Seconds, or nothing when unknown.
# @exitcode 0 Known.
# @exitcode 1 Unknown.
_shell::screen::history::age() {
	local m now
	m="$(shell::fs::stat epoch "$1" 2>/dev/null)" || return "$RETURN_FAILURE"
	case "$m" in '' | *[!0-9]*) return "$RETURN_FAILURE" ;; esac
	now="$(date +%s)"
	printf '%s\n' "$((now - m))"
}

# @internal
# @description Take the history lock (a directory made with `mkdir`). A lock that is older than SHELL_SCREEN_LOCK_STALE
#   seconds, or whose recorded process is gone, is taken over (renamed away first, so only one process can take it).
#   Waits up to about ten seconds.
# @exitcode 0 The lock is held.
# @exitcode 1 The lock could not be taken, or the directory is not writable.
_shell::screen::history::lock() {
	local lock="$SHELL_SCREEN_HISTORY_LOCK" tries=0 age pid
	(umask 077 && mkdir -p "${lock%/*}") 2>/dev/null || {
		shell::logger::error "Cannot create ${lock%/*}"
		return "$RETURN_FAILURE"
	}
	while ! (umask 077 && mkdir "$lock") 2>/dev/null; do
		age="$(_shell::screen::history::age "$lock")" || age=0
		pid="$(cat "$lock/pid" 2>/dev/null)"
		if [ "$age" -ge "$SHELL_SCREEN_LOCK_STALE" ] || {
			case "$pid" in '' | *[!0-9]*) false ;; *) ! kill -0 "$pid" 2>/dev/null ;; esac
		} then
			if mv "$lock" "$lock.stale.$$" 2>/dev/null; then
				rm -rf -- "$lock.stale.$$"
				shell::logger::debug "Took over a stale history lock"
			fi
			continue
		fi
		tries=$((tries + 1))
		if [ "$tries" -gt 100 ]; then
			shell::logger::error "The history is locked by another process ($lock). If no screen command is running, remove that directory."
			return "$RETURN_FAILURE"
		fi
		sleep 0.1
	done
	printf '%s\n' "$$" >"$lock/pid" 2>/dev/null
	return "$RETURN_SUCCESS"
}

# @internal
# @description Run a function while holding the history lock, in a subshell whose traps release it on every exit
#   (also Ctrl+C and termination).
# @arg $1 string The function.
# @arg $@ string Its arguments.
# @exitcode 0 The function's own status.
# @exitcode 1 The lock could not be taken.
_shell::screen::history::locked() {
	local lock="$SHELL_SCREEN_HISTORY_LOCK"
	(
		_shell::screen::history::lock || exit "$RETURN_FAILURE"
		trap 'rm -rf -- "$lock"' EXIT
		trap 'exit 130' INT
		trap 'exit 143' TERM HUP
		"$@"
	)
}

# @internal
# @description Print the valid records, each prefixed with its line number and a tab, oldest first. A record is valid when
#   it has nine fields, starts with `v1`, has a numeric time and an absolute path.
# @stdout `line<TAB>record` lines.
# @exitcode 0 Always (a missing file gives no output).
_shell::screen::history::numbered() {
	[ -f "$SHELL_SCREEN_HISTORY_FILE" ] || return "$RETURN_SUCCESS"
	awk -F'\t' 'NF == 9 && $1 == "v1" && $2 ~ /^[0-9]+$/ && $9 ~ /^\// { print NR "\t" $0 }' "$SHELL_SCREEN_HISTORY_FILE"
}

# @internal
# @description Print the lines of the history that are not valid records.
# @stdout The raw lines.
# @exitcode 0 Always.
_shell::screen::history::invalid_lines() {
	[ -f "$SHELL_SCREEN_HISTORY_FILE" ] || return "$RETURN_SUCCESS"
	awk -F'\t' '!(NF == 9 && $1 == "v1" && $2 ~ /^[0-9]+$/ && $9 ~ /^\//) && $0 != ""' "$SHELL_SCREEN_HISTORY_FILE"
}

# @internal
# @description Print the valid records newest first, as `position<TAB>record` (position 1 = newest). The line number is
#   not included; records are matched by their text, so concurrent changes never shift a selection.
# @stdout `position<TAB>record` lines.
# @exitcode 0 Always.
_shell::screen::history::newest_first() {
	_shell::screen::history::numbered | cut -f2- | awk '{ a[NR] = $0 } END { for (i = NR; i >= 1; i--) print NR - i + 1 "\t" a[i] }'
}

# @internal
# @description Resolve a selector to one record: `last`, a position (1 = newest) or a path.
# @arg $1 string The selector.
# @stdout The record (nine fields).
# @exitcode 0 Found.
# @exitcode 2 No selector.
# @exitcode 3 Nothing matches.
_shell::screen::history::resolve() {
	local sel="${1-}" rec abs
	if [ -z "$sel" ]; then
		shell::logger::error "Say which screenshot: last, a position from 'list', or a path"
		return "$RETURN_INVALID"
	fi
	[ "$sel" = "last" ] && sel=1
	case "$sel" in
	*[!0-9]*)
		case "$sel" in
		/*) abs="$sel" ;;
		*) abs="$PWD/${sel#./}" ;;
		esac
		rec="$(_shell::screen::history::newest_first | cut -f2- | awk -F'\t' -v p="$abs" '$9 == p { r = $0 } END { if (r != "") print r }')"
		;;
	*)
		rec="$(_shell::screen::history::newest_first | awk -F'\t' -v n="$sel" '$1 == n { sub(/^[0-9]+\t/, ""); print }')"
		;;
	esac
	if [ -z "$rec" ]; then
		shell::logger::error "No such screenshot in the history: $1"
		return "$RETURN_NOT_FOUND"
	fi
	printf '%s\n' "$rec"
}

# @internal
# @description Remove from the history every line that equals one of the lines in a file (atomic rewrite). Call with the
#   lock held. Matching by text means a concurrent change never removes the wrong record.
# @arg $1 string A file with the exact lines to remove.
# @exitcode 0 Rewritten (or nothing to do).
# @exitcode 1 The rewrite failed.
_shell::screen::history::drop_lines() {
	local drops="$1" tmp="$SHELL_SCREEN_HISTORY_FILE.tmp.$$"
	[ -s "$drops" ] && [ -f "$SHELL_SCREEN_HISTORY_FILE" ] || return "$RETURN_SUCCESS"
	if (umask 077 && awk 'NR == FNR { d[$0] = 1; next } !($0 in d)' "$drops" "$SHELL_SCREEN_HISTORY_FILE" >"$tmp") 2>/dev/null &&
		mv -f "$tmp" "$SHELL_SCREEN_HISTORY_FILE" 2>/dev/null; then
		return "$RETURN_SUCCESS"
	fi
	rm -f -- "$tmp"
	shell::logger::error "Could not rewrite the history ($SHELL_SCREEN_HISTORY_FILE)"
	return "$RETURN_FAILURE"
}

# @internal
# @description Append one record and trim the index to `history.keep` entries. Call with the lock held.
# @arg $1 string The record line.
# @exitcode 0 Added.
# @exitcode 1 The file could not be written.
_shell::screen::history::append_locked() {
	local line="$1" keep n drops
	if ! (umask 077 && printf '%s\n' "$line" >>"$SHELL_SCREEN_HISTORY_FILE") 2>/dev/null; then
		shell::logger::error "Could not write the history ($SHELL_SCREEN_HISTORY_FILE)"
		return "$RETURN_FAILURE"
	fi
	keep="$(_shell::screen::config::get history.keep)"
	if [ "${keep:-0}" -gt 0 ]; then
		n="$(_shell::screen::history::numbered | wc -l | tr -d ' ')"
		if [ "$n" -gt "$keep" ]; then
			drops="$(mktemp "${SHELL_SCREEN_HISTORY_FILE}.drop.XXXXXX")" || return "$RETURN_SUCCESS"
			_shell::screen::history::numbered | cut -f2- | head -n "$((n - keep))" >"$drops"
			_shell::screen::history::drop_lines "$drops"
			rm -f -- "$drops"
		fi
	fi
	return "$RETURN_SUCCESS"
}

# @internal
# @description Record a saved screenshot in the history. Does nothing when the `history` setting is off. A failure here
#   never fails the capture: it is reported as a warning by the caller.
# @arg $1 string Absolute path of the image.
# @arg $2 string Mode (full, region, window, monitor).
# @arg $3 string Backend tool.
# @arg $4 string Format (png, jpg, webp).
# @exitcode 0 Recorded, or history is off.
# @exitcode 1 The history could not be written.
# @example
#   _shell::screen::history::add "$fp" full maim png
#
_shell::screen::history::add() {
	local fp="${1-}" mode="${2-}" backend="${3-}" fmt="${4-}" dims bytes epoch iso line
	[ "$(_shell::screen::config::get history)" = "on" ] || return "$RETURN_SUCCESS"
	case "$fp" in /*) ;; *) return "$RETURN_INVALID" ;; esac
	_shell::screen::valid::path "$fp" >/dev/null 2>&1 || return "$RETURN_INVALID"
	mode="$(printf '%s' "$mode" | tr -c 'a-z0-9_-' '_')"
	backend="$(printf '%s' "$backend" | tr -c 'a-z0-9_-' '_')"
	fmt="$(printf '%s' "$fmt" | tr -c 'a-z0-9' '_')"
	dims="$(_shell::screen::image::dims "$fp" 2>/dev/null)"
	[ -n "$dims" ] || dims="?"
	bytes="$(_shell::screen::bytes "$fp")"
	epoch="$(date +%s)"
	iso="$(date '+%Y-%m-%dT%H:%M:%S%z')"
	line="$(printf 'v1\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s' "$epoch" "$iso" "$mode" "$backend" "$fmt" "$dims" "${bytes:-0}" "$fp")"
	_shell::screen::history::locked _shell::screen::history::append_locked "$line"
}

# @internal
# @description Ask for confirmation before files are deleted. `--yes` (flag value "true") answers for you; without a
#   terminal there is nobody to ask, so the answer is no.
# @arg $1 string "true" when --yes was given.
# @arg $2 string The question.
# @exitcode 0 Confirmed.
# @exitcode 1 Declined, or no terminal to ask on.
_shell::screen::history::confirm() {
	[ "$1" = "true" ] && return "$RETURN_SUCCESS"
	if [ ! -t 0 ]; then
		shell::logger::error "Not deleting files without a confirmation: add --yes, or --keep-files to only change the index"
		return "$RETURN_FAILURE"
	fi
	shell::ask::accept "$2"
}

# @internal
# @description Print one record as a table row: position, time, mode, size in pixels, file size, state, path.
# @arg $1 string Position.
# @arg $2 string The record.
# @stdout The row.
# @exitcode 0 Always.
_shell::screen::history::row() {
	local pos="$1" rec="$2" iso mode dims bytes fp state f
	local tab=$'\t'
	IFS="$tab" read -r f f iso mode f f dims bytes fp <<EOF_R
$rec
EOF_R
	state="ok"
	[ -f "$fp" ] || state="MISSING"
	printf '%-4s %-19s %-8s %-10s %-9s %-7s %s\n' "$pos" "$(printf '%s' "$iso" | cut -c1-19 | tr 'T' ' ')" "$mode" "$dims" "$(_shell::screen::human "${bytes:-0}")" "$state" "$fp"
}

# @description List the recorded screenshots, newest first (position 1 is the newest). Files that no longer exist are
#   marked `MISSING`; lines that are not valid records are skipped and counted.
# @option -h | --help Show help and return.
# @option -n | --limit <n> Show at most n entries (default 20).
# @option -a | --all Show every entry.
# @option --tsv Machine-readable: `position<TAB>` then the nine record fields, then `ok` or `missing`.
# @stdout The table.
# @exitcode 0 Listed (also when the history is empty).
# @exitcode 2 Invalid option.
# @example
#   shell::screen::history::list -n 5
#
shell::screen::history::list() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "List recorded screenshots, newest first"
		shell::logger::usage "shell::screen::history::list [-n <count> | --all] [--tsv]"
		shell::logger::option "-n, --limit <count>" "Show at most this many (default 20)"
		shell::logger::option "-a, --all" "Show every entry"
		shell::logger::option "--tsv" "Machine-readable output"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::screen::history::list -n 5"
		return "$RETURN_SUCCESS"
	fi
	local limit=20 tsv="false" total shown pos rec fp bad
	while [ "$#" -gt 0 ]; do
		case "$1" in
		-n | --limit)
			if [ "$#" -lt 2 ] || ! _shell::screen::valid::uint "$2" || [ "$2" -lt 1 ]; then
				shell::logger::error "Option $1 needs a number of 1 or more"
				return "$RETURN_INVALID"
			fi
			limit="$2"
			shift
			;;
		-a | --all) limit=0 ;;
		--tsv) tsv="true" ;;
		*)
			shell::logger::error "Unknown option or argument: $1"
			return "$RETURN_INVALID"
			;;
		esac
		shift
	done
	total="$(_shell::screen::history::numbered | wc -l | tr -d ' ')"
	bad="$(_shell::screen::history::invalid_lines | wc -l | tr -d ' ')"
	if [ "$total" -eq 0 ] && [ "$tsv" != "true" ]; then
		_shell::screen::say "The history is empty"
	fi
	shown=0
	while IFS=$'\t' read -r pos rec; do
		[ -n "$pos" ] || continue
		[ "$limit" -eq 0 ] || [ "$shown" -lt "$limit" ] || break
		shown=$((shown + 1))
		if [ "$tsv" = "true" ]; then
			fp="$(printf '%s' "$rec" | cut -f9)"
			if [ -f "$fp" ]; then
				printf '%s\t%s\tok\n' "$pos" "$rec"
			else
				printf '%s\t%s\tmissing\n' "$pos" "$rec"
			fi
		else
			[ "$shown" -eq 1 ] && printf '%-4s %-19s %-8s %-10s %-9s %-7s %s\n' "#" "TIME" "MODE" "SIZE" "FILE" "STATE" "PATH"
			_shell::screen::history::row "$pos" "$rec"
		fi
	done < <(_shell::screen::history::newest_first)
	if [ "$tsv" != "true" ]; then
		[ "$total" -le "$shown" ] || _shell::screen::say "Showing $shown of $total (use --all or -n)"
		[ "$bad" -eq 0 ] || _shell::screen::say "$bad unreadable line(s) in the history are ignored (remove them with: shell::screen::history::prune --invalid)"
	fi
	return "$RETURN_SUCCESS"
}

# @description Show the details of one recorded screenshot.
# @option -h | --help Show help and return.
# @arg $1 string `last`, a position from `list`, or a path.
# @stdout The details, one `key: value` per line.
# @exitcode 0 Shown.
# @exitcode 2 No selector.
# @exitcode 3 Not in the history.
# @example
#   shell::screen::history::show last
#
shell::screen::history::show() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Show the details of one recorded screenshot"
		shell::logger::usage "shell::screen::history::show <last | position | path>"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::screen::history::show last"
		return "$RETURN_SUCCESS"
	fi
	local rec f iso mode backend fmt dims bytes fp
	local tab=$'\t'
	rec="$(_shell::screen::history::resolve "${1-}")" || return $?
	IFS="$tab" read -r f f iso mode backend fmt dims bytes fp <<EOF_S
$rec
EOF_S
	printf 'path: %s\n' "$fp"
	printf 'taken: %s\n' "$iso"
	printf 'mode: %s\n' "$mode"
	printf 'backend: %s\n' "$backend"
	printf 'format: %s\n' "$fmt"
	printf 'size: %s\n' "$dims"
	printf 'bytes: %s (recorded)\n' "$bytes"
	if [ -f "$fp" ]; then
		printf 'file: present, %s bytes now\n' "$(_shell::screen::bytes "$fp")"
	else
		printf 'file: MISSING\n'
	fi
}

# @description Open a recorded screenshot in the system viewer (Preview or Quick Look on macOS, xdg-open on Linux).
# @option -h | --help Show help and return.
# @option -n | --dry-run Print the command instead of running it.
# @arg $1 string `last`, a position from `list`, or a path.
# @exitcode 0 Opened.
# @exitcode 3 Not in the history, the file is missing, or no viewer exists.
# @example
#   shell::screen::history::open last
#
shell::screen::history::open() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Open a recorded screenshot in the system viewer"
		shell::logger::usage "shell::screen::history::open [-n] <last | position | path>"
		shell::logger::option "-n, --dry-run" "Print the command instead of running it"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::screen::history::open last"
		return "$RETURN_SUCCESS"
	fi
	local dry="false" sel=""
	while [ "$#" -gt 0 ]; do
		case "$1" in
		-n | --dry-run) dry="true" ;;
		*) sel="$1" ;;
		esac
		shift
	done
	local rec fp
	rec="$(_shell::screen::history::resolve "$sel")" || return $?
	fp="$(printf '%s' "$rec" | cut -f9)"
	_shell::screen::open_file "$fp" "$dry"
}

# @internal
# @description Open a file in the system viewer.
# @arg $1 string The file.
# @arg $2 string "true" in dry-run mode.
# @exitcode 0 Opened (or printed).
# @exitcode 3 The file is missing or no viewer exists.
_shell::screen::open_file() {
	local fp="$1" dry="${2-false}" viewer
	if [ ! -f "$fp" ]; then
		shell::logger::error "The file is missing: $fp"
		return "$RETURN_NOT_FOUND"
	fi
	if [ "$(_shell::screen::session)" = "macos" ] && command -v open >/dev/null 2>&1; then
		viewer="open"
	elif command -v xdg-open >/dev/null 2>&1; then
		viewer="xdg-open"
	else
		shell::logger::error "No viewer found (open or xdg-open). The file is: $fp"
		return "$RETURN_NOT_FOUND"
	fi
	if [ "$dry" = "true" ]; then
		shell::logger::command_clip "$(_shell::screen::quote "$viewer" -- "$fp")"
		return "$RETURN_SUCCESS"
	fi
	if [ "$viewer" = "open" ]; then
		open -- "$fp" >/dev/null 2>&1
	else
		xdg-open "$fp" >/dev/null 2>&1
	fi
}

# @description Copy a recorded screenshot to the clipboard: the image, or with `--path` its path as text.
# @option -h | --help Show help and return.
# @option --path Copy the path instead of the image.
# @option -n | --dry-run Print the command instead of running it (image only).
# @arg $1 string `last`, a position from `list`, or a path.
# @exitcode 0 Copied.
# @exitcode 3 Not in the history, the file is missing, or no clipboard program exists.
# @example
#   shell::screen::history::copy last
#   shell::screen::history::copy --path 2
#
shell::screen::history::copy() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Copy a recorded screenshot (or its path) to the clipboard"
		shell::logger::usage "shell::screen::history::copy [--path] [-n] <last | position | path>"
		shell::logger::option "--path" "Copy the path as text"
		shell::logger::option "-n, --dry-run" "Print the command instead of running it"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::screen::history::copy last"
		return "$RETURN_SUCCESS"
	fi
	local as_path="false" dry="false" sel=""
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--path) as_path="true" ;;
		-n | --dry-run) dry="true" ;;
		*) sel="$1" ;;
		esac
		shift
	done
	local rec fp
	rec="$(_shell::screen::history::resolve "$sel")" || return $?
	fp="$(printf '%s' "$rec" | cut -f9)"
	if [ ! -f "$fp" ]; then
		shell::logger::error "The file is missing: $fp"
		return "$RETURN_NOT_FOUND"
	fi
	if [ "$as_path" = "true" ]; then
		shell::clipboard::copy -q "$fp" >/dev/null 2>&1 || {
			shell::logger::error "Could not copy the path to the clipboard"
			return "$RETURN_FAILURE"
		}
		_shell::screen::ok "Copied the path"
		return "$RETURN_SUCCESS"
	fi
	if [ "$dry" = "true" ]; then
		shell::screen::clipboard::copy -n "$fp"
	else
		shell::screen::clipboard::copy "$fp"
	fi
}

# @description Remove screenshots from the history, and optionally their files. The index entry is removed first;
#   the image file is deleted only after you confirm, or with `--yes`. `--keep-files` removes the entry and leaves the file.
# @option -h | --help Show help and return.
# @option --keep-files Only remove the index entries.
# @option -y | --yes Delete the files without asking.
# @option -n | --dry-run Say what would be removed, change nothing.
# @arg $@ string One or more of: `last`, a position from `list`, a path.
# @exitcode 0 Done (or nothing to do).
# @exitcode 1 Files were not deleted (declined or no terminal); the index is unchanged.
# @exitcode 3 A selector matched nothing.
# @example
#   shell::screen::history::delete --keep-files 3
#   shell::screen::history::delete -y last
#
shell::screen::history::delete() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Remove screenshots from the history (and their files, after confirmation)"
		shell::logger::usage "shell::screen::history::delete [--keep-files] [-y] [-n] <last | position | path> ..."
		shell::logger::option "--keep-files" "Only remove the index entries; no file is touched"
		shell::logger::option "-y, --yes" "Delete the files without asking"
		shell::logger::option "-n, --dry-run" "Say what would happen, change nothing"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::screen::history::delete --keep-files 3"
		return "$RETURN_SUCCESS"
	fi
	local keep="false" yes="false" dry="false" rec fp rc=0
	local -a sels=()
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--keep-files) keep="true" ;;
		-y | --yes) yes="true" ;;
		-n | --dry-run) dry="true" ;;
		-*)
			shell::logger::error "Unknown option: $1"
			return "$RETURN_INVALID"
			;;
		*) sels+=("$1") ;;
		esac
		shift
	done
	if [ "${#sels[@]}" -eq 0 ]; then
		shell::logger::error "Say which screenshot: last, a position from 'list', or a path"
		return "$RETURN_INVALID"
	fi
	local work drops files s nfiles=0 removed
	work="$(umask 077 && mktemp -d "$(shell::os::temp_dir)/shell-screen.XXXXXX")" || return "$RETURN_FAILURE"
	drops="$work/drops"
	files="$work/files"
	: >"$drops"
	: >"$files"
	for s in "${sels[@]}"; do
		rec="$(_shell::screen::history::resolve "$s")" || {
			rc=$?
			continue
		}
		fp="$(printf '%s' "$rec" | cut -f9)"
		printf '%s\n' "$rec" >>"$drops"
		if [ "$keep" != "true" ] && [ -f "$fp" ]; then
			printf '%s\n' "$fp" >>"$files"
			nfiles=$((nfiles + 1))
		fi
	done
	if [ ! -s "$drops" ]; then
		rm -rf -- "$work"
		return "$rc"
	fi
	if [ "$dry" = "true" ]; then
		_shell::screen::say "Would remove $(wc -l <"$drops" | tr -d ' ') entr(ies) from the history"
		[ "$nfiles" -eq 0 ] || _shell::screen::say "Would delete $nfiles file(s):"
		[ "$nfiles" -eq 0 ] || sed 's/^/  /' "$files" >&2
		rm -rf -- "$work"
		return "$RETURN_SUCCESS"
	fi
	if [ "$nfiles" -gt 0 ]; then
		_shell::screen::say "These files would be deleted:"
		sed 's/^/  /' "$files" >&2
		if ! _shell::screen::history::confirm "$yes" "Delete $nfiles file(s)?"; then
			_shell::screen::say "Nothing was changed"
			rm -rf -- "$work"
			return "$RETURN_FAILURE"
		fi
	fi
	removed="$(wc -l <"$drops" | tr -d ' ')"
	_shell::screen::history::locked _shell::screen::history::drop_lines "$drops" || {
		rm -rf -- "$work"
		return "$RETURN_FAILURE"
	}
	while IFS= read -r fp; do
		[ -n "$fp" ] || continue
		rm -f -- "$fp" 2>/dev/null || shell::logger::warn "Could not delete $fp" >&2
	done <"$files"
	rm -rf -- "$work"
	_shell::screen::ok "Removed $removed entr(ies) from the history"
	return "$rc"
}

# @description Browse the screenshot history with fzf, with an image preview pane (chafa or viu when installed, else the
#   file's name and size). Keys: Enter shows the image in the terminal, Ctrl-O opens it in the system viewer, Ctrl-Y copies
#   the image to the clipboard, Ctrl-P copies its path, Ctrl-D removes the entry (the file is kept), Esc leaves.
#   After an action the list is shown again.
# @option -h | --help Show help and return.
# @exitcode 0 Left (including Esc).
# @exitcode 3 fzf is not installed.
# @example
#   shell::screen::history::browse
#
shell::screen::history::browse() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Browse the screenshot history with an image preview"
		shell::logger::usage "shell::screen::history::browse"
		shell::logger::option "Enter" "Show the image in the terminal"
		shell::logger::option "Ctrl-O / Ctrl-Y / Ctrl-P" "Open in the viewer / copy the image / copy the path"
		shell::logger::option "Ctrl-D" "Remove the entry from the history (the file is kept)"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::screen::history::browse"
		return "$RETURN_SUCCESS"
	fi
	local script rows out key line fp pos rc
	script="$(_shell::data::resolve "$SHELL_SCREEN_PREVIEW_SH")"
	while true; do
		rows="$(_shell::screen::history::newest_first | while IFS=$'\t' read -r pos line; do
			fp="$(printf '%s' "$line" | cut -f9)"
			printf '%s\t%s\t%s\n' "$pos" "$fp" "$(_shell::screen::history::row "$pos" "$line")"
		done)"
		if [ -z "$rows" ]; then
			_shell::screen::say "The history is empty"
			return "$RETURN_SUCCESS"
		fi
		out="$(printf '%s\n' "$rows" | shell::fzf::select --delimiter=$'\t' --with-nth=3 --no-sort \
			--prompt="Screenshots: " --header="enter view | ctrl-o open | ctrl-y copy image | ctrl-p copy path | ctrl-d forget" \
			--expect=ctrl-o,ctrl-y,ctrl-p,ctrl-d \
			--preview="sh '$script' --fzf {2}" --preview-window=right:55%)"
		rc=$?
		[ "$rc" -eq 0 ] || return "$RETURN_SUCCESS"
		key="$(printf '%s\n' "$out" | sed -n '1p')"
		line="$(printf '%s\n' "$out" | sed -n '2p')"
		[ -n "$line" ] || return "$RETURN_SUCCESS"
		pos="$(printf '%s' "$line" | cut -f1)"
		case "$key" in
		ctrl-o) shell::screen::history::open "$pos" ;;
		ctrl-y) shell::screen::history::copy "$pos" ;;
		ctrl-p) shell::screen::history::copy --path "$pos" ;;
		ctrl-d) shell::screen::history::delete --keep-files "$pos" ;;
		*) sh "$script" "$(printf '%s' "$line" | cut -f2)" ;;
		esac
	done
}
