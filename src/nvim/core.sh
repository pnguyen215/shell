#!/usr/bin/env bash
# @file nvim/core.sh
# @brief Private helpers shared by every shell::nvim::* function.
# @description
#   Conventions of the toolkit (all helpers below rely on them):
#
#   * A public function declares `local dry_run=false yes=false verbose=false quiet=false` and feeds every
#     argument it does not know to `_shell::nvim::flag`. The helper sets those variables in the caller
#     (shell variables are dynamically scoped in bash and zsh), so the flags are parsed in one place.
#   * Mutations go through `_shell::nvim::run`, which prints the command instead of running it when
#     `dry_run` is `true`.
#   * Destructive steps ask through `_shell::nvim::confirm` (`--yes` or SHELL_NVIM_ASSUME_YES=1 skip it;
#     without a terminal and without `--yes` the step is refused).
#   * Every path is derived from the settings in constant/nvim.sh and the XDG variables at call time.
#   * Nothing here sets a global trap or calls `exit`; temporary directories are removed on every path out.

# @internal
# @description Consume one of the flags every nvim function shares, setting the caller's local variable.
#   `-n|--dry-run` sets `dry_run`, `-y|--yes` sets `yes`, `-v|--verbose` sets `verbose`, `-q|--quiet` sets `quiet`.
# @arg $1 string The argument to inspect.
# @exitcode 0 The argument was a common flag and was consumed.
# @exitcode 1 It is not a common flag (the caller handles it).
# @example
#   _shell::nvim::flag "$1" && { shift; continue; }
#
_shell::nvim::flag() {
	case "${1-}" in
	-n | --dry-run) dry_run="true" ;;
	-y | --yes) yes="true" ;;
	-v | --verbose) verbose="true" ;;
	-q | --quiet) quiet="true" ;;
	*) return 1 ;;
	esac
	return 0
}

# @internal
# @description Print an informational line unless `quiet` (or SHELL_NVIM_QUIET=1) is set.
# @arg $@ string The message.
# @exitcode 0 Always.
# @example
#   _shell::nvim::info "installing $tag"
#
_shell::nvim::info() {
	[ "${quiet-}" = "true" ] || [ "${SHELL_NVIM_QUIET-}" = "1" ] && return 0
	shell::logger::info "$*"
	return 0
}

# @internal
# @description Print a progress line that is shown only with `--verbose` (or SHELL_NVIM_VERBOSE=1).
# @arg $@ string The message.
# @exitcode 0 Always.
# @example
#   _shell::nvim::debug "checksum source: $source"
#
_shell::nvim::debug() {
	if [ "${verbose-}" = "true" ] || [ "${SHELL_NVIM_VERBOSE-}" = "1" ]; then
		shell::logger::info "[verbose] $*"
	fi
	return 0
}

# @internal
# @description Print a success line unless quiet.
# @arg $@ string The message.
# @exitcode 0 Always.
# @example
#   _shell::nvim::ok "installed $tag"
#
_shell::nvim::ok() {
	[ "${quiet-}" = "true" ] || [ "${SHELL_NVIM_QUIET-}" = "1" ] && return 0
	shell::logger::success "$*"
	return 0
}

# @internal
# @description Run a command (argv style), or only print it when `dry_run` is `true`.
# @arg $@ string The program and its arguments.
# @exitcode 0 Success, or the command was printed.
# @exitcode N Exit status of the command.
# @example
#   _shell::nvim::run mkdir -p "$dir"
#
_shell::nvim::run() {
	if [ "${dry_run-}" = "true" ]; then
		shell::exec::command -n "$@"
		return "$RETURN_SUCCESS"
	fi
	_shell::nvim::debug "run: $*"
	"$@"
}

# @internal
# @description Ask for confirmation of a destructive step.
#   Skipped when `yes` is `true`, SHELL_NVIM_ASSUME_YES=1, or `dry_run` is `true` (nothing will change).
#   Without a terminal and without `--yes` the step is refused and nothing is asked.
# @arg $1 string The question.
# @exitcode 0 Confirmed.
# @exitcode 2 Not interactive and no `--yes`.
# @exitcode 9 Declined or aborted.
# @example
#   _shell::nvim::confirm "Delete profile 'work'?" || return $?
#
_shell::nvim::confirm() {
	if [ "${yes-}" = "true" ] || [ "${SHELL_NVIM_ASSUME_YES-}" = "1" ] || [ "${dry_run-}" = "true" ]; then
		return "$RETURN_SUCCESS"
	fi
	if [ ! -t 0 ]; then
		shell::logger::error "$1 needs confirmation: run it in a terminal, or pass --yes"
		return "$RETURN_INVALID"
	fi
	shell::ask::accept "$1" || {
		shell::logger::info "Cancelled, nothing changed."
		return "$RETURN_CANCELLED"
	}
	return "$RETURN_SUCCESS"
}

# @internal
# @description Split a list on spaces and commas into one word per line.
# @arg $1 string The list.
# @stdout One word per line (empty words dropped).
# @exitcode 0 Always.
# @example
#   _shell::nvim::words "lua,go python"
#
_shell::nvim::words() {
	printf '%s\n' "${1-}" | tr ', ' '\n\n' | sed '/^$/d'
}

# @internal
# @description Validate a profile name: 1-64 characters of `A-Z a-z 0-9 . _ -`, starting with a letter or digit.
#   Names that could escape a directory (`/`, `..`) can never pass, so a profile name is safe in a path.
# @arg $1 string The name.
# @exitcode 0 Valid.
# @exitcode 1 Invalid.
# @example
#   _shell::nvim::valid_name "work" || return 2
#
_shell::nvim::valid_name() {
	local n="${1-}"
	[ -n "$n" ] && [ "${#n}" -le 64 ] || return 1
	case "$n" in
	[!A-Za-z0-9]* | *[!A-Za-z0-9._-]* | *..*) return 1 ;;
	esac
	return 0
}

# @internal
# @description Turn a profile name (`work`, or the app name `nvim-work`) into the bare profile name.
# @arg $1 string Profile name or app name.
# @stdout The profile name (`default` for the plain `nvim`).
# @exitcode 0 Always.
# @example
#   _shell::nvim::profile_name nvim-work   # work
#
_shell::nvim::profile_name() {
	local n="${1-}"
	if [ "$n" = "nvim" ]; then
		printf '%s\n' "$SHELL_NVIM_DEFAULT_PROFILE"
		return 0
	fi
	printf '%s\n' "${n#"$SHELL_NVIM_APPNAME_PREFIX"}"
}

# @internal
# @description Print the NVIM_APPNAME of a profile: `nvim` for the default profile, `nvim-<name>` otherwise.
# @arg $1 string Profile name.
# @stdout The app name.
# @exitcode 0 Success.
# @exitcode 2 Invalid profile name.
# @example
#   app="$(_shell::nvim::appname work)"   # nvim-work
#
_shell::nvim::appname() {
	local n
	n="$(_shell::nvim::profile_name "${1-}")"
	_shell::nvim::valid_name "$n" || {
		shell::logger::error "Invalid profile name '${1-}': use letters, digits, '.', '_' and '-' (start with a letter or digit, up to 64 characters)"
		return "$RETURN_INVALID"
	}
	if [ "$n" = "$SHELL_NVIM_DEFAULT_PROFILE" ]; then
		printf 'nvim\n'
	else
		printf '%s%s\n' "$SHELL_NVIM_APPNAME_PREFIX" "$n"
	fi
}

# @internal
# @description Print an XDG base directory, honouring the environment at call time.
# @arg $1 string One of: config, data, state, cache.
# @stdout The directory.
# @exitcode 0 Success.
# @exitcode 2 Unknown kind.
# @example
#   cfg="$(_shell::nvim::xdg config)"
#
_shell::nvim::xdg() {
	case "${1-}" in
	config) printf '%s\n' "${XDG_CONFIG_HOME:-$HOME/.config}" ;;
	data) printf '%s\n' "${XDG_DATA_HOME:-$HOME/.local/share}" ;;
	state) printf '%s\n' "${XDG_STATE_HOME:-$HOME/.local/state}" ;;
	cache) printf '%s\n' "${XDG_CACHE_HOME:-$HOME/.cache}" ;;
	*) return "$RETURN_INVALID" ;;
	esac
}

# @internal
# @description Print the directory Neovim uses for one kind of data of a profile.
# @arg $1 string Profile name.
# @arg $2 string config, data, state or cache.
# @stdout The absolute directory (it may not exist yet).
# @exitcode 0 Success.
# @exitcode 2 Invalid profile name or kind.
# @example
#   dir="$(_shell::nvim::profile_dir work config)"
#
_shell::nvim::profile_dir() {
	local app base
	app="$(_shell::nvim::appname "${1-}")" || return "$RETURN_INVALID"
	base="$(_shell::nvim::xdg "${2-}")" || return "$RETURN_INVALID"
	printf '%s/%s\n' "$base" "$app"
}

# @internal
# @description Print the profile to act on: the one named, else the active one, else the default.
#   The active profile is the one saved by `shell::nvim::profile::switch`; a NVIM_APPNAME already
#   exported in the shell wins over the saved one.
# @arg $1 string Optional explicit profile name.
# @stdout The profile name.
# @exitcode 0 Always.
# @example
#   profile="$(_shell::nvim::resolve_profile "$profile")"
#
_shell::nvim::resolve_profile() {
	local p="${1-}"
	if [ -z "$p" ] && [ -n "${NVIM_APPNAME-}" ]; then
		p="$(_shell::nvim::profile_name "$NVIM_APPNAME")"
	fi
	if [ -z "$p" ] && [ -r "$SHELL_NVIM_ACTIVE_FILE" ]; then
		IFS= read -r p <"$SHELL_NVIM_ACTIVE_FILE" || true
	fi
	printf '%s\n' "${p:-$SHELL_NVIM_DEFAULT_PROFILE}"
}

# @internal
# @description Run a command with a time limit, with or without a `timeout` program. macOS has none by default (coreutils installs
#   `gtimeout`), so without either the command runs in the background and a watcher stops it when the time is up.
# @arg $1 number Seconds.
# @arg $@ string The command and its arguments.
# @stdout What the command prints.
# @exitcode 0 The command's own status, or 124 when the time ran out.
# @example
#   _shell::nvim::with_timeout 20 nvim --headless +qa
#
_shell::nvim::with_timeout() {
	local secs="$1"
	shift
	if command -v timeout >/dev/null 2>&1; then
		timeout "$secs" "$@"
		return $?
	fi
	if command -v gtimeout >/dev/null 2>&1; then
		gtimeout "$secs" "$@"
		return $?
	fi
	(
		mark="$(mktemp "$(shell::os::temp_dir)/shell-nvim-to.XXXXXX")" || exit 1
		"$@" &
		pid=$!
		(
			sleep "$secs"
			printf x >"$mark"
			kill "$pid" 2>/dev/null
			sleep 1
			kill -9 "$pid" 2>/dev/null
		) >/dev/null 2>&1 &
		wd=$!
		wait "$pid"
		rc=$?
		kill "$wd" 2>/dev/null
		wait "$wd" 2>/dev/null
		[ -s "$mark" ] && rc=124
		rm -f "$mark"
		exit "$rc"
	)
}

# @internal
# @description Print the path of the nvim binary to use: SHELL_NVIM_BIN, else the one on PATH, else the toolkit's link.
# @stdout The path.
# @exitcode 0 Found.
# @exitcode 3 No nvim available.
# @example
#   bin="$(_shell::nvim::bin)" || return $?
#
_shell::nvim::bin() {
	if [ -n "${SHELL_NVIM_BIN-}" ]; then
		[ -x "$SHELL_NVIM_BIN" ] || return "$RETURN_NOT_FOUND"
		printf '%s\n' "$SHELL_NVIM_BIN"
		return 0
	fi
	if command -v nvim >/dev/null 2>&1; then
		command -v nvim
		return 0
	fi
	if [ -x "$SHELL_NVIM_BIN_DIR/nvim" ]; then
		printf '%s\n' "$SHELL_NVIM_BIN_DIR/nvim"
		return 0
	fi
	return "$RETURN_NOT_FOUND"
}

# @internal
# @description Print the version of an nvim binary, as `v0.11.4` or `v0.12.0-dev-123+gabc` (the first line of `--version`).
# @arg $1 string Path of the binary (default: the one in use).
# @stdout The version string, nothing when it cannot be read.
# @exitcode 0 The version was read.
# @exitcode 1 The binary does not run.
# @example
#   current="$(_shell::nvim::version_of)"
#
_shell::nvim::version_of() {
	local bin="${1-}" line
	[ -n "$bin" ] || bin="$(_shell::nvim::bin)" || return 1
	line="$("$bin" --version 2>/dev/null | sed -n '1p')" || return 1
	case "$line" in
	NVIM\ *) printf '%s\n' "${line#NVIM }" ;;
	*) return 1 ;;
	esac
}

# @internal
# @description Normalise a requested Neovim version: `stable`, `nightly`, or a release tag `vX.Y.Z` (the `v` is optional).
# @arg $1 string The requested version.
# @stdout `stable`, `nightly` or `vX.Y.Z`.
# @exitcode 0 Valid.
# @exitcode 2 Not a channel or a release tag.
# @example
#   tag="$(_shell::nvim::norm_version 0.10.4)"   # v0.10.4
#
_shell::nvim::norm_version() {
	local v="${1-}"
	case "$v" in
	stable | nightly)
		printf '%s\n' "$v"
		return 0
		;;
	esac
	v="${v#v}"
	case "$v" in
	'' | *[!0-9.]* | .* | *. | *..*) return "$RETURN_INVALID" ;;
	esac
	case "$v" in
	*.*.*.*) return "$RETURN_INVALID" ;;
	*.*.*) ;;
	*) return "$RETURN_INVALID" ;;
	esac
	printf 'v%s\n' "$v"
}

# @internal
# @description Compare two versions numerically (`v0.10.4` against `0.11.0`; a `-dev...` suffix is ignored).
# @arg $1 string Left version.
# @arg $2 string Right version.
# @stdout -1 when left < right, 0 when equal, 1 when left > right.
# @exitcode 0 Always.
# @example
#   [ "$(_shell::nvim::vcmp v0.10.4 v0.11.0)" = "-1" ] && echo older
#
_shell::nvim::vcmp() {
	awk -v a="${1-}" -v b="${2-}" 'BEGIN {
		sub(/^v/, "", a); sub(/^v/, "", b); sub(/[-+].*/, "", a); sub(/[-+].*/, "", b)
		na = split(a, x, "."); nb = split(b, y, ".")
		n = (na > nb) ? na : nb
		for (i = 1; i <= n; i++) {
			xi = x[i] + 0; yi = y[i] + 0
			if (xi < yi) { print -1; exit }
			if (xi > yi) { print 1; exit }
		}
		print 0
	}'
}

# @internal
# @description Print the SHA-256 of a file (hex only), with whichever tool exists: sha256sum, shasum, openssl.
# @arg $1 string The file.
# @stdout 64 hex characters.
# @exitcode 0 Success.
# @exitcode 3 No hashing tool, or the file is unreadable.
# @example
#   sum="$(_shell::nvim::sha256 "$file")"
#
_shell::nvim::sha256() {
	local out
	[ -r "${1-}" ] || return "$RETURN_NOT_FOUND"
	if command -v sha256sum >/dev/null 2>&1; then
		out="$(sha256sum "$1")"
	elif command -v shasum >/dev/null 2>&1; then
		out="$(shasum -a 256 "$1")"
	elif command -v openssl >/dev/null 2>&1; then
		out="$(openssl dgst -sha256 -r "$1")"
	else
		return "$RETURN_NOT_FOUND"
	fi
	printf '%s\n' "${out%% *}"
}

# @internal
# @description Download a URL to a file through the library's downloader (timeouts, temp file, atomic move).
# @arg $1 string Destination file (overwritten).
# @arg $2 string URL.
# @exitcode 0 Downloaded.
# @exitcode 1 The transfer failed.
# @example
#   _shell::nvim::fetch "$tmp/nvim.tar.gz" "$url" || return $?
#
_shell::nvim::fetch() {
	if [ "${dry_run-}" = "true" ]; then
		shell::net::download -n -f "$1" "$2"
		return 0
	fi
	_shell::nvim::debug "download: $2"
	shell::net::download -f "$1" "$2" >/dev/null
}

# @internal
# @description Print a UTC timestamp for file names: `20261204T101500Z`.
# @stdout The timestamp.
# @exitcode 0 Always.
# @example
#   ts="$(_shell::nvim::timestamp)"
#
_shell::nvim::timestamp() {
	date -u +%Y%m%dT%H%M%SZ
}

# @internal
# @description Remove a directory tree after refusing anything that is not clearly a toolkit path:
#   relative paths, `..` components, `/`, $HOME, the XDG base directories and paths with fewer than two components.
# @arg $1 string Absolute path.
# @exitcode 0 Removed (or already absent, or dry-run).
# @exitcode 1 The removal failed.
# @exitcode 2 The path was refused.
# @example
#   _shell::nvim::rm_tree "$data_dir"
#
_shell::nvim::rm_tree() {
	local p="${1-}" k
	case "$p" in
	/?*) ;;
	*)
		shell::logger::error "Refusing to remove a relative or empty path: '$p'"
		return "$RETURN_INVALID"
		;;
	esac
	while [ "${#p}" -gt 1 ] && [ "${p%/}" != "$p" ]; do p="${p%/}"; done
	case "$p" in
	*/.. | */../* | */. | */./*)
		shell::logger::error "Refusing to remove a path with '.' or '..' components: '$p'"
		return "$RETURN_INVALID"
		;;
	esac
	case "$p" in
	/*/*) ;;
	*)
		shell::logger::error "Refusing to remove a top-level path: '$p'"
		return "$RETURN_INVALID"
		;;
	esac
	if [ "$p" = "$HOME" ] || [ "$p" = "$HOME/.local" ] || [ "$p" = "$HOME/.config" ]; then
		shell::logger::error "Refusing to remove '$p'"
		return "$RETURN_INVALID"
	fi
	for k in config data state cache; do
		if [ "$p" = "$(_shell::nvim::xdg "$k")" ]; then
			shell::logger::error "Refusing to remove the XDG base directory '$p'"
			return "$RETURN_INVALID"
		fi
	done
	[ -e "$p" ] || [ -L "$p" ] || return "$RETURN_SUCCESS"
	_shell::nvim::run rm -rf -- "$p"
}

# @internal
# @description Pack a directory into a timestamped `.tar.gz` under SHELL_NVIM_BACKUP_DIR (mode 600, directory 700).
#   The archive holds one top-level entry, the directory's own name.
# @arg $1 string Directory to archive.
# @arg $2 string Label used in the archive name.
# @stdout The archive path.
# @exitcode 0 The archive exists.
# @exitcode 1 It could not be written.
# @exitcode 3 The directory does not exist.
# @example
#   archive="$(_shell::nvim::archive_dir "$cfg" "nvim-work")" || return $?
#
_shell::nvim::archive_dir() {
	local src="${1-}" label="${2-}" dest tmp n=1 ts
	[ -d "$src" ] || return "$RETURN_NOT_FOUND"
	ts="$(_shell::nvim::timestamp)"
	dest="$SHELL_NVIM_BACKUP_DIR/$label-$ts.tar.gz"
	while [ -e "$dest" ]; do
		n=$((n + 1))
		dest="$SHELL_NVIM_BACKUP_DIR/$label-$ts-$n.tar.gz"
	done
	if [ "${dry_run-}" = "true" ]; then
		shell::exec::command -n tar -czf "$dest" -C "${src%/*}" "${src##*/}"
		printf '%s\n' "$dest"
		return 0
	fi
	(umask 077 && mkdir -p "$SHELL_NVIM_BACKUP_DIR") || return "$RETURN_FAILURE"
	tmp="$dest.part"
	if (umask 077 && tar -czf "$tmp" -C "${src%/*}" "${src##*/}") && mv -f "$tmp" "$dest"; then
		printf '%s\n' "$dest"
		return 0
	fi
	rm -f "$tmp"
	return "$RETURN_FAILURE"
}

# @internal
# @description Set the caller's `nv_home` and `nv_bin` from an optional `--prefix`, else from the settings.
# @arg $1 string Optional prefix directory.
# @exitcode 0 Always.
# @example
#   local nv_home nv_bin; _shell::nvim::layout "$prefix"
#
_shell::nvim::layout() {
	if [ -n "${1-}" ]; then
		nv_home="${1%/}/share/shell-nvim"
		nv_bin="${1%/}/bin"
	else
		nv_home="$SHELL_NVIM_HOME"
		nv_bin="$SHELL_NVIM_BIN_DIR"
	fi
}

# @internal
# @description Run a headless nvim for a profile (stdin closed, `NVIM_APPNAME` set), stopping it after
#   SHELL_NVIM_HEADLESS_TIMEOUT seconds (or the caller's `nv_timeout`) when `timeout` or `gtimeout` exists.
# @arg $1 string Profile name.
# @arg $@ string Arguments for nvim (`--headless` is added).
# @exitcode 0 nvim exited 0 (or dry-run).
# @exitcode 3 No nvim available.
# @exitcode N Exit status of nvim (124 on timeout).
# @example
#   _shell::nvim::headless work "+Lazy! sync" +qa
#
_shell::nvim::headless() {
	local profile="${1-}" app bin
	shift
	app="$(_shell::nvim::appname "$profile")" || return "$RETURN_INVALID"
	bin="$(_shell::nvim::bin)" || {
		if [ "${dry_run-}" = "true" ]; then
			bin="nvim"
		else
			shell::logger::error "nvim was not found: install it with shell::nvim::install"
			return "$RETURN_NOT_FOUND"
		fi
	}
	if [ "${dry_run-}" = "true" ]; then
		shell::exec::command -n env "NVIM_APPNAME=$app" "$bin" --headless "$@"
		return 0
	fi
	_shell::nvim::debug "headless: NVIM_APPNAME=$app $bin --headless $*"
	NVIM_APPNAME="$app" _shell::nvim::with_timeout "${nv_timeout:-$SHELL_NVIM_HEADLESS_TIMEOUT}" "$bin" --headless "$@" </dev/null
}
