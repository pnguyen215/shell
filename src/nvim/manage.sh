#!/usr/bin/env bash
# @file nvim/manage.sh
# @brief The Neovim control panel: one fzf menu, built from registry entries, that runs the toolkit's functions.
# @description
#   `shell::nvim::manage` lists the menu groups (Install and Upgrade, Profiles, Themes, Feature Toggles, Backup and
#   Restore, Health and Diagnostics, Uninstall and Cleanup, and any group a registry file adds), then the entries of a
#   group, with a plain-language description in the list and in the preview pane. It only orchestrates: every entry runs
#   one `shell::nvim::...` function. Entries are `[menu ...]` sections of the registry files (shipped ones in
#   `src/data/nvim/registry/menu.conf`, yours in `~/.shell-config/nvim/registry.d/*.conf`).
#   Every entry also has a non-interactive path: `shell::nvim::manage --list` and `--run <id> [args]`.

# @internal
# @description Print the menu records sorted by id.
# @stdout Records (see `_shell::nvim::registry_file`).
# @exitcode 0 Always.
# @example
#   _shell::nvim::menu_entries
#
_shell::nvim::menu_entries() {
	_shell::nvim::registry menu | LC_ALL=C sort -t "$(printf '\t')" -k2,2
}

# @internal
# @description Tell whether a menu `run` target is acceptable: `shell::nvim::` plus letters, digits, `_` and `:`, and
#   an existing function. Nothing else is ever executed from a registry file.
# @arg $1 string The function name.
# @exitcode 0 Acceptable.
# @exitcode 1 Refused or missing.
# @example
#   _shell::nvim::menu_valid_run "$run" || return 3
#
_shell::nvim::menu_valid_run() {
	case "${1-}" in
	shell::nvim::?*) ;;
	*) return 1 ;;
	esac
	case "$1" in
	*[![:lower:][:digit:]_:]*) return 1 ;;
	esac
	type "$1" >/dev/null 2>&1
}

# @internal
# @description Print the fixed arguments of an entry, one per line. Refuses anything but letters, digits and `. _ : = / , @ + -`.
# @arg $1 string The `args` field.
# @stdout One argument per line.
# @exitcode 0 Accepted.
# @exitcode 1 A character is not allowed.
# @example
#   _shell::nvim::menu_args "--preset standard"
#
_shell::nvim::menu_args() {
	case "${1-}" in
	*[!A-Za-z0-9\ ._:=/,@+-]*) return 1 ;;
	esac
	printf '%s\n' "${1-}" | tr ' ' '\n' | sed '/^$/d'
}

# @internal
# @description Print the one-line state shown above the menu: profile, active theme, features on, last backup.
# @arg $1 string Profile name.
# @stdout The line.
# @exitcode 0 Always.
# @example
#   header="$(_shell::nvim::menu_header work)"
#
_shell::nvim::menu_header() {
	local profile="$1" theme="-" on total last app f ts keys
	if type shell::nvim::theme::current >/dev/null 2>&1; then
		theme="$(shell::nvim::theme::current --profile "$profile" 2>/dev/null)"
		[ -n "$theme" ] || theme="-"
	fi
	keys="$(shell::nvim::feature::status --profile "$profile" --format keys 2>/dev/null)"
	on="$(printf '%s\n' "$keys" | grep -c '=on$')"
	total="$(printf '%s\n' "$keys" | grep -c '=')"
	app="$(_shell::nvim::appname "$profile")"
	last="never"
	f="$(find "$SHELL_NVIM_BACKUP_DIR" -maxdepth 1 -name "$app-*.tar.gz" 2>/dev/null | sort | tail -n 1)"
	if [ -n "$f" ]; then
		ts="$(printf '%s' "${f##*/}" | sed -n "s/^$app-\\([0-9]\\{8\\}\\)T\\([0-9]\\{4\\}\\)[0-9]\\{2\\}Z.*/\\1\\2/p")"
		if [ -n "$ts" ]; then
			last="$(printf '%s' "$ts" | sed 's/^\(....\)\(..\)\(..\)\(..\)\(..\)$/\1-\2-\3 \4:\5Z/')"
		fi
	fi
	printf 'profile: %s  |  theme: %s  |  features: %s/%s on  |  last backup: %s' "$profile" "$theme" "$on" "$total" "$last"
}

# @internal
# @description Run one menu entry. Uses the caller's `dry_run` and `interactive`.
# @arg $1 string The menu record.
# @arg $@ string Extra arguments appended after the fixed ones (non-interactive use).
# @exitcode 0 The entry ran (or dry-run).
# @exitcode 3 The function is missing or refused.
# @exitcode 9 Cancelled at a question or picker.
# @exitcode N The function's own exit code.
# @example
#   _shell::nvim::menu_run "$rec"
#
_shell::nvim::menu_run() {
	local rec="$1" run args ask pick a answer choice pfn fixed pargs
	shift
	run="$(_shell::nvim::rec_field "$rec" 6)"
	args="$(_shell::nvim::rec_field "$rec" 7)"
	ask="$(_shell::nvim::rec_field "$rec" 8)"
	pick="$(_shell::nvim::rec_field "$rec" 9)"
	_shell::nvim::menu_valid_run "$run" || {
		shell::logger::error "Menu entry '$(_shell::nvim::rec_field "$rec" 2)': '$run' is not an available shell::nvim:: function."
		return "$RETURN_NOT_FOUND"
	}
	local -a cmd_args=()
	fixed="$(_shell::nvim::menu_args "$args")" || {
		shell::logger::error "Menu entry '$(_shell::nvim::rec_field "$rec" 2)': arguments contain characters that are not allowed."
		return "$RETURN_INVALID"
	}
	while IFS= read -r a; do
		[ -n "$a" ] && cmd_args+=("$a")
	done <<EOT
$fixed
EOT
	if [ "$#" -gt 0 ]; then
		cmd_args+=("$@")
	elif [ "$interactive" = "true" ]; then
		if [ -n "$pick" ]; then
			local -a pick_args=()
			pfn="${pick%% *}"
			_shell::nvim::menu_valid_run "$pfn" || {
				shell::logger::error "Menu picker '$pfn' is not an available shell::nvim:: function."
				return "$RETURN_NOT_FOUND"
			}
			pargs="$(_shell::nvim::menu_args "${pick#"$pfn"}")" || return "$RETURN_INVALID"
			while IFS= read -r a; do
				[ -n "$a" ] && pick_args+=("$a")
			done <<EOT
$pargs
EOT
			choice="$("$pfn" ${pick_args[@]+"${pick_args[@]}"} 2>/dev/null)"
			if [ -z "$choice" ]; then
				shell::logger::info "Nothing to pick."
				return "$RETURN_SUCCESS"
			fi
			choice="$(printf '%s\n' "$choice" | shell::fzf::select --prompt="$(_shell::nvim::rec_field "$rec" 4): ")" || return "$RETURN_CANCELLED"
			cmd_args+=("$(printf '%s' "$choice" | cut -f1)")
		elif [ -n "$ask" ]; then
			printf '%s: ' "$ask" >&2
			IFS= read -r answer || return "$RETURN_CANCELLED"
			[ -n "$answer" ] || return "$RETURN_CANCELLED"
			cmd_args+=("$answer")
		fi
	fi
	if [ "$dry_run" = "true" ]; then
		shell::logger::info "[dry-run] would run: $run ${cmd_args[*]-}"
		return "$RETURN_SUCCESS"
	fi
	"$run" ${cmd_args[@]+"${cmd_args[@]}"}
}

# @internal
# @description Write the preview texts of the menu into a directory: `g_<group>` for a group, `e_<id>` for an entry
#   (`:` and `/` in ids become `_`).
# @arg $1 string Directory.
# @exitcode 0 Always.
# @example
#   _shell::nvim::menu_preview_files "$work/p"
#
_shell::nvim::menu_preview_files() {
	local dir="$1" rec id label desc run ask pick gid last_g="" body="" gname
	mkdir -p "$dir"
	while IFS= read -r rec; do
		[ -n "$rec" ] || continue
		id="$(_shell::nvim::rec_field "$rec" 2)"
		gname="$(_shell::nvim::rec_field "$rec" 3)"
		label="$(_shell::nvim::rec_field "$rec" 4)"
		desc="$(_shell::nvim::rec_field "$rec" 5)"
		run="$(_shell::nvim::rec_field "$rec" 6)"
		ask="$(_shell::nvim::rec_field "$rec" 8)"
		pick="$(_shell::nvim::rec_field "$rec" 9)"
		gid="${id%%/*}"
		{
			printf '%s\n\n%s\n\n' "$label" "$desc"
			printf 'Runs: %s %s\n' "$run" "$(_shell::nvim::rec_field "$rec" 7)"
			[ -n "$pick" ] && printf 'You choose the target from a list.\n'
			[ -n "$ask" ] && printf 'You will be asked: %s\n' "$ask"
			printf 'Without the menu: shell::nvim::manage --run %s\n' "$id"
		} >"$dir/e_$(printf '%s' "$id" | tr ':/' '__')"
		if [ "$gid" != "$last_g" ]; then
			[ -n "$last_g" ] && printf '%s' "$body" >"$dir/g_$last_g"
			last_g="$gid"
			body="$gname

"
		fi
		body="$body- $label: $desc
"
	done <<EOF
$(_shell::nvim::menu_entries)
EOF
	[ -n "$last_g" ] && printf '%s' "$body" >"$dir/g_$last_g"
	return 0
}

# @internal
# @description The interactive loop of the menu: groups, then entries. Uses the caller's `dry_run`, `profile` and `work`.
# @exitcode 0 The user left the menu.
# @example
#   _shell::nvim::manage_loop
#
_shell::nvim::manage_loop() {
	local tab sel id last_g="" last_e="" hdr rows rec gid prev="" interactive="true" rc gname
	tab="$(printf '\t')"
	local preview="--preview=sh $(_shell::conf::sq "$work/preview.sh") {1}"
	while true; do
		hdr="$(_shell::nvim::menu_header "$profile")"
		rows=""
		prev=""
		while IFS= read -r rec; do
			[ -n "$rec" ] || continue
			id="$(_shell::nvim::rec_field "$rec" 2)"
			gid="${id%%/*}"
			[ "$gid" = "$prev" ] && continue
			prev="$gid"
			rows="$rows
g:$gid$tab$(_shell::nvim::rec_field "$rec" 3)"
		done <<EOF
$(_shell::nvim::menu_entries)
EOF
		sel="$(printf '%s\n%s%s\n' "${rows#?}" "back${tab}" "$SHELL_FZF_BACK_LABEL" | shell::fzf::select --prompt="Neovim: " --header="$hdr" --delimiter="$tab" --with-nth=2.. "$preview" --preview-window="right:55%:wrap" --height=70% --initial "$last_g" --initial-field 1)" || return "$RETURN_SUCCESS"
		id="$(printf '%s' "$sel" | cut -f1)"
		[ "$id" = "back" ] && return "$RETURN_SUCCESS"
		last_g="$id"
		gid="${id#g:}"
		gname="$(_shell::nvim::menu_entries | awk -F'\t' -v g="$gid" 'index($2, g "/") == 1 { print $3; exit }')"
		while true; do
			rows=""
			while IFS= read -r rec; do
				[ -n "$rec" ] || continue
				id="$(_shell::nvim::rec_field "$rec" 2)"
				[ "${id%%/*}" = "$gid" ] || continue
				rows="$rows
e:$id$tab$(_shell::nvim::rec_field "$rec" 4)  -  $(_shell::nvim::rec_field "$rec" 5)"
			done <<EOF
$(_shell::nvim::menu_entries)
EOF
			sel="$(printf '%s\n%s%s\n' "${rows#?}" "back${tab}" "$SHELL_FZF_BACK_LABEL" | shell::fzf::select --prompt="$gname: " --header="$hdr" --delimiter="$tab" --with-nth=2.. "$preview" --preview-window="right:55%:wrap" --height=70% --initial "$last_e" --initial-field 1)" || break
			id="$(printf '%s' "$sel" | cut -f1)"
			[ "$id" = "back" ] && break
			last_e="$id"
			rec="$(_shell::nvim::menu_entries | awk -F'\t' -v k="${id#e:}" '$2 == k { print; exit }')"
			[ -n "$rec" ] || continue
			_shell::nvim::menu_run "$rec"
			rc=$?
			case "$rc" in
			0 | 9) ;;
			*) shell::logger::warn "The entry ended with exit code $rc." ;;
			esac
			printf '\nPress Enter to continue ' >&2
			IFS= read -r _ || return "$RETURN_SUCCESS"
			hdr="$(_shell::nvim::menu_header "$profile")"
		done
	done
}

# @description Open the Neovim control panel: an fzf menu of groups and entries with descriptions, built from the
#   registry. The header shows the profile, the active theme, how many features are on and the time of the last backup.
#   Esc or the back entry leaves. Every entry has a non-interactive form: `--list` prints them, `--run <id> [args]` runs
#   one. Without fzf it offers to install it, and otherwise prints the entries and how to run them.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print the command an entry would run instead of running it.
# @option --list Print the entries (id, group, label, description) and exit.
# @option --run Run the entry with this id without the menu; further arguments go to its function.
# @option --profile Profile shown in the header (default: the active one).
# @arg $@ string With `--run`: arguments passed on to the entry's function.
# @exitcode 0 Left the menu, or the entry succeeded.
# @exitcode 2 Invalid option.
# @exitcode 3 Unknown entry, or fzf is missing and could not be installed.
# @example
#   shell::nvim::manage
#   shell::nvim::manage --list
#   shell::nvim::manage --run 20-profiles/switch work
#   shell::nvim::manage -n --run 10-install/upgrade
#
shell::nvim::manage() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Neovim control panel: install, profiles, themes, features, backup, health, uninstall"
		shell::logger::usage "shell::nvim::manage [-n] [--profile P] [--list | --run <id> [args...]]"
		shell::logger::option "-n, --dry-run" "Print the command an entry would run"
		shell::logger::option "--list" "Print the entries and exit"
		shell::logger::option "--run" "Run one entry without the menu; extra arguments go to its function"
		shell::logger::option "--profile" "Profile shown in the header"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::note "Entries come from the registry: add yours in ~/.shell-config/nvim/registry.d/*.conf."
		shell::logger::example "shell::nvim::manage"
		shell::logger::example "shell::nvim::manage --run 40-features/status"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" list="false" run_id="" interactive="false"
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--list) list="true" ;;
		--profile)
			[ "$#" -ge 2 ] || {
				shell::logger::error "--profile needs a value"
				return "$RETURN_INVALID"
			}
			profile="$2"
			shift
			;;
		--run)
			[ "$#" -ge 2 ] || {
				shell::logger::error "--run needs an entry id (see --list)"
				return "$RETURN_INVALID"
			}
			run_id="$2"
			shift 2
			break
			;;
		*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		esac
		shift
	done
	if [ "$list" = "true" ]; then
		_shell::nvim::menu_entries | awk -F'\t' '{ printf "%-26s %-24s %-32s %s\n", $2, $3, $4, $5 }'
		return "$RETURN_SUCCESS"
	fi
	if [ -n "$run_id" ]; then
		local rec
		rec="$(_shell::nvim::menu_entries | awk -F'\t' -v k="$run_id" '$2 == k { print; exit }')"
		[ -n "$rec" ] || {
			shell::logger::error "Unknown entry '$run_id'. List them with: shell::nvim::manage --list"
			return "$RETURN_NOT_FOUND"
		}
		_shell::nvim::menu_run "$rec" "$@"
		return $?
	fi
	if ! shell::command::exists fzf; then
		shell::dependency::fzf::ensure || true
	fi
	if ! shell::command::exists fzf; then
		shell::logger::warn "fzf is not installed, so the menu cannot open. Entries you can run directly:"
		_shell::nvim::menu_entries | awk -F'\t' '{ printf "  shell::nvim::manage --run %-26s %s\n", $2, $4 }'
		return "$RETURN_NOT_FOUND"
	fi
	profile="$(_shell::nvim::resolve_profile "$profile")"
	_shell::nvim::appname "$profile" >/dev/null || return "$RETURN_INVALID"
	profile="$(_shell::nvim::profile_name "$profile")"
	local work rc
	work="$(mktemp -d "$(shell::os::temp_dir)/shell-nvim-menu.XXXXXX")" || return "$RETURN_FAILURE"
	_shell::nvim::menu_preview_files "$work/p"
	printf '#!/bin/sh\nf="$(printf %%s "$1" | tr ":/" "__")"\ncat %s/"$f" 2>/dev/null\n' "$(_shell::conf::sq "$work/p")" >"$work/preview.sh"
	_shell::nvim::manage_loop
	rc=$?
	rm -rf "$work"
	return "$rc"
}
