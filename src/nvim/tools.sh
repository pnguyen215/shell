#!/usr/bin/env bash
# @file nvim/tools.sh
# @brief Language servers, formatters, linters and debug adapters through Mason, driven by a declarative list.
# @description
#   The package list of a profile is the union of
#
#     * the per-language presets (constant/nvim.sh: lua shell python go js rust java c web yaml docker markdown;
#       default SHELL_NVIM_TOOLS_LANGS = "lua shell"), selected with `--lang`, and
#     * the profile's own list file, `<config dir>/mason-tools.txt` (one package per line, `#` comments),
#       which you edit by hand or extend with `shell::nvim::tools::add`.
#
#   `shell::nvim::tools::sync` installs what is missing by running Mason headlessly inside the profile (it
#   needs mason.nvim in the profile's plugins: the scaffold includes it). Package names are checked against a
#   strict pattern and passed to Neovim through the environment, never through a command string.

# @internal
# @description Print the Mason packages of one language preset, space separated.
# @arg $1 string Language: lua shell python go js rust java c web yaml docker markdown.
# @stdout The packages.
# @exitcode 0 Known language.
# @exitcode 2 Unknown language.
# @example
#   _shell::nvim::tool_preset python
#
_shell::nvim::tool_preset() {
	case "${1-}" in
	lua) printf '%s\n' "$SHELL_NVIM_TOOLS_LUA" ;;
	shell) printf '%s\n' "$SHELL_NVIM_TOOLS_SHELL" ;;
	python) printf '%s\n' "$SHELL_NVIM_TOOLS_PYTHON" ;;
	go) printf '%s\n' "$SHELL_NVIM_TOOLS_GO" ;;
	js) printf '%s\n' "$SHELL_NVIM_TOOLS_JS" ;;
	rust) printf '%s\n' "$SHELL_NVIM_TOOLS_RUST" ;;
	java) printf '%s\n' "$SHELL_NVIM_TOOLS_JAVA" ;;
	c) printf '%s\n' "$SHELL_NVIM_TOOLS_C" ;;
	web) printf '%s\n' "$SHELL_NVIM_TOOLS_WEB" ;;
	yaml) printf '%s\n' "$SHELL_NVIM_TOOLS_YAML" ;;
	docker) printf '%s\n' "$SHELL_NVIM_TOOLS_DOCKER" ;;
	markdown) printf '%s\n' "$SHELL_NVIM_TOOLS_MARKDOWN" ;;
	*) return "$RETURN_INVALID" ;;
	esac
}

# @internal
# @description Validate a Mason package name: lower case letters, digits and `. _ + -`, starting with a letter or digit.
# @arg $1 string The name.
# @exitcode 0 Valid.
# @exitcode 1 Invalid.
# @example
#   _shell::nvim::valid_package "lua-language-server" || return 2
#
_shell::nvim::valid_package() {
	local n="${1-}"
	[ -n "$n" ] && [ "${#n}" -le 80 ] || return 1
	# Explicit letters: a range like a-z also matches capitals in some locales (bash 3.2).
	case "$n" in
	[!abcdefghijklmnopqrstuvwxyz0123456789]* | *[!abcdefghijklmnopqrstuvwxyz0123456789._+-]*) return 1 ;;
	esac
	return 0
}

# @internal
# @description Print the packages of a profile's list file (comments and blank lines dropped), one per line.
# @arg $1 string The list file.
# @stdout Package names.
# @exitcode 0 Always (a missing file is an empty list).
# @example
#   _shell::nvim::read_tools_file "$cfg/mason-tools.txt"
#
_shell::nvim::read_tools_file() {
	[ -r "${1-}" ] || return 0
	sed -e 's/#.*//' -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' "$1" | sed '/^$/d'
}

# @internal
# @description Resolve the package list: language presets plus the profile's file, validated and de-duplicated.
# @arg $1 string Profile name.
# @arg $2 string Languages (comma or space separated; `all` = every preset; empty = SHELL_NVIM_TOOLS_LANGS).
# @arg $3 string `true` to skip the profile's list file.
# @stdout One package per line.
# @exitcode 0 Success.
# @exitcode 2 Unknown language or invalid package name.
# @example
#   pkgs="$(_shell::nvim::tools_resolve work "python go" false)" || return $?
#
_shell::nvim::tools_resolve() {
	local profile="$1" langs="$2" skip_file="$3" l p cfg all=""
	langs="$(printf '%s' "$langs" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
	[ -n "$langs" ] || langs="$SHELL_NVIM_TOOLS_LANGS"
	[ "$langs" = "all" ] && langs="$SHELL_NVIM_TOOLS_ALL_LANGS"
	for l in $(_shell::nvim::words "$langs"); do
		p="$(_shell::nvim::tool_preset "$l")" || {
			shell::logger::error "Unknown language preset '$l': choose from $SHELL_NVIM_TOOLS_ALL_LANGS"
			return "$RETURN_INVALID"
		}
		all="$all $p"
	done
	if [ "$skip_file" != "true" ]; then
		cfg="$(_shell::nvim::profile_dir "$profile" config)" || return "$RETURN_INVALID"
		all="$all $(_shell::nvim::read_tools_file "$cfg/$SHELL_NVIM_TOOLS_FILE_NAME" | tr '\n' ' ')"
	fi
	local seen=" "
	for p in $(_shell::nvim::words "$all"); do
		_shell::nvim::valid_package "$p" || {
			shell::logger::error "Invalid Mason package name '$p' (lower case letters, digits and . _ + - only)"
			return "$RETURN_INVALID"
		}
		case "$seen" in *" $p "*) continue ;; esac
		seen="$seen$p "
		printf '%s\n' "$p"
	done
	return 0
}

# @description Print the Mason packages a profile wants: language presets plus its mason-tools.txt.
# @option -h | --help Show help and return.
# @option --profile Profile (default: the active one).
# @option --lang Language presets (comma or space separated, or `all`). Default: SHELL_NVIM_TOOLS_LANGS.
# @option --no-file Ignore the profile's mason-tools.txt.
# @option --langs Print the available language presets and exit.
# @stdout One package per line.
# @exitcode 0 Success.
# @exitcode 2 Unknown language, invalid package name or option.
# @example
#   shell::nvim::tools::list --lang python,go
#
shell::nvim::tools::list() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Print the Mason packages a profile wants (language presets plus mason-tools.txt)"
		shell::logger::usage "shell::nvim::tools::list [--profile P] [--lang a,b|all] [--no-file] [--langs]"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--lang" "Presets: lua shell python go js rust java c web yaml docker markdown, or all"
		shell::logger::option "--no-file" "Ignore the profile's mason-tools.txt"
		shell::logger::option "--langs" "Print the available presets"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::tools::list --lang python,go"
		return "$RETURN_SUCCESS"
	fi
	local profile="" langs="" skip_file="false"
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--profile | --lang)
			[ "$#" -ge 2 ] || {
				shell::logger::error "$1 needs a value"
				return "$RETURN_INVALID"
			}
			if [ "$1" = "--profile" ]; then profile="$2"; else langs="$langs $2"; fi
			shift
			;;
		--no-file) skip_file="true" ;;
		--langs)
			_shell::nvim::words "$SHELL_NVIM_TOOLS_ALL_LANGS"
			return "$RETURN_SUCCESS"
			;;
		*)
			shell::logger::error "Unknown option: $1"
			return "$RETURN_INVALID"
			;;
		esac
		shift
	done
	profile="$(_shell::nvim::resolve_profile "$profile")"
	_shell::nvim::tools_resolve "$profile" "$langs" "$skip_file"
}

# @description Add Mason packages to a profile's mason-tools.txt (idempotent; the file is created if absent).
#   Names are validated; nothing is installed until `shell::nvim::tools::sync`.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print the lines that would be added.
# @option --profile Profile (default: the active one).
# @arg $@ string Package names.
# @exitcode 0 Added, or already listed.
# @exitcode 1 The file could not be written.
# @exitcode 2 No package, or an invalid name.
# @exitcode 3 The profile does not exist.
# @example
#   shell::nvim::tools::add terraform-ls tflint
#
shell::nvim::tools::add() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Add Mason packages to the profile's mason-tools.txt"
		shell::logger::usage "shell::nvim::tools::add [-n] [--profile P] <package>..."
		shell::logger::option "-n, --dry-run" "Print the lines that would be added"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::tools::add terraform-ls tflint"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" pkgs="" p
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
			_shell::nvim::valid_package "$1" || {
				shell::logger::error "Invalid Mason package name '$1' (lower case letters, digits and . _ + - only)"
				return "$RETURN_INVALID"
			}
			pkgs="$pkgs $1"
			;;
		esac
		shift
	done
	[ -n "$pkgs" ] || {
		shell::logger::error "At least one package name is required."
		return "$RETURN_INVALID"
	}
	profile="$(_shell::nvim::resolve_profile "$profile")"
	local cfg file existing added=""
	cfg="$(_shell::nvim::profile_dir "$profile" config)" || return "$RETURN_INVALID"
	_shell::nvim::profile_exists "$profile" || {
		shell::logger::error "Profile '$profile' does not exist."
		return "$RETURN_NOT_FOUND"
	}
	file="$cfg/$SHELL_NVIM_TOOLS_FILE_NAME"
	existing="$(_shell::nvim::read_tools_file "$file")"
	for p in $(_shell::nvim::words "$pkgs"); do
		case "
$existing
$added
" in *"
$p
"*) continue ;; esac
		added="$added
$p"
	done
	added="$(printf '%s\n' "$added" | sed '/^$/d')"
	if [ -z "$added" ]; then
		_shell::nvim::ok "Already listed in $file."
		return "$RETURN_SUCCESS"
	fi
	if [ "$dry_run" = "true" ]; then
		shell::logger::info "would append to $file:"
		printf '%s\n' "$added"
		return "$RETURN_SUCCESS"
	fi
	printf '%s\n' "$added" >>"$file" || {
		shell::logger::error "Could not write $file"
		return "$RETURN_FAILURE"
	}
	_shell::nvim::ok "Added to $file: $(printf '%s' "$added" | tr '\n' ' ')"
	return "$RETURN_SUCCESS"
}

# @description Install the profile's Mason packages headlessly (missing ones only; installed ones are left alone).
#   Runs Neovim with NVIM_APPNAME set to the profile and waits until every package is installed or failed.
#   Needs mason.nvim in the profile (plugins must have been synced first: `shell::nvim::plugin::sync`).
# @option -h | --help Show help and return.
# @option -n | --dry-run Print the Neovim command and the package list, install nothing.
# @option -q | --quiet Print only warnings and errors.
# @option -v | --verbose Show how the command is run.
# @option --profile Profile (default: the active one).
# @option --lang Language presets (comma or space separated, or `all`).
# @option --no-file Ignore the profile's mason-tools.txt.
# @option --only Install only these packages (comma or space separated), not the preset and list file.
# @option --timeout Seconds to allow (default SHELL_NVIM_HEADLESS_TIMEOUT).
# @exitcode 0 Every package is installed.
# @exitcode 1 A package failed or the run timed out.
# @exitcode 2 Invalid option, language or package name.
# @exitcode 3 nvim, the profile or mason.nvim is missing.
# @example
#   shell::nvim::tools::sync --lang python,go
#   shell::nvim::tools::sync -n --profile work
#
shell::nvim::tools::sync() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Install the profile's Mason packages (LSP, formatters, linters, debuggers) headlessly"
		shell::logger::usage "shell::nvim::tools::sync [-n] [-q] [-v] [--profile P] [--lang a,b|all] [--only pkg,..] [--timeout S]"
		shell::logger::option "-n, --dry-run" "Print the command and the package list, install nothing"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--lang" "Presets: lua shell python go js rust java c web yaml docker markdown, or all"
		shell::logger::option "--only" "Install only these packages"
		shell::logger::option "--no-file" "Ignore the profile's mason-tools.txt"
		shell::logger::option "--timeout" "Seconds to allow"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::tools::sync --lang python,go"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" langs="" only="" nv_timeout="" skip_file="false"
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--profile | --lang | --only | --timeout)
			[ "$#" -ge 2 ] || {
				shell::logger::error "$1 needs a value"
				return "$RETURN_INVALID"
			}
			case "$1" in
			--profile) profile="$2" ;;
			--lang) langs="$langs $2" ;;
			--only) only="$only $2" ;;
			--timeout) nv_timeout="$2" ;;
			esac
			shift
			;;
		--no-file) skip_file="true" ;;
		*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		esac
		shift
	done
	case "$nv_timeout" in *[!0-9]*)
		shell::logger::error "--timeout must be a number of seconds"
		return "$RETURN_INVALID"
		;;
	esac
	profile="$(_shell::nvim::resolve_profile "$profile")"
	_shell::nvim::appname "$profile" >/dev/null || return "$RETURN_INVALID"
	_shell::nvim::profile_exists "$profile" || {
		shell::logger::error "Profile '$profile' does not exist: create it with shell::nvim::profile::create $profile --preset standard"
		return "$RETURN_NOT_FOUND"
	}

	local pkgs p
	if [ -n "$only" ]; then
		for p in $(_shell::nvim::words "$only"); do
			_shell::nvim::valid_package "$p" || {
				shell::logger::error "Invalid Mason package name '$p'"
				return "$RETURN_INVALID"
			}
			pkgs="$pkgs $p"
		done
	else
		pkgs="$(_shell::nvim::tools_resolve "$profile" "$langs" "$skip_file")" || return "$RETURN_INVALID"
	fi
	pkgs="$(printf '%s' "$pkgs" | tr '\n' ' ' | sed 's/^ *//; s/ *$//')"
	[ -n "$pkgs" ] || {
		_shell::nvim::ok "No packages to install."
		return "$RETURN_SUCCESS"
	}
	local script="$SHELL_NVIM_TEMPLATE_DIR/mason_sync.lua"
	[ -r "$script" ] || {
		shell::logger::error "Missing installer script: $script"
		return "$RETURN_NOT_FOUND"
	}
	_shell::nvim::info "Mason packages for '$profile': $pkgs"
	local rc=0
	(
		export SHELL_NVIM_MASON_PACKAGES="$pkgs"
		[ -n "$nv_timeout" ] && export SHELL_NVIM_MASON_WAIT_MS=$((nv_timeout * 1000))
		_shell::nvim::headless "$profile" "+luafile $script"
	)
	rc=$?
	[ "$dry_run" = "true" ] && return "$RETURN_SUCCESS"
	case "$rc" in
	0) _shell::nvim::ok "Mason packages are installed." ;;
	3)
		shell::logger::error "mason.nvim is not available in profile '$profile': run shell::nvim::plugin::sync first."
		return "$RETURN_NOT_FOUND"
		;;
	124)
		shell::logger::error "Timed out: raise --timeout or SHELL_NVIM_HEADLESS_TIMEOUT."
		return "$RETURN_TIMEOUT"
		;;
	*)
		shell::logger::error "Some packages failed to install (exit $rc); see the FAIL lines above."
		return "$RETURN_FAILURE"
		;;
	esac
	return "$RETURN_SUCCESS"
}
