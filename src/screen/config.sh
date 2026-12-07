#!/usr/bin/env bash
# @file screen/config.sh
# @brief Saved settings of the screenshot module: get, set, list, reset.
# @description
#   Settings live in `~/.shell-config/screen/screen.conf`, one `key=value` per line (mode 600, directory 700),
#   written through a temporary file and renamed. A key that is not in the file has its default. Every value is
#   validated before it is saved. Command-line options of the capture functions always win over these values.

# @internal
# @description Print the default of a configuration key.
# @arg $1 string Key.
# @stdout The default value (empty means "chosen at run time", see `dir`).
# @exitcode 0 The key exists.
# @exitcode 1 Unknown key.
_shell::screen::config::default() {
	case "${1-}" in
	dir) printf '\n' ;;
	format) printf 'png\n' ;;
	quality) printf '90\n' ;;
	delay) printf '0\n' ;;
	backend) printf 'auto\n' ;;
	clipboard) printf 'off\n' ;;
	template) printf 'screenshot-%%Y%%m%%d-%%H%%M%%S\n' ;;
	cursor) printf 'off\n' ;;
	history) printf 'on\n' ;;
	history.keep) printf '200\n' ;;
	history.days) printf '0\n' ;;
	history.max_mb) printf '0\n' ;;
	preview) printf 'off\n' ;;
	annotate) printf 'on\n' ;;
	*) return "$RETURN_FAILURE" ;;
	esac
}

# @internal
# @description Print the value of a key: the saved one (the last line wins), else the default.
# @arg $1 string Key.
# @stdout The value.
# @exitcode 0 Always.
_shell::screen::config::get() {
	local key="${1-}" value=""
	if [ -r "$SHELL_SCREEN_CONFIG_FILE" ]; then
		value="$(awk -v k="$key" 'index($0, k "=") == 1 { v = substr($0, length(k) + 2); found = 1 } END { if (found) { print "V" v } }' "$SHELL_SCREEN_CONFIG_FILE")"
	fi
	if [ -n "${value#V}" ]; then
		printf '%s\n' "${value#V}"
	else
		_shell::screen::config::default "$key"
	fi
}

# @internal
# @description Validate a value for a key, and print it in its stored form (for example jpeg becomes jpg).
# @arg $1 string Key.
# @arg $2 string Value.
# @stdout The value to store.
# @exitcode 0 Valid.
# @exitcode 2 Unknown key or invalid value.
_shell::screen::config::normalize() {
	local key="$1" value="$2" tool
	case "$key" in
	dir)
		_shell::screen::valid::path "$value" || return $?
		printf '%s\n' "$value"
		;;
	format) _shell::screen::valid::format "$value" ;;
	quality)
		_shell::screen::valid::quality "$value" || return $?
		printf '%s\n' "$value"
		;;
	delay)
		_shell::screen::valid::delay "$value" || return $?
		printf '%s\n' "$value"
		;;
	backend)
		if [ "$value" != "auto" ]; then
			for tool in screencapture maim scrot import grim gnome-screenshot spectacle; do
				[ "$tool" = "$value" ] && {
					printf '%s\n' "$value"
					return "$RETURN_SUCCESS"
				}
			done
			shell::logger::error "Invalid backend '$value': use auto, screencapture, maim, scrot, import, grim, gnome-screenshot or spectacle"
			return "$RETURN_INVALID"
		fi
		printf '%s\n' "$value"
		;;
	clipboard)
		case "$value" in
		off | also | only) printf '%s\n' "$value" ;;
		*)
			shell::logger::error "Invalid clipboard '$value': use off, also or only"
			return "$RETURN_INVALID"
			;;
		esac
		;;
	template)
		case "$value" in
		'' | */* | -*)
			shell::logger::error "Invalid template '$value': it must not be empty, contain '/', or start with '-'"
			return "$RETURN_INVALID"
			;;
		esac
		printf '%s\n' "$value"
		;;
	cursor | history | preview | annotate)
		case "$value" in
		on | off) printf '%s\n' "$value" ;;
		*)
			shell::logger::error "Invalid value '$value' for $key: use on or off"
			return "$RETURN_INVALID"
			;;
		esac
		;;
	history.keep | history.days | history.max_mb)
		if ! _shell::screen::valid::uint "$value" || [ "${#value}" -gt 9 ]; then
			shell::logger::error "Invalid value '$value' for $key: use a whole number (0 = no limit)"
			return "$RETURN_INVALID"
		fi
		printf '%s\n' "$value"
		;;
	*)
		shell::logger::error "Unknown screen setting '$key'. Keys: $SHELL_SCREEN_CONFIG_KEYS"
		return "$RETURN_INVALID"
		;;
	esac
}

# @internal
# @description Rewrite the configuration file with one key set (or removed when the value is empty and `remove` is true).
#   The new content goes to a temporary file in the same directory and is renamed over the old one.
# @arg $1 string Key.
# @arg $2 string Value.
# @arg $3 string "remove" to delete the key instead.
# @exitcode 0 Written.
# @exitcode 1 The file could not be written.
_shell::screen::config::write() {
	local key="$1" value="$2" mode="${3-}" tmp
	(umask 077 && mkdir -p -- "$SHELL_SCREEN_DIR") 2>/dev/null || {
		shell::logger::error "Cannot create $SHELL_SCREEN_DIR"
		return "$RETURN_FAILURE"
	}
	tmp="$(umask 077 && mktemp "$SHELL_SCREEN_DIR/.screen.conf.XXXXXX")" || return "$RETURN_FAILURE"
	{
		if [ -r "$SHELL_SCREEN_CONFIG_FILE" ]; then
			awk -v k="$key" 'index($0, k "=") != 1' "$SHELL_SCREEN_CONFIG_FILE"
		fi
		[ "$mode" = "remove" ] || printf '%s=%s\n' "$key" "$value"
	} >"$tmp" 2>/dev/null || {
		rm -f -- "$tmp"
		shell::logger::error "Cannot write the screen settings"
		return "$RETURN_FAILURE"
	}
	mv -f -- "$tmp" "$SHELL_SCREEN_CONFIG_FILE" || {
		rm -f -- "$tmp"
		return "$RETURN_FAILURE"
	}
}

# @description Print the value of one screen setting (the saved one, or its default).
# @option -h | --help Show help and return.
# @arg $1 string Setting name (see `shell::screen::config::list`).
# @stdout The value.
# @exitcode 0 Success.
# @exitcode 2 Missing or unknown setting.
# @example
#   shell::screen::config::get format
#
shell::screen::config::get() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Print one screenshot setting"
		shell::logger::usage "shell::screen::config::get <key>"
		shell::logger::item "key" "$SHELL_SCREEN_CONFIG_KEYS"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::screen::config::get format"
		return "$RETURN_SUCCESS"
	fi
	if [ -z "${1-}" ] || ! _shell::screen::config::default "$1" >/dev/null; then
		shell::logger::error "Unknown or missing setting. Keys: $SHELL_SCREEN_CONFIG_KEYS"
		return "$RETURN_INVALID"
	fi
	_shell::screen::config::get "$1"
}

# @description Save one screen setting after validating it.
# @option -h | --help Show help and return.
# @arg $1 string Setting name.
# @arg $2 string Value.
# @exitcode 0 Saved.
# @exitcode 2 Unknown setting or invalid value.
# @exitcode 1 The settings file could not be written.
# @example
#   shell::screen::config::set format webp
#   shell::screen::config::set history.keep 100
#
shell::screen::config::set() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Save one screenshot setting"
		shell::logger::usage "shell::screen::config::set <key> <value>"
		shell::logger::item "key" "$SHELL_SCREEN_CONFIG_KEYS"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::screen::config::set format webp"
		return "$RETURN_SUCCESS"
	fi
	if [ "$#" -ne 2 ]; then
		shell::logger::error "Usage: shell::screen::config::set <key> <value>"
		return "$RETURN_INVALID"
	fi
	local value
	value="$(_shell::screen::config::normalize "$1" "$2")" || return $?
	_shell::screen::config::write "$1" "$value" || return $?
	_shell::screen::ok "$1 = $value"
}

# @description List every screen setting with its value, marking the ones that are still the default.
# @option -h | --help Show help and return.
# @stdout One `key=value` line per setting (a trailing `# default` marks defaults).
# @exitcode 0 Always.
# @example
#   shell::screen::config::list
#
shell::screen::config::list() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "List the screenshot settings"
		shell::logger::usage "shell::screen::config::list"
		shell::logger::option "-h, --help" "Display this help message"
		return "$RETURN_SUCCESS"
	fi
	local key value def
	while IFS= read -r key; do
		value="$(_shell::screen::config::get "$key")"
		def="$(_shell::screen::config::default "$key")"
		if [ "$value" = "$def" ]; then
			printf '%s=%s  # default\n' "$key" "$value"
		else
			printf '%s=%s\n' "$key" "$value"
		fi
	done < <(printf '%s\n' "$SHELL_SCREEN_CONFIG_KEYS" | tr ' ' '\n')
}

# @description Reset one setting (or all of them) to the default.
# @option -h | --help Show help and return.
# @option -y | --yes Do not ask before resetting everything.
# @arg $1 string Optional setting name; without it every setting is reset.
# @exitcode 0 Reset.
# @exitcode 2 Unknown setting.
# @exitcode 9 Cancelled at the confirmation.
# @example
#   shell::screen::config::reset format
#   shell::screen::config::reset --yes
#
shell::screen::config::reset() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Reset one screenshot setting, or all of them, to the default"
		shell::logger::usage "shell::screen::config::reset [-y] [key]"
		shell::logger::option "-y, --yes" "Do not ask for confirmation"
		shell::logger::option "-h, --help" "Display this help message"
		return "$RETURN_SUCCESS"
	fi
	local yes="false" key=""
	while [ "$#" -gt 0 ]; do
		case "$1" in
		-y | --yes) yes="true" ;;
		-*)
			shell::logger::error "Unknown option: $1"
			return "$RETURN_INVALID"
			;;
		*) key="$1" ;;
		esac
		shift
	done
	if [ -n "$key" ]; then
		if ! _shell::screen::config::default "$key" >/dev/null; then
			shell::logger::error "Unknown screen setting '$key'. Keys: $SHELL_SCREEN_CONFIG_KEYS"
			return "$RETURN_INVALID"
		fi
		_shell::screen::config::write "$key" "" remove || return $?
		_shell::screen::ok "$key reset to $(_shell::screen::config::default "$key")"
		return "$RETURN_SUCCESS"
	fi
	if [ "$yes" != "true" ] && ! shell::ask::accept "Reset every screenshot setting to its default?"; then
		_shell::screen::say "Nothing was changed"
		return "$RETURN_CANCELLED"
	fi
	rm -f -- "$SHELL_SCREEN_CONFIG_FILE"
	_shell::screen::ok "All screenshot settings reset"
}
