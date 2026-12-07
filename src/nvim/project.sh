#!/usr/bin/env bash
# @file nvim/project.sh
# @brief Open a project in Neovim's IDE workspace, with registered project roots and a recent-projects list.
# @description
#   `shell::nvim::project::open` starts Neovim in a project folder with a profile (NVIM_APPNAME), optionally applying an
#   IDE preset first, and tells the IDE components how to start (tree open or closed, terminal open or closed, restore
#   the session or start clean) through environment variables the IDE specs read. `--dry-run` prints the command.
#
#   Project sources, all under `~/.shell-config/nvim/ide/`:
#     projects.conf   registered roots, written by `register` and `unregister` (generated, with a header)
#     recent          projects opened lately, newest first, kept to SHELL_NVIM_IDE_RECENT_MAX entries
#   A root is either a project (it has a marker such as `.git`) or a folder that holds projects (its sub-folders with a
#   marker are offered). SHELL_NVIM_PROJECT_ROOTS adds roots from the environment (colon separated, read only).
#   A projects.conf without the `GENERATED` header is yours: it is read but never rewritten.

# @internal
# @description Resolve a folder to its absolute physical path. A leading `~` is expanded.
# @arg $1 string Path.
# @stdout The absolute path.
# @exitcode 0 Resolved.
# @exitcode 3 Not a directory.
# @example
#   dir="$(_shell::nvim::project_abs "~/code/app")" || return $?
#
_shell::nvim::project_abs() {
	local p="${1-}"
	# shellcheck disable=SC2088  # the literal ~ of an argument that arrived quoted
	case "$p" in
	"~" | "~/"*) p="$HOME${p#"~"}" ;;
	esac
	[ -n "$p" ] && [ -d "$p" ] || return "$RETURN_NOT_FOUND"
	_shell::nvim::project_key "$p" || return "$RETURN_NOT_FOUND"
}

# @internal
# @description Tell whether a folder holds a project: it contains one of SHELL_NVIM_IDE_ROOT_MARKERS.
# @arg $1 string Folder.
# @exitcode 0 It is a project.
# @exitcode 1 It is not.
# @example
#   _shell::nvim::project_is "$dir" && echo project
#
_shell::nvim::project_is() {
	local m
	for m in $(_shell::nvim::words "$SHELL_NVIM_IDE_ROOT_MARKERS"); do
		[ -e "$1/$m" ] && return 0
	done
	return 1
}

# @internal
# @description Print the lines of a state file without comments and blank lines.
# @arg $1 string File.
# @stdout The entries.
# @exitcode 0 Always.
# @example
#   _shell::nvim::project_entries "$SHELL_NVIM_IDE_PROJECTS_FILE"
#
_shell::nvim::project_entries() {
	[ -f "${1-}" ] || return 0
	sed '/^[[:space:]]*#/d; /^[[:space:]]*$/d' "$1"
}

# @internal
# @description Print the registered project roots: the generated list, then SHELL_NVIM_PROJECT_ROOTS. No duplicates.
# @stdout Paths, one per line.
# @exitcode 0 Always.
# @example
#   _shell::nvim::project_roots
#
_shell::nvim::project_roots() {
	{
		_shell::nvim::project_entries "$SHELL_NVIM_IDE_PROJECTS_FILE"
		printf '%s\n' "$SHELL_NVIM_PROJECT_ROOTS" | tr ':' '\n' | sed '/^$/d'
	} | awk '!seen[$0]++'
}

# @internal
# @description Print the sub-folders of a root that hold a project (hidden folders are skipped), sorted.
# @arg $1 string Root folder.
# @stdout Paths, one per line.
# @exitcode 0 Always.
# @example
#   _shell::nvim::project_children ~/code
#
_shell::nvim::project_children() {
	local d
	find "$1" -mindepth 1 -maxdepth 1 -type d ! -name '.*' 2>/dev/null | LC_ALL=C sort | while IFS= read -r d; do
		_shell::nvim::project_is "$d" && printf '%s\n' "$d"
	done
	return 0
}

# @internal
# @description Print the projects the picker offers: recent ones that still exist, then every root that is a project, then
#   the sub-folders of each root that are projects. No duplicates.
# @stdout Paths, one per line.
# @exitcode 0 Always.
# @example
#   _shell::nvim::project_candidates | head
#
_shell::nvim::project_candidates() {
	local d root
	{
		_shell::nvim::project_entries "$SHELL_NVIM_IDE_RECENT_FILE" | while IFS= read -r d; do
			[ -d "$d" ] && printf '%s\n' "$d"
		done
		_shell::nvim::project_roots | while IFS= read -r root; do
			[ -n "$root" ] && [ -d "$root" ] || continue
			_shell::nvim::project_is "$root" && printf '%s\n' "$root"
			_shell::nvim::project_children "$root"
		done
	} | awk '!seen[$0]++'
	return 0
}

# @internal
# @description Canonical key of a path for comparing with the registry: `~` expanded, trailing slashes dropped, symlinks
#   resolved. A folder that no longer exists is resolved through its parent, so `/tmp/gone/` and `/private/tmp/gone` match.
# @arg $1 string Path.
# @stdout The key.
# @exitcode 0 A key was built.
# @exitcode 2 Empty path.
# @example
#   key="$(_shell::nvim::project_key "$HOME/old/app/")"
#
_shell::nvim::project_key() {
	local p="${1-}" dir base abs line
	# shellcheck disable=SC2088  # the literal ~ of an argument that arrived quoted
	case "$p" in
	"~" | "~/"*) p="$HOME${p#"~"}" ;;
	esac
	while [ "${#p}" -gt 1 ] && [ "${p%/}" != "$p" ]; do p="${p%/}"; done
	[ -n "$p" ] || return "$RETURN_INVALID"
	if [ -d "$p" ]; then
		abs="$(cd "$p" 2>/dev/null && pwd -P)" || abs=""
		if [ -n "$abs" ]; then
			# Case-insensitive volumes (the macOS default) keep the case that was typed, so `Code` and `code` differ as text
			# and are the same folder: reuse the spelling that is already registered (`-ef` compares the folder itself).
			if [ -f "$SHELL_NVIM_IDE_PROJECTS_FILE" ]; then
				while IFS= read -r line; do
					[ -n "$line" ] || continue
					if [ "$line" != "$abs" ] && [ -d "$line" ] && [ "$line" -ef "$abs" ]; then
						printf '%s\n' "$line"
						return 0
					fi
				done <<<"$(_shell::nvim::project_entries "$SHELL_NVIM_IDE_PROJECTS_FILE")"
			fi
			printf '%s\n' "$abs"
			return 0
		fi
	fi
	case "$p" in
	/*) ;;
	*) p="$PWD/$p" ;;
	esac
	dir="${p%/*}"
	base="${p##*/}"
	[ -n "$dir" ] || dir="/"
	if [ -d "$dir" ] && dir="$(cd "$dir" 2>/dev/null && pwd -P)"; then
		if [ "$dir" = "/" ]; then printf '/%s\n' "$base"; else printf '%s/%s\n' "$dir" "$base"; fi
		return 0
	fi
	printf '%s\n' "$p"
}

# @internal
# @description Take the registry lock (a directory made with mkdir, which is atomic) so two runs never lose each other's
#   update. A lock whose owner is gone, or that is older than a minute, is taken over. Waits up to SHELL_NVIM_LOCK_WAIT
#   seconds (default 5).
# @exitcode 0 Locked.
# @exitcode 1 Still in use after the wait.
# @example
#   _shell::nvim::project_lock || return $?
#
_shell::nvim::project_lock() {
	local dir="$SHELL_NVIM_IDE_DIR/.lock" max="${SHELL_NVIM_LOCK_WAIT:-5}" tries=0 owner
	# A folder that cannot be created is reported by the writer with a clearer message.
	mkdir -p "$SHELL_NVIM_IDE_DIR" 2>/dev/null || return 0
	[ -w "$SHELL_NVIM_IDE_DIR" ] || return 0
	while ! mkdir "$dir" 2>/dev/null; do
		if [ "$tries" -gt $((max * 10)) ]; then
			shell::logger::error "The project registry is in use by another run ($dir). Try again, or remove that folder if no run is active."
			return "$RETURN_FAILURE"
		fi
		owner="$(cat "$dir/pid" 2>/dev/null)"
		if { [ -n "$owner" ] && ! kill -0 "$owner" 2>/dev/null; } ||
			{ [ $((tries % 10)) -eq 9 ] && [ -n "$(find "$dir" -maxdepth 0 -mmin +1 2>/dev/null)" ]; } ||
			{ [ -z "$owner" ] && [ "$tries" -gt 20 ]; }; then
			rm -rf "$dir"
			tries=$((tries + 1))
			continue
		fi
		tries=$((tries + 1))
		sleep 0.1
	done
	printf '%s\n' "$$" >"$dir/pid" 2>/dev/null
	return 0
}

# @internal
# @description Release the registry lock taken by `_shell::nvim::project_lock`.
# @exitcode 0 Always.
# @example
#   _shell::nvim::project_unlock
#
_shell::nvim::project_unlock() {
	rm -rf "$SHELL_NVIM_IDE_DIR/.lock"
	return 0
}

# @internal
# @description Run a command while holding the registry lock (no lock for a dry run: nothing is written).
# @arg $@ string Command and its arguments.
# @exitcode * The command's, or 1 when the lock could not be taken.
# @example
#   _shell::nvim::project_locked _shell::nvim::project_add "$abs"
#
_shell::nvim::project_locked() {
	local rc
	if [ "${dry_run-}" = "true" ]; then
		"$@"
		return $?
	fi
	_shell::nvim::project_lock || return $?
	"$@"
	rc=$?
	_shell::nvim::project_unlock
	return "$rc"
}

# @internal
# @description Write a state file with the generated header plus the given entries, atomically (temp file, then rename).
#   Uses the caller's dry_run. A file that exists without the header is yours and is left alone; a file or folder that
#   cannot be written is reported by name instead of being replaced behind your back.
# @arg $1 string Destination file.
# @arg $2 string Function that generated it (shown in the header).
# @arg $3 string Entries, one per line (may be empty).
# @exitcode 0 Written, unchanged or dry-run.
# @exitcode 1 The write failed, or the file or folder is not writable.
# @exitcode 7 The file is not generated.
# @example
#   _shell::nvim::project_write "$SHELL_NVIM_IDE_PROJECTS_FILE" shell::nvim::project::register "$list"
#
_shell::nvim::project_write() {
	local content="# GENERATED by shell::nvim ($2). One absolute path per line; edit with the shell::nvim::project::* functions."
	[ -z "${3-}" ] || content="$content
$3"
	if [ "${dry_run-}" != "true" ]; then
		if [ -e "$1" ] && [ ! -w "$1" ]; then
			shell::logger::error "$1 is not writable: change its permissions, then retry."
			return "$RETURN_FAILURE"
		fi
		if [ ! -e "$1" ] && [ -d "${1%/*}" ] && [ ! -w "${1%/*}" ]; then
			shell::logger::error "${1%/*} is not writable: the project state cannot be saved."
			return "$RETURN_FAILURE"
		fi
	fi
	_shell::nvim::write_managed "$1" "$content"
}

# @internal
# @description Put a project first in the recent list (newest first, capped). Nothing is rewritten when it is already first.
# @arg $1 string Absolute project path.
# @exitcode 0 Updated or unchanged.
# @example
#   _shell::nvim::project_touch "$abs"
#
_shell::nvim::project_touch() {
	local cur list first nl='
'
	cur="$(_shell::nvim::project_entries "$SHELL_NVIM_IDE_RECENT_FILE")"
	first="${cur%%"$nl"*}"
	[ "$first" != "$1" ] || return 0
	list="$(
		printf '%s\n' "$1"
		printf '%s\n' "$cur" | P="$1" M="$SHELL_NVIM_IDE_RECENT_MAX" awk 'BEGIN { n = 1 } NF && $0 != ENVIRON["P"] && n < ENVIRON["M"] { print; n++ }'
	)"
	_shell::nvim::project_write "$SHELL_NVIM_IDE_RECENT_FILE" shell::nvim::project::open "$list"
}

# @internal
# @description Print the saved session files (persistence.nvim names them after the folder, `/` becoming `%`, plus a
#   `%branch` suffix) of a project and of the folders under it.
# @arg $1 string Absolute project path.
# @stdout File paths, one per line.
# @exitcode 0 Always.
# @example
#   _shell::nvim::project_session_files "$abs"
#
_shell::nvim::project_session_files() {
	local enc f base
	[ -d "$SHELL_NVIM_IDE_SESSION_DIR" ] || return 0
	enc="$(printf '%s' "$1" | sed 's#[\\/:][\\/:]*#%#g')"
	find "$SHELL_NVIM_IDE_SESSION_DIR" -maxdepth 1 -type f 2>/dev/null | while IFS= read -r f; do
		base="${f##*/}"
		case "$base" in
		"$enc.vim" | "$enc"%*) printf '%s\n' "$f" ;;
		esac
	done
	return 0
}

# @internal
# @description Add one canonical path to the registry (the caller holds the lock). Nothing is rewritten for a duplicate.
# @arg $1 string Absolute physical path.
# @exitcode 0 Added or already there.
# @example
#   _shell::nvim::project_locked _shell::nvim::project_add "$abs"
#
_shell::nvim::project_add() {
	local cur list nl='
'
	cur="$(_shell::nvim::project_entries "$SHELL_NVIM_IDE_PROJECTS_FILE")"
	case "$nl$cur$nl" in
	*"$nl$1$nl"*)
		_shell::nvim::info "$1 is already registered."
		return "$RETURN_SUCCESS"
		;;
	esac
	list="$cur${cur:+$nl}$1"
	_shell::nvim::project_write "$SHELL_NVIM_IDE_PROJECTS_FILE" shell::nvim::project::register "$list" || return $?
	[ "$dry_run" = "true" ] || _shell::nvim::ok "Registered $1."
	return "$RETURN_SUCCESS"
}

# @internal
# @description Remove canonical paths from the registry, then the related state: the recent entries (the project and the
#   folders under it) and, after confirmation, its saved sessions. The caller holds the lock.
# @arg $1 string Paths to remove, one per line.
# @exitcode 0 Removed.
# @exitcode 3 One of the paths is not registered (nothing is changed).
# @exitcode 9 Declined at a prompt (the registry change is kept).
# @example
#   _shell::nvim::project_locked _shell::nvim::project_remove "$keys"
#
_shell::nvim::project_remove() {
	local keys="$1" cur keep="" k line recent kept files="" n=0 f nl='
'
	cur="$(_shell::nvim::project_entries "$SHELL_NVIM_IDE_PROJECTS_FILE")"
	while IFS= read -r k; do
		[ -n "$k" ] || continue
		case "$nl$cur$nl" in
		*"$nl$k$nl"*) ;;
		*)
			if printf '%s\n' "$SHELL_NVIM_PROJECT_ROOTS" | tr ':' '\n' | grep -qxF -- "$k"; then
				shell::logger::error "$k comes from SHELL_NVIM_PROJECT_ROOTS: remove it there."
			else
				shell::logger::error "$k is not registered (see: shell::nvim::project::list --roots)."
			fi
			return "$RETURN_NOT_FOUND"
			;;
		esac
	done <<<"$keys"
	while IFS= read -r line; do
		[ -n "$line" ] || continue
		case "$nl$keys$nl" in
		*"$nl$line$nl"*) ;;
		*) keep="$keep${keep:+$nl}$line" ;;
		esac
	done <<<"$cur"
	_shell::nvim::project_write "$SHELL_NVIM_IDE_PROJECTS_FILE" shell::nvim::project::unregister "$keep" || return $?
	while IFS= read -r k; do
		[ -n "$k" ] || continue
		[ "$dry_run" = "true" ] || _shell::nvim::ok "Unregistered $k."
		# Recent entries: the project itself and everything under it.
		recent="$(_shell::nvim::project_entries "$SHELL_NVIM_IDE_RECENT_FILE")"
		kept="$(printf '%s\n' "$recent" | P="$k" awk 'NF && $0 != ENVIRON["P"] && index($0, ENVIRON["P"] "/") != 1')"
		if [ "$kept" != "$recent" ]; then
			_shell::nvim::project_write "$SHELL_NVIM_IDE_RECENT_FILE" shell::nvim::project::open "$kept" >/dev/null || true
		fi
		f="$(_shell::nvim::project_session_files "$k")"
		[ -z "$f" ] || files="$files${files:+$nl}$f"
	done <<<"$keys"
	[ -n "$files" ] || return "$RETURN_SUCCESS"
	n="$(printf '%s\n' "$files" | wc -l | tr -d ' ')"
	if [ "$yes" = "true" ] || [ "${SHELL_NVIM_ASSUME_YES-}" = "1" ] || [ "$dry_run" = "true" ] || [ -t 0 ]; then
		_shell::nvim::confirm "Also remove $n saved session file(s) of the unregistered project(s)?" || {
			shell::logger::info "Kept the saved session file(s)."
			return "$RETURN_CANCELLED"
		}
		if [ "$dry_run" = "true" ]; then
			_shell::nvim::info "[dry-run] would remove $n saved session file(s)"
		else
			while IFS= read -r f; do rm -f -- "$f"; done <<<"$files"
			_shell::nvim::ok "Removed $n saved session file(s)."
		fi
	else
		shell::logger::info "Kept $n saved session file(s); add --yes to remove them."
	fi
	return "$RETURN_SUCCESS"
}

# @description Add a project root to the picker. A root is a project folder or a folder that holds projects. The path is
#   stored canonical (absolute, symlinks resolved, no trailing slash), so every spelling of a folder is one entry, and
#   registering the same folder twice changes nothing. The update runs under a lock and is written atomically. The list is a
#   generated file; one without the header is left alone.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print what would change and write nothing.
# @option -q | --quiet Print only warnings and errors.
# @arg $1 string Folder.
# @exitcode 0 Registered, or already registered.
# @exitcode 1 The registry is not writable, or in use by another run.
# @exitcode 2 Invalid option, or no folder.
# @exitcode 3 The folder does not exist.
# @exitcode 7 projects.conf exists and is not generated.
# @example
#   shell::nvim::project::register ~/code
#
shell::nvim::project::register() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Register a project root for the project picker"
		shell::logger::usage "shell::nvim::project::register [-n] [-q] <folder>"
		shell::logger::option "-n, --dry-run" "Print what would change and write nothing"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::note "A root is a project, or a folder whose sub-folders are projects."
		shell::logger::example "shell::nvim::project::register ~/code"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" target="" abs
	while [ "$#" -gt 0 ]; do
		case "$1" in
		-*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		*)
			[ -z "$target" ] || {
				shell::logger::error "Register one folder at a time."
				return "$RETURN_INVALID"
			}
			target="$1"
			;;
		esac
		shift
	done
	[ -n "$target" ] || {
		shell::logger::error "Name the folder to register."
		return "$RETURN_INVALID"
	}
	abs="$(_shell::nvim::project_abs "$target")" || {
		shell::logger::error "'$target' is not a directory."
		return "$RETURN_NOT_FOUND"
	}
	case "$abs" in
	*"	"* | *"
"*)
		shell::logger::error "A path with a tab or a newline cannot be registered."
		return "$RETURN_INVALID"
		;;
	esac
	_shell::nvim::project_locked _shell::nvim::project_add "$abs"
}

# @description Remove project roots from the picker. Nothing is deleted from disk. The path may be spelled any way (trailing
#   slash, `~`, a symlink, a folder that was moved or deleted). The related state goes too: the recent entries always, and the
#   saved sessions after confirmation (`--yes` confirms; without a terminal they are kept and the message says so). With
#   `--pick` several roots are chosen in fzf (Tab marks). A root that only comes from SHELL_NVIM_PROJECT_ROOTS cannot be
#   removed here.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print what would change and write nothing.
# @option -p | --pick Choose the roots in fzf (multi-select) instead of naming one.
# @option -y | --yes Remove the saved sessions without asking.
# @option -q | --quiet Print only warnings and errors.
# @arg $1 string Folder (it may no longer exist).
# @exitcode 0 Removed.
# @exitcode 1 The registry is not writable, or in use by another run.
# @exitcode 2 Invalid option, no folder, or --pick together with a folder.
# @exitcode 3 The folder is not registered (or fzf is missing for --pick).
# @exitcode 7 projects.conf exists and is not generated.
# @exitcode 8 Nothing is registered to pick.
# @exitcode 9 The picker or the confirmation was cancelled.
# @example
#   shell::nvim::project::unregister ~/code
#   shell::nvim::project::unregister --pick
#
shell::nvim::project::unregister() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Remove registered project roots"
		shell::logger::usage "shell::nvim::project::unregister [-n] [-q] [-y] (<folder> | --pick)"
		shell::logger::option "-p, --pick" "Choose the roots in fzf (Tab marks several)"
		shell::logger::option "-y, --yes" "Also remove the saved sessions without asking"
		shell::logger::option "-n, --dry-run" "Print what would change and write nothing"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::note "The recent entries go too; saved sessions are removed after confirmation."
		shell::logger::example "shell::nvim::project::unregister ~/code"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" target="" pick="false" keys="" sel
	while [ "$#" -gt 0 ]; do
		case "$1" in
		-p | --pick) pick="true" ;;
		-*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		*)
			[ -z "$target" ] || {
				shell::logger::error "Unregister one folder at a time."
				return "$RETURN_INVALID"
			}
			target="$1"
			;;
		esac
		shift
	done
	if [ "$pick" = "true" ]; then
		[ -z "$target" ] || {
			shell::logger::error "--pick chooses the roots itself: give no folder."
			return "$RETURN_INVALID"
		}
		sel="$(_shell::nvim::project_entries "$SHELL_NVIM_IDE_PROJECTS_FILE")"
		[ -n "$sel" ] || {
			shell::logger::error "No registered root to pick (see: shell::nvim::project::register)."
			return "$RETURN_EMPTY"
		}
		if ! _shell::nvim::fzf_ready; then
			shell::logger::warn "fzf is not installed, so the picker cannot open. Name the root instead:"
			printf '%s\n' "$sel" | sed 's/^/  shell::nvim::project::unregister /'
			return "$RETURN_NOT_FOUND"
		fi
		sel="$(printf '%s\n' "$sel" | shell::fzf::select --multi --prompt="Unregister: " --header="Tab marks, Enter removes, Esc leaves" "--preview=ls -1A {}" --preview-window="right:40%" --height=70%)" || sel=""
		if [ -z "$sel" ]; then
			shell::logger::info "Cancelled, nothing changed."
			return "$RETURN_CANCELLED"
		fi
		keys="$sel"
	else
		[ -n "$target" ] || {
			shell::logger::error "Name the folder to unregister, or use --pick (see: shell::nvim::project::list --roots)."
			return "$RETURN_INVALID"
		}
		keys="$(_shell::nvim::project_key "$target")" || keys="$target"
	fi
	_shell::nvim::project_locked _shell::nvim::project_remove "$keys"
}

# @description Show the registered project roots and the projects found in them (plus the recent ones).
# @option -h | --help Show help and return.
# @option --roots Only the registered roots.
# @option --plain Bare paths, one per line (for scripts and pickers).
# @exitcode 0 Printed.
# @exitcode 2 Invalid option.
# @example
#   shell::nvim::project::list
#   shell::nvim::project::list --roots --plain
#
shell::nvim::project::list() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "List project roots and projects"
		shell::logger::usage "shell::nvim::project::list [--roots] [--plain]"
		shell::logger::option "--roots" "Only the registered roots"
		shell::logger::option "--plain" "Bare paths, one per line"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::project::list --roots"
		return "$RETURN_SUCCESS"
	fi
	local roots="false" plain="false" p
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--roots) roots="true" ;;
		--plain) plain="true" ;;
		*)
			shell::logger::error "Unknown option: $1"
			return "$RETURN_INVALID"
			;;
		esac
		shift
	done
	if [ "$roots" = "true" ]; then
		if [ "$plain" = "true" ]; then
			_shell::nvim::project_roots
		else
			printf 'Registered roots:\n'
			while IFS= read -r p; do
				[ -n "$p" ] || continue
				if [ -d "$p" ]; then printf '  %s\n' "$p"; else printf '  %s (missing)\n' "$p"; fi
			done <<EOF
$(_shell::nvim::project_roots)
EOF
		fi
		return "$RETURN_SUCCESS"
	fi
	if [ "$plain" = "true" ]; then
		_shell::nvim::project_candidates
		return "$RETURN_SUCCESS"
	fi
	printf 'Registered roots:\n'
	while IFS= read -r p; do
		[ -n "$p" ] || continue
		if [ -d "$p" ]; then printf '  %s\n' "$p"; else printf '  %s (missing)\n' "$p"; fi
	done <<EOF
$(_shell::nvim::project_roots)
EOF
	printf 'Projects:\n'
	_shell::nvim::project_candidates | sed 's/^/  /'
	return "$RETURN_SUCCESS"
}

# @description Show the projects opened lately, newest first, or clear the list.
# @option -h | --help Show help and return.
# @option -n | --dry-run With --clear: print what would change.
# @option -y | --yes With --clear: do not ask for confirmation.
# @option --plain Bare paths of the projects that still exist, one per line.
# @option --clear Empty the list.
# @exitcode 0 Printed or cleared.
# @exitcode 2 Invalid option.
# @exitcode 7 The recent file exists and is not generated.
# @exitcode 9 Declined.
# @example
#   shell::nvim::project::recent
#   shell::nvim::project::recent --clear -y
#
shell::nvim::project::recent() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Show the recent projects"
		shell::logger::usage "shell::nvim::project::recent [--plain] [--clear [-n] [-y]]"
		shell::logger::option "--plain" "Bare paths of the projects that still exist"
		shell::logger::option "--clear" "Empty the list"
		shell::logger::option "-n, --dry-run" "With --clear: print what would change"
		shell::logger::option "-y, --yes" "With --clear: do not ask for confirmation"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::project::recent"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" plain="false" clear="false" p
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--plain) plain="true" ;;
		--clear) clear="true" ;;
		*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		esac
		shift
	done
	if [ "$clear" = "true" ]; then
		_shell::nvim::confirm "Clear the recent projects list?" || return $?
		_shell::nvim::project_write "$SHELL_NVIM_IDE_RECENT_FILE" shell::nvim::project::recent "" || return $?
		[ "$dry_run" = "true" ] || _shell::nvim::ok "Recent projects cleared."
		return "$RETURN_SUCCESS"
	fi
	while IFS= read -r p; do
		[ -n "$p" ] || continue
		if [ "$plain" = "true" ]; then
			[ -d "$p" ] && printf '%s\n' "$p"
		elif [ -d "$p" ]; then
			printf '%s\n' "$p"
		else
			printf '%s (missing)\n' "$p"
		fi
	done <<EOF
$(_shell::nvim::project_entries "$SHELL_NVIM_IDE_RECENT_FILE")
EOF
	return "$RETURN_SUCCESS"
}

# @description Open a project in Neovim. Runs `nvim` in the project folder with the profile's NVIM_APPNAME, records the
#   project as recent, and tells the IDE components how to start: tree open or closed, terminal open or closed, and
#   restore the folder's session, the last session, or start clean. With `--preset` the IDE preset is applied to the profile
#   first (this changes the profile's flags, like `shell::nvim::ide::apply`). `--dry-run` prints the command and writes
#   nothing. Without a layout option the tree is open, the terminal closed, and the session restored when
#   `ide.sessions` is on.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print the command that would run and change nothing.
# @option -y | --yes Do not ask for confirmation (when --preset changes flags).
# @option -q | --quiet Print only warnings and errors.
# @option --profile Profile whose NVIM_APPNAME is used (default: the active one).
# @option --preset Apply this IDE preset to the profile first: minimal, standard or full.
# @option --restore Restore the session of this folder (the default when ide.sessions is on).
# @option --last Restore the most recent session of any folder.
# @option --clean Start without restoring a session.
# @option --tree Start with the file tree: open or closed.
# @option --terminal Start with the terminal panel: open or closed.
# @arg $1 string Project folder.
# @exitcode 0 Neovim ran and exited cleanly, or dry-run.
# @exitcode 2 Invalid option or value, or no folder.
# @exitcode 3 The folder, the profile or Neovim is missing.
# @exitcode N Exit status of Neovim.
# @example
#   shell::nvim::project::open ~/code/app
#   shell::nvim::project::open ~/code/app --profile work --preset full --clean --terminal open
#   shell::nvim::project::open ~/code/app -n
#
shell::nvim::project::open() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Open a project in the Neovim IDE workspace"
		shell::logger::usage "shell::nvim::project::open [-n] [-y] [--profile P] [--preset minimal|standard|full] [--restore|--last|--clean] [--tree open|closed] [--terminal open|closed] <folder>"
		shell::logger::option "-n, --dry-run" "Print the command that would run and change nothing"
		shell::logger::option "-y, --yes" "Do not ask for confirmation (when --preset changes flags)"
		shell::logger::option "--profile" "Profile whose NVIM_APPNAME is used (default: the active one)"
		shell::logger::option "--preset" "Apply this IDE preset to the profile first"
		shell::logger::option "--restore" "Restore the session of this folder"
		shell::logger::option "--last" "Restore the most recent session of any folder"
		shell::logger::option "--clean" "Start without restoring a session"
		shell::logger::option "--tree" "Start with the file tree: open or closed"
		shell::logger::option "--terminal" "Start with the terminal panel: open or closed"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::note "--preset changes the profile's flags for good; --dry-run shows the command first."
		shell::logger::example "shell::nvim::project::open ~/code/app --profile work --clean"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" preset="" session="" tree="open" term="closed" target=""
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--profile | --preset | --tree | --terminal)
			[ "$#" -ge 2 ] || {
				shell::logger::error "$1 needs a value"
				return "$RETURN_INVALID"
			}
			case "$1" in
			--profile) profile="$2" ;;
			--preset) preset="$2" ;;
			--tree | --terminal)
				case "$2" in
				open | closed) ;;
				*)
					shell::logger::error "$1 takes open or closed (got '$2')."
					return "$RETURN_INVALID"
					;;
				esac
				if [ "$1" = "--tree" ]; then tree="$2"; else term="$2"; fi
				;;
			esac
			shift
			;;
		--restore) session="restore" ;;
		--last) session="last" ;;
		--clean) session="clean" ;;
		-*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		*)
			[ -z "$target" ] || {
				shell::logger::error "Open one project at a time (got '$target' and '$1')."
				return "$RETURN_INVALID"
			}
			target="$1"
			;;
		esac
		shift
	done
	[ -n "$target" ] || {
		shell::logger::error "Name the project folder (or pick one: shell::nvim::project::fzf)."
		return "$RETURN_INVALID"
	}
	if [ -n "$preset" ]; then
		_shell::nvim::ide_preset_keys "$preset" >/dev/null || {
			shell::logger::error "Unknown IDE preset '$preset'. Available: minimal standard full"
			return "$RETURN_NOT_FOUND"
		}
	fi
	local dir app bin
	dir="$(_shell::nvim::project_abs "$target")" || {
		shell::logger::error "'$target' is not a directory."
		return "$RETURN_NOT_FOUND"
	}
	profile="$(_shell::nvim::preset_profile "$profile")" || return $?
	app="$(_shell::nvim::appname "$profile")" || return "$RETURN_INVALID"
	if ! _shell::nvim::profile_exists "$profile"; then
		shell::logger::error "Profile '$profile' does not exist. Create it first: shell::nvim::profile::create $profile"
		return "$RETURN_NOT_FOUND"
	fi
	if ! bin="$(_shell::nvim::bin)"; then
		if [ "$dry_run" = "true" ]; then
			bin="nvim"
			shell::logger::warn "Neovim is not installed (shell::nvim::install); showing the command with 'nvim'."
		else
			shell::logger::error "Neovim is not installed. Install it first: shell::nvim::install"
			return "$RETURN_NOT_FOUND"
		fi
	fi
	if [ -n "$preset" ]; then
		local -a pflags=(--profile "$profile")
		[ "$dry_run" = "true" ] && pflags+=(-n)
		[ "$yes" = "true" ] && pflags+=(-y)
		[ "$quiet" = "true" ] && pflags+=(-q)
		shell::nvim::ide::apply "${pflags[@]}" "$preset" || return $?
	fi
	# Layout: only what the profile actually has is passed on; the session default needs ide.sessions.
	if [ -z "$session" ]; then
		session="clean"
		if _shell::nvim::feature_effective "$profile" ide.sessions; then session="restore"; fi
	fi
	local sq_dir sq_bin line
	sq_dir="$(_shell::conf::sq "$dir")"
	sq_bin="$(_shell::conf::sq "$bin")"
	line="cd $sq_dir && env NVIM_APPNAME=$app SHELL_NVIM_IDE_TREE=$tree SHELL_NVIM_IDE_TERMINAL=$term SHELL_NVIM_IDE_SESSION=$session $sq_bin"
	if [ "$dry_run" = "true" ]; then
		shell::logger::info "[dry-run] $line"
		return "$RETURN_SUCCESS"
	fi
	if ! _shell::nvim::project_is "$dir"; then
		_shell::nvim::info "$dir has no project marker ($SHELL_NVIM_IDE_ROOT_MARKERS); opening it anyway."
	fi
	_shell::nvim::project_touch "$dir" || shell::logger::warn "The recent list was not updated."
	_shell::nvim::debug "run: $line"
	(
		cd "$dir" || exit "$RETURN_NOT_FOUND"
		NVIM_APPNAME="$app" SHELL_NVIM_IDE_TREE="$tree" SHELL_NVIM_IDE_TERMINAL="$term" SHELL_NVIM_IDE_SESSION="$session" exec "$bin"
	)
}

# @description Pick a project with fzf from the recent list and the registered roots, then open it. Takes the options of
#   `shell::nvim::project::open`. Without fzf it lists the projects and how to open one directly.
# @option -h | --help Show help and return.
# @option -n | --dry-run Choose, but only print the command.
# @option -y | --yes Do not ask for confirmation (when --preset changes flags).
# @option --profile Profile whose NVIM_APPNAME is used (default: the active one).
# @option --preset Apply this IDE preset to the profile first.
# @option --restore Restore the session of the chosen folder.
# @option --last Restore the most recent session of any folder.
# @option --clean Start without restoring a session.
# @option --tree Start with the file tree: open or closed.
# @option --terminal Start with the terminal panel: open or closed.
# @exitcode 0 Opened, or left the picker.
# @exitcode 2 Invalid option.
# @exitcode 3 fzf is missing and could not be installed.
# @exitcode 8 There is no project to pick: register a root first.
# @example
#   shell::nvim::project::fzf
#   shell::nvim::project::fzf --profile work --clean
#
shell::nvim::project::fzf() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Pick a project and open it in the Neovim IDE workspace"
		shell::logger::usage "shell::nvim::project::fzf [open options]"
		shell::logger::option "-n, --dry-run" "Choose, but only print the command"
		shell::logger::option "-y, --yes" "Do not ask for confirmation (when --preset changes flags)"
		shell::logger::option "--profile" "Profile whose NVIM_APPNAME is used (default: the active one)"
		shell::logger::option "--preset" "Apply this IDE preset to the profile first"
		shell::logger::option "--restore" "Restore the session of the chosen folder"
		shell::logger::option "--last" "Restore the most recent session of any folder"
		shell::logger::option "--clean" "Start without restoring a session"
		shell::logger::option "--tree" "Start with the file tree: open or closed"
		shell::logger::option "--terminal" "Start with the terminal panel: open or closed"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::note "Candidates: recent projects, then registered roots (shell::nvim::project::register)."
		shell::logger::example "shell::nvim::project::fzf --clean"
		return "$RETURN_SUCCESS"
	fi
	local list sel arg skip="false"
	# The options are forwarded to `open`; reject a wrong one now rather than after the picker.
	for arg in "$@"; do
		if [ "$skip" = "true" ]; then
			skip="false"
			continue
		fi
		case "$arg" in
		-n | --dry-run | -y | --yes | -q | --quiet | -v | --verbose | --restore | --last | --clean) ;;
		--profile | --preset | --tree | --terminal) skip="true" ;;
		*)
			shell::logger::error "Unknown option: $arg"
			return "$RETURN_INVALID"
			;;
		esac
	done
	if [ "$skip" = "true" ]; then
		shell::logger::error "The last option needs a value"
		return "$RETURN_INVALID"
	fi
	list="$(_shell::nvim::project_candidates)"
	if [ -z "$list" ]; then
		shell::logger::error "No project to pick. Register a folder first: shell::nvim::project::register ~/code"
		return "$RETURN_EMPTY"
	fi
	if ! _shell::nvim::fzf_ready; then
		shell::logger::warn "fzf is not installed, so the picker cannot open. Projects you can open directly:"
		printf '%s\n' "$list" | sed 's/^/  shell::nvim::project::open /'
		return "$RETURN_NOT_FOUND"
	fi
	sel="$(printf '%s\n' "$list" | shell::fzf::select --prompt="Project: " --header="Enter opens, Esc leaves" "--preview=ls -1A {}" --preview-window="right:40%" --height=70%)" || return "$RETURN_SUCCESS"
	[ -n "$sel" ] || return "$RETURN_SUCCESS"
	shell::nvim::project::open "$@" "$sel"
}
