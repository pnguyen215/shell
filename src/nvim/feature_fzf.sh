#!/usr/bin/env bash
# @file nvim/feature_fzf.sh
# @brief fzf picker for the Neovim feature flags: mark features, flip them, see the list again.

# @description Pick features and flip them. The list shows each feature's state, group and description; the preview
#   pane adds what it needs and which plugins it controls. Tab marks several, Enter toggles the marked ones through
#   `shell::nvim::feature::toggle` (so dependencies and exclusive groups are handled and confirmed as usual), and the list
#   comes back with the new states. Esc or Ctrl-C leaves. Changes apply at the next Neovim start.
# @option -h | --help Show help and return.
# @option -n | --dry-run Choose, but only print what would change.
# @option -y | --yes Do not ask for confirmation when a toggle needs other features.
# @option --profile Profile (default: the active one).
# @option --group Only this group.
# @option --sync Run the headless plugin sync after each change.
# @exitcode 0 Left the picker.
# @exitcode 2 Invalid option.
# @exitcode 3 fzf is missing and could not be installed.
# @example
#   shell::nvim::feature::fzf
#   shell::nvim::feature::fzf --group lsp --profile work
#
shell::nvim::feature::fzf() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Pick Neovim features and turn them on or off"
		shell::logger::usage "shell::nvim::feature::fzf [-n] [-y] [--profile P] [--group G] [--sync]"
		shell::logger::option "-n, --dry-run" "Choose, but only print what would change"
		shell::logger::option "-y, --yes" "Do not ask for confirmation when a toggle needs other features"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--group" "Only this group"
		shell::logger::option "--sync" "Run the headless plugin sync after each change"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::note "Tab marks several features; Enter flips the marked ones."
		shell::logger::example "shell::nvim::feature::fzf --group lsp"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" group="" sync="false"
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--profile | --group)
			[ "$#" -ge 2 ] || {
				shell::logger::error "$1 needs a value"
				return "$RETURN_INVALID"
			}
			if [ "$1" = "--profile" ]; then profile="$2"; else group="$2"; fi
			shift
			;;
		--sync) sync="true" ;;
		*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		esac
		shift
	done
	shell::dependency::fzf::ensure || return "$RETURN_NOT_FOUND"
	profile="$(_shell::nvim::resolve_profile "$profile")"
	_shell::nvim::appname "$profile" >/dev/null || return "$RETURN_INVALID"
	profile="$(_shell::nvim::profile_name "$profile")"

	local work tab rows rec key st g desc sel line req plugins
	tab="$(printf '\t')"
	work="$(mktemp -d "$(shell::os::temp_dir)/shell-nvim-feat.XXXXXX")" || return "$RETURN_FAILURE"
	printf '#!/bin/sh\ncat %s/"$1" 2>/dev/null\n' "$(_shell::conf::sq "$work")" >"$work/preview.sh"
	local -a flags=(--profile "$profile")
	[ "$dry_run" = "true" ] && flags+=(-n)
	[ "$yes" = "true" ] && flags+=(-y)
	[ "$sync" = "true" ] && flags+=(--sync)
	local last=""
	while true; do
		rows=""
		while IFS= read -r rec; do
			[ -n "$rec" ] || continue
			key="$(_shell::nvim::rec_field "$rec" 2)"
			g="$(_shell::nvim::rec_field "$rec" 3)"
			[ -z "$group" ] || [ "$g" = "$group" ] || continue
			st="$(_shell::nvim::flag_state "$profile" "$key" "$rec")"
			desc="$(_shell::nvim::rec_field "$rec" 4)"
			req="$(_shell::nvim::rec_field "$rec" 6)"
			plugins="$(_shell::nvim::rec_field "$rec" 8)"
			{
				printf '%s  [%s]\n\n%s\n\n' "$key" "$st" "$desc"
				printf 'Group: %s\nDefault: %s\n' "$g" "$(_shell::nvim::rec_field "$rec" 5)"
				[ -n "$req" ] && printf 'Needs: %s\n' "$(printf '%s' "$req" | tr ',' ' ')"
				[ -n "$plugins" ] && printf 'Plugins: %s\n' "$(printf '%s' "$plugins" | tr ',' ' ')"
				[ -n "$(_shell::nvim::rec_field "$rec" 14)" ] && printf 'Toolchain: %s (missing here: %s)\n' "$(_shell::nvim::rec_field "$rec" 14 | tr ',' ' ')" "$(_shell::nvim::feature_missing "$rec" | tr '\n' ' ' | sed 's/ $//; s/^$/none/')"
				[ -n "$(_shell::nvim::rec_field "$rec" 15)" ] && printf 'Hint: %s\n' "$(_shell::nvim::rec_field "$rec" 15)"
				[ -n "$(_shell::nvim::rec_field "$rec" 13)" ] && printf 'Keys:\n%s\n' "$(_shell::nvim::rec_field "$rec" 13 | tr ';' '\n' | sed 's/^/  /')"
				printf '\nEnter flips it. Without the menu: shell::nvim::feature::toggle %s\n' "$key"
			} >"$work/$key"
			rows="$rows
$key$tab$(printf '%-3s' "$st")  $(printf '%-22s' "$key") $desc"
		done <<EOF
$(_shell::nvim::registry feature)
EOF
		if [ -z "${rows#?}" ]; then
			shell::logger::info "No features in group '$group'."
			break
		fi
		sel="$(printf '%s\n' "${rows#?}" | shell::fzf::select --multi --prompt="Features ($profile): " --header="Tab marks, Enter flips, Esc leaves" --delimiter="$tab" --with-nth=2.. "--preview=sh $(_shell::conf::sq "$work/preview.sh") {1}" --preview-window="right:50%:wrap" --height=70% --initial "$last" --initial-field 1)" || break
		local -a picked=()
		while IFS= read -r line; do
			[ -n "$line" ] && picked+=("$(printf '%s' "$line" | cut -f1)")
		done <<EOF
$sel
EOF
		[ "${#picked[@]}" -gt 0 ] || break
		last="${picked[0]}"
		shell::nvim::feature::toggle "${flags[@]}" "${picked[@]}" || shell::logger::warn "Nothing was changed."
		[ "$dry_run" = "true" ] && break
	done
	rm -rf "$work"
	return "$RETURN_SUCCESS"
}
