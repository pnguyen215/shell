#!/usr/bin/env bash
# @file lang/git/open/_helpers.sh
# @brief Private helpers of the open group: helpers.

# @internal
# @description Percent-encode a URL path, keeping `/` as the separator.
#   Letters, digits and `. _ ~ -` stay as they are; every other byte (space,
#   `#`, `?`, `%`, `&`, non-ASCII ...) becomes `%XX`. A branch such as
#   `feature/a b#1` therefore stays one valid path.
# @arg $1 string Path to encode.
# @stdout The encoded path, without a trailing newline.
# @exitcode 0 Always.
# @example
#   _shell::git::open::encode_path "feature/a b#1"   # feature/a%20b%231
#
_shell::git::open::encode_path() {
	printf '%s' "${1-}" | LC_ALL=C awk '
		BEGIN { for (i = 1; i < 256; i++) hex[sprintf("%c", i)] = sprintf("%%%02X", i) }
		{
			n = length($0)
			out = ""
			for (j = 1; j <= n; j++) {
				c = substr($0, j, 1)
				if (c ~ /[A-Za-z0-9._~\/-]/) out = out c
				else out = out hex[c]
			}
			printf "%s", out
		}'
}

# @internal
# @description Turn a git remote URL into the base URL of its web page.
#   Understands the scp-like form (`git@host:owner/repo.git`) and the
#   `https://`, `http://`, `ssh://`, `git://` forms. The result never contains
#   credentials (`user:token@` is dropped), the `.git` suffix or a trailing
#   slash; ssh and git remotes become `https://`, an explicit http(s) port is
#   kept, an ssh port is dropped. The host must be plain (`a-z 0-9 . -`) and the
#   path is percent-encoded, so the URL is safe to hand to a browser opener.
#   SSH config aliases of the form `github.com-work` map back to `github.com`.
# @arg $1 string Remote URL.
# @stdout The web base URL, e.g. `https://github.com/owner/repo`.
# @exitcode 0 A web URL was produced.
# @exitcode 1 The remote is not a web-hostable URL (local path, `file://`, empty ...).
# @example
#   _shell::git::open::web_base "git@github.com:owner/repo.git"   # https://github.com/owner/repo
#
_shell::git::open::web_base() {
	local url="${1-}"
	local web_scheme="https" authority="" host="" port="" repo_path=""
	local scheme rest before

	if [ -z "$url" ]; then
		return 1
	fi

	case "$url" in
	*://*)
		scheme="${url%%://*}"
		rest="${url#*://}"
		case "$scheme" in
		http | https | ssh | git | git+ssh | ssh+git) ;;
		*) return 1 ;;
		esac
		authority="${rest%%/*}"
		if [ "$rest" = "$authority" ]; then
			return 1
		fi
		repo_path="${rest#*/}"
		authority="${authority##*@}"
		case "$authority" in
		*:*)
			host="${authority%%:*}"
			port="${authority#*:}"
			;;
		*) host="$authority" ;;
		esac
		case "$scheme" in
		http | https) web_scheme="$scheme" ;;
		*) port="" ;;
		esac
		;;
	/* | ./* | ../* | [A-Za-z]:*) return 1 ;;
	*:*)
		before="${url%%:*}"
		case "$before" in
		*/*) return 1 ;;
		esac
		host="${before##*@}"
		repo_path="${url#*:}"
		;;
	*) return 1 ;;
	esac

	host="$(printf '%s' "$host" | tr '[:upper:]' '[:lower:]')"
	case "$host" in
	github.com-*) host="github.com" ;;
	gitlab.com-*) host="gitlab.com" ;;
	bitbucket.org-*) host="bitbucket.org" ;;
	esac
	case "$host" in
	'' | *[!a-z0-9.-]* | -* | .*) return 1 ;;
	esac
	case "$port" in
	*[!0-9]*) return 1 ;;
	esac

	repo_path="${repo_path#/}"
	repo_path="${repo_path%/}"
	repo_path="${repo_path%.git}"
	repo_path="${repo_path%/}"
	if [ -z "$repo_path" ]; then
		return 1
	fi

	if [ -n "$port" ]; then
		host="$host:$port"
	fi
	printf '%s://%s/%s\n' "$web_scheme" "$host" "$(_shell::git::open::encode_path "$repo_path")"
}

# @internal
# @description Name the hosting provider of a web base URL.
#   Taken from the host (`github`, `gitlab`, `bitbucket` anywhere in it, so
#   GitHub Enterprise and self-hosted GitLab work). When the host gives no hint,
#   `git config shell.provider <github|gitlab|bitbucket>` decides.
# @arg $1 string Web base URL (from _shell::git::open::web_base).
# @stdout `github`, `gitlab` or `bitbucket`.
# @exitcode 0 The provider is known.
# @exitcode 1 Unknown provider (or an invalid `shell.provider` value).
# @example
#   _shell::git::open::provider "https://gitlab.example.com/group/repo"   # gitlab
#
_shell::git::open::provider() {
	local host="${1-}"
	host="${host#*://}"
	host="${host%%/*}"
	host="${host%%:*}"

	local override
	override="$(git config --get shell.provider 2>/dev/null)"
	case "$override" in
	github | gitlab | bitbucket)
		printf '%s\n' "$override"
		return 0
		;;
	'') ;;
	*) return 1 ;;
	esac

	case "$host" in
	*github*) printf 'github\n' ;;
	*gitlab*) printf 'gitlab\n' ;;
	*bitbucket*) printf 'bitbucket\n' ;;
	*) return 1 ;;
	esac
}

# @internal
# @description Build the web URL of a repository, a branch or a commit.
#
#   | Provider  | Branch            | Commit             |
#   |-----------|-------------------|--------------------|
#   | github    | `/tree/<branch>`  | `/commit/<sha>`    |
#   | gitlab    | `/-/tree/<branch>`| `/-/commit/<sha>`  |
#   | bitbucket | `/src/<branch>`   | `/commits/<sha>`   |
# @arg $1 string Provider: github, gitlab or bitbucket.
# @arg $2 string Web base URL.
# @arg $3 string Kind: repo, branch or commit.
# @arg $4 string Branch name or commit hash (not used for `repo`).
# @stdout The URL.
# @exitcode 0 URL printed.
# @exitcode 1 Unknown provider or kind.
# @example
#   _shell::git::open::url github "https://github.com/o/r" branch feature/x
#
_shell::git::open::url() {
	local provider="${1-}" base="${2-}" kind="${3-}" ref="${4-}"
	local encoded=""
	if [ "$kind" = "branch" ]; then
		encoded="$(_shell::git::open::encode_path "$ref")"
	else
		encoded="$ref"
	fi

	case "$kind" in
	repo) printf '%s\n' "$base" ;;
	branch)
		case "$provider" in
		github) printf '%s/tree/%s\n' "$base" "$encoded" ;;
		gitlab) printf '%s/-/tree/%s\n' "$base" "$encoded" ;;
		bitbucket) printf '%s/src/%s\n' "$base" "$encoded" ;;
		*) return 1 ;;
		esac
		;;
	commit)
		case "$provider" in
		github) printf '%s/commit/%s\n' "$base" "$encoded" ;;
		gitlab) printf '%s/-/commit/%s\n' "$base" "$encoded" ;;
		bitbucket) printf '%s/commits/%s\n' "$base" "$encoded" ;;
		*) return 1 ;;
		esac
		;;
	*) return 1 ;;
	esac
}

# @internal
# @description Choose which git remote to open.
#   Order: the explicit name, then (for a branch) the remote it tracks, then
#   `origin`, then the only remote. Fails when none applies.
# @arg $1 string Explicit remote name (may be empty).
# @arg $2 string Branch whose tracked remote is preferred (may be empty).
# @stdout The remote name.
# @stderr The reason when no remote can be chosen.
# @exitcode 0 A remote was chosen.
# @exitcode 1 No remote, an unknown remote, or several remotes and no `origin`.
# @example
#   remote="$(_shell::git::open::remote "" "$branch")"
#
_shell::git::open::remote() {
	local wanted="${1-}" branch="${2-}"
	local remotes tracked count

	remotes="$(git remote 2>/dev/null)"
	if [ -z "$remotes" ]; then
		shell::logger::error "This repository has no remote configured"
		return 1
	fi

	if [ -n "$wanted" ]; then
		if printf '%s\n' "$remotes" | grep -Fxq -- "$wanted"; then
			printf '%s\n' "$wanted"
			return 0
		fi
		shell::logger::error "Unknown remote: $wanted"
		return 1
	fi

	if [ -n "$branch" ]; then
		tracked="$(git config --get "branch.$branch.remote" 2>/dev/null)"
		if [ -n "$tracked" ] && [ "$tracked" != "." ] && printf '%s\n' "$remotes" | grep -Fxq -- "$tracked"; then
			printf '%s\n' "$tracked"
			return 0
		fi
	fi

	if printf '%s\n' "$remotes" | grep -Fxq -- "origin"; then
		printf 'origin\n'
		return 0
	fi

	count="$(printf '%s\n' "$remotes" | wc -l | tr -d ' ')"
	if [ "$count" = "1" ]; then
		printf '%s\n' "$remotes"
		return 0
	fi

	shell::logger::error "Several remotes and none is named origin; choose one with --remote"
	return 1
}
