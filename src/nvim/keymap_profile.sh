#!/usr/bin/env bash
# @file nvim/keymap_profile.sh
# @brief Keymap profiles (default, vscode, intellij) for the IDE actions, with a cheat sheet and conflict detection.
# @description
#   A profile is a table of IDE actions and the keys that trigger them, kept in `src/data/nvim/keymaps/<profile>.map`.
#   `default` is today's layout: only the new navigation and git keys. `vscode` and `intellij` cover the common IDE
#   actions (go to file, symbol, find in files, rename, code action, format, comments, move and duplicate line,
#   tree, terminal, buffers, recent project, git). The profile in effect is a runtime flag: `keymap.vscode` or
#   `keymap.intellij` (they exclude each other); with neither on, `default` applies.
#
#   Terminals cannot deliver every key (Cmd keys, Ctrl+Shift combinations, Ctrl+Tab, Ctrl+/ ...). A row whose key has a
#   limit also has a fallback key that always works, and both are mapped. A fallback written `=<keys>` names a key that
#   already exists elsewhere (for example `gd`) and is only documented.
#
#   Switching is a flag change, so the generated `lua/shell_managed/ide_keymaps_data.lua` holds only the profile in effect
#   plus the others for the live `:ShellKeymap <profile>` command, which first removes every key of the previous profile.

# @internal
# @description Print the names of the shipped profiles, one per line.
# @stdout Names.
# @exitcode 0 Always.
# @example
#   _shell::nvim::keymap_profiles
#
_shell::nvim::keymap_profiles() {
	local f
	for f in "$SHELL_NVIM_TEMPLATE_DIR"/keymaps/*.map; do
		[ -f "$f" ] || continue
		f="${f##*/}"
		printf '%s\n' "${f%.map}"
	done
}

# @internal
# @description Print the rows of a profile: `action<TAB>modes<TAB>key<TAB>fallback<TAB>limit<TAB>requires<TAB>description`.
# @arg $1 string Profile name.
# @stdout Rows.
# @exitcode 0 Printed.
# @exitcode 3 No such profile.
# @example
#   _shell::nvim::keymap_rows vscode
#
_shell::nvim::keymap_rows() {
	local f="$SHELL_NVIM_TEMPLATE_DIR/keymaps/${1-}.map"
	case "${1-}" in "" | *[![:lower:][:digit:]_-]*) return "$RETURN_NOT_FOUND" ;; esac
	[ -f "$f" ] || return "$RETURN_NOT_FOUND"
	sed '/^[[:space:]]*#/d; /^[[:space:]]*$/d' "$f"
}

# @internal
# @description The keymap profile in effect for a Neovim profile: `vscode`, `intellij` or `default`.
# @arg $1 string Neovim profile name.
# @stdout Profile name.
# @exitcode 0 Always.
# @example
#   name="$(_shell::nvim::keymap_active work)"
#
_shell::nvim::keymap_active() {
	if _shell::nvim::feature_effective "$1" keymap.vscode; then
		printf 'vscode\n'
	elif _shell::nvim::feature_effective "$1" keymap.intellij; then
		printf 'intellij\n'
	else
		printf 'default\n'
	fi
}

# @internal
# @description Print the keys the active keymap profile maps for a Neovim profile, in the format of `_shell::nvim::keymap_collect`:
#   `mode<TAB>lhs<TAB>owner:action<TAB>description`. Rows whose owning feature is off are left out; documentation-only
#   fallbacks (`=<keys>`) are left out too. Nothing is printed while no navigation, keymap or git-view feature is on.
# @arg $1 string Neovim profile name.
# @arg $2 string Keymap profile name (default: the one in effect).
# @stdout Lines.
# @exitcode 0 Always.
# @example
#   _shell::nvim::keymap_profile_lines work
#
_shell::nvim::keymap_profile_lines() {
	local name="${2-}" action modes lhs alt limit req desc src k m tab
	tab="$(printf '\t')"
	[ -n "$name" ] || name="$(_shell::nvim::keymap_active "$1")"
	[ -n "${2-}" ] || _shell::nvim::ide_runtime_active "$1" || return 0
	_shell::nvim::keymap_rows "$name" | while IFS="$tab" read -r action modes lhs alt limit req desc; do
		if [ "$req" != "-" ]; then _shell::nvim::feature_effective "$1" "$req" || continue; fi
		src="$req"
		[ "$req" != "-" ] || src="keymap.$name"
		for k in "$lhs" "$alt"; do
			case "$k" in "-" | "=" | "="*) continue ;; esac
			for m in $(printf '%s' "$modes" | sed 's/./& /g'); do
				printf '%s\t%s\t%s:%s\t%s\n' "$m" "$k" "$src" "$action" "$desc"
				[ "$k" != "<C-/>" ] || printf '%s\t%s\t%s:%s\t%s\n' "$m" "<C-_>" "$src" "$action" "$desc"
			done
		done
	done
	return 0
}

# @internal
# @description Tell whether any feature of the IDE runtime (navigation, keymap profile, git views, performance) is in effect.
# @arg $1 string Neovim profile name.
# @exitcode 0 At least one is.
# @exitcode 1 None.
# @example
#   _shell::nvim::ide_runtime_active work && echo yes
#
_shell::nvim::ide_runtime_active() {
	local file
	file="$(_shell::nvim::flags_file "$1")" || return 1
	# These features are off unless switched on, so the profile's flag file alone tells (one read, no registry walk).
	[ -f "$file" ] && grep -qE '^(nav|keymap|gitview|perf)\.[A-Za-z0-9_.-]+=on$' "$file"
}

# @internal
# @description Print the Lua table of every profile (rows, one table per profile) with the one in effect as `active`.
# @arg $1 string Neovim profile name.
# @stdout Lua source.
# @exitcode 0 Always.
# @example
#   _shell::nvim::keymap_data_lua work
#
_shell::nvim::keymap_data_lua() {
	local active name f
	active="$(_shell::nvim::keymap_active "$1")"
	printf -- '-- GENERATED by shell::nvim (shell::nvim::feature::sync). The keymap profiles; edit the feature flags (keymap.vscode, keymap.intellij), not this file.\n'
	printf 'return {\n  active = "%s",\n  profiles = {\n' "$active"
	for name in $(_shell::nvim::keymap_profiles); do
		f="$SHELL_NVIM_TEMPLATE_DIR/keymaps/$name.map"
		printf '    %s = {\n' "$name"
		_shell::nvim::keymap_rows "$name" | awk -F'\t' '
			function q(s) { gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); return "\"" s "\"" }
			{ printf "      { action = %s, modes = %s, lhs = %s, alt = %s, limit = %s, requires = %s, desc = %s },\n", q($1), q($2), q($3), q($4), q($5), q($6), q($7) }'
		printf '    },\n'
	done
	printf '  },\n}\n'
}

# @internal
# @description Write the IDE runtime of a profile into its managed Lua layer: the shipped runtime files and the keymap
#   tables. Does nothing until a navigation, keymap, git-view or performance feature is on. Files without the
#   `GENERATED` header are never overwritten.
# @arg $1 string Neovim profile name.
# @exitcode 0 Written, unchanged or not needed.
# @exitcode 1 A write failed.
# @example
#   _shell::nvim::ide_runtime_write work || return $?
#
_shell::nvim::ide_runtime_write() {
	local profile="$1" cfg f name rc=0 dir
	cfg="$(_shell::nvim::profile_dir "$profile" config)" || return "$RETURN_INVALID"
	[ -f "$cfg/init.lua" ] || [ -f "$cfg/init.vim" ] || return 0
	_shell::nvim::ide_runtime_active "$profile" || return 0
	dir="$cfg/lua/shell_managed"
	for f in "$SHELL_NVIM_TEMPLATE_DIR"/runtime/*.lua; do
		[ -f "$f" ] || continue
		name="${f##*/}"
		_shell::nvim::write_managed "$dir/$name" "$(cat "$f")" || rc=$?
		[ "$rc" -eq 0 ] || [ "$rc" -eq "$RETURN_EXISTS" ] || return "$rc"
		rc=0
	done
	_shell::nvim::write_managed "$dir/ide_keymaps_data.lua" "$(_shell::nvim::keymap_data_lua "$profile")" || rc=$?
	[ "$rc" -eq 0 ] || [ "$rc" -eq "$RETURN_EXISTS" ] || return "$rc"
	return 0
}

# @internal
# @description Print the cheat sheet of a keymap profile as a table: key, fallback, limit, action, description.
# @arg $1 string Keymap profile name.
# @stdout The table.
# @exitcode 0 Printed.
# @exitcode 3 No such profile.
# @example
#   _shell::nvim::keymap_cheat vscode
#
_shell::nvim::keymap_cheat() {
	local rows tab
	tab="$(printf '\t')"
	rows="$(_shell::nvim::keymap_rows "$1")" || return $?
	printf 'Keymap profile: %s   (key = the IDE key; fallback = works in every terminal; "=" marks a key that exists anyway)\n' "$1"
	printf '%-5s %-14s %-14s %-6s %-18s %s\n' "MODE" "KEY" "FALLBACK" "LIMIT" "ACTION" "WHAT IT DOES"
	printf '%s\n' "$rows" | awk -F"$tab" '{ printf "%-5s %-14s %-14s %-6s %-18s %s\n", $2, $3, $4, $5, $1, $7 }'
	printf '\nLimits: shift = Ctrl+Shift combos, cmd = Cmd/Super keys, tab = Ctrl+Tab, alt = needs Option/Alt as Meta, ctrl = collides with a terminal control code.\n'
}

# @description Show, switch and check the keymap profiles (default, vscode, intellij). `list` shows the profiles and the one
#   in effect, `use <profile>` switches (the previous profile's keys disappear at the next sync; a running Neovim
#   switches live with `:ShellKeymap <profile>`), `cheat [profile]` prints the table with the terminal limits, `conflicts
#   [profile]` reports keys that clash with the language, search, AI and IDE keymaps, `pick` chooses in fzf with the
#   cheat sheet as preview.
# @option -h | --help Show help and return.
# @option --profile Neovim profile (default: the active one).
# @option -n | --dry-run Print what would change and write nothing (`use`).
# @option -y | --yes Do not ask for confirmation (`use`).
# @option -q | --quiet Print only warnings and errors.
# @arg $1 string Subcommand: list (default), use, cheat, conflicts, pick.
# @arg $2 string Keymap profile for use, cheat, conflicts.
# @exitcode 0 Done.
# @exitcode 2 Invalid option or subcommand.
# @exitcode 3 No such keymap profile.
# @exitcode 7 Conflicts found (`conflicts`).
# @exitcode 9 Cancelled.
# @example
#   shell::nvim::ide::keymap use vscode
#   shell::nvim::ide::keymap cheat intellij
#
shell::nvim::ide::keymap() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Show, switch and check the keymap profiles (default, vscode, intellij)"
		shell::logger::usage "shell::nvim::ide::keymap [list | use <profile> | cheat [profile] | conflicts [profile] | pick] [--profile P] [-n] [-y] [-q]"
		shell::logger::option "list" "Show the profiles and the one in effect"
		shell::logger::option "use <profile>" "Switch to default, vscode or intellij"
		shell::logger::option "cheat [profile]" "Print the keys, fallbacks and terminal limits"
		shell::logger::option "conflicts [profile]" "Report keys that clash with other features"
		shell::logger::option "pick" "Choose a profile in fzf, with the cheat sheet as preview"
		shell::logger::option "--profile" "Neovim profile (default: the active one)"
		shell::logger::option "-n, --dry-run" "Print what would change and write nothing"
		shell::logger::option "-y, --yes" "Do not ask for confirmation"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::note "Inside Neovim: :ShellKeys opens the cheat sheet, :ShellKeymap <profile> switches live."
		shell::logger::example "shell::nvim::ide::keymap use vscode"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" sub="" arg="" name active p
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--profile)
			[ "$#" -ge 2 ] || {
				shell::logger::error "--profile needs a value"
				return "$RETURN_INVALID"
			}
			profile="$2"
			shift
			;;
		-*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		*)
			if [ -z "$sub" ]; then
				sub="$1"
			elif [ -z "$arg" ]; then
				arg="$1"
			else
				shell::logger::error "Too many arguments: $1"
				return "$RETURN_INVALID"
			fi
			;;
		esac
		shift
	done
	[ -n "$sub" ] || sub="list"
	profile="$(_shell::nvim::resolve_profile "$profile")"
	_shell::nvim::appname "$profile" >/dev/null || return "$RETURN_INVALID"
	profile="$(_shell::nvim::profile_name "$profile")"
	active="$(_shell::nvim::keymap_active "$profile")"
	local common=(--profile "$profile")
	[ "$dry_run" = "true" ] && common+=(-n)
	[ "$yes" = "true" ] && common+=(-y)
	[ "$quiet" = "true" ] && common+=(-q)
	case "$sub" in
	list)
		printf '%-10s %s\n' "PROFILE" "STATE"
		for name in $(_shell::nvim::keymap_profiles); do
			if [ "$name" = "$active" ]; then printf '%-10s in effect\n' "$name"; else printf '%-10s\n' "$name"; fi
		done
		;;
	use)
		[ -n "$arg" ] || {
			shell::logger::error "Name a keymap profile: $(_shell::nvim::keymap_profiles | tr '\n' ' ')"
			return "$RETURN_INVALID"
		}
		_shell::nvim::keymap_rows "$arg" >/dev/null || {
			shell::logger::error "Unknown keymap profile '$arg'. Available: $(_shell::nvim::keymap_profiles | tr '\n' ' ')"
			return "$RETURN_NOT_FOUND"
		}
		if [ "$arg" = "$active" ]; then
			_shell::nvim::info "Keymap profile '$arg' is already in effect."
			return "$RETURN_SUCCESS"
		fi
		case "$arg" in
		default) shell::nvim::feature::disable "${common[@]}" keymap.vscode keymap.intellij || return $? ;;
		*) shell::nvim::feature::enable "${common[@]}" "keymap.$arg" || return $? ;;
		esac
		[ "$dry_run" = "true" ] || _shell::nvim::ok "Keymap profile '$arg' is in effect for '$profile': keys of '$active' are gone after the sync. In a running Neovim: :ShellKeymap $arg"
		;;
	cheat)
		_shell::nvim::keymap_cheat "${arg:-$active}" || {
			shell::logger::error "Unknown keymap profile '${arg:-$active}'."
			return "$RETURN_NOT_FOUND"
		}
		;;
	conflicts)
		name="${arg:-$active}"
		_shell::nvim::keymap_rows "$name" >/dev/null || {
			shell::logger::error "Unknown keymap profile '$name'."
			return "$RETURN_NOT_FOUND"
		}
		local report
		report="$(
			{
				_shell::nvim::keymap_collect "$profile" | grep -Ev "$(printf '\t')(keymap|nav|gitview)\.[a-z_]+:"
				_shell::nvim::keymap_profile_lines "$profile" "$name"
			} | awk -F'\t' '
				{
					lhs = $2
					if (tolower(lhs) ~ /^<leader>/) lhs = "<leader>" substr(lhs, 9)
					id = $1 SUBSEP lhs
					if (!(id in owner)) { owner[id] = $3; order[++n] = id; next }
					if (index(" " owner[id] " ", " " $3 " ")) next
					owner[id] = owner[id] " " $3
					bad[id] = 1
				}
				END {
					for (i = 1; i <= n; i++) {
						id = order[i]
						if (!(id in bad)) continue
						split(id, p, SUBSEP)
						printf "%s  %s  claimed by: %s\n", p[1], p[2], owner[id]
					}
				}'
		)"
		if [ -z "$report" ]; then
			[ "$quiet" = "true" ] || _shell::nvim::ok "Keymap profile '$name' has no conflict with the enabled features."
			return "$RETURN_SUCCESS"
		fi
		shell::logger::warn "Keymap profile '$name' conflicts (mode, key, owners):"
		printf '%s\n' "$report"
		return "$RETURN_EXISTS"
		;;
	pick)
		_shell::nvim::fzf_ready || {
			shell::logger::warn "fzf is not installed. Use: shell::nvim::ide::keymap use <profile>"
			shell::nvim::ide::keymap list --profile "$profile"
			return "$RETURN_NOT_FOUND"
		}
		local work
		work="$(mktemp -d)" || return "$RETURN_FAILURE"
		for name in $(_shell::nvim::keymap_profiles); do _shell::nvim::keymap_cheat "$name" >"$work/$name"; done
		printf '#!/bin/sh\ncat %s/"$1" 2>/dev/null\n' "$(_shell::conf::sq "$work")" >"$work/preview.sh"
		p="$(_shell::nvim::keymap_profiles | shell::fzf::select --prompt="Keymap profile: " --header="Enter switches, Esc leaves" "--preview=sh $(_shell::conf::sq "$work/preview.sh") {1}" --preview-window="right:70%")"
		rm -rf "$work"
		[ -n "$p" ] || return "$RETURN_CANCELLED"
		shell::nvim::ide::keymap use "$p" "${common[@]}"
		return $?
		;;
	*)
		shell::logger::error "Unknown subcommand '$sub'. Use: list, use, cheat, conflicts, pick."
		return "$RETURN_INVALID"
		;;
	esac
	return "$RETURN_SUCCESS"
}
