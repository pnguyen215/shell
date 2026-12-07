#!/usr/bin/env bash
# @file lang/git/diff/fzf.sh
# @brief shell::git::diff::fzf

# @description Browses the changed files of a commit, a range, the staged changes or the
#   uncommitted changes in fzf, and shows the diff of the file under the cursor.
#
#   - The list shows every changed file with a coloured status: `A` added (green),
#     `M` modified (yellow), `D` deleted (red), `R` renamed (cyan), `T`/`C` other.
#   - The first row is an overview: its preview is `git diff --stat`, and the fzf header
#     counts the files per status.
#   - Move with the arrow keys: the preview follows the file under the cursor
#     (Ctrl-D / Ctrl-U scroll it). Enter opens the full diff of that file in the pager and
#     comes back to the list; ESC leaves. The cursor returns to the file you just viewed
#     (tracked by its path, so you keep reviewing in context instead of starting at the top).
#   - The last entry is "← Back" (SHELL_FZF_BACK_LABEL): picking it leaves the browser with
#     RETURN_BACK, so a caller that opened it as a step can step back. ESC just quits.
#   - Colours are used when the terminal supports them (and `NO_COLOR` is unset); the diff
#     is syntax-highlighted through `delta` when it is installed, else with git's own colours.
#   The list keeps the cursor on the item chosen last when it is shown again (shell::fzf::select --initial).
# @option -s | --staged Optional. Diff the staged changes (`git diff --cached`) instead.
# @option -p | --pick Optional. Pick the commit in fzf first (coloured list: hash, author, date).
# @option -n | --dry-run Optional. Print the git commands instead of opening the browser.
# @option -h | --help Show this help message.
# @arg $1 string Optional. Commit-ish or `<from>..<to>`. Default: uncommitted changes against HEAD.
# @exitcode 0 Success, or the user left the picker with ESC.
# @exitcode 1 Not a repository, no commits, or an unknown commit.
# @exitcode 2 Unknown option.
# @exitcode 11 The user picked the "← Back" entry.
# @example
#   shell::git::diff::fzf
#   shell::git::diff::fzf HEAD~3
#   shell::git::diff::fzf main..feature
#   shell::git::diff::fzf --staged
#   shell::git::diff::fzf --pick
#
shell::git::diff::fzf() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Browse changed files in fzf and view the diff of each one"
		shell::logger::usage "shell::git::diff::fzf [-s] [-p] [-n] [-h] [commit | from..to]"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::option "-s, --staged" "Diff the staged changes"
		shell::logger::option "-p, --pick" "Pick the commit in fzf first"
		shell::logger::option "-n, --dry-run" "Print the git commands instead of opening the browser"
		shell::logger::item "commit | from..to" "What to diff (default: uncommitted changes against HEAD)"
		shell::logger::example "shell::git::diff::fzf"
		shell::logger::example "shell::git::diff::fzf HEAD~3"
		shell::logger::example "shell::git::diff::fzf main..feature"
		shell::logger::example "shell::git::diff::fzf --pick"
		return "$RETURN_SUCCESS"
	fi

	local dry_run="false" staged="false" pick="false" target=""
	while [ "$#" -gt 0 ]; do
		case "$1" in
		-n | --dry-run) dry_run="true" ;;
		-s | --staged) staged="true" ;;
		-p | --pick) pick="true" ;;
		-*)
			shell::logger::error "Unknown option: $1"
			return "$RETURN_INVALID"
			;;
		*) target="$1" ;;
		esac
		shift
	done

	if ! git rev-parse --git-dir >/dev/null 2>&1; then
		shell::logger::error "Not inside a Git repository"
		return "$RETURN_FAILURE"
	fi

	# Step 1 — what to diff.
	if [ "$pick" = "true" ]; then
		local picked pick_fmt='%h %s (%an, %ar)' pick_color="--color=never"
		# Coloured only on a terminal that supports it (fzf --ansi strips the codes from the
		# selection, so the hash is still the first word): hash yellow, author cyan, date green.
		shell::console::detect_colors
		if [ -t 1 ] && [ "${_SHELL_CONSOLE_COLORS:-0}" -ge 8 ]; then
			pick_color="--color=always"
			pick_fmt='%C(yellow)%h%C(reset) %s %C(dim)(%C(reset)%C(cyan)%an%C(reset)%C(dim),%C(reset) %C(green)%ar%C(reset)%C(dim))%C(reset)'
		fi
		picked="$({
			git log -n 500 "$pick_color" --format="$pick_fmt" 2>/dev/null
			printf '%s\n' "$SHELL_FZF_BACK_LABEL"
		} | shell::fzf::select --ansi --prompt="Select commit: ")" || {
			shell::logger::warn "No commit selected — aborting"
			return "$RETURN_SUCCESS"
		}
		if [ "$picked" = "$SHELL_FZF_BACK_LABEL" ]; then
			shell::logger::info "Back — nothing was shown"
			return "$RETURN_BACK"
		fi
		target="${picked%% *}"
	fi

	# Paths from `git diff --name-status` are relative to the repository root, not to the
	# current directory, so every git call below runs with `-C <root>`; otherwise the
	# file list is right but the per-file diff comes back empty from a subdirectory.
	local root
	root="$(git rev-parse --show-toplevel 2>/dev/null)" || {
		shell::logger::error "Cannot locate the repository root"
		return "$RETURN_FAILURE"
	}
	local q_root
	q_root="$(_shell::git::commit::spec::quote "$root")"

	# New (untracked) files are invisible to `git diff HEAD`; they are only part of the
	# "uncommitted changes" view, not of a commit, a range or the staged changes.
	local with_untracked="false"
	local -a diff_args=()
	local line
	if [ -n "$target" ]; then
		while IFS= read -r line; do
			[ -n "$line" ] && diff_args+=("$line")
		done < <(_shell::git::diff::target "$target")
		if [ "${#diff_args[@]}" -eq 0 ]; then
			shell::logger::error "Not a commit or range: $target"
			return "$RETURN_FAILURE"
		fi
	elif [ "$staged" = "true" ]; then
		diff_args=(--cached)
	else
		if ! git rev-parse --verify -q HEAD >/dev/null 2>&1; then
			shell::logger::error "No commits yet — nothing to compare against"
			return "$RETURN_FAILURE"
		fi
		diff_args=(HEAD)
		with_untracked="true"
	fi

	# Step 2 — colour: only on a terminal that supports it; delta adds syntax highlighting.
	local color_flag="--color=never" use_color="false" pipe=""
	shell::console::detect_colors
	if [ -t 1 ] && [ "${_SHELL_CONSOLE_COLORS:-0}" -ge 8 ]; then
		use_color="true"
		color_flag="--color=always"
		if command -v delta >/dev/null 2>&1; then
			pipe=" | delta --paging=never"
		fi
	fi

	local q_args="" arg
	for arg in "${diff_args[@]}"; do
		q_args="${q_args} $(_shell::git::commit::spec::quote "$arg")"
	done

	if [ "$dry_run" = "true" ]; then
		shell::logger::command_clip "git -C ${q_root} diff --name-status -M${q_args}"
		[ "$with_untracked" = "true" ] && shell::logger::command_clip "git -C ${q_root} ls-files --others --exclude-standard"
		shell::logger::command_clip "git -C ${q_root} diff --stat${q_args}"
		shell::logger::command_clip "git -C ${q_root} diff ${color_flag}${q_args} -- <file>${pipe}"
		[ "$with_untracked" = "true" ] && shell::logger::command_clip "git -C ${q_root} diff --no-index ${color_flag} -- /dev/null <new file>${pipe}"
		return "$RETURN_SUCCESS"
	fi

	# Step 3 — changed files. Row: <coloured status + path> TAB <path> TAB <old path>.
	local esc=$'\033' tab=$'\t' st old file_new label code
	local -i n_a=0 n_m=0 n_d=0 n_r=0 n_o=0
	local rows="" c_on c_off
	while IFS="$tab" read -r st old file_new; do
		[ -z "$st" ] && continue
		[ -z "$file_new" ] && file_new="$old"
		code="${st%%[0-9]*}"
		case "$code" in
		A)
			n_a=$((n_a + 1))
			c_on="${esc}[32m"
			;;
		M)
			n_m=$((n_m + 1))
			c_on="${esc}[33m"
			;;
		D)
			n_d=$((n_d + 1))
			c_on="${esc}[31m"
			;;
		R)
			n_r=$((n_r + 1))
			c_on="${esc}[36m"
			;;
		*)
			n_o=$((n_o + 1))
			c_on="${esc}[35m"
			;;
		esac
		c_off="${esc}[0m"
		if [ "$use_color" = "false" ]; then
			c_on=""
			c_off=""
		fi
		label="${c_on}${code}${c_off}  ${file_new}"
		[ "$code" = "R" ] && label="${c_on}${code}${c_off}  ${old} → ${file_new}"
		rows="${rows}${label}${tab}${file_new}${tab}${old}${tab}"$'\n'
	done < <(git -C "$root" diff --name-status -M "${diff_args[@]}" 2>/dev/null)

	# Untracked files: shown as `?` (new, not yet added), counted with the added files.
	if [ "$with_untracked" = "true" ]; then
		c_on="${esc}[32m" c_off="${esc}[0m"
		if [ "$use_color" = "false" ]; then
			c_on=""
			c_off=""
		fi
		while IFS= read -r file_new; do
			[ -z "$file_new" ] && continue
			n_a=$((n_a + 1))
			rows="${rows}${c_on}?${c_off}  ${file_new}${tab}${file_new}${tab}${file_new}${tab}u"$'\n'
		done < <(git -C "$root" ls-files --others --exclude-standard 2>/dev/null)
	fi

	local total=$((n_a + n_m + n_d + n_r + n_o))
	if [ "$total" -eq 0 ]; then
		shell::logger::warn "No changed files to show"
		return "$RETURN_SUCCESS"
	fi

	local header="${total} file(s): ${n_a} added, ${n_m} modified, ${n_d} deleted, ${n_r} renamed"
	[ "$n_o" -gt 0 ] && header="${header}, ${n_o} other"
	header="${header}  |  Enter: full diff  Ctrl-D/U: scroll  ESC: quit"
	# Overview first (empty path column); Back last, so Enter never lands on it by accident.
	rows="Overview — all changed files (${total})${tab}${tab}${tab}"$'\n'"${rows}"
	rows="${rows}${SHELL_FZF_BACK_LABEL}${tab}:back${tab}${tab}"$'\n'

	# Step 4 — the browser. Enter shows the diff in the pager, then the list comes back.
	local preview overview_extra=""
	[ "$with_untracked" = "true" ] && overview_extra="; git -C ${q_root} ls-files --others --exclude-standard | sed 's/^/ ? /'"
	preview="case {2} in '') git -C ${q_root} diff --stat=100 ${color_flag}${q_args}${overview_extra};; :back) echo 'Go back without viewing a diff';; *) if [ {4} = u ]; then git -C ${q_root} diff --no-index ${color_flag} -- /dev/null {2}${pipe}; else git -C ${q_root} diff ${color_flag}${q_args} -- {3} {2}${pipe}; fi;; esac"

	local kind

	local choice file orig

	# Cursor memory: the row last opened is passed back to shell::fzf::select (--initial), which
	# looks it up by value in the list and starts the cursor on it.
	local -a initial_args=()
	while true; do
		choice="$(printf '%s' "$rows" | shell::fzf::select \
			${initial_args[@]+"${initial_args[@]}"} \
			--ansi \
			--prompt="Diff: " \
			--header="$header" \
			--delimiter="$tab" \
			--with-nth=1 \
			--preview="$preview" \
			--preview-window="right:65%:wrap" \
			--bind="ctrl-d:preview-half-page-down,ctrl-u:preview-half-page-up")" || break
		[ -z "$choice" ] && break

		if [ "${choice%%$tab*}" = "$SHELL_FZF_BACK_LABEL" ]; then
			shell::logger::info "Back — left the diff browser"
			return "$RETURN_BACK"
		fi

		file="$(printf '%s' "$choice" | cut -f2)"
		orig="$(printf '%s' "$choice" | cut -f3)"
		kind="$(printf '%s' "$choice" | cut -f4)"
		initial_args=(--initial "$choice") # remember the whole row (the Overview row has no path)
		{
			if [ -z "$file" ]; then
				git -C "$root" diff --stat=100 "$color_flag" "${diff_args[@]}"
				[ "$with_untracked" = "true" ] && git -C "$root" ls-files --others --exclude-standard | sed 's/^/ ? /'
			elif [ "$kind" = "u" ]; then
				git -C "$root" diff --no-index "$color_flag" -- /dev/null "$file"
			else
				git -C "$root" diff "$color_flag" "${diff_args[@]}" -- "$orig" "$file"
			fi
		} 2>&1 | if [ -n "$pipe" ]; then delta --paging=never | _shell::git::history::page; else _shell::git::history::page; fi
	done

	return "$RETURN_SUCCESS"
}
