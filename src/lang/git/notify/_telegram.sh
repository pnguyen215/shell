#!/usr/bin/env bash
# @file lang/git/notify/_telegram.sh
# @brief Private helpers of the notify group: telegram.

# @description Build and send a structured Telegram notification for a git event.
#   The message is written with `shell::markdown::*` (format `telegram`) and sent as
#   MarkdownV2, so every value is escaped correctly. Layout:
#
#       *Branch renamed*                      title (bold)
#
#       *Old:* `feat/a`                       event fields, one per line
#       *New:* `feat/b`
#
#       *Repository:* [name](web url)         context: repository, user, time
#       *User:* Jane Doe
#       *Time:* 2026-01-31 10:00:00
#
#   Identifiers (labels in SHELL_GIT_NOTIFY_CODE_LABELS: branch, hash, tag ...) are shown as
#   inline code. The repository links to its web page when the remote is web-hostable
#   (credentials in the remote URL are never sent); otherwise only its name is shown.
#   Values longer than SHELL_GIT_NOTIFY_VALUE_MAX characters are cut. A field with an empty
#   value is left out. The message is built in a subshell, so a document the caller is
#   building with shell::markdown::* is not touched.
# @internal
# @arg $1 string Event title (for example `Branch renamed`).
# @arg $@ string Event fields as `<label> <value>` pairs.
# @exitcode 0 The notification was sent.
# @exitcode 1 The message could not be built or sent.
# @exitcode 2 A missing title, or a label without a value argument.
# @example
#   _shell::git::telegram::notify "Branch renamed" Old "feat/a" New "feat/b"
#
_shell::git::telegram::notify() {
	local title="${1-}"
	if [ -z "$title" ]; then
		shell::logger::error "A notification title is required"
		return "$RETURN_INVALID"
	fi
	shift
	if [ $(($# % 2)) -ne 0 ]; then
		shell::logger::error "Notification fields must be <label> <value> pairs"
		return "$RETURN_INVALID"
	fi

	local repo_path repo_name remote_url web_url git_user stamp
	repo_path=$(git rev-parse --show-toplevel 2>/dev/null)
	repo_name=$(basename "${repo_path:-.}")
	remote_url=$(git config --get remote.origin.url 2>/dev/null)
	web_url=$(_shell::git::open::web_base "$remote_url" 2>/dev/null)
	git_user=$(git config user.name 2>/dev/null)
	stamp=$(date "+%Y-%m-%d %H:%M:%S")

	local message
	message="$(
		labels=()
		cells=()
		max="$SHELL_GIT_NOTIFY_VALUE_MAX"
		while [ "$#" -ge 2 ]; do
			label="$1"
			value="$2"
			shift 2
			[ -n "$value" ] || continue
			if [ "${#value}" -gt "$max" ]; then
				value="${value:0:$((max - 3))}..."
			fi
			case " $SHELL_GIT_NOTIFY_CODE_LABELS " in
			*" $label "*) value="$(shell::markdown::code "$value")" ;;
			esac
			labels+=("$label")
			cells+=("$value")
		done

		shell::markdown::init -f telegram || return 1
		shell::markdown::heading 2 "$title"
		if [ "${#labels[@]}" -gt 0 ]; then
			shell::markdown::table_header "${labels[@]}"
			shell::markdown::table_row "${cells[@]}"
			shell::markdown::table
		fi
		repo_cell="$repo_name"
		if [ -n "$web_url" ]; then
			repo_cell="$(shell::markdown::link "$repo_name" "$web_url")"
		fi
		shell::markdown::table_header Repository User Time
		shell::markdown::table_row "$repo_cell" "$git_user" "$stamp"
		shell::markdown::table
		shell::markdown::render
	)" || message=""

	if [ -z "$message" ]; then
		shell::logger::error "Could not build the Telegram notification"
		return "$RETURN_FAILURE"
	fi
	shell::git::telegram::history::send -m markdownv2 "$message"
}
