#!/usr/bin/env bash
# @file nvim/ide.sh
# @brief IDE mode components and presets: file tree, terminal panel, buffer tabs, statusline, diagnostics, git, sessions, project root.
# @description
#   Every IDE component is a registry feature (`ide.tree`, `ide.terminal`, `ide.buffers`, `ide.diagnostics`,
#   `ide.sessions`, `ide.root`) with its own flag, description and default Vim-style keys, so the flags, dependencies,
#   managed Lua layer, fzf picker and keymap conflict check all come from `shell::nvim::feature::*`. The statusline
#   (`ui.statusline`) and git (`tools.git`: gitsigns and lazygit) are the starter config's own features and are reused.
#   A preset is a named set of components:
#
#     minimal    ide.tree, ui.statusline
#     standard   minimal + ide.terminal, ide.buffers, ide.sessions
#     full       standard + ide.diagnostics, ide.root, tools.git
#
#   `shell::nvim::ide::apply` enables the members of a preset and switches the other `ide.*` components off (the shared
#   `ui.statusline` and `tools.git` are only ever switched on). The choice is remembered per profile in
#   `~/.shell-config/nvim/profiles/<profile>/ide.conf`. `shell::nvim::project::open` opens a project in that workspace.

# @internal
# @description Print the feature keys of an IDE preset, one per line.
# @arg $1 string Preset name (`minimal`, `standard`, `full`).
# @stdout Feature keys.
# @exitcode 0 Known preset.
# @exitcode 3 Unknown preset.
# @example
#   _shell::nvim::ide_preset_keys standard
#
_shell::nvim::ide_preset_keys() {
	case "${1-}" in
	minimal) _shell::nvim::words "$SHELL_NVIM_IDE_PRESET_MINIMAL" ;;
	standard) _shell::nvim::words "$SHELL_NVIM_IDE_PRESET_STANDARD" ;;
	full) _shell::nvim::words "$SHELL_NVIM_IDE_PRESET_FULL" ;;
	*) return "$RETURN_NOT_FOUND" ;;
	esac
}

# @internal
# @description Print every IDE component: the `ide` group plus the reused statusline and git features.
# @stdout Feature keys.
# @exitcode 0 Always.
# @example
#   _shell::nvim::ide_components
#
_shell::nvim::ide_components() {
	_shell::nvim::preset_keys ide
	_shell::nvim::preset_keys nav
	_shell::nvim::preset_keys gitview
	_shell::nvim::preset_keys perf
	printf '%s\n' ui.statusline tools.git
}

# @internal
# @description Print the path of a profile's IDE preset file.
# @arg $1 string Profile name.
# @stdout The path.
# @exitcode 0 Success.
# @exitcode 2 Invalid profile name.
# @example
#   file="$(_shell::nvim::ide_conf_file work)"
#
_shell::nvim::ide_conf_file() {
	_shell::nvim::appname "${1-}" >/dev/null || return "$RETURN_INVALID"
	printf '%s/%s/ide.conf\n' "$SHELL_NVIM_PROFILES_DIR" "$(_shell::nvim::profile_name "$1")"
}

# @internal
# @description Print the IDE preset of a profile: the one saved by `apply`, else SHELL_NVIM_IDE_PRESET, else `standard`.
# @arg $1 string Profile name.
# @stdout The preset name.
# @exitcode 0 Always.
# @example
#   preset="$(_shell::nvim::ide_current work)"
#
_shell::nvim::ide_current() {
	local file p=""
	file="$(_shell::nvim::ide_conf_file "$1")" || return "$RETURN_INVALID"
	[ -f "$file" ] && p="$(sed -n 's/^preset=//p' "$file" | tail -n 1)"
	_shell::nvim::ide_preset_keys "$p" >/dev/null 2>&1 || p="$SHELL_NVIM_IDE_PRESET"
	_shell::nvim::ide_preset_keys "$p" >/dev/null 2>&1 || p="standard"
	printf '%s\n' "$p"
}

# @internal
# @description Tell whether fzf is usable, trying the library's installer once when it is missing.
# @exitcode 0 fzf is available.
# @exitcode 3 fzf is missing and could not be installed.
# @example
#   _shell::nvim::fzf_ready || return $?
#
_shell::nvim::fzf_ready() {
	shell::command::exists fzf || shell::dependency::fzf::ensure || true
	shell::command::exists fzf || return "$RETURN_NOT_FOUND"
}

# @internal
# @description Generate `lua/shell_managed/ide.lua`: the session folder and the root markers the IDE specs read at run
#   time. Written only while an IDE component is in effect, so a profile without IDE mode gets no extra file. Called by
#   the managed-layer generator. Uses the caller's dry_run.
# @arg $1 string Profile name.
# @exitcode 0 Written, unchanged, skipped, or dry-run.
# @exitcode 1 The write failed.
# @example
#   _shell::nvim::ide_lua_write work
#
_shell::nvim::ide_lua_write() {
	local profile="$1" cfg key active="" dir app m markers="" content rc=0
	cfg="$(_shell::nvim::profile_dir "$profile" config)" || return "$RETURN_INVALID"
	[ -f "$cfg/init.lua" ] || [ -f "$cfg/init.vim" ] || return 0
	for key in $(_shell::nvim::preset_keys ide); do
		_shell::nvim::feature_effective "$profile" "$key" && active="yes"
	done
	[ -n "$active" ] || { _shell::nvim::ide_runtime_active "$profile" && active="yes"; }
	[ -n "$active" ] || return 0
	app="$(_shell::nvim::appname "$profile")" || return "$RETURN_INVALID"
	dir="$SHELL_NVIM_IDE_SESSION_DIR/$app"
	case "$dir" in *[\"\\]* | *"
"*) dir="" ;; esac
	for m in $(_shell::nvim::words "$SHELL_NVIM_IDE_ROOT_MARKERS"); do
		case "$m" in
		*[!A-Za-z0-9._-]*) shell::logger::warn "Ignoring the root marker '$m': use letters, digits, . _ - only." ;;
		*) markers="$markers\"$m\", " ;;
		esac
	done
	content="-- GENERATED by shell::nvim (shell::nvim::feature::sync). Settings of the IDE components: sessions are kept inside ~/.shell-config so they are part of a backup.
return {"
	[ -z "$dir" ] || content="$content
  session_dir = \"$dir\","
	local lib="$SHELL_SRC_DIR/shell.sh"
	case "$lib" in *[\"\\]* | *"
"*) lib="" ;; esac
	[ -z "$lib" ] || content="$content
  lib = \"$lib\","
	content="$content
  root_markers = { ${markers%, } },
$(_shell::nvim::limits_lua)
}"
	_shell::nvim::write_managed "$cfg/lua/shell_managed/ide.lua" "$content" || rc=$?
	[ "$rc" -eq 0 ] || [ "$rc" -eq "$RETURN_EXISTS" ] || return "$rc"
	return 0
}

# @description List the IDE components with their state, the smallest preset that includes them, and a description.
#   Shows the profile's preset on top. The statusline and git rows are the starter config's own features.
# @option -h | --help Show help and return.
# @option --profile Profile (default: the active one).
# @option --enabled Only the enabled components.
# @exitcode 0 Printed.
# @exitcode 2 Invalid option.
# @example
#   shell::nvim::ide::list
#   shell::nvim::ide::list --profile work --enabled
#
shell::nvim::ide::list() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "List the IDE components"
		shell::logger::usage "shell::nvim::ide::list [--profile P] [--enabled]"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--enabled" "Only the enabled components"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::ide::list --enabled"
		return "$RETURN_SUCCESS"
	fi
	local profile="" only="all" key rec st from p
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
		--enabled) only="enabled" ;;
		*)
			shell::logger::error "Unknown option: $1"
			return "$RETURN_INVALID"
			;;
		esac
		shift
	done
	profile="$(_shell::nvim::preset_profile "$profile")" || return $?
	printf 'IDE preset of profile %s: %s\n' "$profile" "$(_shell::nvim::ide_current "$profile")"
	printf '%-5s %-18s %-9s %s\n' "STATE" "COMPONENT" "FROM" "DESCRIPTION"
	for key in $(_shell::nvim::ide_components); do
		rec="$(_shell::nvim::feature_record "$key")" || continue
		st="$(_shell::nvim::flag_state "$profile" "$key" "$rec")"
		[ "$only" != "enabled" ] || [ "$st" = "on" ] || continue
		from="-"
		for p in full standard minimal; do
			_shell::nvim::ide_preset_keys "$p" | grep -qx "$key" && from="$p"
		done
		printf '%-5s %-18s %-9s %s\n' "$st" "$key" "$from" "$(_shell::nvim::rec_field "$rec" 4)"
	done
	return "$RETURN_SUCCESS"
}

# @description Apply an IDE preset to a profile: enable its components, switch the other `ide.*` components off, make the
#   statusline follow the active theme when a theme is on, and remember the preset in the profile's `ide.conf`.
#   `minimal` is the tree and the statusline, `standard` adds the terminal, buffer tabs and sessions, `full` adds the
#   diagnostics panel, root detection and git. The shared statusline and git features are never switched off. Keymap
#   conflicts with language, search, AI and core keys are listed afterwards.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print what would change and write nothing.
# @option -y | --yes Do not ask for confirmation.
# @option -q | --quiet Print only warnings and errors.
# @option --profile Profile (default: the active one).
# @option --sync Also run the headless plugin sync.
# @arg $1 string Preset: minimal, standard or full.
# @exitcode 0 Applied.
# @exitcode 2 Invalid option, or no preset given.
# @exitcode 3 Unknown preset.
# @exitcode 7 `ide.conf` exists and is not generated: the flags were changed, the preset name was not saved.
# @exitcode 9 Declined.
# @example
#   shell::nvim::ide::apply standard
#   shell::nvim::ide::apply full --profile work -n
#
shell::nvim::ide::apply() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Apply an IDE preset: minimal, standard or full"
		shell::logger::usage "shell::nvim::ide::apply [-n] [-y] [-q] [--profile P] [--sync] <minimal|standard|full>"
		shell::logger::option "-n, --dry-run" "Print what would change and write nothing"
		shell::logger::option "-y, --yes" "Do not ask for confirmation"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--sync" "Also run the headless plugin sync"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::note "minimal: tree + statusline. standard: + terminal, buffers, sessions. full: + diagnostics, root, git."
		shell::logger::example "shell::nvim::ide::apply standard --profile work"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" sync="false" name=""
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
		--sync) sync="true" ;;
		-*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		*)
			[ -z "$name" ] || {
				shell::logger::error "Give one preset only (got '$name' and '$1')."
				return "$RETURN_INVALID"
			}
			name="$1"
			;;
		esac
		shift
	done
	[ -n "$name" ] || {
		shell::logger::error "Name a preset: minimal, standard or full."
		return "$RETURN_INVALID"
	}
	_shell::nvim::ide_preset_keys "$name" >/dev/null || {
		shell::logger::error "Unknown IDE preset '$name'. Available: minimal standard full"
		return "$RETURN_NOT_FOUND"
	}
	profile="$(_shell::nvim::preset_profile "$profile")" || return $?

	local members="" key line follow="" t rec rc=0 file
	local -a on_args=() off_args=() common=(--profile "$profile")
	[ "$dry_run" = "true" ] && common+=(-n)
	[ "$yes" = "true" ] && common+=(-y)
	[ "$quiet" = "true" ] && common+=(-q)
	members="$(_shell::nvim::ide_preset_keys "$name")"
	while IFS= read -r line; do [ -n "$line" ] && on_args+=("$line"); done <<EOF
$members
EOF
	for key in $(_shell::nvim::preset_keys ide) $(_shell::nvim::preset_keys nav) $(_shell::nvim::preset_keys gitview) $(_shell::nvim::preset_keys perf); do
		printf '%s\n' "$members" | grep -qx "$key" && continue
		rec="$(_shell::nvim::feature_record "$key")" || continue
		[ "$(_shell::nvim::flag_state "$profile" "$key" "$rec")" = "on" ] && off_args+=("$key")
	done
	# The statusline follows the active theme when a theme is on (theme integration), unless that is already so.
	if printf '%s\n' "$members" | grep -qx ui.statusline; then
		for t in $(_shell::nvim::preset_keys theme); do
			[ "$t" = "theme.statusline_follow" ] && continue
			[ "$(_shell::nvim::flag_state "$profile" "$t")" = "on" ] && follow="yes"
		done
		if [ -n "$follow" ] && [ "$(_shell::nvim::flag_state "$profile" theme.statusline_follow 2>/dev/null)" = "off" ]; then
			on_args+=(theme.statusline_follow)
		fi
	fi
	if [ "${#off_args[@]}" -gt 0 ]; then
		shell::nvim::feature::enable "${common[@]}" "${on_args[@]}" || return $?
		[ "$sync" = "true" ] && common+=(--sync)
		shell::nvim::feature::disable "${common[@]}" "${off_args[@]}" || return $?
	else
		[ "$sync" = "true" ] && common+=(--sync)
		shell::nvim::feature::enable "${common[@]}" "${on_args[@]}" || return $?
	fi
	file="$(_shell::nvim::ide_conf_file "$profile")" || return $?
	_shell::nvim::write_managed "$file" "# GENERATED by shell::nvim (shell::nvim::ide::apply). The IDE preset of this profile: minimal, standard or full.
preset=$name" || rc=$?
	[ "$rc" -eq 0 ] || return "$rc"
	_shell::nvim::ok "IDE preset '$name' applied to profile '$profile'."
	_shell::nvim::preset_conflict_note "$profile"
	return "$RETURN_SUCCESS"
}

# @description Pick an IDE preset with fzf and apply it. Without fzf it lists the presets and how to apply one directly.
# @option -h | --help Show help and return.
# @option -n | --dry-run Choose, but only print what would change.
# @option -y | --yes Do not ask for confirmation.
# @option --profile Profile (default: the active one).
# @option --sync Also run the headless plugin sync.
# @exitcode 0 Applied, or left the picker.
# @exitcode 2 Invalid option.
# @exitcode 3 fzf is missing and could not be installed.
# @exitcode 9 Declined.
# @example
#   shell::nvim::ide::preset_fzf
#
shell::nvim::ide::preset_fzf() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Pick an IDE preset and apply it"
		shell::logger::usage "shell::nvim::ide::preset_fzf [-n] [-y] [--profile P] [--sync]"
		shell::logger::option "-n, --dry-run" "Choose, but only print what would change"
		shell::logger::option "-y, --yes" "Do not ask for confirmation"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--sync" "Also run the headless plugin sync"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::ide::preset_fzf"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" sync="false" p tab sel cur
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
	if ! _shell::nvim::fzf_ready; then
		shell::logger::warn "fzf is not installed, so the picker cannot open. Apply a preset directly:"
		printf '  shell::nvim::ide::apply minimal    file tree + statusline\n'
		printf '  shell::nvim::ide::apply standard   minimal + terminal panel, buffer tabs, sessions\n'
		printf '  shell::nvim::ide::apply full       standard + diagnostics panel, root detection, git\n'
		return "$RETURN_NOT_FOUND"
	fi
	profile="$(_shell::nvim::preset_profile "$profile")" || return $?
	tab="$(printf '\t')"
	cur="$(_shell::nvim::ide_current "$profile")"
	sel="$(printf '%s\n' \
		"minimal${tab}minimal   tree + statusline" \
		"standard${tab}standard  minimal + terminal panel, buffer tabs, sessions" \
		"full${tab}full      standard + diagnostics panel, root detection, git" |
		shell::fzf::select --prompt="IDE preset ($profile, now $cur): " --header="Enter applies, Esc leaves" --delimiter="$tab" --with-nth=2.. --height=40%)" || return "$RETURN_SUCCESS"
	p="$(printf '%s' "$sel" | cut -f1)"
	[ -n "$p" ] || return "$RETURN_SUCCESS"
	local -a flags=(--profile "$profile")
	[ "$dry_run" = "true" ] && flags+=(-n)
	[ "$yes" = "true" ] && flags+=(-y)
	[ "$sync" = "true" ] && flags+=(--sync)
	shell::nvim::ide::apply "${flags[@]}" "$p"
}

# @description Pick single IDE components with fzf and flip them. A thin wrapper over
#   `shell::nvim::feature::fzf --group ide`.
# @option -h | --help Show help and return.
# @option -n | --dry-run Choose, but only print what would change.
# @option -y | --yes Do not ask for confirmation.
# @option --profile Profile (default: the active one).
# @option --sync Run the headless plugin sync after each change.
# @exitcode 0 Left the picker.
# @exitcode 2 Invalid option.
# @exitcode 3 fzf is missing and could not be installed.
# @example
#   shell::nvim::ide::fzf
#
shell::nvim::ide::fzf() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Pick IDE components and turn them on or off"
		shell::logger::usage "shell::nvim::ide::fzf [-n] [-y] [--profile P] [--sync]"
		shell::logger::option "-n, --dry-run" "Choose, but only print what would change"
		shell::logger::option "-y, --yes" "Do not ask for confirmation"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--sync" "Run the headless plugin sync after each change"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::ide::fzf"
		return "$RETURN_SUCCESS"
	fi
	shell::nvim::feature::fzf --group ide "$@"
}

# @description Report IDE keymaps that a language, search, AI, core or other feature also claims. This is
#   `shell::nvim::keymap::conflicts` limited to the conflicts that involve an `ide.*` component. Nothing is changed.
# @option -h | --help Show help and return.
# @option --profile Profile (default: the active one).
# @exitcode 0 No IDE conflict.
# @exitcode 2 Invalid option.
# @exitcode 7 At least one IDE conflict was found.
# @example
#   shell::nvim::ide::conflicts --profile work
#
shell::nvim::ide::conflicts() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Detect keymap conflicts that involve IDE components"
		shell::logger::usage "shell::nvim::ide::conflicts [--profile P]"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::ide::conflicts"
		return "$RETURN_SUCCESS"
	fi
	local profile="" out rc=0 mine quiet="false"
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
	profile="$(_shell::nvim::preset_profile "$profile")" || return $?
	out="$(shell::nvim::keymap::conflicts --profile "$profile" -q 2>&1)" || rc=$?
	if [ "$rc" -ne 0 ] && [ "$rc" -ne "$RETURN_EXISTS" ]; then
		printf '%s\n' "$out" >&2
		return "$rc"
	fi
	mine="$(printf '%s\n' "$out" | grep -E 'claimed by:.*(^| )ide\.' || true)"
	if [ -z "$mine" ]; then
		_shell::nvim::ok "No IDE keymap conflicts."
		return "$RETURN_SUCCESS"
	fi
	shell::logger::warn "IDE keymap conflicts (mode, key, owners): turn one feature off, or remap the key in lua/user/init.lua."
	printf '%s\n' "$mine"
	return "$RETURN_EXISTS"
}

# @description Print the keymaps of the enabled IDE components: mode, key, owner, what it does.
# @option -h | --help Show help and return.
# @option --profile Profile (default: the active one).
# @exitcode 0 Printed.
# @exitcode 2 Invalid option.
# @example
#   shell::nvim::ide::keys
#
shell::nvim::ide::keys() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "List the keymaps of the enabled IDE components"
		shell::logger::usage "shell::nvim::ide::keys [--profile P]"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::ide::keys"
		return "$RETURN_SUCCESS"
	fi
	shell::nvim::keymap::list --feature ide "$@"
}
