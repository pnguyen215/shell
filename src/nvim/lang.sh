#!/usr/bin/env bash
# @file nvim/lang.sh
# @brief Language presets for the Neovim config: Python, Go, Java, CSS, HTML, JavaScript, React, Bash, C and C++.
# @description
#   Every language is a registry feature (`lang.python`, `lang.go`, ...), so it has its own flag, shows in
#   `shell::nvim::feature::*` and in the manager menu, and is switched without editing Lua. A language adds its tree-sitter
#   parser, formatter, linter, debug adapter and filetype options through the managed layer; language servers and
#   tools are Mason packages installed by `shell::nvim::lang::install_tools`. `lang.recommended` bundles all of them.
#   A language whose runtime (node, go, a JDK, a C compiler ...) is missing is still enabled, and the missing
#   executables are reported with an install hint, here and in `shell::nvim::lang::status`.
#   Add a language of your own with a `[feature lang.<name>]` section in `~/.shell-config/nvim/registry.d/*.conf`.

# @internal
# @description Map a language feature key to the Mason preset of `shell::nvim::tools::*` that holds its packages.
# @arg $1 string Feature key (`lang.python`).
# @stdout The preset name, or nothing when the language has no Mason preset (bundles, your own languages).
# @exitcode 0 Always.
# @example
#   _shell::nvim::lang_tools_name lang.html   # web
#
_shell::nvim::lang_tools_name() {
	case "${1#lang.}" in
	python) echo python ;;
	go) echo go ;;
	java) echo java ;;
	css | html) echo web ;;
	javascript | react) echo js ;;
	bash) echo shell ;;
	c) echo c ;;
	esac
}

# @description List the language presets with their state, the executables missing on this machine and a description.
# @option -h | --help Show help and return.
# @option --profile Profile (default: the active one).
# @option --enabled Only the enabled languages.
# @exitcode 0 Printed.
# @exitcode 2 Invalid option.
# @example
#   shell::nvim::lang::list
#   shell::nvim::lang::list --enabled --profile work
#
shell::nvim::lang::list() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "List the language presets"
		shell::logger::usage "shell::nvim::lang::list [--profile P] [--enabled]"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--enabled" "Only the enabled languages"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::lang::list --enabled"
		return "$RETURN_SUCCESS"
	fi
	local profile="" only="all"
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
	_shell::nvim::preset_table "$profile" lang "$only"
	return "$RETURN_SUCCESS"
}

# @description Enable language presets (or the recommended bundle). Dependencies (`lsp.core`) are switched on with
#   confirmation, the managed layer is regenerated, missing runtimes and keymap conflicts are reported afterwards.
#   Takes effect at the next Neovim start; `--install-tools` also installs the language servers, formatters, linters
#   and debug adapters through Mason, `--sync` also installs the plugins.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print what would change and write nothing.
# @option -y | --yes Do not ask for confirmation.
# @option -q | --quiet Print only warnings and errors.
# @option --profile Profile (default: the active one).
# @option --recommended Enable every language.
# @option --install-tools Run the headless Mason install for the enabled languages afterwards.
# @option --sync Also run the headless plugin sync.
# @arg $@ string Languages: python go java css html javascript react bash c (or full keys like lang.go).
# @exitcode 0 Enabled (missing runtimes are warnings).
# @exitcode 2 Invalid option, or nothing to enable.
# @exitcode 3 Unknown language.
# @exitcode 9 Declined.
# @example
#   shell::nvim::lang::enable python go
#   shell::nvim::lang::enable --recommended -y --install-tools
#
shell::nvim::lang::enable() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Enable Neovim language presets"
		shell::logger::usage "shell::nvim::lang::enable [-n] [-y] [--profile P] [--recommended] [--install-tools] [--sync] <language>..."
		shell::logger::option "-n, --dry-run" "Print what would change and write nothing"
		shell::logger::option "-y, --yes" "Do not ask for confirmation"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--recommended" "Enable every language"
		shell::logger::option "--install-tools" "Install the language servers and tools through Mason afterwards"
		shell::logger::option "--sync" "Also run the headless plugin sync"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::note "Languages: python go java css html javascript react bash c"
		shell::logger::example "shell::nvim::lang::enable python go --install-tools"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" names="" recommended="false" tools="false" sync="false"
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
		--recommended) recommended="true" ;;
		--install-tools) tools="true" ;;
		--sync) sync="true" ;;
		-*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		*) names="$names $1" ;;
		esac
		shift
	done
	[ "$recommended" = "true" ] && names="$names recommended"
	[ -n "$(printf '%s' "$names" | tr -d ' ')" ] || {
		shell::logger::error "Name a language (python go java css html javascript react bash c) or use --recommended."
		return "$RETURN_INVALID"
	}
	profile="$(_shell::nvim::preset_profile "$profile")" || return $?
	local keys
	keys="$(_shell::nvim::preset_resolve lang "$names")" || return $?
	local -a flags=(--profile "$profile")
	[ "$dry_run" = "true" ] && flags+=(-n)
	[ "$yes" = "true" ] && flags+=(-y)
	[ "$quiet" = "true" ] && flags+=(-q)
	[ "$sync" = "true" ] && flags+=(--sync)
	local -a karr=()
	local line
	while IFS= read -r line; do [ -n "$line" ] && karr+=("$line"); done <<EOF
$keys
EOF
	shell::nvim::feature::enable "${flags[@]}" "${karr[@]}" || return $?
	# The bundle stands for every language: report on all the ones now in effect.
	case " $(printf '%s' "$keys" | tr '\n' ' ') " in *" lang.recommended "*) karr=() ;; esac
	_shell::nvim::preset_report "$profile" lang "${karr[@]}" || shell::logger::warn "The languages are enabled; install the missing executables, then run shell::nvim::lang::install_tools."
	_shell::nvim::preset_conflict_note "$profile"
	if [ "$tools" = "true" ]; then
		local -a tf=(--profile "$profile")
		[ "$dry_run" = "true" ] && tf+=(-n)
		[ "$quiet" = "true" ] && tf+=(-q)
		shell::nvim::lang::install_tools "${tf[@]}" "${karr[@]}" || return $?
	fi
	return "$RETURN_SUCCESS"
}

# @description Disable language presets. The managed layer stops injecting their parsers, formatters, linters and
#   keys at the next start. Installed Mason packages stay installed (remove them with `shell::nvim::tools::*`).
# @option -h | --help Show help and return.
# @option -n | --dry-run Print what would change and write nothing.
# @option -y | --yes Do not ask for confirmation.
# @option -q | --quiet Print only warnings and errors.
# @option --profile Profile (default: the active one).
# @option --all Disable every language.
# @option --cascade Also disable the features that depend on the language (React needs JavaScript).
# @option --sync Also run the headless plugin sync.
# @arg $@ string Languages.
# @exitcode 0 Disabled.
# @exitcode 2 Invalid option, or nothing to disable.
# @exitcode 3 Unknown language.
# @exitcode 9 Declined.
# @example
#   shell::nvim::lang::disable java
#   shell::nvim::lang::disable --all -y
#
shell::nvim::lang::disable() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Disable Neovim language presets"
		shell::logger::usage "shell::nvim::lang::disable [-n] [-y] [--profile P] [--all] [--cascade] [--sync] <language>..."
		shell::logger::option "-n, --dry-run" "Print what would change and write nothing"
		shell::logger::option "-y, --yes" "Do not ask for confirmation"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--all" "Disable every language"
		shell::logger::option "--cascade" "Also disable the features that depend on it"
		shell::logger::option "--sync" "Also run the headless plugin sync"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::lang::disable java react"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" names="" all="false" cascade="false" sync="false"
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
		--all) all="true" ;;
		--cascade) cascade="true" ;;
		--sync) sync="true" ;;
		-*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		*) names="$names $1" ;;
		esac
		shift
	done
	[ "$all" = "true" ] && names="$names all"
	[ -n "$(printf '%s' "$names" | tr -d ' ')" ] || {
		shell::logger::error "Name a language, or use --all."
		return "$RETURN_INVALID"
	}
	profile="$(_shell::nvim::preset_profile "$profile")" || return $?
	local keys
	keys="$(_shell::nvim::preset_resolve lang "$names")" || return $?
	local -a flags=(--profile "$profile")
	[ "$dry_run" = "true" ] && flags+=(-n)
	[ "$yes" = "true" ] && flags+=(-y)
	[ "$quiet" = "true" ] && flags+=(-q)
	[ "$sync" = "true" ] && flags+=(--sync)
	{ [ "$cascade" = "true" ] || [ "$all" = "true" ]; } && flags+=(--cascade)
	local -a karr=()
	local line
	while IFS= read -r line; do [ -n "$line" ] && karr+=("$line"); done <<EOF
$keys
EOF
	shell::nvim::feature::disable "${flags[@]}" "${karr[@]}"
}

# @description Show the enabled languages and whether the executables they need exist on this machine.
#   Missing executables are reported with the install hint; nothing fails silently.
# @option -h | --help Show help and return.
# @option --profile Profile (default: the active one).
# @exitcode 0 Every enabled language has its executables (or none is enabled).
# @exitcode 2 Invalid option.
# @exitcode 3 An enabled language is missing an executable.
# @example
#   shell::nvim::lang::status
#
shell::nvim::lang::status() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Show the enabled languages and the runtimes they need"
		shell::logger::usage "shell::nvim::lang::status [--profile P]"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::lang::status --profile work"
		return "$RETURN_SUCCESS"
	fi
	local profile=""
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
	local out
	out="$(_shell::nvim::preset_table "$profile" lang enabled)"
	if [ "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" -le 1 ]; then
		shell::logger::info "No language is enabled for profile '$profile' (shell::nvim::lang::enable python go ...)."
		return "$RETURN_SUCCESS"
	fi
	printf '%s\n' "$out"
	_shell::nvim::preset_report "$profile" lang
}

# @description Install the language servers, formatters, linters and debug adapters of the enabled languages (or the
#   ones named) through Mason, headlessly. Uses `shell::nvim::tools::sync`, so the packages are also written to the
#   profile's tool list.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print the Neovim command and the package list, install nothing.
# @option -q | --quiet Print only warnings and errors.
# @option --profile Profile (default: the active one).
# @option --timeout Seconds to allow.
# @arg $@ string Optional languages (default: the enabled ones).
# @exitcode 0 Installed, or nothing to install.
# @exitcode 2 Invalid option.
# @exitcode 3 Unknown language, or Neovim is not installed.
# @exitcode 10 Timed out.
# @example
#   shell::nvim::lang::install_tools
#   shell::nvim::lang::install_tools go python --timeout 600
#
shell::nvim::lang::install_tools() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Install the language tools of the enabled languages through Mason"
		shell::logger::usage "shell::nvim::lang::install_tools [-n] [--profile P] [--timeout S] [<language>...]"
		shell::logger::option "-n, --dry-run" "Print the command and the package list, install nothing"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--timeout" "Seconds to allow"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::lang::install_tools go"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" names="" timeout=""
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--profile | --timeout)
			[ "$#" -ge 2 ] || {
				shell::logger::error "$1 needs a value"
				return "$RETURN_INVALID"
			}
			if [ "$1" = "--profile" ]; then profile="$2"; else timeout="$2"; fi
			shift
			;;
		-*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		*) names="$names $1" ;;
		esac
		shift
	done
	profile="$(_shell::nvim::preset_profile "$profile")" || return $?
	local keys k t langs=""
	if [ -n "$(printf '%s' "$names" | tr -d ' ')" ]; then
		keys="$(_shell::nvim::preset_resolve lang "$names")" || return $?
	else
		keys=""
		for k in $(_shell::nvim::preset_keys lang); do
			_shell::nvim::feature_effective "$profile" "$k" && keys="$keys $k"
		done
	fi
	for k in $(_shell::nvim::words "$keys"); do
		t="$(_shell::nvim::lang_tools_name "$k")"
		[ -n "$t" ] || continue
		case " $langs " in *" $t "*) ;; *) langs="$langs $t" ;; esac
	done
	if [ -z "$(printf '%s' "$langs" | tr -d ' ')" ]; then
		shell::logger::info "No language with Mason tools is enabled: nothing to install."
		return "$RETURN_SUCCESS"
	fi
	local -a args=(--profile "$profile" --lang "$(printf '%s' "$langs" | sed 's/^ //; s/ /,/g')")
	[ "$dry_run" = "true" ] && args+=(-n)
	[ "$quiet" = "true" ] && args+=(-q)
	[ -n "$timeout" ] && args+=(--timeout "$timeout")
	shell::nvim::tools::sync "${args[@]}"
}

# @description Pick language presets with fzf (Tab marks several, the preview shows the toolchain and the
#   executables it needs) and flip them. A thin wrapper over `shell::nvim::feature::fzf --group lang`.
# @option -h | --help Show help and return.
# @option -n | --dry-run Choose, but only print what would change.
# @option -y | --yes Do not ask for confirmation.
# @option --profile Profile (default: the active one).
# @option --sync Run the headless plugin sync after each change.
# @exitcode 0 Left the picker.
# @exitcode 2 Invalid option.
# @exitcode 3 fzf is missing and could not be installed.
# @example
#   shell::nvim::lang::fzf
#
shell::nvim::lang::fzf() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Pick language presets and turn them on or off"
		shell::logger::usage "shell::nvim::lang::fzf [-n] [-y] [--profile P] [--sync]"
		shell::logger::option "-n, --dry-run" "Choose, but only print what would change"
		shell::logger::option "-y, --yes" "Do not ask for confirmation"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--sync" "Run the headless plugin sync after each change"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::lang::fzf"
		return "$RETURN_SUCCESS"
	fi
	shell::nvim::feature::fzf --group lang "$@"
}
