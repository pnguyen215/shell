#!/usr/bin/env bash
# @file lang/git/isolate/_helpers.sh
# @brief Private helpers of the isolate group: helpers.

# @internal
# @description Succeeds when a repository path is safe to pass to git: relative, no `..`, no leading
#   dash, no control characters.
# @arg $1 string Path (relative to the repository root).
# @exitcode 0 The path is acceptable.
# @exitcode 1 The path is empty, absolute, escapes the repository, starts with `-`, or has a control character.
# @example
#   _shell::git::isolate::valid_path "src/lib/a.sh"
#
_shell::git::isolate::valid_path() {
	case "${1-}" in
	'' | /* | -* | .. | ../* | */.. | */../*) return "$RETURN_FAILURE" ;;
	esac
	case "$1" in
	*$'\n'* | *$'\t'* | *$'\r'*) return "$RETURN_FAILURE" ;;
	esac
	return "$RETURN_SUCCESS"
}

# @internal
# @description Resolves a ref or commit-ish to a full commit id.
# @arg $1 string Ref, branch, tag or commit-ish.
# @stdout The 40 (or 64) hex commit id.
# @exitcode 0 Resolved.
# @exitcode 1 Empty, option-like or unknown.
# @example
#   sha="$(_shell::git::isolate::resolve origin/main)"
#
_shell::git::isolate::resolve() {
	case "${1-}" in
	'' | -*) return "$RETURN_FAILURE" ;;
	esac
	git rev-parse --verify --quiet "${1}^{commit}" 2>/dev/null
}

# @internal
# @description Turns free text into a branch/directory-safe slug (lowercase, `[a-z0-9._-]`, at most 32 characters).
# @arg $1 string Text.
# @stdout The slug (`x` when nothing is left).
# @exitcode 0 Always.
# @example
#   _shell::git::isolate::slug "Fix: the Login bug!"   # fix-the-login-bug
#
_shell::git::isolate::slug() {
	local out
	out="$(printf '%s' "${1-}" | tr '[:upper:]' '[:lower:]' | sed -e 's/[^a-z0-9._-]/-/g' -e 's/--*/-/g' -e 's/^[-.]*//' -e 's/[-.]*$//' | cut -c1-32 | sed -e 's/[-.]*$//')"
	printf '%s\n' "${out:-x}"
}

# @internal
# @description Prints a local branch name that does not exist yet (`name`, `name-2`, `name-3`, ...).
# @arg $1 string Wanted branch name.
# @stdout The free branch name.
# @exitcode 0 Found.
# @exitcode 1 No valid free name within 99 attempts.
# @example
#   _shell::git::isolate::unique_branch "isolate/file/main-readme"
#
_shell::git::isolate::unique_branch() {
	local base="${1-}" candidate n=1
	candidate="$base"
	while [ "$n" -le 99 ]; do
		if git check-ref-format --branch "$candidate" >/dev/null 2>&1 &&
			! git show-ref --verify --quiet "refs/heads/$candidate"; then
			printf '%s\n' "$candidate"
			return "$RETURN_SUCCESS"
		fi
		n=$((n + 1))
		candidate="${base}-${n}"
	done
	return "$RETURN_FAILURE"
}

# @internal
# @description Prints a snapshot hash of the state the user cares about, read-only (optional locks off):
#   HEAD, the checked-out branch, every ref, the index (`ls-files -s`), the status, the CONTENT hash of
#   every modified and untracked file, both diffs, the stash list and the linked worktrees.
#   The branch and worktree a session creates are excluded, so only what must NOT change is compared.
# @arg $1 string Optional. Repository root (default: the current one).
# @arg $2 string Optional. Branch to leave out (the session's own).
# @arg $3 string Optional. Worktree directory to leave out (the session's own).
# @stdout A checksum line.
# @exitcode 0 Always.
# @example
#   before="$(_shell::git::isolate::fingerprint "$top" "$branch" "$dir")"
#
_shell::git::isolate::fingerprint() {
	local top="${1-}" skip_branch="${2-}" skip_dir="${3-}"
	[ -n "$top" ] || top="$(git rev-parse --show-toplevel 2>/dev/null)"
	{
		git -C "$top" rev-parse HEAD 2>&1
		git -C "$top" symbolic-ref -q HEAD 2>&1
		git -C "$top" for-each-ref --format='%(refname) %(objectname)' 2>&1 | grep -v -x -F "refs/heads/${skip_branch:-@none@} $(git -C "$top" rev-parse --verify --quiet "refs/heads/${skip_branch:-@none@}" 2>/dev/null)"
		git -C "$top" ls-files -s 2>&1
		GIT_OPTIONAL_LOCKS=0 git -C "$top" status --porcelain=v1 --untracked-files=all 2>&1
		git -C "$top" -c core.quotepath=off ls-files -m -o --exclude-standard 2>/dev/null | git -C "$top" hash-object --stdin-paths 2>&1
		git -C "$top" diff --cached --raw --no-abbrev 2>&1
		git -C "$top" diff --raw --no-abbrev 2>&1
		git -C "$top" stash list 2>&1
		git -C "$top" worktree list --porcelain 2>&1 | awk -v RS= -v ORS="\n\n" -v skip="${skip_dir:-@none@}" 'index($0, "worktree " skip "\n") != 1 && $0 != "worktree " skip'
	} | cksum
}

# @internal
# @description Common pre-flight: inside a non-bare repository that has a commit and supports worktrees.
# @exitcode 0 Ready.
# @exitcode 1 Not a repository, bare, or no commit.
# @exitcode 4 `git worktree` is not available.
# @example
#   _shell::git::isolate::guard || return $?
#
_shell::git::isolate::guard() {
	if ! git rev-parse --git-dir >/dev/null 2>&1; then
		shell::logger::error "Not inside a Git repository"
		return "$RETURN_FAILURE"
	fi
	if [ "$(git rev-parse --is-bare-repository 2>/dev/null)" = "true" ]; then
		shell::logger::error "A bare repository has no working tree to isolate from"
		return "$RETURN_FAILURE"
	fi
	if ! git worktree list >/dev/null 2>&1; then
		shell::logger::error "This Git has no 'git worktree' (Git 2.5 or newer is required)"
		return "$RETURN_NOT_SUPPORTED"
	fi
	if ! git rev-parse --verify --quiet 'HEAD^{commit}' >/dev/null 2>&1; then
		shell::logger::error "The repository has no commit yet"
		return "$RETURN_FAILURE"
	fi
	return "$RETURN_SUCCESS"
}

# @internal
# @description Prints a command via shell::logger::command_clip with every word shell-quoted (dry-run helper).
# @arg $@ string The command words.
# @exitcode 0 Always.
# @example
#   _shell::git::isolate::show git worktree add -b b /tmp/d HEAD
#
_shell::git::isolate::show() {
	shell::logger::command_clip "$(printf '%q ' "$@")"
}

# @internal
# @description Removes what a failed call created: its worktree and its branch. Both names were
#   verified free before the call, so nothing pre-existing is ever touched.
# @arg $1 string Branch created by the call.
# @arg $2 string Worktree directory created by the call.
# @exitcode 0 Always.
# @example
#   _shell::git::isolate::rollback "$branch" "$dir"
#
_shell::git::isolate::rollback() {
	local branch="${1-}" dir="${2-}"
	if [ -n "$dir" ] && { [ -e "$dir" ] || [ -L "$dir" ]; }; then
		git worktree remove --force "$dir" >/dev/null 2>&1 || rm -rf -- "$dir"
	fi
	git worktree prune >/dev/null 2>&1
	if [ -n "$branch" ] && git show-ref --verify --quiet "refs/heads/$branch"; then
		git branch -D "$branch" >/dev/null 2>&1
	fi
	return "$RETURN_SUCCESS"
}

# @internal
# @description Chooses the new branch and worktree directory, then creates them (or prints the
#   command in dry-run). On success sets `_SHELL_GIT_ISOLATE_WT_BRANCH` and `_SHELL_GIT_ISOLATE_WT_DIR`.
#   On failure it rolls back what it created.
# @arg $1 string Kind: commit | file | lines.
# @arg $2 string Label used in the generated branch name.
# @arg $3 string Explicit branch name (may be empty).
# @arg $4 string Explicit directory (may be empty).
# @arg $5 string `true` for dry-run.
# @arg $6 string Start point (commit id).
# @exitcode 0 Created (or planned).
# @exitcode 1 The worktree could not be created.
# @exitcode 2 Invalid branch name or directory.
# @exitcode 7 The branch or directory already exists.
# @example
#   _shell::git::isolate::open file main-readme "" "" false "$base"
#
_shell::git::isolate::open() {
	local kind="${1-}" label="${2-}" branch_opt="${3-}" dir_opt="${4-}" dry_run="${5-false}" start="${6-}"
	local branch dir top out
	_SHELL_GIT_ISOLATE_WT_BRANCH=""
	_SHELL_GIT_ISOLATE_WT_DIR=""

	if [ -n "$branch_opt" ]; then
		if ! git check-ref-format --branch "$branch_opt" >/dev/null 2>&1; then
			shell::logger::error "'$branch_opt' is not a valid branch name"
			return "$RETURN_INVALID"
		fi
		if git show-ref --verify --quiet "refs/heads/$branch_opt"; then
			shell::logger::error "Branch '$branch_opt' already exists; it was left untouched. Choose another name or omit --branch."
			return "$RETURN_EXISTS"
		fi
		branch="$branch_opt"
	else
		branch="$(_shell::git::isolate::unique_branch "isolate/$kind/$label")" || {
			shell::logger::error "Could not find a free branch name for 'isolate/$kind/$label'"
			return "$RETURN_FAILURE"
		}
	fi

	top="$(git rev-parse --show-toplevel 2>/dev/null)"
	if [ -n "$dir_opt" ]; then
		case "$dir_opt" in
		/*) dir="$dir_opt" ;;
		*) dir="$PWD/$dir_opt" ;;
		esac
	else
		dir="$SHELL_GIT_ISOLATE_DIR/$(_shell::git::isolate::slug "$(basename "$top")")-$(printf '%s' "$top" | cksum | cut -d' ' -f1)/$(printf '%s' "$branch" | tr '/' '-')"
	fi
	if [ -e "$dir" ] || [ -L "$dir" ]; then
		shell::logger::error "Directory '$dir' already exists; it was left untouched."
		return "$RETURN_EXISTS"
	fi
	case "$dir/" in
	"$top"/*)
		shell::logger::error "The worktree must live outside the working tree ('$top'); use another --dir."
		return "$RETURN_INVALID"
		;;
	esac

	if [ "$dry_run" = "true" ]; then
		_shell::git::isolate::show git worktree add -b "$branch" "$dir" "$start"
		_SHELL_GIT_ISOLATE_WT_BRANCH="$branch"
		_SHELL_GIT_ISOLATE_WT_DIR="$dir"
		return "$RETURN_SUCCESS"
	fi

	mkdir -p "$(dirname "$dir")" || {
		shell::logger::error "Could not create '$(dirname "$dir")'"
		return "$RETURN_FAILURE"
	}
	if ! out="$(git -c core.hooksPath=/dev/null worktree add -q -b "$branch" "$dir" "$start" 2>&1)"; then
		shell::logger::error "Could not create the worktree: $out"
		_shell::git::isolate::rollback "$branch" "$dir"
		return "$RETURN_FAILURE"
	fi
	_SHELL_GIT_ISOLATE_WT_BRANCH="$branch"
	_SHELL_GIT_ISOLATE_WT_DIR="$dir"
	return "$RETURN_SUCCESS"
}

# @internal
# @description Compares the repository fingerprint with the one taken before and reports the result.
# @arg $1 string Fingerprint taken before the operation.
# @exitcode 0 Unchanged; the success summary was printed.
# @exitcode 1 The repository state changed unexpectedly.
# @example
#   _shell::git::isolate::finish "$before"
#
_shell::git::isolate::finish() {
	local before="${1-}" after
	after="$(_shell::git::isolate::fingerprint "" "$_SHELL_GIT_ISOLATE_WT_BRANCH" "$_SHELL_GIT_ISOLATE_WT_DIR")"
	if [ "$before" != "$after" ]; then
		shell::logger::error "The current repository state changed unexpectedly during the operation; inspect it with 'git status'."
		return "$RETURN_FAILURE"
	fi
	shell::logger::success "Created branch '$_SHELL_GIT_ISOLATE_WT_BRANCH' in an isolated worktree"
	shell::logger::info "Worktree: $_SHELL_GIT_ISOLATE_WT_DIR"
	shell::logger::info "Your current branch, staged, unstaged and untracked changes were left untouched"
	shell::logger::command "cd $(printf '%q' "$_SHELL_GIT_ISOLATE_WT_DIR")"
	return "$RETURN_SUCCESS"
}

# @internal
# @description Validates a line-range spec against the number of lines of the file and normalises it.
#   Accepts `N` and `A-B` items separated by commas or spaces. Rejects invalid items, ranges outside
#   `1..total`, and overlapping or duplicated ranges.
# @arg $1 string Spec, e.g. "3,10-20 25".
# @arg $2 string Number of lines in the file.
# @stdout Normalised, sorted spec (`3-3,10-20,25-25`) on success; a one-line reason on failure.
# @exitcode 0 Valid.
# @exitcode 2 Invalid, out of range, empty or overlapping.
# @example
#   _shell::git::isolate::ranges "3,10-20" 120
#
_shell::git::isolate::ranges() {
	printf '%s' "${1-}" | tr ', ' '\n\n' | awk -v total="${2-0}" '
		NF == 0 { next }
		{
			if ($0 ~ /^[0-9]+$/) { s = $0 + 0; e = s }
			else if ($0 ~ /^[0-9]+-[0-9]+$/) { split($0, p, "-"); s = p[1] + 0; e = p[2] + 0 }
			else { print "invalid line selection \"" $0 "\""; bad = 1; exit }
			if (s < 1 || e < s || e > total) { print "line range \"" $0 "\" is outside 1-" total; bad = 1; exit }
			S[++n] = s; E[n] = e
		}
		END {
			if (bad) exit 2
			if (n == 0) { print "no line selected"; exit 2 }
			for (i = 2; i <= n; i++) {
				ks = S[i]; ke = E[i]; j = i - 1
				while (j >= 1 && S[j] > ks) { S[j + 1] = S[j]; E[j + 1] = E[j]; j-- }
				S[j + 1] = ks; E[j + 1] = ke
			}
			for (i = 2; i <= n; i++)
				if (S[i] <= E[i - 1]) { print "overlapping line ranges " S[i - 1] "-" E[i - 1] " and " S[i] "-" E[i]; exit 2 }
			out = ""
			for (i = 1; i <= n; i++) out = out (i > 1 ? "," : "") S[i] "-" E[i]
			print out
		}
	'
}

# @internal
# @description Builds a zero-context patch (HEAD -> source) containing only the selected source lines.
#   A hunk whose added lines are all selected is applied whole (including the lines it replaces);
#   a partly selected hunk applies only the selected added lines and keeps the old lines; a hunk with
#   no selected line, and pure deletions, are skipped.
# @arg $1 string Base commit id (the new branch start).
# @arg $2 string Source commit id.
# @arg $3 string Path.
# @arg $4 string Normalised ranges (see _shell::git::isolate::ranges).
# @arg $5 string File that receives `full partial skipped` counters.
# @stdout The patch (empty when no selected line differs from the base).
# @exitcode 0 Always (an empty patch means nothing to apply).
# @example
#   _shell::git::isolate::patch "$base" "$sha" src/a.sh "3-5,9-9" "$stats" >"$patch"
#
_shell::git::isolate::patch() {
	git --literal-pathspecs -c core.quotepath=off diff --no-color --no-ext-diff --no-renames --ignore-submodules -U0 "$1" "$2" -- "$3" |
		awk -v ranges="$4" -v path="$3" -v stats="$5" '
			BEGIN {
				n = split(ranges, rr, ",")
				for (i = 1; i <= n; i++) {
					split(rr[i], p, "-")
					if (p[2] == "") p[2] = p[1]
					for (l = p[1] + 0; l <= p[2] + 0; l++) sel[l] = 1
				}
				delta = 0; full = 0; partial = 0; skipped = 0; out = ""; inh = 0
			}
			function flush(   k, cnt, start, body, P) {
				if (!inh) return
				inh = 0
				cnt = 0
				for (k = 1; k <= nad; k++) if ((ns + k - 1) in sel) cnt++
				if (nad > 0 && cnt == nad) {
					start = (ob > 0) ? oa : oa + 1
					body = "@@ -" oa "," ob " +" (start + delta) "," nad " @@\n"
					for (k = 1; k <= ndl; k++) body = body "-" dels[k] "\n"
					for (k = 1; k <= nad; k++) body = body "+" adds[k] "\n"
					out = out body; delta += nad - ndl; full++
				} else if (cnt > 0) {
					P = (ob > 0) ? oa + ob - 1 : oa
					body = "@@ -" P ",0 +" (P + 1 + delta) "," cnt " @@\n"
					for (k = 1; k <= nad; k++) if ((ns + k - 1) in sel) body = body "+" adds[k] "\n"
					out = out body; delta += cnt; partial++
				} else skipped++
			}
			/^@@ / {
				flush(); inh = 1; ndl = 0; nad = 0
				h = $2; sub(/^-/, "", h); split(h, x, ","); oa = x[1] + 0; ob = (x[2] == "") ? 1 : x[2] + 0
				h = $3; sub(/^\+/, "", h); split(h, y, ","); ns = y[1] + 0
				next
			}
			inh && /^-/ { dels[++ndl] = substr($0, 2); next }
			inh && /^\+/ { adds[++nad] = substr($0, 2); next }
			END {
				flush()
				if (out != "") printf "--- a/%s\n+++ b/%s\n%s", path, path, out
				printf "%d %d %d\n", full, partial, skipped > stats
			}
		'
}
