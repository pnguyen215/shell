#!/usr/bin/env bash
# @file lang/git/open/browser.sh
# @brief shell::git::open::browser

# @description Opens the current repository, branch, or specific commit in the web browser.
#
#   Step 1 — Detect the remote provider (GitHub, GitLab, Bitbucket) from the
#   remote URL. SSH and HTTPS remotes both work; credentials in the URL are
#   never copied, `.git` is dropped and SSH config aliases such as
#   `github.com-work` are mapped back to `github.com`.
#   Step 2 — Determine the target from the argument: the repository (default),
#   the current branch (its upstream branch name when it differs), or any
#   commit-ish (a hash, a short hash, a tag, `HEAD~2` ...), resolved to a full hash.
#   Step 3 — Construct the correct web URL for that provider.
#   Step 4 — Open it with shell::net::open_url (`open` on macOS, `xdg-open`
#   on Linux, `wslview` / `explorer.exe` on WSL).
#
#   A warning is printed when the branch or commit is not on the remote yet,
#   because the page would answer 404 until it is pushed. For a self-hosted
#   server whose host name does not contain github, gitlab or bitbucket, run
#   `git config shell.provider <github|gitlab|bitbucket>` once. Bitbucket
#   Server / Data Center uses different URLs and is not supported.
# @option -h | --help Show this help message.
# @option -n | --dry-run Print the open command instead of running it.
# @option -p | --print Print the URL on stdout and do not open it.
# @option -r | --remote Remote to use (default: the branch's tracked remote, then origin, then the only remote).
# @arg $1 string target: Optional. "repo" (default), "branch", or a specific commit hash (any commit-ish).
# @stdout With --print: the URL.
# @exitcode 0 Success.
# @exitcode 1 The operation failed (not a repository, no usable remote, unknown provider, invalid commit, detached HEAD for "branch").
# @exitcode 2 Invalid usage.
# @exitcode 3 No URL opener is installed.
# @exitcode 4 Unsupported operating system for opening a browser.
# @see shell::net::open_url
# @example
#   shell::git::open::browser
#   shell::git::open::browser branch
#   shell::git::open::browser HEAD~2
#   shell::git::open::browser --print a1b2c3d
#   shell::git::open::browser -r upstream branch
#
shell::git::open::browser() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Open the repository, current branch or a commit in the web browser"
		shell::logger::usage "shell::git::open::browser [-n] [-p] [-r <remote>] [repo|branch|<commit>]"
		shell::logger::item "repo" "The repository page (default)"
		shell::logger::item "branch" "The current branch"
		shell::logger::item "<commit>" "A hash, short hash, tag or HEAD~2"
		shell::logger::option "-n, --dry-run" "Print the open command instead of running it"
		shell::logger::option "-p, --print" "Print the URL and do not open it"
		shell::logger::option "-r, --remote <name>" "Remote to use (default: tracked remote, origin, or the only one)"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::open::browser"
		shell::logger::example "shell::git::open::browser branch"
		shell::logger::example "shell::git::open::browser HEAD~2"
		shell::logger::example "shell::git::open::browser --print a1b2c3d"
		return "$RETURN_SUCCESS"
	fi

	local dry_run="false" print_only="false" remote="" target=""
	while [ "$#" -gt 0 ]; do
		case "$1" in
		-n | --dry-run)
			dry_run="true"
			shift
			;;
		-p | --print)
			print_only="true"
			shift
			;;
		-r | --remote)
			if [ "$#" -lt 2 ]; then
				shell::logger::error "Option $1 requires a value"
				return "$RETURN_INVALID"
			fi
			remote="$2"
			shift 2
			;;
		--remote=*)
			remote="${1#*=}"
			shift
			;;
		-*)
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
	target="${target:-repo}"

	case "$remote" in
	-*)
		shell::logger::error "Invalid remote name: $remote"
		return "$RETURN_INVALID"
		;;
	esac

	if ! git rev-parse --git-dir >/dev/null 2>&1; then
		shell::logger::error "Not inside a Git repository"
		return "$RETURN_FAILURE"
	fi

	# Step 2 — what to open.
	local kind="repo" branch="" sha=""
	case "$target" in
	repo) kind="repo" ;;
	branch)
		branch="$(git symbolic-ref --short -q HEAD 2>/dev/null)"
		if [ -z "$branch" ]; then
			shell::logger::error "HEAD is detached; pass a commit hash instead of 'branch'"
			return "$RETURN_FAILURE"
		fi
		kind="branch"
		;;
	-*)
		shell::logger::error "Invalid target: $target"
		return "$RETURN_INVALID"
		;;
	*)
		if ! sha="$(git rev-parse --verify --quiet "${target}^{commit}" 2>/dev/null)"; then
			shell::logger::error "Not a valid commit: $target"
			return "$RETURN_FAILURE"
		fi
		kind="commit"
		;;
	esac

	# Step 1 — remote and provider.
	local remote_name remote_url base provider
	remote_name="$(_shell::git::open::remote "$remote" "$branch")" || return "$RETURN_FAILURE"

	remote_url="$(git remote get-url "$remote_name" 2>/dev/null)"
	if [ -z "$remote_url" ]; then
		remote_url="$(git config --get "remote.$remote_name.url" 2>/dev/null)"
	fi

	if ! base="$(_shell::git::open::web_base "$remote_url")"; then
		shell::logger::error "Remote '$remote_name' is not a web-hostable URL (local path or unsupported scheme)"
		return "$RETURN_FAILURE"
	fi

	if ! provider="$(_shell::git::open::provider "$base")"; then
		local web_host="${base#*://}"
		web_host="${web_host%%/*}"
		shell::logger::error "Unknown provider for '$web_host'; run: git config shell.provider <github|gitlab|bitbucket>"
		return "$RETURN_FAILURE"
	fi

	# Step 3 — the ref and the URL.
	local ref="$sha"
	if [ "$kind" = "branch" ]; then
		ref="$branch"
		local tracked_remote merge_ref
		tracked_remote="$(git config --get "branch.$branch.remote" 2>/dev/null)"
		merge_ref="$(git config --get "branch.$branch.merge" 2>/dev/null)"
		if [ "$tracked_remote" = "$remote_name" ] && [ -n "$merge_ref" ]; then
			ref="${merge_ref#refs/heads/}"
		fi
		if ! git rev-parse --verify --quiet "refs/remotes/$remote_name/$ref" >/dev/null 2>&1; then
			shell::logger::warn "Branch '$ref' is not on remote '$remote_name' yet; the page may not exist until you push"
		fi
	elif [ "$kind" = "commit" ]; then
		if [ -z "$(git for-each-ref --contains "$sha" --count=1 --format='%(refname)' "refs/remotes/$remote_name" 2>/dev/null)" ]; then
			shell::logger::warn "Commit $(printf '%.7s' "$sha") is not on remote '$remote_name' yet; the page may not exist until you push"
		fi
	fi

	local url
	url="$(_shell::git::open::url "$provider" "$base" "$kind" "$ref")" || return "$RETURN_FAILURE"

	if [ "$print_only" = "true" ]; then
		printf '%s\n' "$url"
		return "$RETURN_SUCCESS"
	fi

	# Step 4 — open it.
	if [ "$dry_run" = "true" ]; then
		shell::net::open_url -n "$url"
		return $?
	fi

	shell::logger::info "Opening $url"
	shell::net::open_url "$url"
}
