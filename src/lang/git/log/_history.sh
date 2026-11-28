#!/usr/bin/env bash
# @file lang/git/log/_history.sh
# @brief Private helpers of the log group: history.

# @internal
# @description Turn a function name into the `-L` argument of `git log`.
#   The single place that knows how a function is located. It uses Git's own funcname
#   patterns (`:<name>:<file>`), which are line based, not AST based: renamed functions are
#   not linked to their old name, and languages Git has no pattern for fall back to a generic
#   "line starts with a letter" rule. Define a function with this name AFTER loading the
#   library (for example one backed by tree-sitter that prints `START,END:<file>`) to improve
#   it without touching the rest of the explorer. A `:` in the name is written `[:]` because Git
#   splits the argument at the first colon.
# @arg $1 string Path relative to the repository root.
# @arg $2 string Function name.
# @stdout The `-L` argument.
# @exitcode 0 Always.
# @example
#   _shell::git::history::function::resolve src/a.sh Login   # :Login:src/a.sh
#
_shell::git::history::function::resolve() {
	local file="${1-}" name="${2-}" re=""
	local rest="$name"
	while :; do
		case "$rest" in
		*:*)
			re="${re}${rest%%:*}[:]"
			rest="${rest#*:}"
			;;
		*)
			re="${re}${rest}"
			break
			;;
		esac
	done
	printf ':%s:%s\n' "$re" "$file"
}

# @internal
# @description Show standard input in a pager that waits (`less -R`, or $PAGER), or just print it
#   when stdout is not a terminal. Short output must not vanish when fzf redraws.
# @stdin Text to show.
# @exitcode 0 Always.
# @example
#   git show HEAD | _shell::git::history::page
#
_shell::git::history::page() {
	if [ ! -t 1 ]; then
		cat
		return 0
	fi
	case "${PAGER-}" in
	'' | less | less\ *) less -R ;;
	*) "$PAGER" ;;
	esac
}

# @internal
# @description Print a commit's header, then the part of it that belongs to the scope.
#   Function and line scopes use `git log -L` limited to that commit, which shows only the
#   hunks of the selected lines. When Git cannot resolve the scope at that commit (the commit
#   removed the function), the whole file diff is shown with a note, never silence.
# @arg $1 string Repository root.
# @arg $2 string Scope type.
# @arg $3 string Function name, line range or search text.
# @arg $4 string Commit hash.
# @arg $5 string Path at that commit (`.` for all files).
# @arg $6 string Path before a rename.
# @arg $7 string Optional. `full` shows the whole commit instead of the scope.
# @arg $8 string Optional. Git colour mode (default: never).
# @stdout The header and the diff.
# @exitcode 0 Always.
# @example
#   _shell::git::history::show "$root" function Login "$sha" src/a.go src/a.go
#
_shell::git::history::show() {
	local root="${1-}" type="${2-}" spec="${3-}" sha="${4-}" fpath="${5:-.}" opath="${6-}" which="${7-}" color="${8:-never}"
	local larg

	git -C "$root" show -s "--color=$color" --format='%C(yellow)commit %H%Creset%nParents: %p%nAuthor:  %an <%ae>%nDate:    %ad%n%n    %s%n%n%b' --date=iso "$sha"
	printf '\n'
	if [ "$which" = "full" ]; then
		printf 'Whole commit\n\n'
		git -C "$root" show --format= -M "--color=$color" "$sha"
		return 0
	fi
	case "$type" in
	function | lines)
		if [ "$type" = "function" ]; then
			larg="$(_shell::git::history::function::resolve "$fpath" "$spec")"
		else
			larg="${spec}:${fpath}"
		fi
		if [ "$type" = "lines" ] || ! git -C "$root" log -L "$larg" -n 1 --format= "--color=$color" "$sha" 2>/dev/null; then
			if [ "$type" = "lines" ]; then
				git -C "$root" log -L "$larg" -n 1 --format= "--color=$color" "$sha" 2>/dev/null && return 0
			fi
			printf 'Note: Git cannot resolve the selected %s at this commit (it may have been removed here); showing the whole file diff.\n\n' "$type"
			git -C "$root" show --format= -M "--color=$color" "$sha" -- "$fpath" "${opath:-$fpath}"
		fi
		;;
	*)
		printf 'Changes to %s\n\n' "$fpath"
		git -C "$root" show --format= -M "--color=$color" "$sha" -- "$fpath" "${opath:-$fpath}"
		;;
	esac
	return 0
}
