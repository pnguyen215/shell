#!/usr/bin/env bash
# @file nvim/uninstall.sh
# @brief Remove the Neovim binary, a profile, or the caches and state a profile leaves behind.
# @description
#   Every function asks for confirmation (a terminal, or `--yes`), supports `--dry-run`, and refuses paths that
#   are not clearly the toolkit's own: the `nvim` link is removed only when it is a symlink into the toolkit's
#   install directory, never a regular file or somebody else's install.

# @description Remove the toolkit-managed Neovim binary: the `nvim` link and the `current`/`previous` pointers.
#   The unpacked versions stay (so a reinstall is instant) unless `--purge` is given. A `nvim` that was not
#   installed by this toolkit (a package, a regular file) is never touched. Profiles are not affected.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print the actions without executing them.
# @option -y | --yes Do not ask for confirmation.
# @option -q | --quiet Print only warnings and errors.
# @option --prefix Install prefix used at install time (default SHELL_NVIM_PREFIX).
# @option --purge Also delete every unpacked version.
# @exitcode 0 Removed (or nothing to remove).
# @exitcode 1 A removal failed.
# @exitcode 2 Invalid option, or confirmation needed without a terminal.
# @exitcode 9 Declined.
# @example
#   shell::nvim::uninstall::binary
#   shell::nvim::uninstall::binary -y --purge
#
shell::nvim::uninstall::binary() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Remove the toolkit-managed Neovim binary"
		shell::logger::usage "shell::nvim::uninstall::binary [-n] [-y] [--prefix DIR] [--purge]"
		shell::logger::option "-n, --dry-run" "Print the actions without executing them"
		shell::logger::option "-y, --yes" "Do not ask for confirmation"
		shell::logger::option "--prefix" "Install prefix used at install time"
		shell::logger::option "--purge" "Also delete every unpacked version"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::uninstall::binary --purge -y"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" prefix="" purge="false"
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--prefix)
			[ "$#" -ge 2 ] || {
				shell::logger::error "--prefix needs a value"
				return "$RETURN_INVALID"
			}
			prefix="$2"
			shift
			;;
		--purge) purge="true" ;;
		*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		esac
		shift
	done
	local nv_home nv_bin
	_shell::nvim::layout "$prefix"
	local link="$nv_bin/nvim" target="" todo=""
	if [ -L "$link" ]; then
		target="$(readlink "$link" 2>/dev/null)"
		case "$target" in
		"$nv_home"/*) todo="link" ;;
		*) shell::logger::warn "$link points to $target, not to this toolkit's install: left alone." ;;
		esac
	elif [ -e "$link" ]; then
		shell::logger::warn "$link is not a toolkit symlink: left alone."
	fi
	[ -L "$nv_home/current" ] && todo="$todo current"
	[ -e "$nv_home/previous" ] && todo="$todo previous"
	[ "$purge" = "true" ] && [ -d "$nv_home/versions" ] && todo="$todo versions"
	if [ -z "$(printf '%s' "$todo" | tr -d ' ')" ]; then
		_shell::nvim::info "No toolkit-managed Neovim found under $nv_home."
		return "$RETURN_SUCCESS"
	fi
	_shell::nvim::confirm "Remove the toolkit-managed Neovim binary from $nv_home?" || return $?
	local item
	for item in $(_shell::nvim::words "$todo"); do
		case "$item" in
		link) _shell::nvim::run rm -f -- "$link" || return "$RETURN_FAILURE" ;;
		current) _shell::nvim::run rm -f -- "$nv_home/current" || return "$RETURN_FAILURE" ;;
		previous) _shell::nvim::run rm -f -- "$nv_home/previous" || return "$RETURN_FAILURE" ;;
		versions) _shell::nvim::rm_tree "$nv_home/versions" || return "$RETURN_FAILURE" ;;
		esac
	done
	if [ "$dry_run" != "true" ] && [ "$purge" = "true" ]; then
		# Drop the install directory itself when nothing else lives in it.
		rmdir "$nv_home" 2>/dev/null || true
	fi
	_shell::nvim::ok "Removed the toolkit-managed Neovim binary."
	return "$RETURN_SUCCESS"
}

# @description Delete a profile (config, data, state and cache) after archiving its config.
#   A thin wrapper over `shell::nvim::profile::delete`, kept here so every removal lives under `uninstall`.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print the actions without executing them.
# @option -y | --yes Do not ask for confirmation.
# @option --no-backup Do not archive the config first.
# @arg $1 string Profile name.
# @exitcode 0 Deleted.
# @exitcode 2 Invalid name or option.
# @exitcode 3 The profile does not exist.
# @exitcode 9 Declined.
# @example
#   shell::nvim::uninstall::profile experimental
#
shell::nvim::uninstall::profile() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Delete a profile (config, data, state and cache) after archiving its config"
		shell::logger::usage "shell::nvim::uninstall::profile [-n] [-y] [--no-backup] <name>"
		shell::logger::option "-n, --dry-run" "Print the actions without executing them"
		shell::logger::option "-y, --yes" "Do not ask for confirmation"
		shell::logger::option "--no-backup" "Do not archive the config first"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::note "Same as shell::nvim::profile::delete."
		shell::logger::example "shell::nvim::uninstall::profile experimental"
		return "$RETURN_SUCCESS"
	fi
	shell::nvim::profile::delete "$@"
}

# @description Remove the disposable files of a profile: cache and state by default; `--what` selects more.
#   The config is never removed here. Removing `data` deletes installed plugins and Mason packages (they come
#   back with `shell::nvim::plugin::restore` and `shell::nvim::tools::sync`).
# @option -h | --help Show help and return.
# @option -n | --dry-run Print the actions without executing them.
# @option -y | --yes Do not ask for confirmation.
# @option -q | --quiet Print only warnings and errors.
# @option --profile Profile (default: the active one).
# @option --all Clean every profile.
# @option --what Parts, comma or space separated: cache state data (default: cache state).
# @exitcode 0 Cleaned (or nothing to clean).
# @exitcode 1 A removal failed.
# @exitcode 2 Invalid option or part, or confirmation needed without a terminal.
# @exitcode 9 Declined.
# @example
#   shell::nvim::uninstall::clean --profile work
#   shell::nvim::uninstall::clean --all --what cache,state,data -y
#
shell::nvim::uninstall::clean() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Remove the caches, state and (optionally) plugin data of a profile"
		shell::logger::usage "shell::nvim::uninstall::clean [-n] [-y] [--profile P | --all] [--what cache,state,data]"
		shell::logger::option "-n, --dry-run" "Print the actions without executing them"
		shell::logger::option "-y, --yes" "Do not ask for confirmation"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--all" "Clean every profile"
		shell::logger::option "--what" "Parts: cache state data (default: cache state)"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::uninstall::clean --all --what cache,state"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" all="false" what="cache state"
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--profile | --what)
			[ "$#" -ge 2 ] || {
				shell::logger::error "$1 needs a value"
				return "$RETURN_INVALID"
			}
			if [ "$1" = "--profile" ]; then profile="$2"; else what="$2"; fi
			shift
			;;
		--all) all="true" ;;
		*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		esac
		shift
	done
	local kind
	for kind in $(_shell::nvim::words "$what"); do
		case "$kind" in
		cache | state | data) ;;
		*)
			shell::logger::error "Unknown part '$kind': choose from cache state data (the config is never removed here)"
			return "$RETURN_INVALID"
			;;
		esac
	done
	local profiles
	if [ "$all" = "true" ]; then
		profiles="$(_shell::nvim::list_profiles)"
	else
		profiles="$(_shell::nvim::resolve_profile "$profile")"
		_shell::nvim::appname "$profiles" >/dev/null || return "$RETURN_INVALID"
	fi
	local name dir targets=""
	while IFS= read -r name; do
		[ -n "$name" ] || continue
		for kind in $(_shell::nvim::words "$what"); do
			dir="$(_shell::nvim::profile_dir "$name" "$kind")" || continue
			{ [ -e "$dir" ] || [ -L "$dir" ]; } && targets="$targets
$dir"
		done
	done <<EOF
$profiles
EOF
	if [ -z "$(printf '%s' "$targets" | tr -d '\n ')" ]; then
		_shell::nvim::info "Nothing to clean."
		return "$RETURN_SUCCESS"
	fi
	_shell::nvim::confirm "Remove the $(printf '%s' "$what" | tr ',' ' ') of $(printf '%s' "$profiles" | tr '\n' ' ')?" || return $?
	local rc=0
	while IFS= read -r dir; do
		[ -n "$dir" ] || continue
		_shell::nvim::rm_tree "$dir" || rc="$RETURN_FAILURE"
	done <<EOF
$targets
EOF
	[ "$rc" -eq 0 ] && _shell::nvim::ok "Cleaned."
	return "$rc"
}
