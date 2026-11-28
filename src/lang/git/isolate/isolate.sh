#!/usr/bin/env bash
# @file lang/git/isolate/isolate.sh
# @brief Retrieve a commit, files or lines of another branch in an isolated worktree, never touching the current checkout.
# @description
#   Every operation creates a NEW branch in a NEW linked worktree (`git worktree add -b`), outside
#   the repository's working tree (under SHELL_GIT_ISOLATE_DIR). The user's checkout is never
#   switched, reset, cleaned, merged, rebased or stashed:
#
#     commit  the new branch starts at the chosen commit.
#     file    the new branch starts at the current HEAD; the chosen files are copied from the source
#             branch (staged in the worktree, nothing committed).
#     lines   the new branch starts at the current HEAD; only the chosen source lines are applied, as a
#             patch (`git apply --unidiff-zero --index`), never by replacing the file.
#
#   Safety rules shared by the three functions:
#   - A name that already exists (branch or directory) is never reused or overwritten: generated
#     names get a numeric suffix; an explicit `--branch` / `--dir` that exists is an error.
#   - The repository state (HEAD, branch, staged, unstaged and untracked files) is fingerprinted
#     before and after; a difference is reported as an error.
#   - A failure rolls back only what this call created (its branch and its worktree).
#   - Refs are resolved to full commit ids first, and paths are passed to git after `--` with
#     literal pathspecs; nothing goes through `eval`.
#   - Commits, files and lines are committed to nothing: you review, commit and push inside the
#     worktree, then remove it with `git worktree remove <dir>`.

# @description Persistent interactive session: take commits, files and lines of other branches into ONE
#   isolated branch and worktree, as many times as you like, without touching your checkout.
#
#   1. Pick the source branch (local and remote; the current one is marked; log preview).
#   2. Pick the target strategy, once:
#        - Apply to the current branch (isolated copy): a new branch at the current HEAD;
#        - Create a new branch from a parent branch: pick the parent, then a name (empty = generated).
#      Exactly one branch and one linked worktree (outside the working tree, under SHELL_GIT_ISOLATE_DIR)
#      are created; the strategy cannot change during the session.
#   3. The action menu stays open: Pick Files, Pick Commit, Pick Lines, Switch Source Branch, Back.
#      Each action previews, asks for confirmation, applies inside the worktree and commits there (one
#      commit per action, so a failed action is reverted without losing earlier ones), then returns to
#      the menu. Cancelling a picker or a failing action returns to the menu too.
#   4. Back or ESC leaves. The branch and worktree are KEPT (a summary shows where); only a session that
#      applied nothing offers to remove its empty worktree, and only after an explicit yes.
#
#   The original repository is never written: every write is `git -C <worktree>`. Its HEAD, branch, refs,
#   index, tracked / modified / untracked file contents, stash and other worktrees are fingerprinted before
#   the session, after every action and at the end; a difference stops the session.
# @option -n | --dry-run Optional. Choose source and strategy, print the worktree command, create nothing.
# @option -h | --help Show this help message.
# @exitcode 0 The session ended (ESC, or a dry run).
# @exitcode 1 Not a repository, the worktree could not be created, or the session stopped for safety.
# @exitcode 2 Unknown option.
# @exitcode 7 The chosen branch or directory already exists.
# @exitcode 11 The user went Back.
# @see shell::git::isolate::commit
# @see shell::git::isolate::file
# @see shell::git::isolate::lines
# @example
#   shell::git::isolate
#   shell::git::isolate -n
#
shell::git::isolate() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Persistent session: pick files, commits and lines of other branches into one isolated branch and worktree"
		shell::logger::usage "shell::git::isolate [-n] [-h]"
		shell::logger::option "-n, --dry-run" "Print the worktree command and stop (nothing is created)"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::note "Your checkout is never written. The action menu stays open until Back or ESC; the branch and worktree are kept on exit."
		shell::logger::example "shell::git::isolate"
		return "$RETURN_SUCCESS"
	fi

	local dry_run="false"
	if [ "${1-}" = "-n" ] || [ "${1-}" = "--dry-run" ]; then
		dry_run="true"
		shift
	fi
	if [ "$#" -gt 0 ]; then
		shell::logger::error "Unknown argument: $1"
		return "$RETURN_INVALID"
	fi

	_shell::git::isolate::guard || return $?
	shell::dependency::fzf::ensure

	_SHELL_GIT_ISOLATE_S_TOP="$(git rev-parse --show-toplevel)"
	_SHELL_GIT_ISOLATE_S_BEFORE="$(_shell::git::isolate::fingerprint "$_SHELL_GIT_ISOLATE_S_TOP")"
	_SHELL_GIT_ISOLATE_S_BRANCH=""
	_SHELL_GIT_ISOLATE_S_DIR=""
	_SHELL_GIT_ISOLATE_S_SRC=""
	_SHELL_GIT_ISOLATE_S_SRCSHA=""
	_SHELL_GIT_ISOLATE_S_STRATEGY=""
	_SHELL_GIT_ISOLATE_S_PARENT=""
	_SHELL_GIT_ISOLATE_S_START=""
	_SHELL_GIT_ISOLATE_S_BRANCH_OPT=""
	_SHELL_GIT_ISOLATE_S_LABEL=""
	_SHELL_GIT_ISOLATE_S_APPLIED=0
	_SHELL_GIT_ISOLATE_S_UNSAFE=0

	local rc final
	_shell::git::isolate::session::choose
	rc=$?
	if [ "$rc" -eq "$RETURN_BACK" ]; then
		shell::logger::info "Back — nothing was changed"
		return "$RETURN_BACK"
	fi
	if [ "$rc" -ne 0 ]; then
		shell::logger::info "Closed"
		return "$RETURN_SUCCESS"
	fi

	_shell::git::isolate::open session "$_SHELL_GIT_ISOLATE_S_LABEL" "$_SHELL_GIT_ISOLATE_S_BRANCH_OPT" "" "$dry_run" "$_SHELL_GIT_ISOLATE_S_START" || return $?
	_SHELL_GIT_ISOLATE_S_BRANCH="$_SHELL_GIT_ISOLATE_WT_BRANCH"
	_SHELL_GIT_ISOLATE_S_DIR="$_SHELL_GIT_ISOLATE_WT_DIR"
	if [ "$dry_run" = "true" ]; then
		shell::logger::info "Dry run: no session was started"
		return "$RETURN_SUCCESS"
	fi
	if ! _shell::git::isolate::session::verify; then
		_shell::git::isolate::rollback "$_SHELL_GIT_ISOLATE_S_BRANCH" "$_SHELL_GIT_ISOLATE_S_DIR"
		return "$RETURN_FAILURE"
	fi
	shell::logger::success "Isolated destination ready: branch '$_SHELL_GIT_ISOLATE_S_BRANCH' in $_SHELL_GIT_ISOLATE_S_DIR"
	shell::logger::info "Source '$_SHELL_GIT_ISOLATE_S_SRC'; base ${_SHELL_GIT_ISOLATE_S_START:0:7}${_SHELL_GIT_ISOLATE_S_PARENT:+ (from '$_SHELL_GIT_ISOLATE_S_PARENT')}"

	_shell::git::isolate::session::loop
	rc=$?
	final=0
	_shell::git::isolate::session::verify || final=1

	if [ "$_SHELL_GIT_ISOLATE_S_UNSAFE" -ne 1 ]; then
		shell::logger::info "Session summary: ${_SHELL_GIT_ISOLATE_S_APPLIED} action(s) applied"
	fi
	shell::logger::info "Destination branch: $_SHELL_GIT_ISOLATE_S_BRANCH"
	shell::logger::info "Worktree: $_SHELL_GIT_ISOLATE_S_DIR"
	if [ "$_SHELL_GIT_ISOLATE_S_APPLIED" -eq 0 ] && [ "$_SHELL_GIT_ISOLATE_S_UNSAFE" -ne 1 ] && _shell::git::isolate::session::alive; then
		if shell::ask::accept "Nothing was applied. Remove the empty worktree and branch '$_SHELL_GIT_ISOLATE_S_BRANCH'?"; then
			_shell::git::isolate::rollback "$_SHELL_GIT_ISOLATE_S_BRANCH" "$_SHELL_GIT_ISOLATE_S_DIR"
			shell::logger::info "Removed the empty worktree and branch"
			[ "$final" -eq 0 ] && return "$rc"
			return "$RETURN_FAILURE"
		fi
	fi
	shell::logger::command "cd $(printf '%q' "$_SHELL_GIT_ISOLATE_S_DIR")"
	shell::logger::info "Your checkout was left untouched. Remove later with: git worktree remove $(printf '%q' "$_SHELL_GIT_ISOLATE_S_DIR")"
	[ "$final" -ne 0 ] && return "$RETURN_FAILURE"
	return "$rc"
}
