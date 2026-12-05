#!/usr/bin/env bash
# @file nvim/theme.sh
# @brief Colour themes for the Neovim config: list, apply, current, reset and an fzf picker.
# @description
#   A theme is a feature of the registry (`theme.<name>`, group `theme`, exclusive): turning one on turns the others off,
#   so the choice lives in the profile's `features.conf` like every other flag. The managed Lua layer adds the theme's
#   plugin spec and applies its colorscheme once every plugin has loaded, so it also wins over the colorscheme of the
#   starter config. With no theme on, your config's own colorscheme is used. Shipped themes: dracula, monokai (the
#   Sublime Text look), tokyonight, catppuccin, gruvbox, onedark and nord; add more in a registry drop-in.
#   `theme.statusline_follow` (off by default) makes lualine follow the theme.

# @internal
# @description Print the theme records (features of group `theme` that name a colorscheme).
# @stdout Feature records.
# @exitcode 0 Always.
# @example
#   _shell::nvim::theme_records
#
_shell::nvim::theme_records() {
	_shell::nvim::registry feature | awk -F'\t' '$3 == "theme" && $11 != ""'
}

# @internal
# @description Turn a theme name (`dracula` or `theme.dracula`) into its feature key and check that it exists.
# @arg $1 string The name.
# @stdout The feature key.
# @exitcode 0 Found.
# @exitcode 2 Empty or malformed name.
# @exitcode 3 Not a registered theme.
# @example
#   key="$(_shell::nvim::theme_key dracula)" || return $?
#
_shell::nvim::theme_key() {
	local n="${1-}"
	case "$n" in
	'' | *[!A-Za-z0-9._-]*)
		shell::logger::error "Invalid theme name '$n'."
		return "$RETURN_INVALID"
		;;
	esac
	n="${n#theme.}"
	if ! _shell::nvim::theme_records | awk -F'\t' -v k="theme.$n" '$2 == k { f = 1 } END { exit !f }'; then
		shell::logger::error "Unknown theme '$n'. Available: $(_shell::nvim::theme_records | cut -f2 | sed 's/^theme\.//' | tr '\n' ' ')"
		return "$RETURN_NOT_FOUND"
	fi
	printf 'theme.%s\n' "$n"
}

# @internal
# @description Print the name of the active theme of a profile (empty when none is on).
# @arg $1 string Profile name.
# @stdout The name without the `theme.` prefix.
# @exitcode 0 Always.
# @example
#   active="$(_shell::nvim::theme_active work)"
#
_shell::nvim::theme_active() {
	local rec key
	while IFS= read -r rec; do
		[ -n "$rec" ] || continue
		key="$(_shell::nvim::rec_field "$rec" 2)"
		if [ "$(_shell::nvim::flag_state "$1" "$key" "$rec")" = "on" ]; then
			printf '%s\n' "${key#theme.}"
			return 0
		fi
	done <<EOF
$(_shell::nvim::theme_records)
EOF
	return 0
}

# @description List the themes with a one-line description; the active one is marked.
# @option -h | --help Show help and return.
# @option --profile Profile (default: the active one).
# @option --names Print only the names.
# @stdout The table.
# @exitcode 0 Success.
# @exitcode 2 Invalid option.
# @example
#   shell::nvim::theme::list
#
shell::nvim::theme::list() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "List the Neovim themes"
		shell::logger::usage "shell::nvim::theme::list [--profile P] [--names]"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--names" "Print only the names"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::theme::list"
		return "$RETURN_SUCCESS"
	fi
	local profile="" names="false" rec key active mark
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
		--names) names="true" ;;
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
	active="$(_shell::nvim::theme_active "$profile")"
	[ "$names" = "true" ] || printf '%-2s %-12s %s\n' "" "THEME" "DESCRIPTION"
	while IFS= read -r rec; do
		[ -n "$rec" ] || continue
		key="$(_shell::nvim::rec_field "$rec" 2)"
		if [ "$names" = "true" ]; then
			printf '%s\n' "${key#theme.}"
			continue
		fi
		mark=" "
		[ "${key#theme.}" = "$active" ] && mark="*"
		printf '%-2s %-12s %s\n' "$mark" "${key#theme.}" "$(_shell::nvim::rec_field "$rec" 4)"
	done <<EOF
$(_shell::nvim::theme_records)
EOF
	return "$RETURN_SUCCESS"
}

# @description Apply a theme: turn its feature on (the others off), write the managed theme config and install the
#   plugin with a headless sync. The choice is kept in the profile's `features.conf`. Without a Neovim to run, or with
#   `--no-sync`, the plugin installs at the next Neovim start.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print what would change and write nothing.
# @option -q | --quiet Print only warnings and errors.
# @option --profile Profile (default: the active one).
# @option --no-sync Do not run the headless plugin sync.
# @arg $1 string Theme name, for example dracula or monokai.
# @exitcode 0 Applied (or already active).
# @exitcode 1 The flag file could not be written.
# @exitcode 2 Invalid option or name.
# @exitcode 3 Unknown theme.
# @example
#   shell::nvim::theme::apply dracula
#   shell::nvim::theme::apply monokai --profile work --no-sync
#
shell::nvim::theme::apply() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Apply a Neovim theme (installs its plugin if needed)"
		shell::logger::usage "shell::nvim::theme::apply [-n] [--profile P] [--no-sync] <theme>"
		shell::logger::option "-n, --dry-run" "Print what would change and write nothing"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--no-sync" "Do not run the headless plugin sync"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::theme::apply dracula"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" sync="true" name=""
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
		--no-sync) sync="false" ;;
		-*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		*)
			[ -z "$name" ] || {
				shell::logger::error "Only one theme can be applied."
				return "$RETURN_INVALID"
			}
			name="$1"
			;;
		esac
		shift
	done
	[ -n "$name" ] || {
		shell::logger::error "A theme name is required (list them with: shell::nvim::theme::list)."
		return "$RETURN_INVALID"
	}
	local key rc
	key="$(_shell::nvim::theme_key "$name")"
	rc=$?
	[ "$rc" -eq 0 ] || return "$rc"
	profile="$(_shell::nvim::resolve_profile "$profile")"
	_shell::nvim::appname "$profile" >/dev/null || return "$RETURN_INVALID"
	profile="$(_shell::nvim::profile_name "$profile")"
	local -a common=(--profile "$profile" -y)
	[ "$dry_run" = "true" ] && common+=(-n)
	[ "$quiet" = "true" ] && common+=(-q)
	shell::nvim::feature::enable "${common[@]}" "$key" || return $?
	if [ "$sync" = "true" ]; then
		if [ "$dry_run" = "true" ]; then
			shell::nvim::plugin::sync -n --profile "$profile"
		elif ! shell::nvim::plugin::sync --profile "$profile" >/dev/null 2>&1; then
			shell::logger::warn "Could not install the plugin now; it is installed at the next Neovim start."
		fi
	fi
	return "$RETURN_SUCCESS"
}

# @description Print the name of the active theme of a profile, or `none` when the config's own colorscheme is used.
# @option -h | --help Show help and return.
# @option --profile Profile (default: the active one).
# @stdout The theme name.
# @exitcode 0 Success.
# @exitcode 2 Invalid option.
# @example
#   shell::nvim::theme::current
#
shell::nvim::theme::current() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Print the active Neovim theme"
		shell::logger::usage "shell::nvim::theme::current [--profile P]"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::theme::current"
		return "$RETURN_SUCCESS"
	fi
	local profile="" active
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
	active="$(_shell::nvim::theme_active "$profile")"
	printf '%s\n' "${active:-none}"
}

# @description Turn the managed theme off, so the config's own colorscheme is used again. The theme plugin stays
#   installed until `shell::nvim::plugin::clean` or a sync removes it.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print what would change and write nothing.
# @option -q | --quiet Print only warnings and errors.
# @option --profile Profile (default: the active one).
# @exitcode 0 Done (or no theme was active).
# @exitcode 1 The flag file could not be written.
# @exitcode 2 Invalid option.
# @example
#   shell::nvim::theme::reset
#
shell::nvim::theme::reset() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Go back to the config's own colorscheme"
		shell::logger::usage "shell::nvim::theme::reset [-n] [--profile P]"
		shell::logger::option "-n, --dry-run" "Print what would change and write nothing"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::theme::reset"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" active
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
		*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		esac
		shift
	done
	profile="$(_shell::nvim::resolve_profile "$profile")"
	_shell::nvim::appname "$profile" >/dev/null || return "$RETURN_INVALID"
	profile="$(_shell::nvim::profile_name "$profile")"
	active="$(_shell::nvim::theme_active "$profile")"
	if [ -z "$active" ]; then
		_shell::nvim::info "No managed theme is active."
		return "$RETURN_SUCCESS"
	fi
	local -a common=(--profile "$profile" -y)
	[ "$dry_run" = "true" ] && common+=(-n)
	[ "$quiet" = "true" ] && common+=(-q)
	shell::nvim::feature::disable "${common[@]}" "theme.$active"
}

# @description Pick a theme with fzf: the list has a description, the preview pane tells what it looks like and which
#   plugin it installs, and Enter applies it (`shell::nvim::theme::apply`). Esc leaves without changing anything.
# @option -h | --help Show help and return.
# @option -n | --dry-run Choose, but only print what would change.
# @option --profile Profile (default: the active one).
# @option --no-sync Do not run the headless plugin sync.
# @exitcode 0 Applied, or left without a choice.
# @exitcode 2 Invalid option.
# @exitcode 3 fzf is missing and could not be installed.
# @example
#   shell::nvim::theme::fzf
#
shell::nvim::theme::fzf() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Pick a Neovim theme with a description and apply it"
		shell::logger::usage "shell::nvim::theme::fzf [-n] [--profile P] [--no-sync]"
		shell::logger::option "-n, --dry-run" "Choose, but only print what would change"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--no-sync" "Do not run the headless plugin sync"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::theme::fzf"
		return "$RETURN_SUCCESS"
	fi
	local profile="" dry_run="false" nosync="false"
	local -a pass=()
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
		-n | --dry-run) dry_run="true" ;;
		--no-sync) nosync="true" ;;
		*)
			shell::logger::error "Unknown option: $1"
			return "$RETURN_INVALID"
			;;
		esac
		shift
	done
	shell::dependency::fzf::ensure || return "$RETURN_NOT_FOUND"
	profile="$(_shell::nvim::resolve_profile "$profile")"
	_shell::nvim::appname "$profile" >/dev/null || return "$RETURN_INVALID"
	profile="$(_shell::nvim::profile_name "$profile")"
	local work tab rows rec key name active sel plugins
	tab="$(printf '\t')"
	work="$(mktemp -d "$(shell::os::temp_dir)/shell-nvim-theme.XXXXXX")" || return "$RETURN_FAILURE"
	printf '#!/bin/sh\ncat %s/"$1" 2>/dev/null\n' "$(_shell::conf::sq "$work")" >"$work/preview.sh"
	active="$(_shell::nvim::theme_active "$profile")"
	rows=""
	while IFS= read -r rec; do
		[ -n "$rec" ] || continue
		key="$(_shell::nvim::rec_field "$rec" 2)"
		name="${key#theme.}"
		plugins="$(_shell::nvim::rec_field "$rec" 8 | tr ',' ' ')"
		{
			printf '%s\n\n%s\n\n' "$name" "$(_shell::nvim::rec_field "$rec" 4)"
			printf 'Colorscheme: %s\nPlugin: %s\n' "$(_shell::nvim::rec_field "$rec" 11)" "$plugins"
			[ "$name" = "$active" ] && printf '\nThis is the active theme.\n'
			printf '\nEnter applies it to profile %s and installs the plugin if needed.\n' "$profile"
		} >"$work/$name"
		rows="$rows
$name$tab$([ "$name" = "$active" ] && printf '* ' || printf '  ')$(printf '%-12s' "$name") $(_shell::nvim::rec_field "$rec" 4)"
	done <<EOF
$(_shell::nvim::theme_records)
EOF
	sel="$(printf '%s\n' "${rows#?}" | shell::fzf::select --prompt="Theme ($profile): " --header="Active: ${active:-none}" --delimiter="$tab" --with-nth=2.. "--preview=sh $(_shell::conf::sq "$work/preview.sh") {1}" --preview-window="right:50%:wrap" --height=60% --initial "$active" --initial-field 1)"
	local rc=$?
	rm -rf "$work"
	[ "$rc" -eq 0 ] || return "$RETURN_SUCCESS"
	name="$(printf '%s' "$sel" | cut -f1)"
	[ "$dry_run" = "true" ] && pass+=(-n)
	[ "$nosync" = "true" ] && pass+=(--no-sync)
	shell::nvim::theme::apply "${pass[@]+"${pass[@]}"}" --profile "$profile" "$name"
}
