#!/usr/bin/env bash
# @file lang/git/commit/pick_fzf.sh
# @brief shell::git::commit::pick::fzf

# @description Finds commits with fzf and cherry-picks the ones you select.
#
#   Without arguments it is a guided workflow. 1. Choose the source branch
#   (local and remote-tracking, newest first; a remote branch that equals the
#   local one of the same name is not repeated). 2. Choose a mode: **by commit**
#   lists the branch's commits that are not yet in HEAD, **by files** lists the
#   files they changed, one row per commit and file (so a file changed by several
#   commits appears once per commit, with that commit beside it). The preview is
#   on the right. Mark with Tab (the cursor stays put); Ctrl-T flips to the other
#   mode. 3. Choose the action. By commit: cherry-pick, with `-x`, without
#   committing, or preview, replayed oldest first. By files: apply only those
#   files' changes from their commits, staged and not committed. Merge commits
#   are not listed. Every stage has a back entry, and going back, or flipping
#   modes, restores the query, the marks and the cursor row; ESC cancels.
#
#   With a `<source>` or `--all` the workflow is the former one: a single list of
#   commits (the history of the source, or of all refs), then the action menu.
# @option --all Optional. Skip the source and mode steps: list the commits of all refs (the former default).
# @option --include-head Optional. Also list commits already in HEAD (they are skipped when applied).
# @option -c | --count Optional. Maximum number of commits listed (default 500).
# @option -n | --dry-run Optional. Print the git command instead of executing it.
# @option -h | --help Show this help message.
# @arg $1 string source: Optional. Limit the list to the history of this revision (branch, tag, ...); skips the source and mode steps.
# @exitcode 0 The commits were applied.
# @exitcode 1 Cancelled, nothing to pick, or the cherry-pick failed or stopped on a conflict.
# @exitcode 2 Invalid usage.
# @exitcode 11 The user picked "← Back" at the source list; nothing was changed.
# @see shell::git::commit::pick::apply
# @example
#   shell::git::commit::pick::fzf
#   shell::git::commit::pick::fzf feature/login
#   shell::git::commit::pick::fzf --all
#   shell::git::commit::pick::fzf -c 100 -n
#
shell::git::commit::pick::fzf() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Find commits with fzf (preview, multi-select) and cherry-pick them"
		shell::logger::usage "shell::git::commit::pick::fzf [-n] [-c <N>] [--include-head] [--all | <source>]"
		shell::logger::item "source" "Only the history of this revision (skips the source and mode steps)"
		shell::logger::option "--all" "List the commits of all refs (skips the source and mode steps)"
		shell::logger::option "--include-head" "Also list commits already in HEAD"
		shell::logger::option "-c, --count <N>" "Maximum commits listed (default 500)"
		shell::logger::option "-n, --dry-run" "Print the git command instead of executing it"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::note "Without arguments: pick the source branch, then pick by commit or by files (Ctrl-T flips)."
		shell::logger::note "Tab marks several commits; they are applied oldest first."
		shell::logger::example "shell::git::commit::pick::fzf"
		shell::logger::example "shell::git::commit::pick::fzf feature/login"
		shell::logger::example "shell::git::commit::pick::fzf --all"
		return "$RETURN_SUCCESS"
	fi

	local fzf_dry_run fzf_count fzf_rest include_head="false" all="false" source="" item
	local fzf_extra_ok="true"
	_shell::git::commit::pick::fzf::parse "$@" || return $?

	local -a rest=() log_args=()
	while IFS= read -r item; do
		case "$item" in
		'') ;;
		--include-head) include_head="true" ;;
		--all) all="true" ;;
		-*)
			shell::logger::error "Unknown option: $item"
			return "$RETURN_INVALID"
			;;
		*)
			if [ -n "$source" ]; then
				shell::logger::error "Only one source is accepted (got '$source' and '$item')"
				return "$RETURN_INVALID"
			fi
			source="$item"
			;;
		esac
	done <<EOF
$fzf_rest
EOF

	if [ "$all" = "true" ] && [ -n "$source" ]; then
		shell::logger::error "--all and a source cannot be combined"
		return "$RETURN_INVALID"
	fi
	if ! git rev-parse --git-dir >/dev/null 2>&1; then
		shell::logger::error "Not inside a Git repository"
		return "$RETURN_FAILURE"
	fi
	if [ "$all" = "false" ] && [ -z "$source" ]; then
		_shell::git::commit::pick::fzf::flow "$fzf_dry_run" "$fzf_count" "$include_head"
		return $?
	fi
	if [ -n "$source" ]; then
		shell::git::commit::pick::validate -q -- "$source" || {
			shell::logger::error "Not a valid commit: '${source}'"
			return "$RETURN_FAILURE"
		}
		log_args+=("$source")
	else
		log_args+=(--all)
	fi
	if [ "$include_head" = "false" ]; then log_args+=(--not HEAD); fi

	_shell::git::commit::pick::fzf::engine "$fzf_dry_run" "$fzf_count" "Cherry-pick (Tab to mark): " "${log_args[@]}"
}
