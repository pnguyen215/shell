#!/usr/bin/env bash
# @file lang/git/commit/pick_fzf_backport.sh
# @brief shell::git::commit::pick::fzf::backport

# @description Picks commits with fzf and backports them to a release branch.
#   Three steps, each with a way back: choose the target branch (local or
#   remote-tracking; pass it to skip this step), mark the commits to backport
#   (only those missing from the target are listed), then confirm. The work is
#   done by shell::git::commit::pick::backport: a new branch from the target
#   (or the target itself with `--in-place`), cherry-picked with `-x`.
# @option -s | --source Optional. Only list commits from the history of this revision (e.g. `main`).
# @option --in-place Optional. Apply on the local target branch instead of a new branch.
# @option -b | --branch Optional. Name of the new branch.
# @option -c | --count Optional. Maximum number of commits listed (default 500).
# @option -n | --dry-run Optional. Print the git commands instead of executing them.
# @option -h | --help Show this help message.
# @arg $1 string target: Optional. The release branch; omit to choose it with fzf.
# @exitcode 0 The commits were backported.
# @exitcode 1 Cancelled, nothing to pick, or the backport failed or stopped on a conflict.
# @exitcode 2 Invalid usage.
# @see shell::git::commit::pick::backport
# @example
#   shell::git::commit::pick::fzf::backport
#   shell::git::commit::pick::fzf::backport release/1.2 --source main
#
shell::git::commit::pick::fzf::backport() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Pick commits with fzf and backport them to a release branch"
		shell::logger::usage "shell::git::commit::pick::fzf::backport [-n] [-c <N>] [-s <rev>] [--in-place] [-b <name>] [<target>]"
		shell::logger::item "target" "Release branch; omit to choose it with fzf"
		shell::logger::option "-s, --source <rev>" "Only commits from the history of this revision"
		shell::logger::option "--in-place" "Apply on the local target branch itself"
		shell::logger::option "-b, --branch <name>" "Name of the new branch"
		shell::logger::option "-c, --count <N>" "Maximum commits listed (default 500)"
		shell::logger::option "-n, --dry-run" "Print the git commands instead of executing them"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::commit::pick::fzf::backport"
		shell::logger::example "shell::git::commit::pick::fzf::backport release/1.2 --source main"
		return "$RETURN_SUCCESS"
	fi

	local dry_run="false" count="500" source="" in_place="false" custom="" target="" opt val
	while [ "$#" -gt 0 ]; do
		case "$1" in
		-n | --dry-run)
			dry_run="true"
			shift
			;;
		--in-place)
			in_place="true"
			shift
			;;
		-c | --count | --count=* | -s | --source | --source=* | -b | --branch | --branch=*)
			opt="$1"
			case "$opt" in
			--*=*)
				val="${opt#*=}"
				opt="${opt%%=*}"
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
			case "$opt" in
			-c | --count)
				case "$val" in
				'' | *[!0-9]* | 0*)
					shell::logger::error "--count must be a positive whole number (got '$val')"
					return "$RETURN_INVALID"
					;;
				esac
				count="$val"
				;;
			-s | --source) source="$val" ;;
			-b | --branch) custom="$val" ;;
			esac
			;;
		-?*)
			shell::logger::error "Unknown option: $1"
			return "$RETURN_INVALID"
			;;
		*)
			if [ -n "$target" ]; then
				shell::logger::error "Only one target is accepted (got '$target' and '$1')"
				return "$RETURN_INVALID"
			fi
			target="$1"
			shift
			;;
		esac
	done

	_shell::git::commit::pick::guard stage || return "$RETURN_FAILURE"
	if [ -n "$source" ]; then
		shell::git::commit::pick::validate -q -- "$source" || {
			shell::logger::error "Not a valid source revision: '${source}'"
			return "$RETURN_FAILURE"
		}
	fi
	if [ -n "$target" ]; then
		shell::git::commit::pick::validate -q -- "$target" || {
			shell::logger::error "Not a valid target: '${target}'"
			return "$RETURN_FAILURE"
		}
	fi

	local targets candidates step choice rc hash
	local -a hashes=() backport_args=() log_args=() target_list=()
	targets="$(_shell::git::commit::pick::branches true)"
	while IFS= read -r hash; do
		if [ -n "$hash" ]; then target_list+=("$hash"); fi
	done <<EOF
$targets
EOF

	if [ -n "$target" ]; then
		step="pick"
	else
		if [ -z "$targets" ]; then
			shell::logger::warn "There is no other branch to backport onto"
			return "$RETURN_FAILURE"
		fi
		step="target"
	fi

	while true; do
		case "$step" in
		target)
			choice="$(shell::ask::option::back --prompt "Backport onto: " "${target_list[@]}")"
			rc=$?
			if [ "$rc" -ne 0 ] || [ -z "$choice" ]; then
				shell::logger::info "Cancelled — nothing was applied"
				return "$RETURN_FAILURE"
			fi
			target="$choice"
			step="pick"
			;;
		pick)
			# Only commits the target does not have yet.
			log_args=()
			if [ -n "$source" ]; then log_args+=("$source"); else log_args+=(--all); fi
			log_args+=(--not "$target")
			candidates="$(_shell::git::commit::pick::fzf::candidates "$count" "${log_args[@]}")"
			if [ -z "$candidates" ]; then
				shell::logger::warn "Every commit is already in '${target}'; nothing to backport"
				return "$RETURN_FAILURE"
			fi
			choice="$(_shell::git::commit::pick::fzf::choose "$candidates" "Backport to ${target} (Tab to mark): ")"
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
			step="confirm"
			;;
		confirm)
			shell::logger::info "${#hashes[@]} commit(s) will be backported to '${target}', oldest first:"
			for hash in "${hashes[@]}"; do
				shell::logger::info "  • $(git log -1 --format='%h %s' "$hash")"
			done
			choice="$(shell::ask::option::back --prompt "Proceed? " "Backport" "Abort")"
			rc=$?
			case "$rc" in
			0) ;;
			"$RETURN_BACK")
				step="pick"
				continue
				;;
			*)
				shell::logger::info "Cancelled — nothing was applied"
				return "$RETURN_FAILURE"
				;;
			esac
			if [ "$choice" != "Backport" ]; then
				shell::logger::info "Cancelled — nothing was applied"
				return "$RETURN_FAILURE"
			fi
			backport_args=()
			if [ "$dry_run" = "true" ]; then backport_args+=(-n); fi
			if [ "$in_place" = "true" ]; then backport_args+=(--in-place); fi
			if [ -n "$custom" ]; then backport_args+=(-b "$custom"); fi
			shell::git::commit::pick::backport ${backport_args[@]+"${backport_args[@]}"} "$target" "${hashes[@]}"
			return $?
			;;
		esac
	done
}
