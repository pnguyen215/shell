#!/usr/bin/env bash
# @file nvim/plugin.sh
# @brief Plugin lifecycle of a profile (lazy.nvim): sync, update, restore, clean, list and lockfile snapshots.
# @description
#   Every action runs Neovim headlessly with NVIM_APPNAME set to the profile (`+Lazy! <command>`; the `!`
#   makes lazy.nvim wait until the command is done). Output is hidden unless `--verbose` or the run fails, in
#   which case the end of it is shown.
#
#   The lockfile is `<config dir>/lazy-lock.json`. `sync` and `update` change it; `restore` makes the installed
#   plugins match it, which is how a second machine gets the same commits. Before `sync` and `update`, the
#   current lockfile is saved as a snapshot (disable with `--no-snapshot`); snapshots live under
#   SHELL_NVIM_SNAPSHOT_DIR/<app name>/ and can be restored with `shell::nvim::plugin::snapshot::restore`.

# @internal
# @description Print the lockfile path of a profile.
# @arg $1 string Profile name.
# @stdout The path.
# @exitcode 0 Success.
# @exitcode 2 Invalid profile name.
# @example
#   lock="$(_shell::nvim::lockfile work)"
#
_shell::nvim::lockfile() {
	local cfg
	cfg="$(_shell::nvim::profile_dir "${1-}" config)" || return "$RETURN_INVALID"
	printf '%s/lazy-lock.json\n' "$cfg"
}

# @internal
# @description Print the snapshot directory of a profile.
# @arg $1 string Profile name.
# @stdout The directory.
# @exitcode 0 Success.
# @exitcode 2 Invalid profile name.
# @example
#   dir="$(_shell::nvim::snapshot_dir work)"
#
_shell::nvim::snapshot_dir() {
	local app
	app="$(_shell::nvim::appname "${1-}")" || return "$RETURN_INVALID"
	printf '%s/%s\n' "$SHELL_NVIM_SNAPSHOT_DIR" "$app"
}

# @internal
# @description Run one lazy.nvim command headlessly in a profile, hiding its output unless verbose or failing.
#   Uses the caller's dry_run, verbose, quiet.
# @arg $1 string Profile name.
# @arg $2 string The lazy command: sync, update, restore, clean or install.
# @exitcode 0 Done (or dry-run).
# @exitcode 1 Neovim failed.
# @exitcode 3 nvim or the profile is missing.
# @example
#   _shell::nvim::lazy_run work sync
#
_shell::nvim::lazy_run() {
	local profile="$1" cmd="$2" log rc
	_shell::nvim::profile_exists "$profile" || {
		shell::logger::error "Profile '$profile' does not exist: create it with shell::nvim::profile::create $profile --preset standard"
		return "$RETURN_NOT_FOUND"
	}
	if [ "$dry_run" = "true" ]; then
		_shell::nvim::headless "$profile" "+Lazy! $cmd" +qa
		return "$RETURN_SUCCESS"
	fi
	_shell::nvim::info "lazy.nvim $cmd in profile '$profile'..."
	if [ "$verbose" = "true" ]; then
		_shell::nvim::headless "$profile" "+Lazy! $cmd" +qa
		rc=$?
	else
		log="$(mktemp "$(shell::os::temp_dir)/shell-nvim-lazy.XXXXXX")" || return "$RETURN_FAILURE"
		_shell::nvim::headless "$profile" "+Lazy! $cmd" +qa >"$log" 2>&1
		rc=$?
		if [ "$rc" -ne 0 ]; then
			sed "s/$(printf '\033')\[[0-9;]*m//g" "$log" | tail -n 25 >&2
		fi
		rm -f "$log"
	fi
	if [ "$rc" -eq 3 ] && ! _shell::nvim::bin >/dev/null 2>&1; then
		return "$RETURN_NOT_FOUND"
	fi
	if [ "$rc" -ne 0 ]; then
		shell::logger::error "lazy.nvim $cmd failed in profile '$profile' (exit $rc)."
		return "$RETURN_FAILURE"
	fi
	_shell::nvim::ok "lazy.nvim $cmd finished."
	return "$RETURN_SUCCESS"
}

# @internal
# @description Parse the shared options of the plugin actions and run one lazy command.
# @arg $1 string The lazy command.
# @arg $2 string `snapshot` to save the lockfile first, empty otherwise.
# @arg $@ string The public function's arguments.
# @exitcode 0 Done.
# @exitcode 1 Failed.
# @exitcode 2 Invalid option.
# @exitcode 3 nvim or the profile is missing.
# @example
#   _shell::nvim::plugin_action sync snapshot "$@"
#
_shell::nvim::plugin_action() {
	local cmd="$1" snap="$2" dry_run="false" yes="false" verbose="false" quiet="false" profile="" take="true"
	shift 2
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
		--no-snapshot) take="false" ;;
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
	if [ "$snap" = "snapshot" ] && [ "$take" = "true" ] && [ -f "$(_shell::nvim::lockfile "$profile")" ]; then
		local sargs=(--profile "$profile" --label "before-$cmd")
		[ "$dry_run" = "true" ] && sargs=(-n ${sargs[@]+"${sargs[@]}"})
		if [ "$dry_run" = "true" ]; then
			shell::nvim::plugin::snapshot ${sargs[@]+"${sargs[@]}"}
		else
			shell::nvim::plugin::snapshot -q ${sargs[@]+"${sargs[@]}"} >/dev/null || shell::logger::warn "Could not snapshot the lockfile; continuing."
		fi
	fi
	_shell::nvim::lazy_run "$profile" "$cmd"
}

# @description Install missing plugins, update the others and remove unused ones (`:Lazy sync`), headlessly.
#   The lockfile is snapshotted first (unless `--no-snapshot`) and rewritten afterwards.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print the Neovim command and run nothing.
# @option -q | --quiet Print only warnings and errors.
# @option -v | --verbose Stream lazy.nvim's output.
# @option --profile Profile (default: the active one).
# @option --no-snapshot Do not save the lockfile before syncing.
# @exitcode 0 Synced.
# @exitcode 1 Neovim failed.
# @exitcode 2 Invalid option.
# @exitcode 3 nvim or the profile is missing.
# @example
#   shell::nvim::plugin::sync --profile work
#
shell::nvim::plugin::sync() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Headless plugin sync: install missing, update, clean (lazy.nvim)"
		shell::logger::usage "shell::nvim::plugin::sync [-n] [-q] [-v] [--profile P] [--no-snapshot]"
		shell::logger::option "-n, --dry-run" "Print the command and run nothing"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--no-snapshot" "Do not save the lockfile first"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::plugin::sync --profile work"
		return "$RETURN_SUCCESS"
	fi
	_shell::nvim::plugin_action sync snapshot "$@"
}

# @description Update every plugin to its latest commit (`:Lazy update`), headlessly; the lockfile changes.
#   The lockfile is snapshotted first (unless `--no-snapshot`), so an update can be undone with
#   `shell::nvim::plugin::snapshot::restore --apply`.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print the Neovim command and run nothing.
# @option -q | --quiet Print only warnings and errors.
# @option -v | --verbose Stream lazy.nvim's output.
# @option --profile Profile (default: the active one).
# @option --no-snapshot Do not save the lockfile before updating.
# @exitcode 0 Updated.
# @exitcode 1 Neovim failed.
# @exitcode 2 Invalid option.
# @exitcode 3 nvim or the profile is missing.
# @example
#   shell::nvim::plugin::update
#
shell::nvim::plugin::update() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Headless plugin update (lazy.nvim); the lockfile is snapshotted first"
		shell::logger::usage "shell::nvim::plugin::update [-n] [-q] [-v] [--profile P] [--no-snapshot]"
		shell::logger::option "-n, --dry-run" "Print the command and run nothing"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--no-snapshot" "Do not save the lockfile first"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::plugin::update"
		return "$RETURN_SUCCESS"
	fi
	_shell::nvim::plugin_action update snapshot "$@"
}

# @description Make the installed plugins match the lockfile (`:Lazy restore`), headlessly: reproducible setups.
#   Missing plugins are installed first, so this also bootstraps a cloned config on a new machine.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print the Neovim commands and run nothing.
# @option -q | --quiet Print only warnings and errors.
# @option -v | --verbose Stream lazy.nvim's output.
# @option --profile Profile (default: the active one).
# @exitcode 0 Restored.
# @exitcode 1 Neovim failed.
# @exitcode 2 Invalid option.
# @exitcode 3 nvim or the profile is missing.
# @example
#   shell::nvim::plugin::restore --profile work
#
shell::nvim::plugin::restore() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Headless plugin restore from the lockfile (lazy.nvim)"
		shell::logger::usage "shell::nvim::plugin::restore [-n] [-q] [-v] [--profile P]"
		shell::logger::option "-n, --dry-run" "Print the commands and run nothing"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::plugin::restore --profile work"
		return "$RETURN_SUCCESS"
	fi
	# `restore` only moves installed plugins: install the missing ones first, as a fresh clone has none.
	_shell::nvim::plugin_action install "" "$@" || return $?
	_shell::nvim::plugin_action restore "" "$@"
}

# @description Remove plugins that are no longer in the config (`:Lazy clean`), headlessly.
#   Only plugin directories under the profile's data directory are touched; `sync` brings back anything wanted.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print the Neovim command and run nothing.
# @option -q | --quiet Print only warnings and errors.
# @option -v | --verbose Stream lazy.nvim's output.
# @option --profile Profile (default: the active one).
# @exitcode 0 Cleaned.
# @exitcode 1 Neovim failed.
# @exitcode 2 Invalid option.
# @exitcode 3 nvim or the profile is missing.
# @example
#   shell::nvim::plugin::clean
#
shell::nvim::plugin::clean() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Headless removal of plugins that are no longer in the config (lazy.nvim)"
		shell::logger::usage "shell::nvim::plugin::clean [-n] [-q] [-v] [--profile P]"
		shell::logger::option "-n, --dry-run" "Print the command and run nothing"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::plugin::clean"
		return "$RETURN_SUCCESS"
	fi
	_shell::nvim::plugin_action clean "" "$@"
}

# @description List the plugins pinned in the lockfile: name, branch and short commit.
# @option -h | --help Show help and return.
# @option --profile Profile (default: the active one).
# @stdout One line per plugin: `name  branch  commit`.
# @exitcode 0 Success.
# @exitcode 2 Invalid option.
# @exitcode 3 The profile has no lockfile yet (run shell::nvim::plugin::sync).
# @example
#   shell::nvim::plugin::list --profile work
#
shell::nvim::plugin::list() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "List the plugins pinned in the lockfile (name, branch, commit)"
		shell::logger::usage "shell::nvim::plugin::list [--profile P]"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::plugin::list"
		return "$RETURN_SUCCESS"
	fi
	local profile="" lock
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
	lock="$(_shell::nvim::lockfile "$profile")" || return "$RETURN_INVALID"
	[ -r "$lock" ] || {
		shell::logger::error "No lockfile at $lock: run shell::nvim::plugin::sync first."
		return "$RETURN_NOT_FOUND"
	}
	sed -n 's/^[[:space:]]*"\([^"]*\)":[[:space:]]*{[[:space:]]*"branch":[[:space:]]*"\([^"]*\)",[[:space:]]*"commit":[[:space:]]*"\([0-9a-f]\{7\}\)[0-9a-f]*".*/\1  \2  \3/p' "$lock"
}

# @description Save the profile's plugin lockfile as a timestamped snapshot (reproducible setups, undo for updates).
# @option -h | --help Show help and return.
# @option -n | --dry-run Print where the snapshot would go.
# @option -q | --quiet Print only the snapshot path.
# @option --profile Profile (default: the active one).
# @option --label A short word appended to the name (letters, digits, `.`, `_`, `-`).
# @stdout The snapshot path.
# @exitcode 0 Saved.
# @exitcode 1 The copy failed.
# @exitcode 2 Invalid option or label.
# @exitcode 3 The profile has no lockfile.
# @example
#   shell::nvim::plugin::snapshot --label stable-setup
#
shell::nvim::plugin::snapshot() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Save the plugin lockfile as a timestamped snapshot"
		shell::logger::usage "shell::nvim::plugin::snapshot [-n] [--profile P] [--label word]"
		shell::logger::option "-n, --dry-run" "Print where the snapshot would go"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--label" "A short word appended to the name"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::plugin::snapshot --label stable-setup"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" label="" lock dir dest n=1 ts
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--profile | --label)
			[ "$#" -ge 2 ] || {
				shell::logger::error "$1 needs a value"
				return "$RETURN_INVALID"
			}
			if [ "$1" = "--profile" ]; then profile="$2"; else label="$2"; fi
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
	if [ -n "$label" ]; then
		case "$label" in
		[!A-Za-z0-9]* | *[!A-Za-z0-9._-]*)
			shell::logger::error "Invalid label '$label': letters, digits, '.', '_' and '-' only"
			return "$RETURN_INVALID"
			;;
		esac
	fi
	profile="$(_shell::nvim::resolve_profile "$profile")"
	lock="$(_shell::nvim::lockfile "$profile")" || return "$RETURN_INVALID"
	dir="$(_shell::nvim::snapshot_dir "$profile")"
	[ -f "$lock" ] || {
		shell::logger::error "No lockfile at $lock: nothing to snapshot (run shell::nvim::plugin::sync first)."
		return "$RETURN_NOT_FOUND"
	}
	ts="$(_shell::nvim::timestamp)"
	dest="$dir/$ts${label:+-$label}.json"
	while [ -e "$dest" ]; do
		n=$((n + 1))
		dest="$dir/$ts${label:+-$label}-$n.json"
	done
	if [ "$dry_run" = "true" ]; then
		shell::exec::command -n cp "$lock" "$dest"
		return "$RETURN_SUCCESS"
	fi
	(umask 077 && mkdir -p "$dir") || return "$RETURN_FAILURE"
	if ! (umask 077 && cp "$lock" "$dest.part") || ! mv -f "$dest.part" "$dest"; then
		rm -f "$dest.part"
		shell::logger::error "Could not write the snapshot $dest"
		return "$RETURN_FAILURE"
	fi
	printf '%s\n' "$dest"
	return "$RETURN_SUCCESS"
}

# @description List the lockfile snapshots of a profile, oldest first.
# @option -h | --help Show help and return.
# @option --profile Profile (default: the active one).
# @stdout One snapshot id per line (the file name without `.json`).
# @exitcode 0 Success (an empty list is fine).
# @exitcode 2 Invalid option.
# @example
#   shell::nvim::plugin::snapshot::list
#
shell::nvim::plugin::snapshot::list() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "List the plugin lockfile snapshots of a profile"
		shell::logger::usage "shell::nvim::plugin::snapshot::list [--profile P]"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::plugin::snapshot::list"
		return "$RETURN_SUCCESS"
	fi
	local profile="" dir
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
	dir="$(_shell::nvim::snapshot_dir "$profile")" || return "$RETURN_INVALID"
	[ -d "$dir" ] || return "$RETURN_SUCCESS"
	find "$dir" -maxdepth 1 -name '*.json' 2>/dev/null | sed 's|.*/||; s|\.json$||' | sort
	return "$RETURN_SUCCESS"
}

# @description Restore a lockfile snapshot into the profile (the current lockfile is snapshotted first).
#   With `--apply` the plugins are then restored to match it (`shell::nvim::plugin::restore`).
# @option -h | --help Show help and return.
# @option -n | --dry-run Print the actions and change nothing.
# @option -q | --quiet Print only warnings and errors.
# @option --profile Profile (default: the active one).
# @option --apply Also run `shell::nvim::plugin::restore` afterwards.
# @arg $1 string Snapshot id from `snapshot::list`, or `latest` (default).
# @exitcode 0 Restored.
# @exitcode 1 A step failed.
# @exitcode 2 Invalid option or snapshot id.
# @exitcode 3 The snapshot does not exist.
# @example
#   shell::nvim::plugin::snapshot::restore latest --apply
#
shell::nvim::plugin::snapshot::restore() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Restore a plugin lockfile snapshot (the current lockfile is snapshotted first)"
		shell::logger::usage "shell::nvim::plugin::snapshot::restore [-n] [--profile P] [--apply] [<id>|latest]"
		shell::logger::option "-n, --dry-run" "Print the actions and change nothing"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--apply" "Also restore the plugins to match the lockfile"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::plugin::snapshot::restore latest --apply"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" apply="false" id="" lock dir src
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
		--apply) apply="true" ;;
		-*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		*) id="$1" ;;
		esac
		shift
	done
	[ -n "$id" ] || id="latest"
	case "$id" in
	[!A-Za-z0-9]* | *[!A-Za-z0-9._-]*)
		shell::logger::error "Invalid snapshot id '$id'"
		return "$RETURN_INVALID"
		;;
	esac
	profile="$(_shell::nvim::resolve_profile "$profile")"
	lock="$(_shell::nvim::lockfile "$profile")" || return "$RETURN_INVALID"
	dir="$(_shell::nvim::snapshot_dir "$profile")"
	if [ "$id" = "latest" ]; then
		id="$(shell::nvim::plugin::snapshot::list --profile "$profile" | tail -n 1)"
		[ -n "$id" ] || {
			shell::logger::error "There are no snapshots for profile '$profile'."
			return "$RETURN_NOT_FOUND"
		}
	fi
	src="$dir/$id.json"
	[ -f "$src" ] || {
		shell::logger::error "Snapshot '$id' does not exist in $dir"
		return "$RETURN_NOT_FOUND"
	}
	if [ "$dry_run" = "true" ]; then
		[ -f "$lock" ] && shell::exec::command -n cp "$lock" "$dir/<timestamp>-before-restore.json"
		shell::exec::command -n cp "$src" "$lock"
		[ "$apply" = "true" ] && shell::nvim::plugin::restore -n --profile "$profile"
		return "$RETURN_SUCCESS"
	fi
	if [ -f "$lock" ]; then
		shell::nvim::plugin::snapshot -q --profile "$profile" --label before-restore >/dev/null || {
			shell::logger::error "Could not snapshot the current lockfile: nothing was restored."
			return "$RETURN_FAILURE"
		}
	fi
	if ! cp "$src" "$lock.part" || ! mv -f "$lock.part" "$lock"; then
		rm -f "$lock.part"
		shell::logger::error "Could not write $lock"
		return "$RETURN_FAILURE"
	fi
	_shell::nvim::ok "Lockfile restored from snapshot $id."
	if [ "$apply" = "true" ]; then
		local -a rargs=(--profile "$profile")
		[ "$quiet" = "true" ] && rargs=(-q ${rargs[@]+"${rargs[@]}"})
		shell::nvim::plugin::restore ${rargs[@]+"${rargs[@]}"} || return $?
	else
		_shell::nvim::info "Next: shell::nvim::plugin::restore --profile $profile   (installs the pinned commits)"
	fi
	return "$RETURN_SUCCESS"
}
