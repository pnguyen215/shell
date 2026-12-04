#!/usr/bin/env bash
# @file lang/git/commit/create.sh
# @brief shell::git::commit::create

# @description Joins the parts of a commit message the way Conventional Commits 1.0.0
#   lays them out: the header, then (each one blank line after the previous part) the
#   optional body and the optional footers.
#
#       <header>
#
#       <body: any number of paragraphs>
#
#       <footer>
#       <footer>
# @internal
# @arg $1 string Header, `<type>[(scope)]: <description>`.
# @arg $2 string Optional. Body; paragraphs are separated by a blank line.
# @arg $3 string Optional. Footers, one `Token: value` per line.
# @stdout The whole message.
# @exitcode 0 Always.
# @example
#   _shell::git::commit::compose "fix: x" "Why." "Refs: #1"
#
_shell::git::commit::compose() {
	local out="${1-}"
	if [ -n "${2-}" ]; then
		out="${out}"$'\n\n'"${2}"
	fi
	if [ -n "${3-}" ]; then
		out="${out}"$'\n\n'"${3}"
	fi
	printf '%s\n' "$out"
}

# @description Reads the optional body of a commit message: any number of paragraphs
#   (Conventional Commits 1.0.0, rule 7). Type a paragraph on one or more lines; an
#   empty line ends the paragraph, and an empty line where a paragraph would start
#   finishes the body. Typing nothing at all gives an empty body.
#   Prompts and hints go to stderr, the body to stdout, so the function works in `$(...)`.
# @internal
# @stdout The paragraphs, separated by one blank line (nothing when none was typed).
# @exitcode 0 The body was read (it may be empty).
# @exitcode 9 End of input (Ctrl-D).
# @exitcode 11 The user typed `:back`: nothing was added.
# @example
#   body="$(_shell::git::commit::body::read)"
#
_shell::git::commit::body::read() {
	local line paragraph="" body="" nl=$'\n'

	printf 'Body — type a paragraph; an empty line ends it, an empty line after that finishes (:back cancels)\n' >&2
	while true; do
		printf '  > ' >&2
		if ! read -r line; then
			printf '\n' >&2
			return "$RETURN_CANCELLED"
		fi

		if [ "$line" = ":back" ]; then
			return "$RETURN_BACK"
		fi

		if [ -n "$line" ]; then
			paragraph="${paragraph:+${paragraph}${nl}}${line}"
			continue
		fi

		# An empty line: it ends the paragraph being typed, or finishes the body.
		if [ -z "$paragraph" ]; then
			break
		fi
		body="${body:+${body}${nl}${nl}}${paragraph}"
		paragraph=""
		printf 'Next paragraph — or an empty line to finish\n' >&2
	done

	if [ -n "$body" ]; then
		printf '%s\n' "$body"
	fi
	return "$RETURN_SUCCESS"
}

# @description Checks a footer token and prints it in its canonical form.
#   A token is one word with `-` in place of whitespace (`Acked-by`); the exception is
#   `BREAKING CHANGE`, which must be uppercase (rules 9, 15, 16), so `breaking change`
#   and `breaking-change` are accepted and printed as `BREAKING CHANGE`.
# @internal
# @arg $1 string Token as typed.
# @stdout The canonical token.
# @exitcode 0 The token is valid.
# @exitcode 1 It is not (empty, a space, a colon, a leading or trailing `-`, ...).
# @example
#   _shell::git::commit::footer::token "breaking change"   # → BREAKING CHANGE
#   _shell::git::commit::footer::token "Acked by"          # fails: use Acked-by
#
_shell::git::commit::footer::token() {
	local token="${1-}" upper
	upper="$(printf '%s' "$token" | tr '[:lower:]' '[:upper:]')"
	case "$upper" in
	"BREAKING CHANGE" | "BREAKING-CHANGE")
		printf 'BREAKING CHANGE\n'
		return 0
		;;
	esac
	case "$token" in
	'' | -* | *- | *[!A-Za-z0-9-]*) return 1 ;;
	esac
	printf '%s\n' "$token"
}

# @description Reads one footer of a commit message and prints it as `Token: value`.
#   A table lists the tokens of SHELL_GIT_COMMIT_FOOTERS (BREAKING CHANGE, Refs,
#   Reviewed-by, ...), then "(custom token)" and "← Back". The value is typed on one
#   line. `:back` at the value prompt returns to the table.
#   The list keeps the cursor on the item chosen last when it is shown again (shell::fzf::select --initial).
# @internal
# @stdout The footer, `Token: value`.
# @exitcode 0 A footer was read.
# @exitcode 9 ESC / Ctrl-C / end of input.
# @exitcode 11 "← Back" was picked: no more footers.
# @see _shell::git::commit::footer::token
# @example
#   footer="$(_shell::git::commit::footer::read)"
#
_shell::git::commit::footer::read() {
	local rows picked kind token value rc

	# Rows are `<kind><TAB><display>`; fzf shows the display column only (see
	# _shell::git::commit::scope::pick).
	rows="$(printf '%s\n' "${SHELL_GIT_COMMIT_FOOTERS-}" | awk -F'|' -v back="$SHELL_FZF_BACK_LABEL" '
		function pad(text, width,   out) {
			out = text
			while (length(out) < width) out = out " "
			return out
		}
		function dim(text) { return "\033[2m" text "\033[0m" }
		NF && $1 != "" {
			n++; name[n] = $1; desc[n] = $2
			if (length($1) > w) w = length($1)
		}
		END {
			custom = "(custom token)"
			if (length(custom) > w) w = length(custom)
			for (i = 1; i <= n; i++)
				printf "footer:%s\t%s  %s\n", name[i], pad(name[i], w), dim(desc[i])
			printf "custom\t%s  %s\n", pad(custom, w), dim("type your own token, e.g. Acked-by")
			printf "back\t%s  %s\n", back, dim("no more footers")
		}')"

	local -a initial_args=() # CHANGED: cursor memory across re-shown lists
	while true; do
		picked="$(printf '%s\n' "$rows" | shell::fzf::select \
			${initial_args[@]+"${initial_args[@]}"} \
			--prompt="Footer: " \
			--header="Pick a footer token, then type its value — Back when done" \
			--delimiter=$'\t' \
			--with-nth=2 \
			--height=50%)"
		rc=$?
		if [ "$rc" -ne 0 ] || [ -z "$picked" ]; then
			return "$RETURN_CANCELLED"
		fi

		initial_args=(--initial "$picked") # CHANGED: remember the cursor
		kind="${picked%%$'\t'*}"
		case "$kind" in
		back) return "$RETURN_BACK" ;;
		footer:*) token="${kind#footer:}" ;;
		custom)
			value="$(_shell::git::commit::input "Enter a footer token (e.g. Acked-by, BREAKING CHANGE)")"
			rc=$?
			case "$rc" in
			0) ;;
			"$RETURN_BACK") continue ;;
			*) return "$RETURN_CANCELLED" ;;
			esac
			if ! token="$(_shell::git::commit::footer::token "$value")"; then
				shell::logger::warn "A footer token is one word, with '-' instead of spaces (Acked-by) — or BREAKING CHANGE"
				continue
			fi
			;;
		*) return "$RETURN_CANCELLED" ;;
		esac

		value="$(_shell::git::commit::input "Value for ${token}")"
		rc=$?
		case "$rc" in
		0) ;;
		"$RETURN_BACK") continue ;;
		*) return "$RETURN_CANCELLED" ;;
		esac

		printf '%s: %s\n' "$token" "$value"
		return "$RETURN_SUCCESS"
	done
}

# @description Interactively builds and commits a formatted Git commit message, one
#   step at a time. Every menu has a "← Back" entry (and the text prompts accept
#   `:back`), so a wrong choice is fixed by stepping back instead of aborting.
#   ESC / Ctrl-C still abort the whole command. In default mode it prompts for
#   commit type, description and issue number, then commits, sends a
#   Telegram activity notification and pushes to origin. In --empty mode it
#   presents pre-defined empty commit messages grouped by category and runs
#   git commit --allow-empty.
#
#   The message is a Conventional Commits 1.0.0 header, `<type>[(scope)]: <description> <issue>`:
#   the type is always the prefix, and a menu label that is not a conventional type
#   is mapped onto one (`WIP` → `chore(wip)`, `dependency` → `build(deps)`).
#   An emoji is off by default; when it is on (`--emoji`, or SHELL_GIT_COMMIT_EMOJI=true)
#   the gitmoji goes after the colon, part of the description: `feat: :sparkles: add login`.
#
#   Default mode (Back returns to the previous step; at step 1 it leaves):
#   1. Select commit type (feat, fix, chore, …)            [Back = leave]
#   2. Select the scope of that type from a table: (no scope), feat(docs), feat(git), …,
#      a custom scope, or Back. Skipped for a type whose header already has a scope
#      (WIP → chore(wip), dependency → build(deps)) and when SHELL_GIT_COMMIT_SCOPES
#      is empty                                             [Back = step 1]
#   3. Read commit description (kept when going back)       [:back = step 2, or 1 without step 2]
#   4. Read issue number (kept when going back)             [:back = step 3]
#   5. Build `<type>[(scope)]: [<emoji> ]<description> <issue>`, then Commit / Add body /
#      Add footer / (Clear body, Clear footers when there are some) / Abort  [Back = step 4]
#      - Add body: any number of paragraphs (an empty line ends one, a second empty line
#        finishes; `:back` cancels). Optional.
#      - Add footer: pick a token from a table (BREAKING CHANGE, Refs, Reviewed-by, ...) or
#        type your own, then its value; repeat for more, Back when done. Optional.
#        Tokens follow Conventional Commits: one word with `-` instead of spaces, or BREAKING CHANGE.
#   6. git commit -m "<message>" [-m "<body>"] [-m "<footers>"] (passed to git verbatim)
#   7. Send Telegram notification via shell::git::telegram::history::send (the header only)
#   8. git push origin <current_branch>
#
#   Empty mode (--empty):
#   1. Select category, then a message (shell::git::commit::message::base --back)
#      [Back in the message list = categories; Back in the categories = leave]
#   2. Choose Create empty commit / Abort                    [Back = step 1]
#   3. git commit --allow-empty -m "<message>"
# @option -n | --dry-run Optional. Print the git commit command via shell::logger::command_clip instead of executing it.
# @option -h | --help Show this help message.
# @option -e | --empty Optional. Switch to empty-commit mode — select a pre-defined message and run git commit --allow-empty.
# @option --emoji Optional. Put a gitmoji after the colon (`feat: :sparkles: add x`), whatever SHELL_GIT_COMMIT_EMOJI says.
# @option --no-emoji Optional. Leave the emoji out, whatever SHELL_GIT_COMMIT_EMOJI says (the default).
# @exitcode 0 Success, or the user backed out / cancelled.
# @exitcode 1 The operation failed.
# @exitcode 11 The user picked the "← Back" entry (SHELL_FZF_BACK_LABEL); nothing was changed.
# @exitcode 2 Invalid option.
# @see shell::ask::option::back
# @see shell::git::commit::message::base
# @see _shell::git::commit::emoji::enabled
# @see _shell::git::commit::scope::pick
# @see _shell::git::commit::body::read
# @see _shell::git::commit::footer::read
# @example
#   shell::git::commit::create
#   shell::git::commit::create --empty
#   shell::git::commit::create -n
#   shell::git::commit::create --emoji
#   SHELL_GIT_COMMIT_EMOJI=true shell::git::commit::create
#
shell::git::commit::create() {
	local nl=$'\n'
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Interactively build and commit a formatted Git commit message (with Back navigation)"
		shell::logger::usage "shell::git::commit::create [-n] [-e] [--emoji | --no-emoji] [-h]"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::option "-n, --dry-run" "Print the git commit command instead of executing it"
		shell::logger::option "-e, --empty" "Use a pre-defined empty commit message (--allow-empty)"
		shell::logger::option "--emoji" "Put a gitmoji after the colon (feat: :sparkles: add x)"
		shell::logger::option "--no-emoji" "Leave the emoji out (the default)"
		shell::logger::note "The message is predicted from the diff itself: the functions added or changed, headings added to docs, dependencies bumped, the kind of fix, the scope, and what your recent commits already say."
		shell::logger::note "Emoji are off unless SHELL_GIT_COMMIT_EMOJI=true or --emoji is given. The type always stays the prefix (Conventional Commits)."
		shell::logger::note "Pick '$SHELL_FZF_BACK_LABEL' in a menu, or type :back at a text prompt, to return to the previous step."
		shell::logger::note "After the type, pick a scope from a table (feat(docs), feat(git), ...) or (no scope). The list is SHELL_GIT_COMMIT_SCOPES; set it empty to skip the step."
		shell::logger::note "At the confirmation, 'Add body' adds paragraphs and 'Add footer' adds Token: value lines (BREAKING CHANGE, Refs, ...; SHELL_GIT_COMMIT_FOOTERS). Both are optional."
		shell::logger::example "shell::git::commit::create"
		shell::logger::example "shell::git::commit::create --empty"
		shell::logger::example "shell::git::commit::create -n"
		shell::logger::example "shell::git::commit::create --emoji"
		return "$RETURN_SUCCESS"
	fi

	# use_emoji: empty follows SHELL_GIT_COMMIT_EMOJI; --emoji / --no-emoji force it.
	local dry_run="false" empty_mode="false" use_emoji=""
	while [ "$#" -gt 0 ]; do
		case "$1" in
		-n | --dry-run)
			dry_run="true"
			shift
			;;
		-e | --empty)
			empty_mode="true"
			shift
			;;
		--emoji)
			use_emoji="true"
			shift
			;;
		--no-emoji)
			use_emoji="false"
			shift
			;;
		-h | --help)
			shell::git::commit::create --help
			return $?
			;;
		*)
			shell::logger::error "Unknown option: $1"
			return "$RETURN_INVALID"
			;;
		esac
	done

	if ! git rev-parse --git-dir >/dev/null 2>&1; then
		shell::logger::error "Not inside a Git repository"
		return "$RETURN_FAILURE"
	fi

	# Declared once, before any loop: re-declaring a local inside a loop prints
	# its value in zsh.
	local rc choice value step
	local selected_message selected_type commit_message type_line shown
	local selected_scope="" format_type
	local commit_description="" issue_number=""
	local commit_body="" commit_footers="" full_message
	local -a commit_types=() base_args=(--back) confirm_options=() commit_args=()
	local cmd_commit_empty empty_branch

	# ===========================================================================
	# Empty commit mode — delegate the pick to shell::git::commit::message::base.
	# ===========================================================================
	if [ "$empty_mode" = "true" ]; then
		# The catalog carries an emoji per template: show it only when emoji are on.
		if ! _shell::git::commit::emoji::enabled "$use_emoji"; then
			base_args+=(--plain)
		fi

		while true; do
			selected_message="$(shell::git::commit::message::base "${base_args[@]}")"
			rc=$?

			# A real failure (e.g. the templates are missing): pass it on.
			if [ "$rc" -ne 0 ] && [ "$rc" -ne "$RETURN_BACK" ]; then
				return "$rc"
			fi

			# Back from the first screen, or ESC: nothing to commit.
			if [ "$rc" -eq "$RETURN_BACK" ] || [ -z "$selected_message" ]; then
				return "$RETURN_SUCCESS"
			fi

			shell::logger::info "Selected commit message: ${selected_message}"

			choice="$(shell::ask::option::back --prompt "Create this empty commit? " "Create empty commit" "Abort")"
			rc=$?
			case "$rc" in
			0) ;;
			"$RETURN_BACK") continue ;;
			*)
				shell::logger::info "Commit aborted"
				return "$RETURN_SUCCESS"
				;;
			esac

			if [ "$choice" != "Create empty commit" ]; then
				shell::logger::info "Commit aborted"
				return "$RETURN_SUCCESS"
			fi
			break
		done

		cmd_commit_empty="git commit --allow-empty -m \"${selected_message}\""
		if [ "$dry_run" = "true" ]; then
			shell::logger::command_clip "$cmd_commit_empty"
			return "$RETURN_SUCCESS"
		fi

		shell::logger::assert "$cmd_commit_empty" \
			"Empty commit created successfully" "Empty commit aborted" || return $?

		# Push the commit via interactive push command picker.
		empty_branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)
		shell::git::branch::push "${empty_branch}"

		return "$RETURN_SUCCESS"
	fi

	# ===========================================================================
	# Default mode — formatted commit: <type>[(scope)]: [emoji ]description issue.
	# A small state machine: each step can send the user back to the previous one.
	# ===========================================================================
	while IFS= read -r type_line; do
		commit_types+=("$type_line")
	done < <(_shell::git::commit::types)

	step="type"
	while true; do
		case "$step" in
		type)
			selected_type="$(shell::ask::option::back --prompt "Commit type: " "${commit_types[@]}")"
			rc=$?

			# Back from the first step leaves the command.
			if [ "$rc" -eq "$RETURN_BACK" ]; then
				shell::logger::info "Commit cancelled"
				return "$RETURN_SUCCESS"
			fi
			if [ "$rc" -ne 0 ] || [ -z "$selected_type" ]; then
				shell::logger::warn "No commit type selected — aborting"
				return "$RETURN_SUCCESS"
			fi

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
			format_type="$selected_type"
			if [ -n "$selected_scope" ]; then
				format_type="${selected_type}(${selected_scope})"
			fi
			commit_message="$(_shell::git::commit::predict::format "$format_type" "$commit_description" "$issue_number" "$use_emoji")"
			full_message="$(_shell::git::commit::compose "$commit_message" "$commit_body" "$commit_footers")"
			shell::logger::info "Commit message: ${full_message}"

			# The body and the footers are optional: Commit stays the first entry, so
			# Enter commits as before.
			confirm_options=("Commit" "Add body" "Add footer")
			if [ -n "$commit_body" ]; then
				confirm_options+=("Clear body")
			fi
			if [ -n "$commit_footers" ]; then
				confirm_options+=("Clear footers")
			fi
			confirm_options+=("Abort")

			choice="$(shell::ask::option::back --prompt "Proceed with this commit? " "${confirm_options[@]}")"
			rc=$?
			case "$rc" in
			0)
				case "$choice" in
				"Commit") break ;;
				"Add body")
					value="$(_shell::git::commit::body::read)"
					rc=$?
					case "$rc" in
					0)
						if [ -n "$value" ]; then
							commit_body="${commit_body:+${commit_body}${nl}${nl}}${value}"
						fi
						;;
					"$RETURN_BACK") ;;
					*)
						shell::logger::warn "Input cancelled — aborting"
						return "$RETURN_SUCCESS"
						;;
					esac
					;;
				"Add footer")
					# One footer per round; Back in the table ends the loop.
					while true; do
						value="$(_shell::git::commit::footer::read)"
						rc=$?
						case "$rc" in
						0)
							commit_footers="${commit_footers:+${commit_footers}${nl}}${value}"
							shell::logger::info "Footer added: ${value}"
							;;
						"$RETURN_BACK") break ;;
						*)
							shell::logger::warn "Input cancelled — aborting"
							return "$RETURN_SUCCESS"
							;;
						esac
					done
					;;
				"Clear body") commit_body="" ;;
				"Clear footers") commit_footers="" ;;
				*)
					shell::logger::info "Commit aborted"
					return "$RETURN_SUCCESS"
					;;
				esac
				;;
			"$RETURN_BACK") step="issue" ;;
			*)
				shell::logger::info "Commit aborted"
				return "$RETURN_SUCCESS"
				;;
			esac
			;;
		esac
	done

	# Commit. argv style: the message is passed to git verbatim, so quotes, `$`
	# and backticks in it cannot be interpreted by the shell. The body and the footers
	# are separate -m arguments: git puts a blank line between them, which is what
	# Conventional Commits wants (header, blank line, body, blank line, footers).
	commit_args=(-m "$commit_message")
	if [ -n "$commit_body" ]; then
		commit_args+=(-m "$commit_body")
	fi
	if [ -n "$commit_footers" ]; then
		commit_args+=(-m "$commit_footers")
	fi

	if [ "$dry_run" = "true" ]; then
		shown="$(printf '%s' "$commit_message" | sed 's/[\\"$`]/\\&/g')"
		shown="git commit -m \"${shown}\""
		if [ -n "$commit_body" ]; then
			shown="${shown} -m \"$(printf '%s' "$commit_body" | sed 's/[\\"$`]/\\&/g')\""
		fi
		if [ -n "$commit_footers" ]; then
			shown="${shown} -m \"$(printf '%s' "$commit_footers" | sed 's/[\\"$`]/\\&/g')\""
		fi
		shell::logger::command_clip "$shown"
		return "$RETURN_SUCCESS"
	fi

	shell::exec::command git commit "${commit_args[@]}" || return $?
	shell::logger::success "Commit created: ${commit_message}"

	# Telegram notification, then push the current branch.
	_shell::git::commit::publish "$commit_message"

	return "$RETURN_SUCCESS"
}
