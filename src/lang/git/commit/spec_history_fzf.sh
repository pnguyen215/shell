#!/usr/bin/env bash
# @file lang/git/commit/spec_history_fzf.sh
# @brief shell::git::commit::spec::history::fzf

# @description Interactive commit history browser: selects a commit via fzf, then loops
#   through view-action picks until the user explicitly chooses Exit.
#
#   Step 1 — Verify git repository and resolve target branch.
#   Step 2 — Build a coloured commit list (full 40-char hash per entry).
#   Step 3 — Present commit picker via shell::ask::option (fzf wrapper).
#   Step 4 — Extract 40-char commit hash from the selected line.
#   Step 5 — Collect commit metadata (author, date, subject).
#   Step 6-7 (loop) — Repeatedly present view-action picker via
#   shell::ask::option::value, render the selected view in a tmux
#   display-popup (90 × 90 %) or less, then return to the picker.
#   Available actions:
#   • diff          — full git show (what changed in this commit)
#   • blame         — git blame per file at this commit (who wrote each line)
#   • file_history  — git log --follow -p per file (full change history)
#   • stat          — files changed with line-count stats only
#   • exit          — leave the view loop and return to the terminal
#   Step 8 — Log commit info and copy to clipboard via shell::clipboard::copy.
# @option -n | --dry-run Optional. Print the git log command instead of executing.
# @option -h | --help Show this help message.
# @arg $1 string branch: Optional. Branch to inspect. Defaults to current branch.
# @exitcode 0 Success.
# @exitcode 1 The operation failed.
# @exitcode 11 The user picked the "← Back" entry (SHELL_FZF_BACK_LABEL); nothing was changed.
# @exitcode 2 Invalid or missing arguments.
# @example
#   shell::git::commit::spec::history::fzf
#   shell::git::commit::spec::history::fzf "feature/my-branch"
#   shell::git::commit::spec::history::fzf -n
#
shell::git::commit::spec::history::fzf() {
	if [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Interactive commit history browser — select commit via fzf, view details in tmux popup"
		shell::logger::usage "shell::git::commit::spec::history::fzf [-n] [-h] [<branch>]"
		shell::logger::item "branch" "Branch to inspect. Defaults to current branch."
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::option "-n, --dry-run" "Print the git log command instead of executing"
		shell::logger::example "shell::git::commit::spec::history::fzf"
		shell::logger::example "shell::git::commit::spec::history::fzf \"feature/my-branch\""
		shell::logger::example "shell::git::commit::spec::history::fzf -n"
		shell::logger::info ""
		shell::logger::info "View actions (selected after picking a commit):"
		shell::logger::info "  diff          Full diff — what changed in this commit (git show)"
		shell::logger::info "  blame         Per-file blame — who wrote each line at this commit"
		shell::logger::info "  file_history  Per-file change history with diffs (git log --follow -p)"
		shell::logger::info "  stat          Files changed with +/- line counts only"
		shell::logger::info "  exit          Leave the view loop and return to the terminal"
		shell::logger::info ""
		shell::logger::info "Inside the tmux popup / less pager:"
		shell::logger::info "  j / k         Scroll line by line"
		shell::logger::info "  d / u         Scroll half page"
		shell::logger::info "  /pattern      Search forward"
		shell::logger::info "  n / N         Next / previous search result"
		shell::logger::info "  g / G         Go to top / bottom"
		shell::logger::info "  q             Close and return"
		return $RETURN_SUCCESS
	fi

	local dry_run="false"
	if [ "$1" = "-n" ] || [ "$1" = "--dry-run" ]; then
		dry_run="true"
		shift
	fi

	if ! git rev-parse --git-dir >/dev/null 2>&1; then
		shell::logger::error "Not inside a Git repository"
		return $RETURN_FAILURE
	fi

	# ---------------------------------------------------------------------------
	# Step 1 — Resolve target branch.
	# ---------------------------------------------------------------------------
	local target_branch="${1:-}"
	if [ -z "$target_branch" ]; then
		target_branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)
	fi

	if ! git rev-parse --verify --quiet "refs/heads/${target_branch}" >/dev/null 2>&1 &&
		! git rev-parse --verify --quiet "refs/remotes/origin/${target_branch}" >/dev/null 2>&1; then
		shell::logger::error "Branch '${target_branch}' does not exist locally or on origin"
		return $RETURN_INVALID
	fi

	# ---------------------------------------------------------------------------
	# Step 2 — Build coloured commit list.
	# ---------------------------------------------------------------------------
	shell::dependency::fzf::ensure >/dev/null 2>&1

	local log_format="%C(bold blue)%H (%h)%C(reset) - %C(bold green)(%ar)%C(reset) %C(white)%an%C(reset)%C(bold yellow)%d%C(reset) %C(dim white)- %s%C(reset)"
	local -a commit_lines
	while IFS= read -r line; do
		commit_lines+=("$line")
	done < <(git log --format=format:"${log_format}" --color=always "${target_branch}" 2>/dev/null)

	if [ "${#commit_lines[@]}" -eq 0 ]; then
		shell::logger::warn "No commits found on branch '${target_branch}' — aborting"
		return $RETURN_SUCCESS
	fi

	shell::logger::info "Loaded ${#commit_lines[@]} commits from '${target_branch}'"

	if [ "$dry_run" = "true" ]; then
		shell::logger::command_clip "git log --format=format:\"${log_format}\" --color=always \"${target_branch}\" | fzf --ansi"
		return $RETURN_SUCCESS
	fi

	# ---------------------------------------------------------------------------
	# Step 3 — Commit picker via shell::ask::option (fzf wrapper).
	# ---------------------------------------------------------------------------
	local selected_line
	local rc
	selected_line=$(shell::ask::option::back "${commit_lines[@]}")
	rc=$? # CHANGED: back entry
	if [ "$rc" -eq "$RETURN_BACK" ]; then
		shell::logger::info "Back — nothing was shown"
		return $RETURN_BACK
	fi

	if [ -z "$selected_line" ]; then
		shell::logger::warn "No commit selected — aborting"
		return $RETURN_SUCCESS
	fi

	# ---------------------------------------------------------------------------
	# Step 4 — Extract 40-char commit hash.
	# ---------------------------------------------------------------------------
	local commit_hash
	commit_hash=$(printf '%s' "$selected_line" | grep -oE '[0-9a-f]{40}' | head -1)

	if [ -z "$commit_hash" ]; then
		shell::logger::warn "Could not extract commit hash from selection — aborting"
		return $RETURN_SUCCESS
	fi

	# ---------------------------------------------------------------------------
	# Step 5 — Collect commit metadata.
	# ---------------------------------------------------------------------------
	local commit_subject commit_author commit_author_email commit_date
	commit_subject=$(git log -1 --format='%s' "$commit_hash" 2>/dev/null)
	commit_author=$(git log -1 --format='%an' "$commit_hash" 2>/dev/null)
	commit_author_email=$(git log -1 --format='%ae' "$commit_hash" 2>/dev/null)
	commit_date=$(git log -1 --format='%ad' --date=format:'%Y-%m-%d %H:%M:%S' "$commit_hash" 2>/dev/null)

	local repo_path repo_name
	repo_path=$(git rev-parse --show-toplevel 2>/dev/null)
	repo_name=$(basename "${repo_path}")

	local has_delta="false"
	shell::command::exists delta && has_delta="true"

	shell::logger::info "Selected: ${commit_hash:0:12}  ${commit_subject}"
	shell::logger::info "Author  : ${commit_author} <${commit_author_email}>"
	shell::logger::info "Date    : ${commit_date}"

	# ---------------------------------------------------------------------------
	# Steps 6–7 (loop) — Action picker → render view → repeat until Exit.
	# ---------------------------------------------------------------------------
	local -a action_options=(
		"View full diff — what changed in this commit (git show):diff"
		"View blame — who wrote each line at this commit (git blame per file):blame"
		"View file history — full change log with diffs per file (git log --follow -p):file_history"
		"View stat — files changed with +/- line counts only:stat"
		"Exit — return to terminal:exit"
	)

	while true; do
		local action
		action=$(shell::ask::option::value "${action_options[@]}")

		# Empty selection (ESC) or explicit exit → leave the loop.
		if [ -z "$action" ] || [ "$action" = "exit" ]; then
			shell::logger::info "Exiting commit viewer"
			break
		fi

		# Build content into a tmpfile.
		local tmpfile
		tmpfile=$(mktemp 2>/dev/null || mktemp -t 'git_hist_view')

		# Common header.
		{
			printf "\033[1;36m══════════════════════════════════════════════════════════════\033[0m\n"
			printf "\033[1;33m  Commit:  \033[0m%s\n" "${commit_hash:0:12}  —  ${commit_subject}"
			printf "\033[1;33m  Author:  \033[0m%s <%s>\n" "${commit_author}" "${commit_author_email}"
			printf "\033[1;33m  Date:    \033[0m%s\n" "${commit_date}"
			printf "\033[1;33m  Branch:  \033[0m%s\n" "${target_branch}"
			printf "\033[1;33m  Repo:    \033[0m%s\n" "${repo_name}"
			printf "\033[1;36m══════════════════════════════════════════════════════════════\033[0m\n\n"
		} >"$tmpfile"

		case "$action" in
		# -------------------------------------------------------------------
		diff)
			if [ "$has_delta" = "true" ]; then
				git show --color=always "$commit_hash" 2>/dev/null |
					delta --no-gitconfig --line-numbers --navigate --dark 2>/dev/null \
						>>"$tmpfile" ||
					git show --color=always "$commit_hash" 2>/dev/null >>"$tmpfile"
			else
				git show --color=always "$commit_hash" 2>/dev/null >>"$tmpfile"
			fi
			;;

		# -------------------------------------------------------------------
		blame)
			local -a changed_files_blame
			while IFS= read -r f; do
				[ -n "$f" ] && changed_files_blame+=("$f")
			done < <(git diff-tree --no-commit-id --name-only -r "$commit_hash" 2>/dev/null)

			if [ "${#changed_files_blame[@]}" -eq 0 ]; then
				printf "  (no files changed in this commit)\n" >>"$tmpfile"
			else
				printf "\033[1;35m  Files changed: %d\033[0m\n\n" "${#changed_files_blame[@]}" >>"$tmpfile"
				local f_blame
				for f_blame in "${changed_files_blame[@]}"; do
					{
						printf "\033[1;34m────────────────────────────────────────────────────────────\033[0m\n"
						printf "\033[1;33m  %-6s %s\033[0m\n" "File:" "$f_blame"
						printf "\033[1;34m────────────────────────────────────────────────────────────\033[0m\n"
						git blame --date=short -c "${commit_hash}" -- "$f_blame" 2>/dev/null ||
							printf "  (blame not available for this file at this commit)\n"
						printf "\n"
					} >>"$tmpfile"
				done
			fi
			;;

		# -------------------------------------------------------------------
		file_history)
			local -a changed_files_hist
			while IFS= read -r f; do
				[ -n "$f" ] && changed_files_hist+=("$f")
			done < <(git diff-tree --no-commit-id --name-only -r "$commit_hash" 2>/dev/null)

			if [ "${#changed_files_hist[@]}" -eq 0 ]; then
				printf "  (no files changed in this commit)\n" >>"$tmpfile"
			else
				printf "\033[1;35m  Files changed: %d\033[0m\n\n" "${#changed_files_hist[@]}" >>"$tmpfile"
				local f_hist hist_fmt
				hist_fmt="%C(bold blue)%H (%h)%C(reset) %C(bold green)%ad%C(reset) %C(white)%an%C(reset) - %s"
				for f_hist in "${changed_files_hist[@]}"; do
					{
						printf "\033[1;34m────────────────────────────────────────────────────────────\033[0m\n"
						printf "\033[1;33m  History: %s\033[0m\n" "$f_hist"
						printf "\033[1;34m────────────────────────────────────────────────────────────\033[0m\n"
						git log --color=always --follow -p \
							--format="${hist_fmt}" \
							--date=format:'%Y-%m-%d %H:%M:%S' \
							-- "$f_hist" 2>/dev/null ||
							printf "  (history not available for this file)\n"
						printf "\n"
					} >>"$tmpfile"
				done
			fi
			;;

		# -------------------------------------------------------------------
		stat)
			git show --stat --color=always "$commit_hash" 2>/dev/null >>"$tmpfile"
			;;
		esac

		# Show in tmux display-popup (blocking with -E) or fall back to less.
		if [ -n "${TMUX:-}" ] && shell::command::exists tmux; then
			tmux display-popup -E \
				-d "#{pane_current_path}" \
				-w "90%" -h "90%" -xC -yC \
				"less -R '${tmpfile}'"
		else
			less -R "$tmpfile"
		fi
		rm -f "$tmpfile" 2>/dev/null
	done

	# ---------------------------------------------------------------------------
	# Step 8 — Log summary and copy to clipboard.
	# ---------------------------------------------------------------------------
	local notify_message="Hash: ${commit_hash} | Subject: ${commit_subject} | Author: ${commit_author} | Date: ${commit_date} | Branch: ${target_branch} | Repository: ${repo_name}"
	shell::logger::info "${notify_message}"
	shell::clipboard::copy --best-effort "${notify_message}"

	return $RETURN_SUCCESS
}
