#!/usr/bin/env bash
# @file nvim/alias.sh
# @brief Short aliases for the Neovim manager, the IDE functions and the project functions, with collision checks.
# @description
#   `snvim` (in alias/alias.sh) already opens `shell::nvim::manage`, so the generated set covers the project and IDE functions.
#   The alias set is generated, not hand-written, so it can be switched on and off and never takes over a name you already
#   use. `shell::nvim::ide::alias enable` checks every name against what the shell knows (`command -v`: commands, functions
#   and aliases) and against the library's own alias file; a name that is taken is skipped, or renamed with `--rename`, and
#   every skip is reported. The result is `~/.shell-config/nvim/ide/aliases.sh`, loaded by `src/alias/nvim.sh` the same way
#   the library's other aliases are (the alias group of the loader). `-n` variants (`snepo-n`) run the dry run of the function.

# @internal
# @description Print the alias table: `alias<TAB>target<TAB>description`. A dry-run twin (`<alias>-n`) is listed for every
#   function that has `-n`.
# @stdout One line per alias.
# @exitcode 0 Always.
# @example
#   _shell::nvim::alias_table | cut -f1
#
_shell::nvim::alias_table() {
	cat <<'EOF'
snepo	shell::nvim::project::open	Open a project in the IDE workspace
snepf	shell::nvim::project::fzf	Pick a project (recent and registered) and open it
snepr	shell::nvim::project::register	Register a project root
snepu	shell::nvim::project::unregister	Unregister project roots
snepl	shell::nvim::project::list	List registered roots and projects
snepc	shell::nvim::project::recent	Recently opened projects
sneia	shell::nvim::ide::apply	Apply an IDE preset (minimal, standard, full)
sneil	shell::nvim::ide::list	List the IDE components and their state
sneip	shell::nvim::ide::preset_fzf	Pick an IDE preset with fzf
sneif	shell::nvim::ide::fzf	Flip IDE components with fzf
sneic	shell::nvim::ide::conflicts	Report IDE keymap conflicts
sneik	shell::nvim::ide::keymap	Keymap profiles (default, vscode, intellij)
sneim	shell::nvim::ide::limits	Show and change the IDE limits
sneit	shell::nvim::ide::perf	Measure IDE startup against the budget
sneis	shell::nvim::ide::status	Buffers, language servers and terminals in use
sneix	shell::nvim::ide::clean	Release idle buffers, language servers and terminals
sneie	shell::nvim::ide::alias	List, enable or disable these aliases
EOF
}

# @internal
# @description Tell why a name cannot be used for an alias: another command, function or alias already has it. Prints nothing
#   (and returns 1) when the name is free, or when it is already this very alias.
# @arg $1 string Alias name.
# @arg $2 string The function it would point to.
# @stdout What owns the name.
# @exitcode 0 Taken.
# @exitcode 1 Free.
# @example
#   _shell::nvim::alias_taken sne shell::nvim::manage
#
_shell::nvim::alias_taken() {
	local known
	known="$(command -v "$1" 2>/dev/null)" || known=""
	if [ -n "$known" ]; then
		case "$known" in
		*"$2"*) ;; # it is this alias (generated earlier)
		*)
			printf '%s\n' "$known"
			return 0
			;;
		esac
	fi
	if [ -f "$SHELL_SRC_DIR/alias/alias.sh" ] && grep -qE "^[[:space:]]*alias[[:space:]]+$1=" "$SHELL_SRC_DIR/alias/alias.sh"; then
		printf 'alias %s (src/alias/alias.sh)\n' "$1"
		return 0
	fi
	return 1
}

# @internal
# @description Resolve the alias table against what is taken. Prints `alias<TAB>target<TAB>description<TAB>state` where state
#   is `ok`, `renamed:<new>` or `skipped:<owner>`.
# @arg $1 string `rename` to rename a taken name instead of skipping it.
# @stdout One line per alias.
# @exitcode 0 Always.
# @example
#   _shell::nvim::alias_resolve skip
#
_shell::nvim::alias_resolve() {
	local name target desc owner tab try
	tab="$(printf '\t')"
	hash -r 2>/dev/null # a command installed after the shell started must still be seen
	_shell::nvim::alias_table | while IFS="$tab" read -r name target desc; do
		if owner="$(_shell::nvim::alias_taken "$name" "$target")"; then
			if [ "${1-}" = "rename" ]; then
				try="${name}_"
				if _shell::nvim::alias_taken "$try" "$target" >/dev/null; then
					printf '%s\t%s\t%s\tskipped:%s\n' "$name" "$target" "$desc" "$owner"
				else
					printf '%s\t%s\t%s\trenamed:%s\n' "$name" "$target" "$desc" "$try"
				fi
			else
				printf '%s\t%s\t%s\tskipped:%s\n' "$name" "$target" "$desc" "$owner"
			fi
		else
			printf '%s\t%s\t%s\tok\n' "$name" "$target" "$desc"
		fi
	done
}

# @description List, enable or disable the short aliases of the Neovim functions. `enable` writes the alias file after checking
#   every name for a collision (a taken name is skipped, or renamed with `--rename`, and reported); `disable` removes it;
#   `list` shows each alias with its target, its description and its state. Open a new shell (or source the printed file) to use them.
# @option -h | --help Show help and return.
# @option --rename Rename a taken alias (a trailing `_`) instead of skipping it.
# @option -n | --dry-run Print what would change and write nothing.
# @option -q | --quiet Print only warnings and errors.
# @arg $1 string Subcommand: list (default), enable, disable.
# @exitcode 0 Done.
# @exitcode 2 Invalid option or subcommand.
# @exitcode 7 The alias file exists and was not generated (left alone).
# @example
#   shell::nvim::ide::alias enable
#   shell::nvim::ide::alias list
#
shell::nvim::ide::alias() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "List, enable or disable the short aliases of the Neovim functions"
		shell::logger::usage "shell::nvim::ide::alias [list | enable | disable] [--rename] [-n] [-q]"
		shell::logger::option "list" "Every alias with its target, description and state"
		shell::logger::option "enable" "Write the alias file; taken names are skipped and reported"
		shell::logger::option "disable" "Remove the alias file"
		shell::logger::option "--rename" "Rename a taken alias with a trailing underscore instead of skipping it"
		shell::logger::option "-n, --dry-run" "Print what would change and write nothing"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::note "File: $SHELL_NVIM_IDE_ALIASES_FILE, loaded with the library's other aliases. Append -n to an alias for the dry run (snepo-n)."
		shell::logger::example "shell::nvim::ide::alias enable"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" sub="" mode="skip" rows content line name target state owner tab skipped=""
	tab="$(printf '\t')"
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--rename) mode="rename" ;;
		-*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		*)
			[ -z "$sub" ] || {
				shell::logger::error "Too many arguments: $1"
				return "$RETURN_INVALID"
			}
			sub="$1"
			;;
		esac
		shift
	done
	[ -n "$sub" ] || sub="list"
	case "$sub" in
	list)
		rows="$(_shell::nvim::alias_resolve "$mode")"
		printf '%-8s %-34s %-9s %s\n' "ALIAS" "TARGET" "STATE" "WHAT IT DOES"
		printf '%s\n' "$rows" | while IFS="$tab" read -r name target line state; do
			case "$state" in
			ok) state="free" ;;
			renamed:*) state="as ${state#renamed:}" ;;
			skipped:*) state="taken" ;;
			esac
			printf '%-8s %-34s %-9s %s\n' "$name" "${target#shell::nvim::}" "$state" "$line"
		done
		if [ -f "$SHELL_NVIM_IDE_ALIASES_FILE" ]; then
			printf '\nEnabled: %s\n' "$SHELL_NVIM_IDE_ALIASES_FILE"
		else
			printf '\nNot enabled: shell::nvim::ide::alias enable\n'
		fi
		;;
	enable)
		rows="$(_shell::nvim::alias_resolve "$mode")"
		content="# GENERATED by shell::nvim (shell::nvim::ide::alias). Aliases of the Neovim IDE functions; regenerate with shell::nvim::ide::alias enable, remove with disable."
		while IFS="$tab" read -r name target line state; do
			[ -n "$name" ] || continue
			case "$state" in
			ok) ;;
			renamed:*) name="${state#renamed:}" ;;
			skipped:*)
				owner="${state#skipped:}"
				skipped="$skipped
  $name (already $owner)"
				continue
				;;
			esac
			content="$content
alias $name=\"$target\"
alias $name-n=\"$target -n\""
		done <<EOF
$rows
EOF
		_shell::nvim::write_managed "$SHELL_NVIM_IDE_ALIASES_FILE" "$content" || return $?
		[ -z "$skipped" ] || shell::logger::warn "Skipped, the name is taken (use --rename for a trailing underscore):$skipped"
		[ "$dry_run" = "true" ] || [ "$quiet" = "true" ] || _shell::nvim::ok "Aliases written to $SHELL_NVIM_IDE_ALIASES_FILE: open a new shell, or: source \"$SHELL_NVIM_IDE_ALIASES_FILE\""
		;;
	disable)
		if [ ! -e "$SHELL_NVIM_IDE_ALIASES_FILE" ]; then
			_shell::nvim::info "The aliases are not enabled."
			return "$RETURN_SUCCESS"
		fi
		if ! sed -n '1p' "$SHELL_NVIM_IDE_ALIASES_FILE" | grep -q 'GENERATED by shell::nvim'; then
			shell::logger::warn "$SHELL_NVIM_IDE_ALIASES_FILE is not a generated file: left alone."
			return "$RETURN_EXISTS"
		fi
		if [ "$dry_run" = "true" ]; then
			_shell::nvim::info "[dry-run] would remove $SHELL_NVIM_IDE_ALIASES_FILE"
			return "$RETURN_SUCCESS"
		fi
		rm -f "$SHELL_NVIM_IDE_ALIASES_FILE"
		[ "$quiet" = "true" ] || _shell::nvim::ok "Aliases disabled. They stay defined in shells that are already open (unalias them or open a new shell)."
		;;
	*)
		shell::logger::error "Unknown subcommand '$sub'. Use: list, enable, disable."
		return "$RETURN_INVALID"
		;;
	esac
	return "$RETURN_SUCCESS"
}
