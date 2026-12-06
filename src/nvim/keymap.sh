#!/usr/bin/env bash
# @file nvim/keymap.sh
# @brief Keymaps declared by features, and conflict detection between them.
# @description
#   A feature declares the keys it maps with repeatable `key = <modes> <lhs> <description>` lines in its registry
#   section. Nothing is executed to read them: the declarations are compared as text. The comparison covers every
#   feature in effect (on, with everything it requires on) plus the `map("n", "<lhs>", ...)` lines of the profile's
#   own `lua/core/keymaps.lua`, so a language, search or AI keymap that shadows a core key is reported too.

# @internal
# @description Tell whether a feature is in effect for a profile: its flag is on and everything it requires is on.
# @arg $1 string Profile name.
# @arg $2 string Feature key.
# @arg $3 string Optional registry record.
# @exitcode 0 In effect.
# @exitcode 1 Off, or a required feature is off.
# @example
#   _shell::nvim::feature_effective work ai.claude && echo active
#
_shell::nvim::feature_effective() {
	local rec="${3-}" req p
	[ -n "$rec" ] || rec="$(_shell::nvim::feature_record "$2")" || return 1
	[ "$(_shell::nvim::flag_state "$1" "$2" "$rec")" = "on" ] || return 1
	req="$(_shell::nvim::rec_field "$rec" 6)"
	for p in $(printf '%s' "$req" | tr ',' ' '); do
		[ "$(_shell::nvim::flag_state "$1" "$p")" = "on" ] || return 1
	done
	return 0
}

# @internal
# @description Print every keymap in effect for a profile, one per line: `mode<TAB>lhs<TAB>source<TAB>description`.
#   A declaration with several modes (`nx`) becomes one line per mode.
# @arg $1 string Profile name.
# @stdout The keymaps.
# @exitcode 0 Always.
# @example
#   _shell::nvim::keymap_collect work | sort
#
_shell::nvim::keymap_collect() {
	local profile="$1" rec key entry modes lhs desc m cfg tab
	tab="$(printf '\t')"
	while IFS= read -r rec; do
		[ -n "$rec" ] || continue
		key="$(_shell::nvim::rec_field "$rec" 2)"
		_shell::nvim::feature_effective "$profile" "$key" "$rec" || continue
		while IFS= read -r entry; do
			[ -n "$entry" ] || continue
			modes="${entry%% *}"
			entry="${entry#* }"
			lhs="${entry%% *}"
			desc="${entry#"$lhs"}"
			desc="${desc# }"
			for m in $(printf '%s' "$modes" | sed 's/./& /g'); do
				printf '%s\t%s\t%s\t%s\n' "$m" "$lhs" "$key" "$desc"
			done
		done <<EOF
$(_shell::nvim::rec_field "$rec" 13 | tr ';' '\n')
EOF
	done <<EOF
$(_shell::nvim::registry feature)
EOF
	_shell::nvim::keymap_profile_lines "$profile"
	cfg="$(_shell::nvim::profile_dir "$profile" config 2>/dev/null)" || return 0
	[ -f "$cfg/lua/core/keymaps.lua" ] || return 0
	sed -n 's/^[[:space:]]*map([[:space:]]*"\([nvxsoict]*\)"[[:space:]]*,[[:space:]]*"\([^"]*\)".*/\1\t\2/p' "$cfg/lua/core/keymaps.lua" |
		while IFS="$tab" read -r modes lhs; do
			for m in $(printf '%s' "$modes" | sed 's/./& /g'); do
				printf '%s\t%s\t%s\t%s\n' "$m" "$lhs" "core" "lua/core/keymaps.lua"
			done
		done
}

# @description Print the keymaps of every feature in effect: mode, key, which feature owns it, what it does.
# @option -h | --help Show help and return.
# @option --profile Profile (default: the active one).
# @option --feature Only keymaps of features whose key starts with this prefix (for example `ai`).
# @exitcode 0 Printed.
# @exitcode 2 Invalid option.
# @example
#   shell::nvim::keymap::list
#   shell::nvim::keymap::list --feature search
#
shell::nvim::keymap::list() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "List the keymaps declared by the enabled Neovim features"
		shell::logger::usage "shell::nvim::keymap::list [--profile P] [--feature PREFIX]"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--feature" "Only features whose key starts with this prefix"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::keymap::list --feature lang"
		return "$RETURN_SUCCESS"
	fi
	local profile="" prefix=""
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--profile | --feature)
			[ "$#" -ge 2 ] || {
				shell::logger::error "$1 needs a value"
				return "$RETURN_INVALID"
			}
			if [ "$1" = "--profile" ]; then profile="$2"; else prefix="$2"; fi
			shift
			;;
		*)
			shell::logger::error "Unknown option: $1"
			return "$RETURN_INVALID"
			;;
		esac
		shift
	done
	profile="$(_shell::nvim::resolve_profile "$profile")"
	_shell::nvim::appname "$profile" >/dev/null || return "$RETURN_INVALID"
	profile="$(_shell::nvim::profile_name "$profile")"
	printf '%-5s %-20s %-22s %s\n' "MODE" "KEY" "FEATURE" "DOES"
	_shell::nvim::keymap_collect "$profile" | LC_ALL=C sort -t "$(printf '\t')" -k2,2 -k1,1 |
		awk -F'\t' -v p="$prefix" 'p == "" || index($3, p) == 1 { printf "%-5s %-20s %-22s %s\n", $1, $2, $3, $4 }'
	return "$RETURN_SUCCESS"
}

# @description Report keymaps that two enabled features (or a feature and your core keymaps) both claim.
#   Compared per mode and per key, case-insensitively for `<leader>`. Language, search and AI keymaps are all
#   included. Nothing is changed: the report says which feature to turn off or which key to remap.
# @option -h | --help Show help and return.
# @option --profile Profile (default: the active one).
# @option -q | --quiet Print nothing when there is no conflict.
# @exitcode 0 No conflict.
# @exitcode 2 Invalid option.
# @exitcode 7 At least one conflict was found.
# @example
#   shell::nvim::keymap::conflicts
#   shell::nvim::keymap::conflicts --profile work -q
#
shell::nvim::keymap::conflicts() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Detect keymap conflicts between enabled Neovim features"
		shell::logger::usage "shell::nvim::keymap::conflicts [--profile P] [-q]"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "-q, --quiet" "Print nothing when there is no conflict"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::keymap::conflicts"
		return "$RETURN_SUCCESS"
	fi
	local profile="" quiet="false" verbose="false"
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
		-q | --quiet) quiet="true" ;;
		*)
			shell::logger::error "Unknown option: $1"
			return "$RETURN_INVALID"
			;;
		esac
		shift
	done
	profile="$(_shell::nvim::resolve_profile "$profile")"
	_shell::nvim::appname "$profile" >/dev/null || return "$RETURN_INVALID"
	profile="$(_shell::nvim::profile_name "$profile")"
	local report
	report="$(_shell::nvim::keymap_collect "$profile" |
		awk -F'\t' '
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
		}')"
	if [ -z "$report" ]; then
		[ "$quiet" = "true" ] || _shell::nvim::ok "No keymap conflicts between the enabled features."
		return "$RETURN_SUCCESS"
	fi
	shell::logger::warn "Keymap conflicts (mode, key, owners): turn one feature off, or remap the key in lua/user/init.lua."
	printf '%s\n' "$report"
	return "$RETURN_EXISTS"
}
