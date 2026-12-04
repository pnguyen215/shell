#!/usr/bin/env bash
# @file lang/git/commit/message_base.sh
# @brief shell::git::commit::message::base

# @description Pick a pre-defined commit message from a categorized menu and print it.
#   A two-level fzf menu (category, then message) over the catalog of
#   _shell::git::commit::message::catalog. Meant for scripted or empty commits
#   (`git commit --allow-empty`); shell::git::commit::create --empty uses it.
#
#   Every message follows Conventional Commits 1.0.0, `<type>[(scope)][!]: <description>`,
#   so the type is always the prefix and tools such as commitlint, semantic-release
#   or release-please can parse it. By default a gitmoji shortcode is placed
#   **after** the colon (`feat: :sparkles: add ...`), which keeps the message
#   valid; `--plain` leaves it out (`feat: add ...`).
#
#   With `--back` both menus get a "← Back" entry: in the message menu it returns
#   to the category menu; in the category menu it leaves with `RETURN_BACK`, so
#   a caller can step back one screen (ESC still aborts).
# @option -h | --help Show this help message.
# @option -p | --plain Omit the emoji: print `type(scope)!: description` only.
# @option -b | --back Add a "← Back" entry to both menus.
# @stdout The selected commit message (nothing when the menu is cancelled or left with Back).
# @exitcode 0 A message was printed, or the menu was cancelled (ESC).
# @exitcode 1 The template file is missing.
# @exitcode 2 Unknown option.
# @exitcode 11 --back: "Back" was picked in the category menu.
# @see shell::git::commit::create
# @see shell::ask::option::back
# @example
#   shell::git::commit::message::base
#   shell::git::commit::message::base --plain
#   shell::git::commit::message::base --back
#   git commit --allow-empty -m "$(shell::git::commit::message::base)"
#
shell::git::commit::message::base() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Select a Conventional Commits message from a categorized menu"
		shell::logger::usage "shell::git::commit::message::base [-p] [-b]"
		shell::logger::option "-p, --plain" "Omit the emoji (type(scope)!: description)"
		shell::logger::option "-b, --back" "Add a back entry to both menus"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::commit::message::base"
		shell::logger::example "shell::git::commit::message::base --plain"
		shell::logger::example "shell::git::commit::message::base --back"
		shell::logger::example "git commit --allow-empty -m \"\$(shell::git::commit::message::base)\""
		return "$RETURN_SUCCESS"
	fi

	local plain="false" back="false"
	while [ "$#" -gt 0 ]; do
		case "$1" in
		-p | --plain)
			plain="true"
			shift
			;;
		-b | --back)
			back="true"
			shift
			;;
		*)
			shell::logger::error "Unknown option: $1"
			return "$RETURN_INVALID"
			;;
		esac
	done

	# Fail early (the scan has already said why) instead of showing an empty menu.
	local catalog
	if ! catalog="$(_shell::git::commit::message::catalog)"; then
		return "$RETURN_FAILURE"
	fi

	# Categories, in the order they first appear in the catalog.
	local -a categories=()
	local line
	while IFS= read -r line; do
		categories+=("$line")
	done < <(printf '%s\n' "$catalog" | awk -F'|' '!seen[$1]++ { print $1 }')

	# The picker is the plain menu, or the one with a "← Back" entry.
	local -a pick=(shell::ask::option)
	if [ "$back" = "true" ]; then
		pick=(shell::ask::option::back)
	fi

	# Declared once, before the loop (re-declaring a local in a loop prints in zsh).
	local selected_category selected_message rc
	local category emoji header description
	local -a messages=()

	while true; do
		# Step 1 — category.
		selected_category="$("${pick[@]}" "${categories[@]}")"
		rc=$?
		if [ "$rc" -eq "$RETURN_BACK" ]; then
			return "$RETURN_BACK"
		fi
		if [ "$rc" -ne 0 ] || [ -z "$selected_category" ]; then
			shell::logger::warn "No category selected — aborting"
			return "$RETURN_SUCCESS"
		fi

		# Step 2 — render the messages of that category.
		messages=()
		while IFS='|' read -r category emoji header description; do
			if [ "$category" != "$selected_category" ]; then
				continue
			fi
			if [ "$plain" = "true" ] || [ -z "$emoji" ]; then
				messages+=("${header}: ${description}")
			else
				messages+=("${header}: ${emoji} ${description}")
			fi
		done < <(printf '%s\n' "$catalog")

		# Step 3 — pick one. Back returns to the category menu.
		selected_message="$("${pick[@]}" "${messages[@]}")"
		rc=$?
		if [ "$rc" -eq "$RETURN_BACK" ]; then
			continue
		fi
		if [ "$rc" -ne 0 ] || [ -z "$selected_message" ]; then
			shell::logger::warn "No message selected — aborting"
			return "$RETURN_SUCCESS"
		fi

		printf '%s\n' "$selected_message"
		return "$RETURN_SUCCESS"
	done
}
