#!/usr/bin/env bash
# @file lang/git/commit/_scope.sh
# @brief Private helpers of the commit group: scope.

# @description Tells whether the scope menu applies to a commit type. It does not when
#   SHELL_GIT_COMMIT_SCOPES is empty, or when the header the type is committed with
#   already carries a scope (`WIP` → `chore(wip)`, `dependency` → `build(deps)`):
#   _shell::git::commit::predict::format keeps that scope, so asking for another
#   one would have no effect.
# @internal
# @arg $1 string Commit type label (feat, "initial source", ...).
# @exitcode 0 The scope menu applies.
# @exitcode 1 It does not.
# @example
#   _shell::git::commit::scope::applies "feat"          # yes
#   _shell::git::commit::scope::applies "dependency"    # no: it is build(deps)
#
_shell::git::commit::scope::applies() {
	local header
	if ! printf '%s' "${SHELL_GIT_COMMIT_SCOPES-}" | grep -q '[^[:space:]]'; then
		return 1
	fi
	header="$(_shell::git::commit::type::resolve "${1-}")"
	case "$header" in
	*\(*) return 1 ;;
	esac
	return 0
}

# @description Second menu of shell::git::commit::create: once the type is chosen it
#   lists that type with every scope of SHELL_GIT_COMMIT_SCOPES as a table, one row
#   per line, so it stays readable however long the list gets (type to filter):
#
#       feat              (no scope) plain "feat: ..."
#       feat(docs)        Documentation, README and guides
#       feat(git)         Git helpers and hooks
#       ...
#       feat(<custom>)    type your own scope
#       ← Back  return to the commit type list
#
#   "(no scope)" comes first (Enter keeps the old behaviour), "← Back" last. For a
#   type that is mapped onto another header (`improvement` → `perf`) the rows show
#   the header that will be committed.
#   The list keeps the cursor on the item chosen last when it is shown again (shell::fzf::select --initial).
# @internal
# @arg $1 string Commit type label chosen in the first menu.
# @stdout The chosen scope, or nothing for "(no scope)".
# @exitcode 0 A scope (or no scope) was chosen.
# @exitcode 9 ESC / Ctrl-C / end of input.
# @exitcode 11 "← Back" was picked.
# @see _shell::git::commit::scope::applies
# @example
#   scope="$(_shell::git::commit::scope::pick "feat")"
#
_shell::git::commit::scope::pick() {
	local label="${1-}" header rows picked kind value rc
	header="$(_shell::git::commit::type::resolve "$label")"

	# Rows are `<kind><TAB><display>`; fzf shows the display column only. What
	# comes back is the kind (`none`, `scope:<name>`, `custom`, `back`), so a scope
	# that is called like the back label cannot be mistaken for it.
	rows="$(printf '%s\n' "${SHELL_GIT_COMMIT_SCOPES-}" | awk -F'|' \
		-v hdr="$header" -v back="$SHELL_FZF_BACK_LABEL" '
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
			# ASCII only in the padded column: awk may count bytes, not characters.
			custom = hdr "(<custom>)"
			width = length(hdr) + w + 2
			if (length(custom) > width) width = length(custom)
			printf "none\t%s  %s\n", pad(hdr, width), dim("(no scope) plain \"" hdr ": ...\"")
			for (i = 1; i <= n; i++)
				printf "scope:%s\t%s  %s\n", name[i], pad(hdr "(" name[i] ")", width), dim(desc[i])
			printf "custom\t%s  %s\n", pad(custom, width), dim("type your own scope")
			printf "back\t%s  %s\n", back, dim("return to the commit type list")
		}')"

	local -a initial_args=() # CHANGED: cursor memory across re-shown lists
	while true; do
		picked="$(printf '%s\n' "$rows" | shell::fzf::select \
			${initial_args[@]+"${initial_args[@]}"} \
			--prompt="Scope for ${label}: " \
			--header="${header}(<scope>): … — pick (no scope) for a plain '${header}:'" \
			--delimiter=$'\t' \
			--with-nth=2 \
			--height=60%)"
		rc=$?
		if [ "$rc" -ne 0 ] || [ -z "$picked" ]; then
			return "$RETURN_CANCELLED"
		fi

		initial_args=(--initial "$picked") # CHANGED: remember the cursor
		kind="${picked%%$'\t'*}"
		case "$kind" in
		none) return "$RETURN_SUCCESS" ;;
		back) return "$RETURN_BACK" ;;
		scope:*)
			printf '%s\n' "${kind#scope:}"
			return "$RETURN_SUCCESS"
			;;
		custom)
			value="$(_shell::git::commit::input "Enter a scope for ${header} (e.g. api, ui)")"
			rc=$?
			case "$rc" in
			0) ;;
			"$RETURN_BACK") continue ;;
			*) return "$RETURN_CANCELLED" ;;
			esac
			# A scope is one word: no spaces, no parentheses, no colon.
			case "$value" in
			*[!a-zA-Z0-9._/-]*)
				shell::logger::warn "A scope may only contain letters, digits, '.', '_', '-' and '/' — please try again"
				continue
				;;
			esac
			printf '%s\n' "$value"
			return "$RETURN_SUCCESS"
			;;
		*) return "$RETURN_CANCELLED" ;;
		esac
	done
}
