#!/usr/bin/env bash
# @file nvim/env.sh
# @brief Environment and dependency check for the Neovim toolkit (OS, package manager, prerequisites, Nerd Font).
# @description
#   `shell::nvim::env::check` is read-only and reports; `shell::nvim::env::install` installs what is missing
#   through the library's package manager layer (`shell::package::install`); `shell::nvim::env::font` only
#   looks for a Nerd Font and never installs one.
#
#   Required: git, curl, a C compiler and make (treesitter parsers are compiled), ripgrep (`rg`), fd
#   (`fd`, or `fdfind` on Debian/Ubuntu), node, python3 with pip and venv, and a clipboard provider
#   (pbcopy on macOS; wl-copy, xclip, xsel or win32yank on Linux). Optional: lazygit, fzf.

# @internal
# @description Tell whether one prerequisite is available.
# @arg $1 string One of: git curl cc make rg fd node python3 clipboard lazygit fzf.
# @exitcode 0 Available.
# @exitcode 1 Missing.
# @example
#   _shell::nvim::dep_have rg || echo "ripgrep is missing"
#
_shell::nvim::dep_have() {
	case "${1-}" in
	cc) command -v cc >/dev/null 2>&1 || command -v gcc >/dev/null 2>&1 || command -v clang >/dev/null 2>&1 ;;
	fd) command -v fd >/dev/null 2>&1 || command -v fdfind >/dev/null 2>&1 ;;
	python3)
		command -v python3 >/dev/null 2>&1 &&
			python3 -m pip --version >/dev/null 2>&1 &&
			python3 -m venv --help >/dev/null 2>&1
		;;
	clipboard)
		command -v pbcopy >/dev/null 2>&1 || command -v wl-copy >/dev/null 2>&1 ||
			command -v xclip >/dev/null 2>&1 || command -v xsel >/dev/null 2>&1 ||
			command -v win32yank.exe >/dev/null 2>&1
		;;
	git | curl | make | rg | node | lazygit | fzf) command -v "$1" >/dev/null 2>&1 ;;
	*) return 1 ;;
	esac
}

# @internal
# @description Print the native packages that provide a prerequisite, one per line.
# @arg $1 string The prerequisite (see `_shell::nvim::dep_have`).
# @arg $2 string Package manager (apt, dnf, yum, pacman, zypper, apk, brew).
# @stdout Package names; nothing when the manager has none (the caller prints a hint).
# @exitcode 0 Packages printed.
# @exitcode 1 No package for this manager.
# @example
#   _shell::nvim::dep_packages fd apt   # fd-find
#
_shell::nvim::dep_packages() {
	local dep="${1-}" mgr="${2-}"
	case "$dep" in
	git | curl | fzf) printf '%s\n' "$dep" ;;
	rg) printf 'ripgrep\n' ;;
	cc | make)
		case "$mgr" in
		apt) printf 'build-essential\n' ;;
		pacman) printf 'base-devel\n' ;;
		apk) printf 'build-base\n' ;;
		dnf | yum | zypper) printf 'gcc\nmake\n' ;;
		brew)
			[ "$dep" = "make" ] && printf 'make\n' || return 1
			;;
		*) return 1 ;;
		esac
		;;
	fd)
		case "$mgr" in
		apt | dnf | yum) printf 'fd-find\n' ;;
		*) printf 'fd\n' ;;
		esac
		;;
	node)
		case "$mgr" in
		brew) printf 'node\n' ;;
		*) printf 'nodejs\nnpm\n' ;;
		esac
		;;
	python3)
		case "$mgr" in
		apt) printf 'python3\npython3-pip\npython3-venv\n' ;;
		dnf | yum | zypper) printf 'python3\npython3-pip\n' ;;
		pacman) printf 'python\npython-pip\n' ;;
		apk) printf 'python3\npy3-pip\n' ;;
		brew) printf 'python\n' ;;
		*) return 1 ;;
		esac
		;;
	clipboard)
		[ "$mgr" = "brew" ] && return 1
		if [ -n "${WAYLAND_DISPLAY-}" ]; then printf 'wl-clipboard\n'; else printf 'xclip\n'; fi
		;;
	lazygit)
		case "$mgr" in
		brew | pacman | apk) printf 'lazygit\n' ;;
		*) return 1 ;;
		esac
		;;
	*) return 1 ;;
	esac
}

# @description Look for a Nerd Font and report it; a missing font is a warning, never an error.
#   Searches the usual font directories (and `fc-list` when present) for files or families with "nerd" in
#   the name. Nothing is installed: pick one at https://www.nerdfonts.com (for example
#   `brew install --cask font-jetbrains-mono-nerd-font` on macOS).
# @option -h | --help Show help and return.
# @option -q | --quiet Print nothing, only return the status.
# @exitcode 0 A Nerd Font was found.
# @exitcode 1 None was found (a warning was printed).
# @example
#   shell::nvim::env::font || echo "icons will render as boxes"
#
shell::nvim::env::font() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Detect an installed Nerd Font (warn only; never installs one)"
		shell::logger::usage "shell::nvim::env::font [-q]"
		shell::logger::option "-q, --quiet" "Print nothing, only return the status"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::env::font"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false"
	while [ "$#" -gt 0 ]; do
		_shell::nvim::flag "$1" || {
			shell::logger::error "Unknown option: $1"
			return "$RETURN_INVALID"
		}
		shift
	done

	local dir found=""
	for dir in "$HOME/Library/Fonts" /Library/Fonts "$HOME/.local/share/fonts" "$HOME/.fonts" /usr/share/fonts /usr/local/share/fonts; do
		[ -d "$dir" ] || continue
		found="$(find "$dir" -iname '*nerd*' 2>/dev/null | sed -n '1p')"
		[ -n "$found" ] && break
	done
	if [ -z "$found" ] && command -v fc-list >/dev/null 2>&1; then
		found="$(fc-list 2>/dev/null | grep -i 'nerd' | sed -n '1p')"
	fi
	if [ -n "$found" ]; then
		_shell::nvim::info "Nerd Font: found"
		return "$RETURN_SUCCESS"
	fi
	if [ "$quiet" != "true" ]; then
		shell::logger::warn "No Nerd Font found: icons in the statusline and file tree will render as boxes. Install one from https://www.nerdfonts.com and select it in your terminal (it is not installed for you)."
	fi
	return "$RETURN_FAILURE"
}

# @description Report the platform and every prerequisite of the Neovim toolkit (read-only).
#   Shows OS, architecture, package manager, each required and optional tool, the installed Neovim against
#   the minimum the generated config supports (SHELL_NVIM_MIN_VERSION), and warns about a missing Nerd Font.
# @option -h | --help Show help and return.
# @option --missing Print only the names of missing required tools, one per line (no report).
# @option --optional Count the optional tools (lazygit, fzf) as required.
# @option -q | --quiet Print only warnings and errors.
# @stdout With `--missing`: the missing names.
# @exitcode 0 Every required tool is present.
# @exitcode 3 At least one required tool is missing.
# @example
#   shell::nvim::env::check
#   shell::nvim::env::check --missing
#
shell::nvim::env::check() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Report OS, package manager and the prerequisites of the Neovim toolkit"
		shell::logger::usage "shell::nvim::env::check [--missing] [--optional] [-q]"
		shell::logger::option "--missing" "Print only the missing required tools, one per line"
		shell::logger::option "--optional" "Treat lazygit and fzf as required too"
		shell::logger::option "-q, --quiet" "Print only warnings and errors"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::env::check"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" only_missing="false" strict_optional="false"
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--missing) only_missing="true" ;;
		--optional) strict_optional="true" ;;
		*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		esac
		shift
	done

	local dep missing=0 required="$SHELL_NVIM_DEPS_REQUIRED"
	[ "$strict_optional" = "true" ] && required="$required $SHELL_NVIM_DEPS_OPTIONAL"

	if [ "$only_missing" = "true" ]; then
		local names=""
		for dep in $(_shell::nvim::words "$required"); do
			_shell::nvim::dep_have "$dep" || names="$names$dep"$'\n'
		done
		[ -z "$names" ] && return "$RETURN_SUCCESS"
		printf '%s' "$names"
		return "$RETURN_NOT_FOUND"
	fi

	local manager
	manager="$(shell::package::manager 2>/dev/null)" || manager="unknown"
	_shell::nvim::info "Platform: $(shell::os::type) / $(shell::os::arch), package manager: $manager"
	if [ "$manager" = "unknown" ]; then
		shell::logger::warn "No supported package manager found: missing tools cannot be installed automatically."
	fi

	local is_req
	for dep in $(_shell::nvim::words "$SHELL_NVIM_DEPS_REQUIRED $SHELL_NVIM_DEPS_OPTIONAL"); do
		is_req="false"
		case " $required " in *" $dep "*) is_req="true" ;; esac
		if _shell::nvim::dep_have "$dep"; then
			_shell::nvim::info "  ok       $dep"
		elif [ "$is_req" = "true" ]; then
			shell::logger::error "  missing  $dep (required)"
			missing=$((missing + 1))
		else
			shell::logger::warn "  missing  $dep (optional)"
		fi
	done

	local cur
	if cur="$(_shell::nvim::version_of 2>/dev/null)" && [ -n "$cur" ]; then
		if [ "$cur" != "nightly" ] && [ "$(_shell::nvim::vcmp "$cur" "$SHELL_NVIM_MIN_VERSION")" = "-1" ]; then
			shell::logger::warn "  nvim $cur is older than $SHELL_NVIM_MIN_VERSION, which the generated config needs: run shell::nvim::upgrade"
		else
			_shell::nvim::info "  ok       nvim $cur"
		fi
	else
		shell::logger::warn "  missing  nvim (install it with shell::nvim::install)"
	fi

	shell::nvim::env::font -q || shell::logger::warn "  no Nerd Font found (not installed for you; see shell::nvim::env::font -h)"

	if [ "$missing" -gt 0 ]; then
		shell::logger::error "$missing required tool(s) missing: run shell::nvim::env::install"
		return "$RETURN_NOT_FOUND"
	fi
	_shell::nvim::ok "All required tools are present."
	return "$RETURN_SUCCESS"
}

# @description Install the missing prerequisites with the native package manager.
#   Asks for confirmation (the package manager may use sudo); `--dry-run` prints the commands only.
#   On Debian and Ubuntu the `fd` binary is called `fdfind`: a user-level `fd` link is created next to
#   the toolkit's binary link. A tool the manager does not package gets a hint instead of a failure.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print the commands instead of running them.
# @option -y | --yes Do not ask for confirmation.
# @option --optional Also install lazygit and fzf.
# @option -q | --quiet Print only warnings and errors.
# @exitcode 0 Everything required is present afterwards (or dry-run printed).
# @exitcode 1 A package failed to install.
# @exitcode 2 Invalid option, or not interactive without `--yes`.
# @exitcode 3 No package manager is available.
# @exitcode 9 Declined.
# @example
#   shell::nvim::env::install -n
#   shell::nvim::env::install -y --optional
#
shell::nvim::env::install() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Install the missing prerequisites of the Neovim toolkit"
		shell::logger::usage "shell::nvim::env::install [-n] [-y] [--optional] [-q]"
		shell::logger::option "-n, --dry-run" "Print the commands instead of executing them"
		shell::logger::option "-y, --yes" "Do not ask for confirmation"
		shell::logger::option "--optional" "Also install lazygit and fzf"
		shell::logger::option "-q, --quiet" "Print only warnings and errors"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::env::install -n"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" optional="false"
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--optional) optional="true" ;;
		*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		esac
		shift
	done

	local deps="$SHELL_NVIM_DEPS_REQUIRED" dep missing="" manager pkgs="" p
	[ "$optional" = "true" ] && deps="$deps $SHELL_NVIM_DEPS_OPTIONAL"
	for dep in $(_shell::nvim::words "$deps"); do
		_shell::nvim::dep_have "$dep" || missing="$missing $dep"
	done
	if [ -z "$missing" ]; then
		_shell::nvim::ok "Nothing to install: every prerequisite is present."
		return "$RETURN_SUCCESS"
	fi

	manager="$(shell::package::manager 2>/dev/null)" || manager="unknown"
	if [ "$manager" = "unknown" ] && ! shell::os::is_macos; then
		shell::logger::error "No supported package manager found; install these yourself:$missing"
		return "$RETURN_NOT_FOUND"
	fi

	for dep in $(_shell::nvim::words "$missing"); do
		if p="$(_shell::nvim::dep_packages "$dep" "$manager")" && [ -n "$p" ]; then
			pkgs="$pkgs $(printf '%s' "$p" | tr '\n' ' ')"
		elif [ "$dep" = "cc" ] && [ "$manager" = "brew" ]; then
			shell::logger::warn "A C compiler comes with the Xcode command line tools: run 'xcode-select --install'."
		else
			shell::logger::warn "No $manager package for '$dep'; install it by hand."
		fi
	done
	if [ -z "$(printf '%s' "$pkgs" | tr -d ' ')" ]; then
		return "$RETURN_NOT_FOUND"
	fi

	_shell::nvim::info "Missing:$missing"
	_shell::nvim::confirm "Install with $manager:$pkgs?" || return $?

	local -a pkg_args=()
	[ "$dry_run" = "true" ] && pkg_args=(-n)
	for p in $(_shell::nvim::words "$pkgs"); do pkg_args=(${pkg_args[@]+"${pkg_args[@]}"} "$p"); done
	shell::package::install ${pkg_args[@]+"${pkg_args[@]}"} || return "$RETURN_FAILURE"

	# Debian and Ubuntu install fd as `fdfind`: give it its usual name without touching system paths.
	if [ "$dry_run" != "true" ] && ! command -v fd >/dev/null 2>&1 && command -v fdfind >/dev/null 2>&1; then
		mkdir -p "$SHELL_NVIM_BIN_DIR" && ln -sf "$(command -v fdfind)" "$SHELL_NVIM_BIN_DIR/fd" &&
			_shell::nvim::info "Linked fd -> fdfind in $SHELL_NVIM_BIN_DIR (make sure it is on PATH)"
	fi
	[ "$dry_run" = "true" ] && return "$RETURN_SUCCESS"

	hash -r 2>/dev/null || rehash 2>/dev/null
	shell::nvim::env::check -q --missing >/dev/null || {
		shell::logger::error "Some prerequisites are still missing: run shell::nvim::env::check"
		return "$RETURN_NOT_FOUND"
	}
	_shell::nvim::ok "Prerequisites installed."
	return "$RETURN_SUCCESS"
}
