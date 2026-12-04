#!/usr/bin/env bash
# @file lang/git/isolate/fzf.sh
# @brief shell::git::isolate::fzf

# @description Alias of shell::git::isolate, kept for compatibility: the persistent interactive session.
# @option -n | --dry-run Optional. Choose source and strategy, print the worktree command, create nothing.
# @option -h | --help Show this help message.
# @exitcode 0 The session ended.
# @exitcode 1 Not a repository, or the session stopped for safety.
# @exitcode 11 The user went Back.
# @see shell::git::isolate
# @example
#   shell::git::isolate::fzf
#
shell::git::isolate::fzf() {
	shell::git::isolate "$@"
}
