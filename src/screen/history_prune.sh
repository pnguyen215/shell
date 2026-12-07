#!/usr/bin/env bash
# @file screen/history_prune.sh
# @brief Retention for the screenshot history: prune and clear.
# @description
#   `prune` removes old entries by count (`--keep`), age (`--days`) or total size of the files (`--max-mb`), and cleans up
#   (`--missing`, `--invalid`). With none of those options it applies the configured retention (`history.keep`,
#   `history.days`, `history.max_mb`; 0 = no limit). Files are deleted only after a confirmation or `--yes`;
#   `--keep-files` touches the index only. `--dry-run` shows the plan and changes nothing.

# @internal
# @description Work out which records a prune would remove. Prints one record per line (oldest first) to stdout.
#   Reads the caller's variables: keep, days, max_mb, missing.
# @stdout Records to remove.
# @exitcode 0 Always.
_shell::screen::history::prune_plan() {
	local all now cutoff n total=0 sz fp rec i chosen="" nl=$'\n'
	all="$(_shell::screen::history::numbered | cut -f2-)"
	[ -n "$all" ] || return "$RETURN_SUCCESS"
	n="$(printf '%s\n' "$all" | wc -l | tr -d ' ')"
	now="$(date +%s)"
	cutoff=0
	[ "${days:-0}" -gt 0 ] && cutoff=$((now - days * 86400))
	# Pass 1: oldest first; count, age and missing rules.
	i=0
	while IFS= read -r rec; do
		[ -n "$rec" ] || continue
		i=$((i + 1))
		fp="$(printf '%s' "$rec" | cut -f9)"
		if { [ "${keep:-0}" -gt 0 ] && [ "$((n - i))" -ge "$keep" ]; } ||
			{ [ "$cutoff" -gt 0 ] && [ "$(printf '%s' "$rec" | cut -f2)" -lt "$cutoff" ]; } ||
			{ [ "$missing" = "true" ] && [ ! -f "$fp" ]; }; then
			chosen="$chosen$rec$nl"
			printf '%s\n' "$rec"
		fi
	done < <(printf '%s\n' "$all")
	# Pass 2: total size of the files that remain, newest kept first (only for records not already chosen above).
	if [ "${max_mb:-0}" -gt 0 ]; then
		total=0
		while IFS= read -r rec; do
			[ -n "$rec" ] || continue
			case "$nl$chosen" in *"$nl$rec$nl"*) continue ;; esac
			fp="$(printf '%s' "$rec" | cut -f9)"
			[ -f "$fp" ] || continue
			sz="$(_shell::screen::bytes "$fp")"
			total=$((total + ${sz:-0}))
			if [ "$total" -gt "$((max_mb * 1048576))" ]; then
				# Over the budget: this (older) record goes, unless pass 1 already listed it.
				printf '%s\n' "$rec"
			fi
		done < <(printf '%s\n' "$all" | awk '{ a[NR] = $0 } END { for (i = NR; i >= 1; i--) print a[i] }')
	fi
}

# @description Remove old entries from the screenshot history. Choose what to remove with `--keep`, `--days`, `--max-mb`,
#   `--missing` and `--invalid`; with none of them the configured retention applies (`history.keep`, `history.days`,
#   `history.max_mb`). The files of removed entries are deleted only after you confirm or pass `--yes`; with `--keep-files`
#   only the index changes. Nothing is changed with `--dry-run`.
# @option -h | --help Show help and return.
# @option --keep <n> Keep only the newest n entries.
# @option --days <n> Remove entries older than n days.
# @option --max-mb <n> Keep the newest files while their total size stays within n megabytes.
# @option --missing Remove entries whose file no longer exists (index only).
# @option --invalid Remove lines of the index that are not valid records (index only).
# @option --keep-files Only change the index; never delete a file.
# @option -y | --yes Delete the files without asking.
# @option -n | --dry-run Show the plan and change nothing.
# @exitcode 0 Done, or nothing to prune.
# @exitcode 1 Files were not deleted (declined, or no terminal to ask on); nothing was changed.
# @exitcode 2 Invalid option.
# @example
#   shell::screen::history::prune --days 30 -n
#   shell::screen::history::prune --missing --invalid
#   shell::screen::history::prune --keep 50 --keep-files
#
shell::screen::history::prune() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Remove old entries from the screenshot history (files only after confirmation)"
		shell::logger::usage "shell::screen::history::prune [--keep n] [--days n] [--max-mb n] [--missing] [--invalid] [--keep-files] [-y] [-n]"
		shell::logger::option "--keep <n>" "Keep only the newest n entries"
		shell::logger::option "--days <n>" "Remove entries older than n days"
		shell::logger::option "--max-mb <n>" "Keep the newest files within n megabytes in total"
		shell::logger::option "--missing" "Remove entries whose file is gone"
		shell::logger::option "--invalid" "Remove unreadable lines from the index"
		shell::logger::option "--keep-files" "Only change the index; delete no file"
		shell::logger::option "-y, --yes" "Delete the files without asking"
		shell::logger::option "-n, --dry-run" "Show the plan, change nothing"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::note "With none of --keep/--days/--max-mb, the settings history.keep, history.days and history.max_mb apply."
		shell::logger::example "shell::screen::history::prune --days 30 -n"
		return "$RETURN_SUCCESS"
	fi
	local keep="" days="" max_mb="" missing="false" invalid="false" keepfiles="false" yes="false" dry="false"
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--keep | --days | --max-mb)
			if [ "$#" -lt 2 ] || ! _shell::screen::valid::uint "$2" || [ "${#2}" -gt 7 ]; then
				shell::logger::error "Option $1 needs a whole number"
				return "$RETURN_INVALID"
			fi
			case "$1" in
			--keep) keep="$2" ;;
			--days) days="$2" ;;
			*) max_mb="$2" ;;
			esac
			shift
			;;
		--missing) missing="true" ;;
		--invalid | --repair) invalid="true" ;;
		--keep-files) keepfiles="true" ;;
		-y | --yes) yes="true" ;;
		-n | --dry-run) dry="true" ;;
		*)
			shell::logger::error "Unknown option or argument: $1"
			return "$RETURN_INVALID"
			;;
		esac
		shift
	done
	if [ -z "$keep$days$max_mb" ] && [ "$missing" != "true" ] && [ "$invalid" != "true" ]; then
		keep="$(_shell::screen::config::get history.keep)"
		days="$(_shell::screen::config::get history.days)"
		max_mb="$(_shell::screen::config::get history.max_mb)"
	fi
	local work plan drops files rec fp nfiles=0 nentries nbad=0
	work="$(umask 077 && mktemp -d "$(shell::os::temp_dir)/shell-screen.XXXXXX")" || return "$RETURN_FAILURE"
	plan="$work/plan"
	drops="$work/drops"
	files="$work/files"
	_shell::screen::history::prune_plan | awk '!seen[$0]++' >"$plan"
	cp -- "$plan" "$drops"
	: >"$files"
	while IFS= read -r rec; do
		[ -n "$rec" ] || continue
		fp="$(printf '%s' "$rec" | cut -f9)"
		if [ "$keepfiles" != "true" ] && [ -f "$fp" ]; then
			printf '%s\n' "$fp" >>"$files"
			nfiles=$((nfiles + 1))
		fi
	done <"$plan"
	if [ "$invalid" = "true" ]; then
		_shell::screen::history::invalid_lines >>"$drops"
		nbad="$(_shell::screen::history::invalid_lines | wc -l | tr -d ' ')"
	fi
	nentries="$(wc -l <"$plan" | tr -d ' ')"
	if [ ! -s "$drops" ]; then
		_shell::screen::say "Nothing to prune"
		rm -rf -- "$work"
		return "$RETURN_SUCCESS"
	fi
	_shell::screen::say "Entries to remove: $nentries${nbad:+, unreadable lines: $nbad}; files that would be deleted: $nfiles"
	if [ "$nfiles" -gt 0 ]; then
		sed 's/^/  /' "$files" >&2
	fi
	if [ "$dry" = "true" ]; then
		_shell::screen::say "Dry run: nothing was changed"
		rm -rf -- "$work"
		return "$RETURN_SUCCESS"
	fi
	if [ "$nfiles" -gt 0 ] && ! _shell::screen::history::confirm "$yes" "Delete $nfiles file(s)?"; then
		_shell::screen::say "Nothing was changed"
		rm -rf -- "$work"
		return "$RETURN_FAILURE"
	fi
	_shell::screen::history::locked _shell::screen::history::drop_lines "$drops" || {
		rm -rf -- "$work"
		return "$RETURN_FAILURE"
	}
	while IFS= read -r fp; do
		[ -n "$fp" ] || continue
		rm -f -- "$fp" 2>/dev/null || shell::logger::warn "Could not delete $fp" >&2
	done <"$files"
	rm -rf -- "$work"
	_shell::screen::ok "Pruned $nentries entr(ies)${nbad:+ and $nbad unreadable line(s)}; deleted $nfiles file(s)"
	return "$RETURN_SUCCESS"
}

# @description Remove every entry from the screenshot history. The image files stay unless you add `--files`, and then
#   they are deleted only after a confirmation or `--yes`.
# @option -h | --help Show help and return.
# @option --files Also delete the image files of the entries.
# @option -y | --yes Do not ask.
# @option -n | --dry-run Say what would happen, change nothing.
# @exitcode 0 Cleared.
# @exitcode 1 Declined, or no terminal to ask on; nothing was changed.
# @example
#   shell::screen::history::clear
#   shell::screen::history::clear --files --yes
#
shell::screen::history::clear() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Remove every entry from the screenshot history (files stay unless --files)"
		shell::logger::usage "shell::screen::history::clear [--files] [-y] [-n]"
		shell::logger::option "--files" "Also delete the image files"
		shell::logger::option "-y, --yes" "Do not ask"
		shell::logger::option "-n, --dry-run" "Say what would happen, change nothing"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::screen::history::clear"
		return "$RETURN_SUCCESS"
	fi
	local files="false" yes="false" dry="false"
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--files) files="true" ;;
		-y | --yes) yes="true" ;;
		-n | --dry-run) dry="true" ;;
		*)
			shell::logger::error "Unknown option or argument: $1"
			return "$RETURN_INVALID"
			;;
		esac
		shift
	done
	local n nf=0 fp list
	n="$(_shell::screen::history::numbered | wc -l | tr -d ' ')"
	if [ ! -f "$SHELL_SCREEN_HISTORY_FILE" ]; then
		_shell::screen::say "The history is already empty"
		return "$RETURN_SUCCESS"
	fi
	list="$(_shell::screen::history::numbered | cut -f2- | cut -f9 | while IFS= read -r fp; do [ -f "$fp" ] && printf '%s\n' "$fp"; done)"
	[ "$files" != "true" ] || [ -z "$list" ] || nf="$(printf '%s\n' "$list" | wc -l | tr -d ' ')"
	if [ "$dry" = "true" ]; then
		_shell::screen::say "Would remove $n entr(ies)$([ "$files" = "true" ] && printf '; files to delete: %s' "$nf")"
		return "$RETURN_SUCCESS"
	fi
	if [ "$nf" -gt 0 ]; then
		printf '%s\n' "$list" | sed 's/^/  /' >&2
		_shell::screen::history::confirm "$yes" "Delete $nf file(s) and clear the history?" || {
			_shell::screen::say "Nothing was changed"
			return "$RETURN_FAILURE"
		}
	elif [ "$yes" != "true" ] && [ -t 0 ]; then
		shell::ask::accept "Clear the history ($n entries)?" || {
			_shell::screen::say "Nothing was changed"
			return "$RETURN_FAILURE"
		}
	elif [ "$yes" != "true" ]; then
		shell::logger::error "Not clearing the history without a confirmation: add --yes"
		return "$RETURN_FAILURE"
	fi
	_shell::screen::history::locked _shell::screen::history::truncate || return "$RETURN_FAILURE"
	if [ "$nf" -gt 0 ]; then
		while IFS= read -r fp; do
			rm -f -- "$fp" 2>/dev/null || shell::logger::warn "Could not delete $fp" >&2
		done < <(printf '%s\n' "$list")
	fi
	_shell::screen::ok "The history was cleared"
}

# @internal
# @description Empty the history file (atomic). Call with the lock held.
# @exitcode 0 Emptied.
# @exitcode 1 The write failed.
_shell::screen::history::truncate() {
	local tmp="$SHELL_SCREEN_HISTORY_FILE.tmp.$$"
	if (umask 077 && : >"$tmp") 2>/dev/null && mv -f "$tmp" "$SHELL_SCREEN_HISTORY_FILE" 2>/dev/null; then
		return "$RETURN_SUCCESS"
	fi
	rm -f -- "$tmp"
	return "$RETURN_FAILURE"
}
