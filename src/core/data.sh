#!/usr/bin/env bash
# @file core/data.sh
# @brief Locate the read-only data files shipped in src/data.
# @description
#   `src/data` holds files that are read, never sourced: awk programs, a preview script and
#   the commit message templates. They are grouped by domain (`function/`, `git/`, `zsh/`);
#   before layout 2 they lived flat in `src/data` (`zsh-hook.awk`, ...).
#
#   Every consumer reaches a data file through `_shell::data::resolve`. It returns the path
#   when the file exists, and otherwise the same file under the other layout. That keeps a
#   shell that was opened before an upgrade working: its `SHELL_*_AWK` variables still hold
#   the old paths, which the upgrade has replaced. Using a path of the other layout is
#   reported once per session.

# @internal
# @description Print the same data file under the other layout (flat <-> grouped).
# @arg $1 string Path of a data file relative to `src/data` (for example `zsh/hook.awk`).
# @stdout The counterpart relative path, or nothing when the file is not in the table.
# @exitcode 0 A counterpart exists.
# @exitcode 1 The file is not one of the known data files.
# @example
#   _shell::data::counterpart zsh-hook.awk   # zsh/hook.awk
#
_shell::data::counterpart() {
	case "${1-}" in
	function/catalog.awk) printf '%s\n' "function-catalog.awk" ;;
	function/doc.awk) printf '%s\n' "function-doc.awk" ;;
	function/preview.sh) printf '%s\n' "function-preview.sh" ;;
	git/git-commit-messages.txt) printf '%s\n' "git-commit-messages.txt" ;;
	zsh/history.awk) printf '%s\n' "zsh-history.awk" ;;
	zsh/hook.awk) printf '%s\n' "zsh-hook.awk" ;;
	zsh/process.awk) printf '%s\n' "zsh-process.awk" ;;
	zsh/ssh-block.awk) printf '%s\n' "zsh-ssh-block.awk" ;;
	function-catalog.awk) printf '%s\n' "function/catalog.awk" ;;
	function-doc.awk) printf '%s\n' "function/doc.awk" ;;
	function-preview.sh) printf '%s\n' "function/preview.sh" ;;
	git-commit-messages.txt) printf '%s\n' "git/git-commit-messages.txt" ;;
	zsh-history.awk) printf '%s\n' "zsh/history.awk" ;;
	zsh-hook.awk) printf '%s\n' "zsh/hook.awk" ;;
	zsh-process.awk) printf '%s\n' "zsh/process.awk" ;;
	zsh-ssh-block.awk) printf '%s\n' "zsh/ssh-block.awk" ;;
	*) return 1 ;;
	esac
}

# @internal
# @description Print the path of a data file, trying the other layout when the file is missing.
#   A path outside `src/data`, or one that is not a known data file, is printed unchanged,
#   so the caller's own "missing file" handling still applies.
# @arg $1 string Absolute path of a data file (normally a `SHELL_*_AWK` style constant).
# @stdout The path that exists, or the given path when none does.
# @set SHELL_DATA_LEGACY_NOTED string Set to 1 after the first notice (once per session).
# @exitcode 0 Always.
# @example
#   awk -f "$(_shell::data::resolve "$SHELL_ZSH_HOOK_AWK")" < "$rc"
#
_shell::data::resolve() {
	local given="${1-}" base rel alt
	if [ -z "$given" ] || [ -f "$given" ]; then
		printf '%s\n' "$given"
		return "$RETURN_SUCCESS"
	fi
	base="$SHELL_SRC_DIR/data/"
	case "$given" in
	"$base"?*) rel="${given#"$base"}" ;;
	*)
		printf '%s\n' "$given"
		return "$RETURN_SUCCESS"
		;;
	esac
	alt="$(_shell::data::counterpart "$rel")" || {
		printf '%s\n' "$given"
		return "$RETURN_SUCCESS"
	}
	if [ -f "$base$alt" ]; then
		if [ -z "${SHELL_DATA_LEGACY_NOTED-}" ]; then
			SHELL_DATA_LEGACY_NOTED=1
			shell::logger::debug "Data file '$rel' now lives at '$alt' (data layout $SHELL_DATA_LAYOUT); open a new shell to refresh SHELL_* paths"
		fi
		printf '%s\n' "$base$alt"
		return "$RETURN_SUCCESS"
	fi
	printf '%s\n' "$given"
}
