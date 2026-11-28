#!/usr/bin/env bash
# @file lang/git/commit/predict.sh
# @brief shell::git::commit::predict

# @description Guesses the issue reference of the current work from a branch name.
#   Recognises a tracker key (`ABC-123`) or a bare number segment
#   (`feat/123-login` → `#123`, `fix/issue-45` → `#45`). A four-digit number
#   that looks like a year (19xx / 20xx) is ignored.
# @internal
# @arg $1 string Branch name.
# @stdout The issue reference, or nothing.
# @exitcode 0 Always.
# @example
#   _shell::git::commit::predict::issue "feat/123-login"   # → #123
#
_shell::git::commit::predict::issue() {
	printf '%s\n' "${1-}" | awk '
		{
			if (match($0, "[A-Z][A-Z0-9]+-[0-9]+")) {
				print substr($0, RSTART, RLENGTH)
				exit
			}
			n = split($0, parts, "[/_-]")
			for (i = 1; i <= n; i++) {
				token = parts[i]
				sub(/^#/, "", token)
				if (token ~ /^[0-9]+$/ && !(length(token) == 4 && token ~ /^(19|20)/)) {
					print "#" token
					exit
				}
			}
		}'
}

# @description Collects the evidence the smart prediction needs into a directory:
#   `patch` (the change as `git diff -U0 -M`, staged, or the working tree plus
#   the untracked files when nothing is staged; capped in size) and `history`
#   (the subjects of the last 150 non-merge commits).
# @internal
# @arg $1 string Existing directory to write into.
# @arg $2 string `true` to read the working tree instead of the index.
# @exitcode 0 The files were written (they may be empty).
# @exitcode 2 No directory given.
# @example
#   _shell::git::commit::predict::evidence "$dir" false
#
_shell::git::commit::predict::evidence() {
	local dir="${1-}" from_tree="${2-false}" untracked_file=""
	if [ -z "$dir" ] || [ ! -d "$dir" ]; then
		return "$RETURN_INVALID"
	fi

	if [ "$from_tree" = "true" ]; then
		git -c core.quotepath=off diff -U0 -M --no-color --no-ext-diff 2>/dev/null | head -c 400000 >"$dir/patch"
		# New files are not in `git diff`: show each one as an all-added file (the first 30).
		git ls-files --others --exclude-standard 2>/dev/null | head -n 30 | while IFS= read -r untracked_file; do
			git -c core.quotepath=off diff --no-index --no-color -U0 -- /dev/null "$untracked_file" 2>/dev/null | head -c 20000 >>"$dir/patch"
		done
	else
		git -c core.quotepath=off diff --cached -U0 -M --no-color --no-ext-diff 2>/dev/null | head -c 400000 >"$dir/patch"
	fi
	git log -n 150 --no-merges --format='%s' 2>/dev/null >"$dir/history"
	return "$RETURN_SUCCESS"
}

# @description Predicts the commit message from your changes and lets you pick one.
#   Where `sgcf` (shell::git::commit::create) starts from a blank prompt, this
#   starts from the staged diff: it proposes the most likely messages, already
#   formatted as Conventional Commits headers, `<type>[(scope)]: <description> <issue>`.
#   Pick one — or choose
#   "Enter manually" to fill in the type, description and issue yourself, exactly
#   as `sgcf` asks for them. Either way you get a confirmation step (Commit /
#   Edit message / Abort), then the same commit, Telegram notification and push.
#
#   The type is always the prefix, as Conventional Commits 1.0.0 requires. An emoji
#   is off by default; when it is on (`--emoji`, or SHELL_GIT_COMMIT_EMOJI=true) it
#   goes after the colon: `feat: :sparkles: add login`.
#
#   The issue reference is taken from the branch name (`feat/123-login` →
#   `#123`) and pre-filled, so Enter keeps it. With nothing staged the working
#   tree is analysed instead; with no changes at all it goes straight to manual
#   entry. Every menu has "← Back" and the text prompts accept `:back`.
#
#   1. Pick a prediction, or "Enter manually (sgcf style)"      [Back = leave]
#   2. (manual) type → scope → description → issue              [Back = previous step]
#      The scope step is the table of _shell::git::commit::scope::pick: (no scope),
#      feat(docs), feat(git), …, a custom scope, or Back. It is skipped for a type whose
#      header already has a scope (WIP → chore(wip)) and when SHELL_GIT_COMMIT_SCOPES is empty.
#   3. Commit / Edit message / Abort                            [Back = step 1, or the issue]
#   4. git commit -m "<message>", Telegram notification, push
# @option -n | --dry-run Optional. Print the git commit command instead of executing it.
# @option -l | --list Optional. Only print the predicted messages (no menu, no commit).
# @option -c | --count Optional. How many predictions to offer (1-9, default 3).
# @option --emoji Optional. Put a gitmoji after the colon (`feat: :sparkles: add x`), whatever SHELL_GIT_COMMIT_EMOJI says.
# @option --no-emoji Optional. Leave the emoji out, whatever SHELL_GIT_COMMIT_EMOJI says (the default).
# @option -h | --help Show this help message.
# @exitcode 0 Success, or the user backed out / cancelled.
# @exitcode 1 Not inside a Git repository, or the commit failed.
# @exitcode 2 Invalid option.
# @exitcode 8 --list: there was nothing to predict from.
# @see shell::git::commit::create
# @see shell::git::commit::predict::candidates
# @see _shell::git::commit::emoji::enabled
# @see _shell::git::commit::scope::pick
# @example
#   shell::git::commit::predict
#   shell::git::commit::predict --list
#   shell::git::commit::predict -n --count 5
#   shell::git::commit::predict --emoji
#   SHELL_GIT_COMMIT_EMOJI=true shell::git::commit::predict
#
shell::git::commit::predict() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Predict the commit message from your changes, pick one or type your own (like sgcf)"
		shell::logger::usage "shell::git::commit::predict [-n] [-l] [-c <count>] [--emoji | --no-emoji] [-h]"
		shell::logger::option "-n, --dry-run" "Print the git commit command instead of executing it"
		shell::logger::option "-l, --list" "Only print the predicted messages"
		shell::logger::option "-c, --count" "How many predictions to offer (1-9, default 3)"
		shell::logger::option "--emoji" "Put a gitmoji after the colon (feat: :sparkles: add x)"
		shell::logger::option "--no-emoji" "Leave the emoji out (the default)"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::note "The message is predicted from the diff itself: the functions added or changed, headings added to docs, dependencies bumped, the kind of fix, the scope, and what your recent commits already say."
		shell::logger::note "Emoji are off unless SHELL_GIT_COMMIT_EMOJI=true or --emoji is given. The type always stays the prefix (Conventional Commits)."
		shell::logger::note "Pick '$SHELL_FZF_BACK_LABEL' in a menu, or type :back at a text prompt, to return to the previous step."
		shell::logger::note "When you enter the message manually, a scope menu follows the type (feat(docs), feat(git), ...) or (no scope). The list is SHELL_GIT_COMMIT_SCOPES; set it empty to skip the step."
		shell::logger::example "shell::git::commit::predict"
		shell::logger::example "shell::git::commit::predict --list"
		shell::logger::example "shell::git::commit::predict -n --count 5"
		shell::logger::example "shell::git::commit::predict --emoji"
		return "$RETURN_SUCCESS"
	fi

	# use_emoji: empty follows SHELL_GIT_COMMIT_EMOJI; --emoji / --no-emoji force it.
	local dry_run="false" list_only="false" count=3 use_emoji=""
	while [ "$#" -gt 0 ]; do
		case "$1" in
		-n | --dry-run)
			dry_run="true"
			shift
			;;
		-l | --list)
			list_only="true"
			shift
			;;
		-c | --count)
			if [ "$#" -lt 2 ]; then
				shell::logger::error "Option $1 needs a value"
				return "$RETURN_INVALID"
			fi
			count="$2"
			shift 2
			;;
		--emoji)
			use_emoji="true"
			shift
			;;
		--no-emoji)
			use_emoji="false"
			shift
			;;
		*)
			shell::logger::error "Unknown option: $1"
			return "$RETURN_INVALID"
			;;
		esac
	done

	case "$count" in
	'' | *[!0-9]* | 0 | ??*)
		shell::logger::error "--count must be a number from 1 to 9"
		return "$RETURN_INVALID"
		;;
	esac

	if ! git rev-parse --git-dir >/dev/null 2>&1; then
		shell::logger::error "Not inside a Git repository"
		return "$RETURN_FAILURE"
	fi

	# ---------------------------------------------------------------------------
	# Gather the evidence: staged changes first, else the working tree.
	# ---------------------------------------------------------------------------
	local changes hint="" branch initial="false" issue from_tree="false"
	changes="$(git diff --cached --name-status -M 2>/dev/null)"
	if [ -z "$changes" ]; then
		from_tree="true"
		changes="$({
			git diff --name-status -M 2>/dev/null
			git ls-files --others --exclude-standard 2>/dev/null | awk '{ print "A\t" $0 }'
		})"
	fi

	if [ "$from_tree" = "true" ]; then
		hint="$(git diff -U0 2>/dev/null | grep '^+' | head -c 20000 | tr -c 'A-Za-z0-9' ' ' | tr 'A-Z' 'a-z')"
	else
		hint="$(git diff --cached -U0 2>/dev/null | grep '^+' | head -c 20000 | tr -c 'A-Za-z0-9' ' ' | tr 'A-Z' 'a-z')"
	fi

	if ! git rev-parse --verify -q HEAD >/dev/null 2>&1; then
		initial="true"
	fi
	branch="$(git symbolic-ref --short -q HEAD 2>/dev/null)"
	issue="$(_shell::git::commit::predict::issue "$branch")"

	# ---------------------------------------------------------------------------
	# Predict. Declared once, before any loop (zsh prints re-declared locals).
	# ---------------------------------------------------------------------------
	local ptype pdesc evidence_dir=""
	local -a predictions=()
	if [ -n "$changes" ]; then
		# The patch and the recent history let the engine say what changed, not just which files.
		evidence_dir="$(mktemp -d 2>/dev/null || mktemp -d -t 'git_predict')"
		if [ -n "$evidence_dir" ]; then
			_shell::git::commit::predict::evidence "$evidence_dir" "$from_tree"
		fi
		while IFS='|' read -r ptype pdesc; do
			if [ -z "$ptype" ]; then
				continue
			fi
			predictions+=("$(_shell::git::commit::predict::format "$ptype" "$pdesc" "$issue" "$use_emoji")")
		done < <(printf '%s\n' "$changes" | shell::git::commit::predict::candidates \
			--branch "$branch" --hint "$hint" --initial "$initial" --count "$count" \
			--patch-file "${evidence_dir:+$evidence_dir/patch}" --history-file "${evidence_dir:+$evidence_dir/history}")
		if [ -n "$evidence_dir" ]; then
			rm -rf "$evidence_dir" 2>/dev/null
		fi
	fi

	if [ "$list_only" = "true" ]; then
		if [ "${#predictions[@]}" -eq 0 ]; then
			return "$RETURN_EMPTY"
		fi
		printf '%s\n' "${predictions[@]}"
		return "$RETURN_SUCCESS"
	fi

	local have_predictions="false"
	if [ "${#predictions[@]}" -gt 0 ]; then
		have_predictions="true"
		if [ "$from_tree" = "true" ]; then
			shell::logger::warn "Nothing is staged — predicting from the working tree (git add the files you want to commit)"
		fi
	else
		shell::logger::warn "No changes found to predict from — enter the message manually"
	fi

	# ---------------------------------------------------------------------------
	# Choose. A small state machine, like sgcf: every step can go back.
	# ---------------------------------------------------------------------------
	local manual_label="Enter manually (sgcf style)"
	local step origin="predict" rc choice value selected selected_type type_line
	local commit_description="" issue_number="$issue" commit_message=""
	local selected_scope="" format_type
	local -a commit_types=()
	while IFS= read -r type_line; do
		commit_types+=("$type_line")
	done < <(_shell::git::commit::types)

	step="predict"
	if [ "$have_predictions" = "false" ]; then
		step="type"
		origin="manual"
	fi

	while true; do
		case "$step" in
		predict)
			selected="$(shell::ask::option::back --prompt "Predicted commit message: " \
				"${predictions[@]}" "$manual_label")"
			rc=$?
			if [ "$rc" -eq "$RETURN_BACK" ]; then
				shell::logger::info "Commit cancelled"
				return "$RETURN_SUCCESS"
			fi
			if [ "$rc" -ne 0 ] || [ -z "$selected" ]; then
				shell::logger::warn "No commit message selected — aborting"
				return "$RETURN_SUCCESS"
			fi
			if [ "$selected" = "$manual_label" ]; then
				step="type"
			else
				commit_message="$selected"
				origin="predict"
				step="confirm"
			fi
			;;

		type)
			selected_type="$(shell::ask::option::back --prompt "Commit type: " "${commit_types[@]}")"
			rc=$?
			if [ "$rc" -eq "$RETURN_BACK" ]; then
				# Back from the first manual step: the predictions, or leave.
				if [ "$have_predictions" = "true" ]; then
					step="predict"
					continue
				fi
				shell::logger::info "Commit cancelled"
				return "$RETURN_SUCCESS"
			fi
			if [ "$rc" -ne 0 ] || [ -z "$selected_type" ]; then
				shell::logger::warn "No commit type selected — aborting"
				return "$RETURN_SUCCESS"
			fi
			origin="manual"

			# A new type starts without a scope. The scope menu is skipped for the
			# types whose header already has one (WIP, dependency, ...).
			selected_scope=""
			if _shell::git::commit::scope::applies "$selected_type"; then
				step="scope"
			else
				step="description"
			fi
			;;

		scope)
			value="$(_shell::git::commit::scope::pick "$selected_type")"
			rc=$?
			case "$rc" in
			0)
				selected_scope="$value"
				step="description"
				;;
			"$RETURN_BACK") step="type" ;;
			*)
				shell::logger::warn "No commit scope selected — aborting"
				return "$RETURN_SUCCESS"
				;;
			esac
			;;

		description)
			value="$(_shell::git::commit::input "Enter a concise and clear commit description" "$commit_description")"
			rc=$?
			case "$rc" in
			0)
				commit_description="$value"
				step="issue"
				;;
			"$RETURN_BACK")
				if _shell::git::commit::scope::applies "$selected_type"; then
					step="scope"
				else
					step="type"
				fi
				;;
			*)
				shell::logger::warn "Input cancelled — aborting"
				return "$RETURN_SUCCESS"
				;;
			esac
			;;

		issue)
			value="$(_shell::git::commit::input "Enter issue number (e.g. #1)" "$issue_number")"
			rc=$?
			case "$rc" in
			0)
				issue_number="$value"
				format_type="$selected_type"
				if [ -n "$selected_scope" ]; then
					format_type="${selected_type}(${selected_scope})"
				fi
				commit_message="$(_shell::git::commit::predict::format "$format_type" "$commit_description" "$issue_number" "$use_emoji")"
				step="confirm"
				;;
			"$RETURN_BACK") step="description" ;;
			*)
				shell::logger::warn "Input cancelled — aborting"
				return "$RETURN_SUCCESS"
				;;
			esac
			;;

		confirm)
			shell::logger::info "Commit message: ${commit_message}"
			choice="$(shell::ask::option::back --prompt "Proceed with this commit? " "Commit" "Edit message" "Abort")"
			rc=$?
			case "$rc" in
			0)
				case "$choice" in
				"Commit") break ;;
				"Edit message")
					value="$(_shell::git::commit::input "Edit the commit message" "$commit_message")"
					rc=$?
					case "$rc" in
					0) commit_message="$value" ;;
					"$RETURN_BACK") ;;
					*)
						shell::logger::warn "Input cancelled — aborting"
						return "$RETURN_SUCCESS"
						;;
					esac
					;;
				*)
					shell::logger::info "Commit aborted"
					return "$RETURN_SUCCESS"
					;;
				esac
				;;
			"$RETURN_BACK")
				if [ "$origin" = "manual" ]; then
					step="issue"
				else
					step="predict"
				fi
				;;
			*)
				shell::logger::info "Commit aborted"
				return "$RETURN_SUCCESS"
				;;
			esac
			;;
		esac
	done

	# ---------------------------------------------------------------------------
	# Commit. argv style: the message is passed to git verbatim, so quotes, `$`
	# and backticks in it cannot be interpreted by the shell.
	# ---------------------------------------------------------------------------
	if [ "$dry_run" = "true" ]; then
		local shown
		shown="$(printf '%s' "$commit_message" | sed 's/[\\"$`]/\\&/g')"
		shell::logger::command_clip "git commit -m \"${shown}\""
		return "$RETURN_SUCCESS"
	fi

	shell::exec::command git commit -m "$commit_message" || return $?
	shell::logger::success "Commit created: ${commit_message}"

	_shell::git::commit::publish "$commit_message"

	return "$RETURN_SUCCESS"
}
