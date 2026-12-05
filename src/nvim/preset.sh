#!/usr/bin/env bash
# @file nvim/preset.sh
# @brief Shared helpers of the language, search and AI presets: a preset is a group of registry features.
# @description
#   `lang.*`, `search.*` and `ai.*` features are ordinary registry features, so flags, dependencies, exclusive
#   groups, the managed Lua layer and the picker all come from `shell::nvim::feature::*`. This file adds what presets
#   share: the list of a group, the executables a feature needs on this machine, and the check that reports the
#   missing ones instead of failing silently.

# @internal
# @description Print the keys of the features of a group, in registry order, one per line.
# @arg $1 string Group name (`lang`, `search`, `ai`).
# @stdout Feature keys.
# @exitcode 0 Always.
# @example
#   _shell::nvim::preset_keys lang
#
_shell::nvim::preset_keys() {
	_shell::nvim::registry feature | awk -F'\t' -v g="$1" '$3 == g { print $2 }'
}

# @internal
# @description Resolve a preset name to a feature key: `python` becomes `lang.python` when `lang` is the group; a full
#   key is accepted as it is. Only keys of the group are accepted.
# @arg $1 string Group name.
# @arg $2 string Name or key.
# @stdout The feature key.
# @exitcode 0 Resolved.
# @exitcode 3 Not a preset of the group.
# @example
#   key="$(_shell::nvim::preset_key lang python)" || return $?
#
_shell::nvim::preset_key() {
	local want="$2" k
	case "$want" in
	"$1".*) ;;
	*) want="$1.$want" ;;
	esac
	for k in $(_shell::nvim::preset_keys "$1"); do
		[ "$k" = "$want" ] && {
			printf '%s\n' "$k"
			return 0
		}
	done
	return "$RETURN_NOT_FOUND"
}

# @internal
# @description Tell whether an executable is on the PATH. `a|b` accepts either name (`fd|fdfind`).
# @arg $1 string Executable, or `a|b`.
# @exitcode 0 Found.
# @exitcode 1 Missing.
# @example
#   _shell::nvim::have_bin 'fd|fdfind'
#
_shell::nvim::have_bin() {
	local alt
	for alt in $(printf '%s' "$1" | tr '|' ' '); do
		command -v "$alt" >/dev/null 2>&1 && return 0
	done
	return 1
}

# @internal
# @description Print the executables a feature needs that this machine does not have, one per line.
# @arg $1 string Registry record of the feature.
# @stdout Missing executables.
# @exitcode 0 Always.
# @example
#   missing="$(_shell::nvim::feature_missing "$rec")"
#
_shell::nvim::feature_missing() {
	local b
	for b in $(_shell::nvim::rec_field "$1" 14 | tr ',' ' '); do
		_shell::nvim::have_bin "$b" || printf '%s\n' "$b"
	done
}

# @internal
# @description Report, for the given features (or every enabled one of a group), the executables that are missing.
#   Prints one warning per feature with the install hint of the registry. Never fails the caller's change: it only
#   returns 3 so the caller can show a summary.
# @arg $1 string Profile name.
# @arg $2 string Group name.
# @arg $@ string Optional feature keys; default: every feature of the group that is in effect.
# @exitcode 0 Nothing missing.
# @exitcode 3 Something is missing.
# @example
#   _shell::nvim::preset_report work lang lang.python lang.go
#
_shell::nvim::preset_report() {
	local profile="$1" group="$2" rec key missing hint rc=0 keys
	shift 2
	keys="$*"
	local given="$#"
	[ -n "$keys" ] || keys="$(_shell::nvim::preset_keys "$group")"
	for key in $(_shell::nvim::words "$keys"); do
		rec="$(_shell::nvim::feature_record "$key")" || continue
		if [ "$given" -eq 0 ]; then _shell::nvim::feature_effective "$profile" "$key" "$rec" || continue; fi
		missing="$(_shell::nvim::feature_missing "$rec" | tr '\n' ' ')"
		[ -n "${missing% }" ] || continue
		hint="$(_shell::nvim::rec_field "$rec" 15)"
		shell::logger::warn "$key needs ${missing% } on this machine${hint:+ ($hint)}."
		rc="$RETURN_NOT_FOUND"
	done
	return "$rc"
}

# @internal
# @description Print one line per feature of a group: state, key, missing executables, description.
# @arg $1 string Profile name.
# @arg $2 string Group name.
# @arg $3 string `all` (default) or `enabled`.
# @stdout The table.
# @exitcode 0 Always.
# @example
#   _shell::nvim::preset_table work lang all
#
_shell::nvim::preset_table() {
	local rec key st missing only="${3:-all}"
	printf '%-5s %-22s %-18s %s\n' "STATE" "FEATURE" "MISSING" "DESCRIPTION"
	while IFS= read -r rec; do
		[ -n "$rec" ] || continue
		[ "$(_shell::nvim::rec_field "$rec" 3)" = "$2" ] || continue
		key="$(_shell::nvim::rec_field "$rec" 2)"
		st="$(_shell::nvim::flag_state "$1" "$key" "$rec")"
		[ "$only" != "enabled" ] || [ "$st" = "on" ] || continue
		missing="$(_shell::nvim::feature_missing "$rec" | tr '\n' ',')"
		printf '%-5s %-22s %-18s %s\n' "$st" "$key" "${missing%,}" "$(_shell::nvim::rec_field "$rec" 4)"
	done <<EOF
$(_shell::nvim::registry feature)
EOF
}

# @internal
# @description Resolve the profile argument the way every preset function does: default profile, name check.
# @arg $1 string Profile name or empty.
# @stdout The canonical profile name.
# @exitcode 0 Resolved.
# @exitcode 2 Invalid name.
# @example
#   profile="$(_shell::nvim::preset_profile "$profile")" || return $?
#
_shell::nvim::preset_profile() {
	local p
	p="$(_shell::nvim::resolve_profile "${1-}")"
	_shell::nvim::appname "$p" >/dev/null || return "$RETURN_INVALID"
	_shell::nvim::profile_name "$p"
}

# @internal
# @description Turn the names a preset command received into feature keys of the group, or fail on the first unknown
#   one. `all` selects the whole group.
# @arg $1 string Group name.
# @arg $2 string Names separated by spaces or commas.
# @stdout Feature keys, one per line.
# @exitcode 0 Resolved.
# @exitcode 3 A name is not a preset of the group.
# @example
#   keys="$(_shell::nvim::preset_resolve lang "python go")" || return $?
#
_shell::nvim::preset_resolve() {
	local g="$1" n k
	for n in $(_shell::nvim::words "${2-}"); do
		if [ "$n" = "all" ]; then
			_shell::nvim::preset_keys "$g"
			continue
		fi
		k="$(_shell::nvim::preset_key "$g" "$n")" || {
			shell::logger::error "Unknown $g preset '$n'. Available: $(_shell::nvim::preset_keys "$g" | sed "s/^$g\\.//" | tr '\n' ' ')"
			return "$RETURN_NOT_FOUND"
		}
		printf '%s\n' "$k"
	done
}

# @internal
# @description Print a warning when enabled features of the profile claim the same key. Never fails.
# @arg $1 string Profile name.
# @exitcode 0 Always.
# @example
#   _shell::nvim::preset_conflict_note work
#
_shell::nvim::preset_conflict_note() {
	[ "${dry_run-}" = "true" ] && return 0
	shell::nvim::keymap::conflicts --profile "$1" -q || true
	return 0
}
