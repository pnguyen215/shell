#!/usr/bin/env bash
# @file lang/git/isolate/commit.sh
# @brief shell::git::isolate::commit

# @description Creates a new branch at a commit of another branch, in an isolated worktree.
#
#   The current checkout is never touched. The new branch is `isolate/commit/<short-id>-<subject>`
#   (numeric suffix on collision) unless `--branch` is given; the worktree lives under
#   SHELL_GIT_ISOLATE_DIR unless `--dir` is given.
# @option -b | --branch <name> Optional. Name of the new branch (an existing name is an error).
# @option -d | --dir <path> Optional. Worktree directory (must not exist and must be outside the working tree).
# @option -p | --preview Optional. Show the commit and create nothing.
# @option -n | --dry-run Optional. Print the git command instead of running it.
# @option -h | --help Show this help message.
# @arg $1 string commit: Commit id, branch, tag or any commit-ish.
# @exitcode 0 Success (or preview / dry-run).
# @exitcode 1 Not a repository, or the worktree could not be created.
# @exitcode 2 Invalid arguments.
# @exitcode 3 The commit does not exist.
# @exitcode 7 The branch or directory already exists.
# @see shell::git::isolate::file
# @see shell::git::isolate::fzf
# @example
#   shell::git::isolate::commit a1b2c3d
#   shell::git::isolate::commit -b hotfix/from-release origin/release~2
#
shell::git::isolate::commit() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "New branch at a commit of another branch, in an isolated worktree (your checkout is never touched)"
		shell::logger::usage "shell::git::isolate::commit [-n] [-p] [-b <name>] [-d <dir>] [-h] <commit>"
		shell::logger::option "-b, --branch <name>" "Name of the new branch (default: isolate/commit/<id>-<subject>)"
		shell::logger::option "-d, --dir <path>" "Worktree directory (default under SHELL_GIT_ISOLATE_DIR)"
		shell::logger::option "-p, --preview" "Show the commit and create nothing"
		shell::logger::option "-n, --dry-run" "Print the git command instead of running it"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::item "commit" "Commit id, branch, tag or any commit-ish"
		shell::logger::example "shell::git::isolate::commit a1b2c3d"
		return "$RETURN_SUCCESS"
	fi

	local dry_run="false" preview="false" branch_opt="" dir_opt="" target=""
	while [ "$#" -gt 0 ]; do
		case "$1" in
		-n | --dry-run) dry_run="true" ;;
		-p | --preview) preview="true" ;;
		-b | --branch | -d | --dir)
			if [ "$#" -lt 2 ]; then
				shell::logger::error "Option $1 requires a value"
				return "$RETURN_INVALID"
			fi
			case "$1" in -b | --branch) branch_opt="$2" ;; *) dir_opt="$2" ;; esac
			shift
			;;
		-*)
			shell::logger::error "Unknown option: $1"
			return "$RETURN_INVALID"
			;;
		*)
			if [ -n "$target" ]; then
				shell::logger::error "Only one commit can be given"
				return "$RETURN_INVALID"
			fi
			target="$1"
			;;
		esac
		shift
	done
	if [ -z "$target" ]; then
		shell::logger::error "A commit is required"
		return "$RETURN_INVALID"
	fi

	_shell::git::isolate::guard || return $?
	local sha short subject before rc
	if ! sha="$(_shell::git::isolate::resolve "$target")"; then
		shell::logger::error "Commit '$target' does not exist (or was removed from this repository)"
		return "$RETURN_NOT_FOUND"
	fi
	short="$(git rev-parse --short=7 "$sha")"
	subject="$(git log -1 --format=%s "$sha")"

	if [ "$preview" = "true" ]; then
		git --no-pager show --stat --pretty=format:'commit %H%nAuthor: %an%nDate:   %ad%n%n    %s%n' "$sha"
		return "$RETURN_SUCCESS"
	fi

	before="$(_shell::git::isolate::fingerprint)"
	_shell::git::isolate::open commit "${short}-$(_shell::git::isolate::slug "$subject")" "$branch_opt" "$dir_opt" "$dry_run" "$sha" || return $?
	if [ "$dry_run" = "true" ]; then
		return "$RETURN_SUCCESS"
	fi
	shell::logger::info "Commit ${short}  ${subject}"
	_shell::git::isolate::finish "$before"
	rc=$?
	return "$rc"
}
