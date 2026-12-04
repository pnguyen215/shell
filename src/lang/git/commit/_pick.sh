#!/usr/bin/env bash
# @file lang/git/commit/_pick.sh
# @brief Private helpers of the commit group: pick.

# @internal
# @description Tell whether a cherry-pick (or a multi-commit sequence) is in progress.
#   True when `CHERRY_PICK_HEAD` exists (stopped on a commit) or the sequencer
#   still has a to-do list (stopped between two commits). Paths come from
#   `git rev-parse --git-path`, so it also works in linked worktrees.
# @exitcode 0 A cherry-pick is in progress.
# @exitcode 1 None is in progress (or not in a repository).
# @example
#   _shell::git::commit::pick::in_progress && echo "busy"
#
_shell::git::commit::pick::in_progress() {
	local head_file todo_file
	head_file="$(git rev-parse --git-path CHERRY_PICK_HEAD 2>/dev/null)"
	todo_file="$(git rev-parse --git-path sequencer/todo 2>/dev/null)"

	if [ -n "$head_file" ] && [ -e "$head_file" ]; then
		return 0
	fi
	if [ -n "$todo_file" ] && [ -s "$todo_file" ]; then
		return 0
	fi
	return 1
}

# @internal
# @description Check that a new cherry-pick can start.
#   Refuses when: not in a repository; no commit yet; a cherry-pick, merge or
#   revert is already in progress; or (commit mode) there are staged changes,
#   which git itself refuses to mix into a pick. Unstaged edits and untracked
#   files are fine.
# @arg $1 string Mode: `commit` (default, creates commits) or `stage` (--no-commit).
# @stderr The reason when the state is not safe.
# @exitcode 0 Safe to start.
# @exitcode 1 Not safe (the reason is printed).
# @example
#   _shell::git::commit::pick::guard commit || return $?
#
_shell::git::commit::pick::guard() {
	local mode="${1:-commit}" marker

	if ! git rev-parse --git-dir >/dev/null 2>&1; then
		shell::logger::error "Not inside a Git repository"
		return "$RETURN_FAILURE"
	fi
	if ! git rev-parse --verify --quiet HEAD >/dev/null 2>&1; then
		shell::logger::error "This repository has no commits yet"
		return "$RETURN_FAILURE"
	fi
	if _shell::git::commit::pick::in_progress; then
		shell::logger::error "A cherry-pick is already in progress; finish it (shell::git::commit::pick::continue / skip) or cancel it (abort / quit)"
		return "$RETURN_FAILURE"
	fi
	for marker in MERGE_HEAD REVERT_HEAD; do
		if [ -e "$(git rev-parse --git-path "$marker")" ]; then
			shell::logger::error "A ${marker} operation is in progress; finish or abort it first"
			return "$RETURN_FAILURE"
		fi
	done
	if [ "$mode" = "commit" ] && ! git diff --cached --quiet 2>/dev/null; then
		shell::logger::error "There are staged changes; commit or unstage them first (or use --no-commit)"
		return "$RETURN_FAILURE"
	fi
	return "$RETURN_SUCCESS"
}

# @internal
# @description Decide which of the resolved commits will really be applied.
#   Drops what would leave git stuck half-way (it keeps the repository in
#   "cherry-pick in progress" for a commit that becomes empty):
#   - a commit already contained in the base is skipped, with a warning;
#   - so is one whose patch is already there under another hash (it was
#     cherry-picked before; found with `git cherry`);
#   - an empty commit is skipped, with a warning, unless `allow_empty` is true;
#   - duplicates are skipped.
#   Merge commits are checked against the mainline: a merge without a mainline
#   (or a mainline larger than its parent count) and a mainline on a non-merge
#   commit are errors, and nothing is returned.
# @arg $1 string Mainline parent number (empty for none).
# @arg $2 string `true` to keep empty commits.
# @arg $3 string Base revision the commits will be applied onto (HEAD, or a target branch).
# @arg $@ string Full commit hashes, in the order they should be applied.
# @stdout The hashes to apply, one per line, in the same order.
# @stderr Warnings for skipped commits and the reason for errors.
# @exitcode 0 At least one commit remains.
# @exitcode 1 An error, or nothing is left to apply.
# @example
#   hashes="$(_shell::git::commit::pick::plan "" false HEAD "$h1" "$h2")" || return $?
#
_shell::git::commit::pick::plan() {
	local mainline="${1-}" allow_empty="${2-false}" base="${3-HEAD}"
	shift 3

	local hash parents equal errors=0 kept=0 seen=" " out=""
	for hash in "$@"; do
		case "$seen" in
		*" $hash "*) continue ;;
		esac
		seen="$seen$hash "

		parents="$(git rev-list --parents -n 1 "$hash" 2>/dev/null | wc -w | tr -d ' ')"
		parents=$((parents - 1))

		if [ "$parents" -gt 1 ]; then
			if [ -z "$mainline" ]; then
				shell::logger::error "$(git log -1 --format='%h %s' "$hash") is a merge commit; use shell::git::commit::pick::merge -m <parent-number> (1 = the branch the merge was made on)"
				errors=$((errors + 1))
				continue
			fi
			if [ "$mainline" -gt "$parents" ]; then
				shell::logger::error "$(git log -1 --format='%h' "$hash") has only ${parents} parents; -m ${mainline} is out of range"
				errors=$((errors + 1))
				continue
			fi
		elif [ -n "$mainline" ]; then
			shell::logger::error "$(git log -1 --format='%h %s' "$hash") is not a merge commit; -m ${mainline} only applies to merges"
			errors=$((errors + 1))
			continue
		fi

		if git merge-base --is-ancestor "$hash" "$base" 2>/dev/null; then
			shell::logger::warn "Skipping $(git log -1 --format='%h %s' "$hash"): already contained in ${base}"
			continue
		fi

		# A commit that was cherry-picked before has another hash but the same
		# patch; picking it again would end in an empty commit and a stuck state.
		if [ "$parents" -eq 1 ]; then
			equal="$(git cherry "$base" "$hash" "${hash}^" 2>/dev/null | head -n 1)"
			case "$equal" in
			-*)
				shell::logger::warn "Skipping $(git log -1 --format='%h %s' "$hash"): a patch-equivalent commit is already in ${base}"
				continue
				;;
			esac
		fi

		if [ "$parents" -le 1 ] && [ "$allow_empty" != "true" ] &&
			[ -z "$(git diff-tree --no-commit-id --name-only -r --root "$hash" 2>/dev/null)" ]; then
			shell::logger::warn "Skipping $(git log -1 --format='%h %s' "$hash"): it is an empty commit (use --allow-empty to keep it)"
			continue
		fi

		out="$out$hash"$'\n'
		kept=$((kept + 1))
	done

	if [ "$errors" -gt 0 ]; then
		return "$RETURN_FAILURE"
	fi
	if [ "$kept" -eq 0 ]; then
		shell::logger::warn "Nothing to apply"
		return "$RETURN_FAILURE"
	fi
	printf '%s' "$out"
}

# @internal
# @description Print the paths that are still in conflict (unmerged), one per line.
#   Works whenever the index has unmerged entries, not only during a cherry-pick.
#   Paths are printed as they are (no quoting of unusual characters).
# @stdout The unmerged paths.
# @exitcode 0 Always.
# @example
#   [ -n "$(_shell::git::commit::pick::conflict_files)" ] && echo "still conflicted"
#
_shell::git::commit::pick::conflict_files() {
	git -c core.quotepath=off diff --name-only --diff-filter=U 2>/dev/null
}

# @internal
# @description Print the sequencer's to-do list as `hash<TAB>subject`, one line per commit.
#   While git is stopped on a commit, that commit is the first line (it is also
#   `CHERRY_PICK_HEAD`). Comment lines are ignored and a `# ` in front of the
#   subject (newer git versions) is removed.
# @stdout The to-do entries.
# @exitcode 0 Always (nothing printed when there is no to-do list).
# @example
#   _shell::git::commit::pick::todo | head -n 1
#
_shell::git::commit::pick::todo() {
	local todo_file line rest hash subject
	todo_file="$(git rev-parse --git-path sequencer/todo 2>/dev/null)"
	if [ -z "$todo_file" ] || [ ! -s "$todo_file" ]; then
		return "$RETURN_SUCCESS"
	fi

	while IFS= read -r line || [ -n "$line" ]; do
		case "$line" in
		'' | '#'*) continue ;;
		esac
		rest="${line#* }"
		hash="${rest%% *}"
		subject=""
		case "$rest" in
		*' '*) subject="${rest#* }" ;;
		esac
		subject="${subject#\# }"
		printf '%s\t%s\n' "$hash" "$subject"
	done <"$todo_file"
}

# @internal
# @description Print the full hash git is stopped on (`CHERRY_PICK_HEAD`), if any.
# @stdout The 40-character hash.
# @exitcode 0 A commit is being picked.
# @exitcode 1 There is no `CHERRY_PICK_HEAD`.
# @example
#   hash="$(_shell::git::commit::pick::head_hash)" || return $?
#
_shell::git::commit::pick::head_hash() {
	local head_file hash
	head_file="$(git rev-parse --git-path CHERRY_PICK_HEAD 2>/dev/null)"
	if [ -z "$head_file" ] || [ ! -e "$head_file" ]; then
		return "$RETURN_FAILURE"
	fi
	hash="$(git rev-parse --verify --quiet CHERRY_PICK_HEAD 2>/dev/null)"
	if [ -z "$hash" ]; then
		return "$RETURN_FAILURE"
	fi
	printf '%s\n' "$hash"
}

# @internal
# @description Run `git cherry-pick --continue | --skip | --abort | --quit`.
#   Shared by the four public functions. It checks that a cherry-pick really is
#   in progress (git's own message is unclear otherwise; `--quit` would even
#   "succeed" doing nothing) and, for `continue`, that no file is still in
#   conflict. When the sequence stops again on another conflict, it says so.
# @arg $1 string Action: continue, skip, abort or quit.
# @arg $@ string Options: `-n`/`--dry-run`, and `--no-edit` (continue only).
# @exitcode 0 Done.
# @exitcode 1 Nothing in progress, conflicts left, stopped again, or git failed.
# @exitcode 2 Invalid usage.
# @example
#   _shell::git::commit::pick::control continue --no-edit
#
_shell::git::commit::pick::control() {
	local action="${1-}"
	shift

	local dry_run="false" no_edit="false" conflicts count file
	while [ "$#" -gt 0 ]; do
		case "$1" in
		-n | --dry-run)
			dry_run="true"
			shift
			;;
		--no-edit)
			if [ "$action" != "continue" ]; then
				shell::logger::error "--no-edit only applies to continue"
				return "$RETURN_INVALID"
			fi
			no_edit="true"
			shift
			;;
		*)
			shell::logger::error "Unknown option or argument: $1"
			return "$RETURN_INVALID"
			;;
		esac
	done

	if ! git rev-parse --git-dir >/dev/null 2>&1; then
		shell::logger::error "Not inside a Git repository"
		return "$RETURN_FAILURE"
	fi
	if ! _shell::git::commit::pick::in_progress; then
		shell::logger::warn "No cherry-pick in progress; nothing to ${action}"
		return "$RETURN_FAILURE"
	fi

	if [ "$action" = "continue" ]; then
		conflicts="$(_shell::git::commit::pick::conflict_files)"
		if [ -n "$conflicts" ]; then
			count="$(printf '%s\n' "$conflicts" | wc -l | tr -d ' ')"
			shell::logger::error "${count} file(s) are still in conflict; resolve them first (shell::git::commit::pick::resolve):"
			while IFS= read -r file; do
				shell::logger::error "  ✗ ${file}"
			done <<EOF
$conflicts
EOF
			return "$RETURN_FAILURE"
		fi
	fi

	local -a git_args=(cherry-pick "--${action}")
	if [ "$no_edit" = "true" ]; then
		git_args+=(--no-edit)
	fi

	if [ "$dry_run" = "true" ]; then
		shell::exec::command -n git "${git_args[@]}"
		return "$RETURN_SUCCESS"
	fi

	if [ "$action" = "abort" ]; then
		shell::logger::warn "Aborting puts HEAD back where the cherry-pick started and drops what it changed"
	fi

	if shell::exec::command git "${git_args[@]}"; then
		case "$action" in
		continue) shell::logger::success "Cherry-pick continued and completed" ;;
		skip) shell::logger::success "Commit skipped; the cherry-pick completed" ;;
		abort) shell::logger::success "Cherry-pick aborted; the branch is back where it started" ;;
		quit) shell::logger::success "Cherry-pick state cleared; the index and working tree were left as they are" ;;
		esac
		return "$RETURN_SUCCESS"
	fi

	if _shell::git::commit::pick::in_progress; then
		shell::logger::warn "Stopped again (another conflict); see shell::git::commit::pick::status"
	else
		shell::logger::error "git cherry-pick --${action} failed"
	fi
	return "$RETURN_FAILURE"
}

# @internal
# @description List the branches that can be a source or a target, newest first.
#   Local branches, and optionally remote-tracking ones. The branch you are on
#   and the symbolic `<remote>/HEAD` refs are left out (a symbolic ref's short
#   name can look like a plain remote name, so the full ref name is checked).
# @arg $1 string `true` to include remote-tracking branches.
# @stdout One branch name per line.
# @exitcode 0 Always.
# @example
#   _shell::git::commit::pick::branches true
#
_shell::git::commit::pick::branches() {
	local current
	local -a refs=(refs/heads)
	if [ "${1-false}" = "true" ]; then
		refs+=(refs/remotes)
	fi
	current="$(git symbolic-ref --short -q HEAD 2>/dev/null)"
	git for-each-ref --sort=-committerdate --format='%(refname) %(refname:short)' "${refs[@]}" 2>/dev/null |
		awk -v cur="$current" '$1 !~ /\/HEAD$/ && $2 != cur { print $2 }'
}

# @internal
# @description List commits for a picker, newest first, as `hash<TAB>coloured line`.
#   Dependency order (`--topo-order`), merge commits left out (a merge needs `-m`
#   and is cherry-picked with shell::git::commit::pick::merge), capped at N.
#   The first column is the full hash, used by the picker's preview and by the
#   selection; fzf hides it.
# @arg $1 string Maximum number of commits.
# @arg $@ string Arguments for `git log` (revisions, `--all`, `--not HEAD`, ...).
# @stdout The picker lines.
# @exitcode 0 Always.
# @example
#   _shell::git::commit::pick::fzf::candidates 500 --all --not HEAD
#
_shell::git::commit::pick::fzf::candidates() {
	local count="${1-500}"
	shift
	git log --topo-order --no-merges "--max-count=${count}" --color=always \
		'--format=%H%x09%C(bold blue)%h%C(reset) - %C(bold green)(%ar)%C(reset) %C(white)%an%C(reset)%C(bold yellow)%d%C(reset) %C(dim white)- %s%C(reset)' \
		"$@" 2>/dev/null
}

# @internal
# @description Order chosen hashes oldest first, by their place in the candidate list.
#   The candidate list is newest first and in dependency order (parents before
#   children when read from the bottom), which is the order a cherry-pick must
#   replay them in, whatever order they were marked in.
# @arg $1 string The candidate lines (`hash<TAB>...`).
# @arg $2 string The chosen hashes, separated by spaces.
# @stdout The chosen hashes that are in the list, one per line, oldest first.
# @exitcode 0 Always.
# @example
#   _shell::git::commit::pick::fzf::oldest_first "$candidates" "$h1 $h2"
#
_shell::git::commit::pick::fzf::oldest_first() {
	local candidates="${1-}" hashes="${2-}"
	printf '%s\n' "$candidates" | awk -F'\t' -v sel="$hashes" '
        BEGIN { n = split(sel, a, " "); for (i = 1; i <= n; i++) s[a[i]] = 1 }
        ($1 in s) { list[++c] = $1 }
        END { for (i = c; i >= 1; i--) print list[i] }'
}

# @internal
# @description Build one fzf action with its argument, e.g. `change-query(text)`.
#   fzf has no escape for the argument, so the first bracket pair that the value
#   does not contain is used (`()`, `[]`, `{}`, `<>`, then symmetric characters).
# @arg $1 string Action name.
# @arg $2 string Argument.
# @stdout The action.
# @exitcode 0 The action was built.
# @exitcode 1 Every delimiter occurs in the value (practically never).
# @example
#   _shell::git::commit::pick::fzf::action change-query "fix(auth)"   # change-query[fix(auth)]
#
_shell::git::commit::pick::fzf::action() {
	local name="${1-}" value="${2-}" pair open close
	for pair in '()' '[]' '{}' '<>' '~~' '!!' '@@' '##' '%%' '^^' '&&' '**' ';;' '//' '||'; do
		open="${pair%?}"
		close="${pair#?}"
		case "$value" in
		*"$open"* | *"$close"*) ;;
		*)
			printf '%s%s%s%s' "$name" "$open" "$value" "$close"
			return "$RETURN_SUCCESS"
			;;
		esac
	done
	return "$RETURN_FAILURE"
}

# @internal
# @description Turn a picker's saved state into the actions of fzf's `start` event.
#   State lives in `<prefix>.sel` (ids marked, one per line), `<prefix>.query`
#   and `<prefix>.pos` (cursor line, 1-based, in the list the query shows). The
#   marks are applied on the full list first, then the query, then the cursor,
#   so a mark hidden by the query is kept and the cursor lands on the same row.
#   fzf keeps only one `start` binding, so everything is one chained action.
# @arg $1 string State prefix (path).
# @arg $2 string The rows (`id<TAB>display`), in the order they are given to fzf.
# @stdout The chained actions (empty when there is no saved state).
# @exitcode 0 Always.
# @example
#   chain="$(_shell::git::commit::pick::fzf::restore "$state" "$rows")"
#
_shell::git::commit::pick::fzf::restore() {
	local state="${1-}" rows="${2-}" chain="" query pos act
	if [ -s "${state}.sel" ]; then
		chain="$(printf '%s\n' "$rows" | awk -F'\t' '
			NR == FNR { sel[$0] = 1; next }
			($1 in sel) { printf "pos(%d)+toggle+", FNR }' "${state}.sel" -)"
	fi
	query="$(cat "${state}.query" 2>/dev/null)"
	if [ -n "$query" ]; then
		act="$(_shell::git::commit::pick::fzf::action change-query "$query")" && chain="${chain}${act}+"
	fi
	pos="$(cat "${state}.pos" 2>/dev/null)"
	case "$pos" in
	'' | *[!0-9]* | 0) ;;
	*) chain="${chain}pos(${pos})+" ;;
	esac
	printf '%s' "${chain%+}"
}

# @internal
# @description Multi-select picker over `id<TAB>display` rows that keeps its state between visits.
#   Tab marks or unmarks the row under the cursor and leaves the cursor where it
#   is (fzf's default also moves down); Shift-Tab does the same. With a state
#   prefix the query, the marks and the cursor row are saved when the picker is
#   left and applied again the next time it is shown with the same rows. With
#   `switch`, Ctrl-T leaves the picker with exit code 11 after saving that state,
#   so the caller can show the other selection mode.
# @arg $1 string Prompt.
# @arg $2 string fzf preview command (`{1}` is the id).
# @arg $3 string Optional. State prefix (path); empty = no state.
# @arg $4 string Optional. Header line.
# @arg $5 string Optional. `true` to enable Ctrl-T (needs a state prefix).
# @stdin Rows `id<TAB>display`; the id is hidden.
# @stdout The marked ids (or the one under the cursor when none is marked), one per line, in fzf's order.
# @exitcode 0 At least one id was chosen.
# @exitcode 9 Cancelled (ESC) or nothing chosen.
# @exitcode 11 Ctrl-T was pressed (state saved).
# @example
#   ids="$(printf 'a\tA\nb\tB\n' | _shell::git::commit::pick::fzf::rows "Pick: " 'echo {1}' "$state")"
#
_shell::git::commit::pick::fzf::rows() {
	local prompt="${1-}" preview="${2-}" state="${3-}" header="${4-}" switch="${5-false}"
	local tab rows picked rc query chain
	local -a args=()
	tab="$(printf '\t')"
	rows="$(cat)"

	args=(--multi --height=80% "--delimiter=${tab}" --with-nth=2.. "--prompt=${prompt}" "--preview=${preview}"
		--preview-window='right:55%:wrap' --bind=tab:toggle --bind=btab:toggle)
	if [ -n "$header" ]; then args+=("--header=${header}"); fi
	if [ -n "$state" ]; then
		rm -f "${state}.sw"
		# $FZF_POS, $FZF_QUERY and $FZF_SELECT_COUNT are set by fzf for `execute`; the
		# state path travels in the environment so it never has to be quoted into a binding.
		args+=(--print-query '--bind=focus:execute-silent(printf %s "$FZF_POS" >"$SHELL_GIT_PICK_STATE.pos")')
		if [ "$switch" = "true" ]; then
			args+=('--bind=ctrl-t:execute-silent(printf %s "$FZF_QUERY" >"$SHELL_GIT_PICK_STATE.query"; : >"$SHELL_GIT_PICK_STATE.sel"; if [ "$FZF_SELECT_COUNT" -gt 0 ]; then printf "%s\n" {+1} >"$SHELL_GIT_PICK_STATE.sel"; fi; : >"$SHELL_GIT_PICK_STATE.sw")+abort')
		fi
		chain="$(_shell::git::commit::pick::fzf::restore "$state" "$rows")"
		if [ -n "$chain" ]; then args+=(--sync "--bind=start:${chain}"); fi
		export SHELL_GIT_PICK_STATE="$state"
	fi

	picked="$(printf '%s\n' "$rows" | shell::fzf::select "${args[@]}")"
	rc=$?
	unset SHELL_GIT_PICK_STATE
	if [ -n "$state" ] && [ -f "${state}.sw" ]; then
		return "$RETURN_BACK"
	fi
	if [ "$rc" -ne 0 ] || [ -z "$picked" ]; then
		return "$RETURN_CANCELLED"
	fi
	if [ -n "$state" ]; then
		query="$(printf '%s\n' "$picked" | head -n 1)"
		picked="$(printf '%s\n' "$picked" | sed '1d')"
		if [ -z "$picked" ]; then
			return "$RETURN_CANCELLED"
		fi
		printf '%s' "$query" >"${state}.query"
		printf '%s\n' "$picked" | cut -f1 >"${state}.sel"
	fi
	printf '%s\n' "$picked" | cut -f1
}

# @internal
# @description Pick several commits with fzf and print their hashes, oldest first.
#   Multi-select (Tab marks, without moving the cursor), with a preview of the
#   highlighted commit on the right. The hashes come back in dependency order
#   (parents before children), which is the order a cherry-pick must replay them
#   in, whatever order they were marked in. With a state prefix the query, marks
#   and cursor are restored the next time the same list is shown.
# @arg $1 string The candidate lines from _shell::git::commit::pick::fzf::candidates.
# @arg $2 string Prompt text.
# @arg $3 string Optional. State prefix (see _shell::git::commit::pick::fzf::rows).
# @arg $4 string Optional. `true` to let Ctrl-T leave with exit code 11.
# @arg $5 string Optional. Header line.
# @stdout The selected full hashes, one per line, oldest first.
# @exitcode 0 At least one commit was selected.
# @exitcode 9 Cancelled (ESC) or nothing selected.
# @exitcode 11 Ctrl-T was pressed (only when enabled).
# @example
#   hashes="$(_shell::git::commit::pick::fzf::choose "$candidates" "Pick: ")" || return $?
#
_shell::git::commit::pick::fzf::choose() {
	local candidates="${1-}" prompt="${2-Select commits: }" state="${3-}" switch="${4-false}" header="${5-}" selected rc
	selected="$(printf '%s\n' "$candidates" | _shell::git::commit::pick::fzf::rows "$prompt" \
		'git show --stat --patch --color=always {1} | head -n 300' "$state" "$header" "$switch")"
	rc=$?
	if [ "$rc" -ne 0 ]; then
		return "$rc"
	fi
	_shell::git::commit::pick::fzf::oldest_first "$candidates" "$(printf '%s\n' "$selected" | tr '\n' ' ')"
}

# @internal
# @description Show the chosen commits, ask how to apply them, and apply them onto HEAD.
#   The menu: cherry-pick, with `-x`, without committing, or preview (which
#   returns to the menu). The apply is shell::git::commit::pick::apply.
# @arg $1 string `true` for a dry-run.
# @arg $@ string The chosen full hashes, oldest first.
# @exitcode 0 The commits were applied (or the dry-run commands printed).
# @exitcode 1 The apply failed or stopped on a conflict.
# @exitcode 2 Invalid usage (from the apply).
# @exitcode 9 Cancelled (ESC); nothing was applied.
# @exitcode 11 The user picked "← Back"; nothing was applied.
# @example
#   _shell::git::commit::pick::fzf::actions false "${hashes[@]}"
#
_shell::git::commit::pick::fzf::actions() {
	local dry_run="${1-false}" choice rc hash
	shift
	local -a flags=()
	while true; do
		shell::logger::info "$# commit(s) selected, oldest first:"
		for hash in "$@"; do
			shell::logger::info "  • $(git log -1 --format='%h %s' "$hash")"
		done
		choice="$(shell::ask::option::back --prompt "Apply the selected commits: " \
			"Cherry-pick" "Cherry-pick with reference (-x)" "Apply without committing (--no-commit)" "Preview only")"
		rc=$?
		case "$rc" in
		0) ;;
		"$RETURN_BACK") return "$RETURN_BACK" ;;
		*) return "$RETURN_CANCELLED" ;;
		esac

		flags=()
		case "$choice" in
		"Preview only")
			shell::git::commit::pick::preview -- "$@"
			continue
			;;
		"Cherry-pick with reference (-x)") flags+=(-x) ;;
		"Apply without committing (--no-commit)") flags+=(--no-commit) ;;
		esac
		if [ "$dry_run" = "true" ]; then flags+=(-n); fi
		shell::git::commit::pick::apply ${flags[@]+"${flags[@]}"} -- "$@"
		return $?
	done
}

# @internal
# @description Pick commits with fzf, choose how to apply them, and apply them onto HEAD.
#   The shared engine of shell::git::commit::pick::fzf and its `local`, `remote`,
#   `branch` and `range` variants. Flow, every step with a way back:
#   1. a multi-select picker; 2. the menu of _shell::git::commit::pick::fzf::actions;
#   3. the apply, through shell::git::commit::pick::apply. ESC cancels. When the
#   menu goes back, the picker returns with the same query, marks and cursor row.
# @arg $1 string `true` for a dry-run.
# @arg $2 string Maximum number of commits listed.
# @arg $3 string Picker prompt.
# @arg $@ string Arguments for `git log` selecting the commits to list.
# @exitcode 0 The commits were applied (or the dry-run commands printed).
# @exitcode 1 Cancelled, nothing to pick, or the apply failed or stopped on a conflict.
# @example
#   _shell::git::commit::pick::fzf::engine false 500 "Pick: " --all --not HEAD
#
_shell::git::commit::pick::fzf::engine() {
	local dry_run="${1-false}" count="${2-500}" prompt="${3-Select commits: }"
	shift 3

	_shell::git::commit::pick::guard stage || return "$RETURN_FAILURE"

	local candidates state rc
	candidates="$(_shell::git::commit::pick::fzf::candidates "$count" "$@")"
	if [ -z "$candidates" ]; then
		shell::logger::warn "No commits to pick from"
		return "$RETURN_FAILURE"
	fi

	# Scratch space for the picker's saved state; removed on every way out.
	state="$(mktemp -d "${TMPDIR:-/tmp}/shell-pick.XXXXXX" 2>/dev/null)" || state=""
	_shell::git::commit::pick::fzf::engine_loop "$dry_run" "$prompt" "$candidates" "${state:+${state}/pick}"
	rc=$?
	if [ -n "$state" ]; then rm -rf "$state"; fi
	return "$rc"
}

# @internal
# @description The pick → action loop of _shell::git::commit::pick::fzf::engine.
# @arg $1 string `true` for a dry-run.
# @arg $2 string Picker prompt.
# @arg $3 string The candidate lines.
# @arg $4 string Optional. State prefix for the picker (empty = no state kept).
# @exitcode 0 The commits were applied (or the dry-run commands printed).
# @exitcode 1 Cancelled or the apply failed.
# @example
#   _shell::git::commit::pick::fzf::engine_loop false "Pick: " "$candidates" "$dir/pick"
#
_shell::git::commit::pick::fzf::engine_loop() {
	local dry_run="${1-false}" prompt="${2-}" candidates="${3-}" state="${4-}" choice rc hash
	local -a hashes=()
	while true; do
		choice="$(_shell::git::commit::pick::fzf::choose "$candidates" "$prompt" "$state")"
		rc=$?
		if [ "$rc" -ne 0 ] || [ -z "$choice" ]; then
			shell::logger::info "Cancelled — nothing was applied"
			return "$RETURN_FAILURE"
		fi
		hashes=()
		while IFS= read -r hash; do
			if [ -n "$hash" ]; then hashes+=("$hash"); fi
		done <<EOF
$choice
EOF
		_shell::git::commit::pick::fzf::actions "$dry_run" "${hashes[@]}"
		rc=$?
		case "$rc" in
		"$RETURN_BACK") continue ;;
		"$RETURN_CANCELLED")
			shell::logger::info "Cancelled — nothing was applied"
			return "$RETURN_FAILURE"
			;;
		*) return "$rc" ;;
		esac
	done
}

# @internal
# @description List the branches that can be a source: local and remote-tracking, one row each, newest first.
#   Same rules as _shell::git::commit::pick::branches (the branch you are on and
#   the symbolic `<remote>/HEAD` refs are left out), but every row keeps the FULL
#   ref name, so a local `x` and a remote `origin/x` can never be mixed up later.
#   A remote branch that points at the same commit as the local branch of the
#   same name is not listed again; the local row says `(= origin)` instead. When
#   the two differ, both rows are listed. A row is `[local]`/`[remote]`, the
#   branch name (bold green local, bold cyan remote) padded so the date and time
#   (dimmed) and the subject line up.
# @stdout Rows `display<TAB>full-ref`.
# @exitcode 0 Always (nothing printed when there is no candidate).
# @example
#   _shell::git::commit::pick::fzf::sources
#
_shell::git::commit::pick::fzf::sources() {
	local current
	current="$(git symbolic-ref --short -q HEAD 2>/dev/null)"
	git for-each-ref --sort=-committerdate \
		'--format=%(refname)%09%(objectname)%09%(committerdate:format:%Y-%m-%d %H:%M)%09%(subject)' \
		refs/heads refs/remotes 2>/dev/null |
		awk -F'\t' -v cur="$current" '
			$1 ~ /\/HEAD$/ { next }
			{ n++; ref[n] = $1; sha[n] = $2; day[n] = $3; subj[n] = $4
			  if (index($1, "refs/heads/") == 1) loc[substr($1, 12)] = $2 }
			END {
				esc = sprintf("%c", 27)
				for (i = 1; i <= n; i++) {
					if (index(ref[i], "refs/remotes/") != 1) continue
					rest = substr(ref[i], 14); slash = index(rest, "/")
					if (slash == 0) continue
					short = substr(rest, slash + 1)
					if ((short in loc) && loc[short] == sha[i]) {
						dup[i] = 1; also[short] = also[short] (also[short] == "" ? "" : ",") substr(rest, 1, slash - 1)
					}
				}
				for (i = 1; i <= n; i++) {
					if (dup[i]) continue
					if (index(ref[i], "refs/heads/") == 1) {
						name = substr(ref[i], 12)
						if (name == cur) continue
						tag = "[local]"; col = "1;32"
						mark = (name in also) ? " (= " also[name] ")" : ""
					} else {
						name = substr(ref[i], 14)
						tag = "[remote]"; col = "1;36"; mark = ""
					}
					m++; tg[m] = tag; cl[m] = col; nm[m] = name; mk[m] = mark; dt[m] = day[i]; sb[m] = subj[i]; full[m] = ref[i]
					if (length(name mark) > w) w = length(name mark)
				}
				for (i = 1; i <= m; i++)
					printf "%-8s %s\t%s\n", tg[i], esc "[" cl[i] "m" nm[i] esc "[0m" mk[i] sprintf("%" (w - length(nm[i] mk[i])) "s", "") "  " esc "[2m" dt[i] esc "[0m  " sb[i], full[i]
			}'
}

# @internal
# @description List the files changed by the commits of a log, one row per (commit, file).
#   Rows `id<TAB>display<TAB>path`, grouped by path (so the commits that touch a
#   file sit together, newest first) and then stripped of the path column. The id
#   is `<full hash>:<path>`; paths come from `git log -z`, so spaces, quotes and
#   non-ASCII are exact, and a tab or newline in a path is stored as `\002` /
#   `\001` (decoded by _shell::git::commit::pick::fzf::file_decode) so a row is
#   always one line. Merge commits are left out, as in the commit list.
# @arg $1 string Maximum number of commits.
# @arg $@ string Arguments for `git log` (revisions, `--not HEAD`, ...).
# @stdout Rows `id<TAB>display`.
# @exitcode 0 Always.
# @example
#   _shell::git::commit::pick::fzf::file_rows 500 feature --not HEAD
#
_shell::git::commit::pick::fzf::file_rows() {
	local count="${1-500}"
	shift
	git log --topo-order --no-merges "--max-count=${count}" -z --name-only --no-renames --date=short \
		'--format=%x1e%H%x1f%h%x1f%ad%x1f%an%x1f%s' "$@" 2>/dev/null |
		tr '\000\n\t' '\n\001\002' |
		awk '
			function swap(s, from, to,    out, i) {
				out = ""
				while ((i = index(s, from)) > 0) { out = out substr(s, 1, i - 1) to; s = substr(s, i + length(from)) }
				return out s
			}
			BEGIN { RS_ = sprintf("%c", 30); US = sprintf("%c", 31); SOH = sprintf("%c", 1); STX = sprintf("%c", 2); ESC = sprintf("%c", 27) }
			substr($0, 1, 1) == RS_ {
				split(substr($0, 2), f, US)
				hash = f[1]; short = f[2]; meta = f[3] " " f[4] " - " f[5]
				meta = swap(swap(meta, SOH, " "), STX, " ")
				first = 1
				next
			}
			{
				p = $0
				if (first && substr(p, 1, 1) == SOH) p = substr(p, 2)
				first = 0
				if (p == "") next
				vis = swap(swap(p, SOH, "\\n"), STX, "\\t")
				printf "%s:%s\t%s  %s%s%s %s%s%s\t%s\n", hash, p, vis, ESC "[1;34m", short, ESC "[0m", ESC "[2m", meta, ESC "[0m", vis
			}' |
		LC_ALL=C sort -s -t "$(printf '\t')" -k3,3 |
		cut -f1,2
}

# @internal
# @description Decode the path part of a file row id (`\001` → newline, `\002` → tab).
# @arg $1 string The path as stored in the id (the part after the first `:`).
# @stdout The path (no trailing newline).
# @exitcode 0 Always.
# @example
#   path="$(_shell::git::commit::pick::fzf::file_decode "${id#*:}")"
#
_shell::git::commit::pick::fzf::file_decode() {
	local enc="${1-}" soh stx nl tab
	soh="$(printf '\001')"
	stx="$(printf '\002')"
	tab="$(printf '\t')"
	nl='
'
	# The control characters go through variables: zsh does not expand $'..' inside "${...}".
	enc="${enc//"$soh"/"$nl"}"
	enc="${enc//"$stx"/"$tab"}"
	printf '%s' "$enc"
}

# @internal
# @description Apply only the chosen files of the chosen commits onto the working tree and index.
#   For each commit, oldest first, the commit's own change to the chosen files
#   (`git diff-tree -p`, limited to those paths, literal pathspecs) is applied
#   with `git apply --index --3way`. Nothing is committed. A conflict leaves
#   conflict markers in the files and stops; the commits applied before it stay staged.
# @arg $1 string `true` for a dry-run (prints the commands).
# @arg $2 string The candidate lines (they give the commit order).
# @arg $3 string The chosen ids (`hash:path`), one per line.
# @exitcode 0 Applied (or the dry-run commands printed).
# @exitcode 1 A change did not apply, or the patch could not be built.
# @example
#   _shell::git::commit::pick::fzf::files_apply false "$candidates" "$ids"
#
_shell::git::commit::pick::fzf::files_apply() {
	local dry_run="${1-false}" candidates="${2-}" ids="${3-}" hashes ordered c id p patch cmd applied=0 total=0
	local -a paths=()
	hashes="$(printf '%s\n' "$ids" | cut -d: -f1 | sort -u | tr '\n' ' ')"
	ordered="$(_shell::git::commit::pick::fzf::oldest_first "$candidates" "$hashes")"
	patch="$(mktemp "${TMPDIR:-/tmp}/shell-pick.XXXXXX" 2>/dev/null)" || patch=""
	while IFS= read -r c; do
		[ -n "$c" ] || continue
		paths=()
		while IFS= read -r id; do
			case "$id" in
			"${c}:"*) paths+=("$(_shell::git::commit::pick::fzf::file_decode "${id#*:}")") ;;
			esac
		done <<EOF
$ids
EOF
		if [ "${#paths[@]}" -eq 0 ]; then continue; fi
		total=$((total + ${#paths[@]}))
		if [ "$dry_run" = "true" ]; then
			cmd="git --literal-pathspecs diff-tree -p --binary --no-renames --root --no-commit-id -r ${c} --"
			for p in "${paths[@]}"; do cmd="${cmd} $(_shell::git::commit::spec::quote "$p")"; done
			shell::logger::command_clip "${cmd} | git apply --index --3way"
			continue
		fi
		if [ -z "$patch" ]; then
			shell::logger::error "Could not create a temporary file"
			return "$RETURN_FAILURE"
		fi
		if ! git --literal-pathspecs diff-tree -p --binary --no-renames --root --no-commit-id -r "$c" -- "${paths[@]}" >"$patch" 2>/dev/null; then
			shell::logger::error "Could not read the changes of $(git log -1 --format='%h %s' "$c")"
			rm -f "$patch"
			return "$RETURN_FAILURE"
		fi
		if [ ! -s "$patch" ]; then
			shell::logger::warn "No change to apply from $(git log -1 --format='%h' "$c")"
			continue
		fi
		if ! git apply --index --3way "$patch"; then
			shell::logger::error "Could not apply the chosen files of $(git log -1 --format='%h %s' "$c") ($applied commit(s) applied before it, staged). Resolve with git status, or undo with git reset --hard"
			rm -f "$patch"
			return "$RETURN_FAILURE"
		fi
		applied=$((applied + 1))
	done <<EOF
$ordered
EOF
	if [ -n "$patch" ]; then rm -f "$patch"; fi
	if [ "$dry_run" = "true" ]; then return "$RETURN_SUCCESS"; fi
	shell::logger::success "Applied ${total} file change(s) from ${applied} commit(s); staged, not committed"
	shell::logger::info "Next: review with git diff --cached, then git commit"
	return "$RETURN_SUCCESS"
}

# @internal
# @description Show the chosen files, ask what to do with them, and apply them.
#   The menu: apply (staged, no commit) or preview (which returns to the menu).
# @arg $1 string `true` for a dry-run.
# @arg $2 string The candidate lines (commit order).
# @arg $3 string The chosen ids (`hash:path`), one per line.
# @exitcode 0 Applied (or the dry-run commands printed).
# @exitcode 1 The apply failed.
# @exitcode 9 Cancelled (ESC).
# @exitcode 11 The user picked "← Back".
# @example
#   _shell::git::commit::pick::fzf::files_actions false "$candidates" "$ids"
#
_shell::git::commit::pick::fzf::files_actions() {
	local dry_run="${1-false}" candidates="${2-}" ids="${3-}" choice rc id p vis
	local n nl tab
	n="$(printf '%s\n' "$ids" | grep -c .)"
	tab="$(printf '\t')"
	nl='
'
	while true; do
		shell::logger::info "${n} file change(s) selected:"
		while IFS= read -r id; do
			[ -n "$id" ] || continue
			p="$(_shell::git::commit::pick::fzf::file_decode "${id#*:}")"
			vis="${p//"$nl"/\\n}"
			vis="${vis//"$tab"/\\t}"
			shell::logger::info "  • ${vis}  ($(git log -1 --format='%h %s' "${id%%:*}"))"
		done <<EOF
$ids
EOF
		choice="$(shell::ask::option::back --prompt "Apply the selected files: " \
			"Apply to the working tree (staged, no commit)" "Preview only")"
		rc=$?
		case "$rc" in
		0) ;;
		"$RETURN_BACK") return "$RETURN_BACK" ;;
		*) return "$RETURN_CANCELLED" ;;
		esac
		case "$choice" in
		"Preview only")
			while IFS= read -r id; do
				[ -n "$id" ] || continue
				p="$(_shell::git::commit::pick::fzf::file_decode "${id#*:}")"
				git --literal-pathspecs show --stat --patch "${id%%:*}" -- "$p"
			done <<EOF
$ids
EOF
			continue
			;;
		esac
		_shell::git::commit::pick::fzf::files_apply "$dry_run" "$candidates" "$ids"
		return $?
	done
}

# @internal
# @description The interactive workflow of shell::git::commit::pick::fzf without arguments.
#   Source branch → mode (by commit / by files) → picker → action. Every stage
#   has a way back, ESC cancels, and Ctrl-T in a picker flips to the other mode.
#   The query, marks and cursor row of each mode are kept for the whole run, so
#   going back, or flipping modes, returns to where you were.
# @arg $1 string `true` for a dry-run.
# @arg $2 string Maximum number of commits listed.
# @arg $3 string `true` to also list commits already in HEAD.
# @exitcode 0 Applied (or the dry-run commands printed).
# @exitcode 1 Cancelled, nothing to pick, or the apply failed.
# @exitcode 11 The user picked "← Back" at the source list; nothing was changed.
# @example
#   _shell::git::commit::pick::fzf::flow false 500 false
#
_shell::git::commit::pick::fzf::flow() {
	local dry_run="${1-false}" count="${2-500}" include_head="${3-false}" sources dir rc
	_shell::git::commit::pick::guard stage || return "$RETURN_FAILURE"
	sources="$(_shell::git::commit::pick::fzf::sources)"
	if [ -z "$sources" ]; then
		shell::logger::warn "There is no other branch to pick from"
		return "$RETURN_FAILURE"
	fi
	dir="$(mktemp -d "${TMPDIR:-/tmp}/shell-pick.XXXXXX" 2>/dev/null)" || dir=""
	_shell::git::commit::pick::fzf::flow_loop "$dry_run" "$count" "$include_head" "$sources" "$dir"
	rc=$?
	if [ -n "$dir" ]; then rm -rf "$dir"; fi
	return "$rc"
}

# @internal
# @description The stage machine of _shell::git::commit::pick::fzf::flow.
# @arg $1 string `true` for a dry-run.
# @arg $2 string Maximum number of commits listed.
# @arg $3 string `true` to also list commits already in HEAD.
# @arg $4 string The source rows from _shell::git::commit::pick::fzf::sources.
# @arg $5 string Scratch directory for the pickers' state (empty = no state kept).
# @exitcode 0 Applied (or the dry-run commands printed).
# @exitcode 1 Cancelled, nothing to pick, or the apply failed.
# @exitcode 11 The user picked "← Back" at the source list.
# @example
#   _shell::git::commit::pick::fzf::flow_loop false 500 false "$sources" "$dir"
#
_shell::git::commit::pick::fzf::flow_loop() {
	local dry_run="${1-false}" count="${2-500}" include_head="${3-false}" sources="${4-}" dir="${5-}"
	local step="source" mode="" ref="" name="" picked choice rc candidates="" rows="" ids="" hash pv
	local tab back="$SHELL_FZF_BACK_LABEL" switch="false"
	local -a log_args=() hashes=() init_args=() mode_args=()
	tab="$(printf '\t')"
	if [ -n "$dir" ]; then switch="true"; fi
	pv='id="$1"; h="${id%%:*}"; p="$(printf "%s" "${id#*:}" | tr "\001\002" "\n\t")"; git --literal-pathspecs show --color=always --stat --patch "$h" -- "$p" | head -n 300'

	while true; do
		case "$step" in
		source)
			picked="$(printf '%s\n%s\t%s\n' "$sources" "$back" "@back" | shell::fzf::select ${init_args[@]+"${init_args[@]}"} \
				--height=60% "--delimiter=${tab}" --with-nth=1 --prompt="Source branch: " \
				"--preview=sh -c 'case \"\$1\" in @back) echo \"Go back without changing anything\";; *) git log --oneline --color=always -n 15 \"\$1\" -- ;; esac' _ {2}" \
				--preview-window='right:55%:wrap')"
			rc=$?
			if [ "$rc" -ne 0 ] || [ -z "$picked" ]; then
				shell::logger::info "Cancelled — nothing was applied"
				return "$RETURN_FAILURE"
			fi
			choice="${picked##*"$tab"}"
			if [ "$choice" = "@back" ]; then
				shell::logger::info "Back — nothing was applied"
				return "$RETURN_BACK"
			fi
			if ! git rev-parse --verify --quiet "${choice}^{commit}" >/dev/null 2>&1; then
				shell::logger::error "The branch is not available any more: '${choice}'"
				return "$RETURN_FAILURE"
			fi
			ref="$choice"
			name="${ref#refs/heads/}"
			name="${name#refs/remotes/}"
			init_args=(--initial "$ref" --initial-field 2) # remembered for when the user comes back
			log_args=("$ref")
			if [ "$include_head" = "false" ]; then log_args+=(--not HEAD); fi
			candidates="$(_shell::git::commit::pick::fzf::candidates "$count" "${log_args[@]}")"
			if [ -z "$candidates" ]; then
				shell::logger::warn "No commits to pick from '${name}'"
				continue
			fi
			step="mode"
			;;
		mode)
			mode_args=()
			if [ -n "$mode" ]; then mode_args=(--initial "$mode"); fi # the menu comes back on the mode used last
			picked="$(printf '%s\n%s\n%s\n' "Pick by commit" "Pick by files" "$back" | shell::fzf::select ${mode_args[@]+"${mode_args[@]}"} \
				--height=30% --prompt="Pick from ${name}: ")"
			rc=$?
			if [ "$rc" -ne 0 ] || [ -z "$picked" ]; then
				shell::logger::info "Cancelled — nothing was applied"
				return "$RETURN_FAILURE"
			fi
			case "$picked" in
			"$back") step="source" ;;
			"Pick by files")
				mode="$picked"
				step="files"
				;;
			*)
				mode="$picked"
				step="commits"
				;;
			esac
			;;
		commits)
			choice="$(_shell::git::commit::pick::fzf::choose "$candidates" "Commits of ${name} (Tab to mark): " \
				"${dir:+${dir}/commit}" "$switch" "Tab: mark   Ctrl-T: pick by files   ESC: cancel")"
			rc=$?
			if [ "$rc" -eq "$RETURN_BACK" ]; then
				mode="Pick by files"
				step="files"
				continue
			fi
			if [ "$rc" -ne 0 ] || [ -z "$choice" ]; then
				shell::logger::info "Cancelled — nothing was applied"
				return "$RETURN_FAILURE"
			fi
			hashes=()
			while IFS= read -r hash; do
				if [ -n "$hash" ]; then hashes+=("$hash"); fi
			done <<EOF
$choice
EOF
			step="commit_action"
			;;
		commit_action)
			_shell::git::commit::pick::fzf::actions "$dry_run" "${hashes[@]}"
			rc=$?
			case "$rc" in
			"$RETURN_BACK") step="commits" ;;
			"$RETURN_CANCELLED")
				shell::logger::info "Cancelled — nothing was applied"
				return "$RETURN_FAILURE"
				;;
			*) return "$rc" ;;
			esac
			;;
		files)
			if [ -z "$rows" ]; then
				rows="$(_shell::git::commit::pick::fzf::file_rows "$count" "${log_args[@]}")"
			fi
			if [ -z "$rows" ]; then
				shell::logger::warn "The commits of '${name}' change no files"
				mode="Pick by commit"
				step="commits"
				continue
			fi
			ids="$(printf '%s\n' "$rows" | _shell::git::commit::pick::fzf::rows "Files of ${name} (Tab to mark): " \
				"sh -c '${pv}' _ {1}" "${dir:+${dir}/files}" "Tab: mark   Ctrl-T: pick by commit   ESC: cancel" "$switch")"
			rc=$?
			if [ "$rc" -eq "$RETURN_BACK" ]; then
				mode="Pick by commit"
				step="commits"
				continue
			fi
			if [ "$rc" -ne 0 ] || [ -z "$ids" ]; then
				shell::logger::info "Cancelled — nothing was applied"
				return "$RETURN_FAILURE"
			fi
			step="files_action"
			;;
		files_action)
			_shell::git::commit::pick::fzf::files_actions "$dry_run" "$candidates" "$ids"
			rc=$?
			case "$rc" in
			"$RETURN_BACK") step="files" ;;
			"$RETURN_CANCELLED")
				shell::logger::info "Cancelled — nothing was applied"
				return "$RETURN_FAILURE"
				;;
			*) return "$rc" ;;
			esac
			;;
		esac
	done
}

# @internal
# @description Parse the options every picker shares: `-n`, `-c <N>` and `-h`.
#   Sets `fzf_dry_run` and `fzf_count` in the caller (the callers declare them)
#   and leaves the remaining arguments in `fzf_rest` (a newline-separated string).
# @arg $@ string The caller's arguments.
# @stderr The reason for an invalid option.
# @exitcode 0 Parsed.
# @exitcode 2 Invalid usage.
# @example
#   _shell::git::commit::pick::fzf::parse "$@" || return $?
#
_shell::git::commit::pick::fzf::parse() {
	fzf_dry_run="false"
	fzf_count="500"
	fzf_rest=""
	local opt val
	while [ "$#" -gt 0 ]; do
		case "$1" in
		-n | --dry-run)
			fzf_dry_run="true"
			shift
			;;
		-c | --count | --count=*)
			opt="$1"
			case "$opt" in
			--count=*)
				val="${opt#*=}"
				shift
				;;
			*)
				if [ "$#" -lt 2 ]; then
					shell::logger::error "Option $opt requires a value"
					return "$RETURN_INVALID"
				fi
				val="$2"
				shift 2
				;;
			esac
			case "$val" in
			'' | *[!0-9]* | 0*)
				shell::logger::error "--count must be a positive whole number (got '$val')"
				return "$RETURN_INVALID"
				;;
			esac
			fzf_count="$val"
			;;
		--)
			shift
			while [ "$#" -gt 0 ]; do
				fzf_rest="${fzf_rest}${1}"$'\n'
				shift
			done
			;;
		-?*)
			if [ "${fzf_extra_ok-}" = "true" ]; then
				fzf_rest="${fzf_rest}${1}"$'\n'
				shift
			else
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			fi
			;;
		*)
			fzf_rest="${fzf_rest}${1}"$'\n'
			shift
			;;
		esac
	done
	return "$RETURN_SUCCESS"
}
