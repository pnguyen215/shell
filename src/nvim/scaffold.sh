#!/usr/bin/env bash
# @file nvim/scaffold.sh
# @brief Generate a modular Lua starter config (lazy.nvim, LSP, completion, treesitter, picker, git, format, lint, DAP).
# @description
#   Layout written into the profile's config directory:
#
#     init.lua                      entry point
#     lua/core/{options,keymaps,autocmds}.lua
#     lua/config/{lazy,diagnostics,lsp}.lua    plugin manager bootstrap (with lockfile) and shared setup
#     lua/plugins/<feature>.lua     one lazy.nvim spec file per feature
#     lua/user/init.lua             your own layer, loaded last
#     mason-tools.txt               your extra Mason packages (see shell::nvim::tools::sync)
#
#   The files are templates under SHELL_NVIM_TEMPLATE_DIR (src/data/nvim). Only missing files are created:
#   a file that already exists is never opened for writing, so edits are always safe, and re-running with a
#   bigger preset only adds what is absent. Anything of yours belongs in lua/user/ or in extra
#   lua/plugins/*.lua files, which are never generated. What was generated is recorded with checksums in
#   `.shell-nvim.manifest`, so `--status` can tell edited files from untouched ones.
#
#   Presets (plugin groups): minimal = treesitter picker whichkey statusline;
#   standard = minimal + lsp completion git format lint; full = standard + dap.

# @internal
# @description Print the template files (relative paths, one per line) for a preset and its adjustments.
# @arg $1 string Preset: minimal, standard or full.
# @arg $2 string Picker: telescope or fzf-lua.
# @arg $3 string Groups to add (space or comma separated).
# @arg $4 string Groups to remove.
# @stdout Relative file paths.
# @exitcode 0 Success.
# @exitcode 2 Unknown preset, picker or group.
# @example
#   _shell::nvim::scaffold_files standard telescope "dap" "lint"
#
_shell::nvim::scaffold_files() {
	local preset="$1" picker="$2" with="$3" without="$4" groups g valid
	case "$preset" in
	minimal) groups="$SHELL_NVIM_PRESET_MINIMAL" ;;
	standard) groups="$SHELL_NVIM_PRESET_STANDARD" ;;
	full) groups="$SHELL_NVIM_PRESET_FULL" ;;
	*)
		shell::logger::error "Unknown preset '$preset': use minimal, standard or full"
		return "$RETURN_INVALID"
		;;
	esac
	case "$picker" in
	telescope | fzf-lua) ;;
	*)
		shell::logger::error "Unknown picker '$picker': use telescope or fzf-lua"
		return "$RETURN_INVALID"
		;;
	esac
	for g in $(_shell::nvim::words "$with $without"); do
		valid="false"
		case " $SHELL_NVIM_GROUPS " in *" $g "*) valid="true" ;; esac
		if [ "$valid" != "true" ]; then
			shell::logger::error "Unknown plugin group '$g': choose from $SHELL_NVIM_GROUPS"
			return "$RETURN_INVALID"
		fi
	done
	for g in $(_shell::nvim::words "$with"); do
		case " $groups " in *" $g "*) ;; *) groups="$groups $g" ;; esac
	done
	for g in $(_shell::nvim::words "$without"); do
		groups="$(printf '%s\n' "$groups" | tr ' ' '\n' | grep -vx "$g" | tr '\n' ' ')"
	done

	printf '%s\n' init.lua lua/core/options.lua lua/core/keymaps.lua lua/core/autocmds.lua \
		lua/config/lazy.lua lua/config/diagnostics.lua lua/plugins/colorscheme.lua lua/plugins/mason.lua \
		lua/user/init.lua mason-tools.txt
	for g in $(_shell::nvim::words "$groups"); do
		case "$g" in
		picker) printf 'lua/plugins/picker-%s.lua\n' "$picker" ;;
		lsp) printf 'lua/plugins/lsp.lua\nlua/config/lsp.lua\n' ;;
		*) printf 'lua/plugins/%s.lua\n' "$g" ;;
		esac
	done
}

# @description Generate the modular starter config for a profile (only missing files; nothing is overwritten).
#   Presets: minimal, standard (default) or full; adjust with `--with` and `--without` (groups: treesitter,
#   picker, whichkey, statusline, lsp, completion, git, format, lint, dap) and choose the picker with
#   `--picker telescope|fzf-lua`. `--status` shows which generated files you have edited; `--list` shows the
#   files a selection would create.
# @option -h | --help Show help and return.
# @option -n | --dry-run List what would be created, write nothing.
# @option -q | --quiet Print only warnings and errors.
# @option -v | --verbose Also list the files that were kept.
# @option --profile Profile to write into (default: the active profile).
# @option --dir Write into this absolute directory instead of a profile.
# @option --preset minimal, standard (default) or full.
# @option --picker telescope (default) or fzf-lua.
# @option --with Groups to add to the preset (comma or space separated).
# @option --without Groups to remove from the preset.
# @option --list Print the files of the selection and exit.
# @option --status Compare generated files with the manifest and exit.
# @exitcode 0 Success (created files, or everything already present).
# @exitcode 1 A file could not be written.
# @exitcode 2 Invalid option, preset, picker, group or directory.
# @exitcode 3 A template is missing from SHELL_NVIM_TEMPLATE_DIR.
# @example
#   shell::nvim::scaffold --profile work --preset standard
#   shell::nvim::scaffold --preset minimal --with git --picker fzf-lua
#   shell::nvim::scaffold --status
#
shell::nvim::scaffold() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Generate a modular Lua starter config (creates missing files only)"
		shell::logger::usage "shell::nvim::scaffold [-n] [-q] [--profile P | --dir DIR] [--preset minimal|standard|full] [--picker telescope|fzf-lua] [--with g,..] [--without g,..] [--list] [--status]"
		shell::logger::option "-n, --dry-run" "List what would be created, write nothing"
		shell::logger::option "--profile" "Profile to write into (default: the active one)"
		shell::logger::option "--dir" "Absolute directory to write into instead of a profile"
		shell::logger::option "--preset" "minimal, standard (default) or full"
		shell::logger::option "--picker" "telescope (default) or fzf-lua"
		shell::logger::option "--with" "Plugin groups to add: treesitter picker whichkey statusline lsp completion git format lint dap"
		shell::logger::option "--without" "Plugin groups to remove"
		shell::logger::option "--list" "Print the files of the selection and exit"
		shell::logger::option "--status" "Show generated files that were edited"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::scaffold --profile work --preset full"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false"
	local profile="" dir="" preset="$SHELL_NVIM_PRESET" picker="$SHELL_NVIM_PICKER" with="" without="" list="false" show_status="false"
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--profile | --dir | --preset | --picker | --with | --without)
			[ "$#" -ge 2 ] || {
				shell::logger::error "$1 needs a value"
				return "$RETURN_INVALID"
			}
			case "$1" in
			--profile) profile="$2" ;;
			--dir) dir="$2" ;;
			--preset) preset="$2" ;;
			--picker) picker="$2" ;;
			--with) with="$with $2" ;;
			--without) without="$without $2" ;;
			esac
			shift
			;;
		--list) list="true" ;;
		--status) show_status="true" ;;
		*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		esac
		shift
	done

	local files
	files="$(_shell::nvim::scaffold_files "$preset" "$picker" "$with" "$without")" || return "$RETURN_INVALID"
	if [ "$list" = "true" ]; then
		printf '%s\n' "$files"
		return "$RETURN_SUCCESS"
	fi

	if [ -n "$dir" ]; then
		case "$dir" in
		/?*) ;;
		*)
			shell::logger::error "--dir must be an absolute path"
			return "$RETURN_INVALID"
			;;
		esac
	else
		profile="$(_shell::nvim::resolve_profile "$profile")"
		dir="$(_shell::nvim::profile_dir "$profile" config)" || return "$RETURN_INVALID"
	fi
	local manifest="$dir/.shell-nvim.manifest" rel sum recorded

	if [ "$show_status" = "true" ]; then
		[ -r "$manifest" ] || {
			shell::logger::error "No manifest in $dir: nothing was generated there by shell::nvim::scaffold."
			return "$RETURN_NOT_FOUND"
		}
		while IFS="	" read -r recorded rel; do
			[ -n "$rel" ] || continue
			if [ ! -e "$dir/$rel" ]; then
				printf 'missing    %s\n' "$rel"
			elif [ "$(_shell::nvim::sha256 "$dir/$rel")" = "$recorded" ]; then
				printf 'unchanged  %s\n' "$rel"
			else
				printf 'edited     %s\n' "$rel"
			fi
		done <"$manifest"
		return "$RETURN_SUCCESS"
	fi

	local created=0 kept=0 tmp parent
	while IFS= read -r rel; do
		[ -n "$rel" ] || continue
		[ -r "$SHELL_NVIM_TEMPLATE_DIR/$rel" ] || {
			shell::logger::error "Template missing: $SHELL_NVIM_TEMPLATE_DIR/$rel"
			return "$RETURN_NOT_FOUND"
		}
		if [ -e "$dir/$rel" ] || [ -L "$dir/$rel" ]; then
			kept=$((kept + 1))
			_shell::nvim::debug "kept (exists): $rel"
			continue
		fi
		created=$((created + 1))
		if [ "$dry_run" = "true" ]; then
			shell::logger::info "would create: $dir/$rel"
			continue
		fi
		parent="$dir"
		case "$rel" in */*) parent="$dir/${rel%/*}" ;; esac
		mkdir -p "$parent" || return "$RETURN_FAILURE"
		tmp="$dir/$rel.tmp.$$"
		if ! cp "$SHELL_NVIM_TEMPLATE_DIR/$rel" "$tmp" || ! mv "$tmp" "$dir/$rel"; then
			rm -f "$tmp"
			shell::logger::error "Could not write $dir/$rel"
			return "$RETURN_FAILURE"
		fi
		sum="$(_shell::nvim::sha256 "$dir/$rel")"
		printf '%s\t%s\n' "$sum" "$rel" >>"$manifest"
		_shell::nvim::debug "created: $rel"
	done <<EOF
$files
EOF
	if [ "$dry_run" = "true" ]; then
		_shell::nvim::info "$created file(s) would be created in $dir, $kept already present (never overwritten)."
	else
		_shell::nvim::ok "Scaffold: $created file(s) created, $kept already present (never overwritten) in $dir"
	fi
	return "$RETURN_SUCCESS"
}
