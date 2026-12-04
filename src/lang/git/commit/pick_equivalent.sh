#!/usr/bin/env bash
# @file lang/git/commit/pick_equivalent.sh
# @brief shell::git::commit::pick::equivalent

# @description Checks whether commits already exist on another branch, by patch.
#
#   Uses `git cherry`, which compares the *patch* of a commit with the commits
#   of the target, so a fix that was cherry-picked (a different hash, the same
#   change) is recognised. Use it before a backport to see what is still missing.
#   One line per commit on stdout: `<status><TAB><hash><TAB><subject>`, where the
#   status is `contained` (the commit itself is in the target), `equivalent`
#   (an equal patch is in the target), `missing`, or `unsupported` (merge and
#   root commits have no comparable patch).
# @option -t | --target Optional. The branch or revision to look in (default: HEAD).
# @option -q | --quiet Optional. Print nothing; only the exit status tells.
# @option -h | --help Show this help message.
# @arg $@ string revision: One or more commits to look for.
# @stdout One `status<TAB>hash<TAB>subject` line per commit.
# @exitcode 0 Every commit is already in the target (contained or equivalent).
# @exitcode 1 At least one is missing or unsupported, or a revision is invalid.
# @exitcode 2 Invalid usage.
# @see shell::git::commit::pick::validate
# @example
#   shell::git::commit::pick::equivalent a1b2c3d
#   shell::git::commit::pick::equivalent -t release/1.2 a1b2c3d e4f5a6b
#
shell::git::commit::pick::equivalent() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Check whether commits already exist on another branch (patch-equivalent)"
		shell::logger::usage "shell::git::commit::pick::equivalent [-t <target>] [-q] [-h] <revision>..."
		shell::logger::option "-t, --target <rev>" "Branch or revision to look in (default: HEAD)"
		shell::logger::option "-q, --quiet" "Print nothing; only the exit status tells"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::note "Status: contained | equivalent | missing | unsupported (merge or root commit). Exit 0 only when none is missing."
		shell::logger::example "shell::git::commit::pick::equivalent a1b2c3d"
		shell::logger::example "shell::git::commit::pick::equivalent -t release/1.2 a1b2c3d e4f5a6b"
		return "$RETURN_SUCCESS"
	fi

	local target="HEAD" quiet="false" end_opts="false" opt val resolved target_hash
	local hash parents status_word line missing=0 subject
	local -a revs=()
	while [ "$#" -gt 0 ]; do
		if [ "$end_opts" = "false" ]; then
			case "$1" in
			-q | --quiet)
				quiet="true"
				shift
				continue
				;;
			-t | --target | --target=*)
				opt="$1"
				case "$opt" in
				--target=*)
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
				target="$val"
				continue
				;;
			--)
				end_opts="true"
				shift
				continue
				;;
			-?*)
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
				;;
			esac
		fi
		revs+=("$1")
		shift
	done

	if [ "${#revs[@]}" -eq 0 ]; then
		shell::logger::error "At least one commit is required"
		return "$RETURN_INVALID"
	fi
	if [ -z "$target" ]; then
		shell::logger::error "--target needs a value"
		return "$RETURN_INVALID"
	fi

	target_hash="$(shell::git::commit::pick::validate -- "$target")" || return "$RETURN_FAILURE"
	resolved="$(shell::git::commit::pick::validate -- "${revs[@]}")" || return "$RETURN_FAILURE"

	while IFS= read -r hash; do
		if [ -z "$hash" ]; then continue; fi
		subject="$(git log -1 --format='%s' "$hash" 2>/dev/null)"
		parents="$(git rev-list --parents -n 1 "$hash" 2>/dev/null | wc -w | tr -d ' ')"
		parents=$((parents - 1))

		if git merge-base --is-ancestor "$hash" "$target_hash" 2>/dev/null; then
			status_word="contained"
		elif [ "$parents" -ne 1 ]; then
			status_word="unsupported"
		else
			line="$(git cherry "$target_hash" "$hash" "${hash}^" 2>/dev/null | head -n 1)"
			case "$line" in
			-*) status_word="equivalent" ;;
			*) status_word="missing" ;;
			esac
		fi

		case "$status_word" in
		contained | equivalent) ;;
		*) missing=$((missing + 1)) ;;
		esac
		if [ "$quiet" = "false" ]; then
			printf '%s\t%s\t%s\n' "$status_word" "$hash" "$subject"
		fi
	done <<EOF
$resolved
EOF

	if [ "$missing" -gt 0 ]; then
		return "$RETURN_FAILURE"
	fi
	return "$RETURN_SUCCESS"
}
