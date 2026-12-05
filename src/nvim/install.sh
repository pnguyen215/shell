#!/usr/bin/env bash
# @file nvim/install.sh
# @brief Install, upgrade, downgrade and roll back Neovim (user-level, checksum-verified, atomic).
# @description
#   Layout (all under SHELL_NVIM_HOME, default ~/.local/share/shell-nvim; no root needed):
#
#     versions/<tag>/     one unpacked release per version (v0.11.4, nightly)
#     current             symlink to the active versions/<tag>
#     previous            file holding the tag that was active before the last switch (for rollback)
#     <bin dir>/nvim      symlink to current/bin/nvim (SHELL_NVIM_BIN_DIR, default ~/.local/bin)
#
#   Targets: `stable` (default; resolves to the latest release tag), `nightly`, or a release tag
#   (`v0.11.4` or `0.11.4`). Order of preference with `--method auto`: the official release tarball,
#   verified against the SHA-256 GitHub publishes for it, then (stable only) the package manager.
#
#   Safety: the tarball is downloaded, verified, unpacked and smoke-tested in a staging directory
#   inside the same file system, moved into place with one rename, and only then linked. If the link
#   does not run, the previous version is linked again and the new files are removed. A checksum
#   mismatch is never retried with another method.

# @internal
# @description Print the release asset names that fit this OS and architecture, best first.
# @stdout One asset file name per line.
# @exitcode 0 Success.
# @exitcode 4 No official tarball for this platform.
# @example
#   _shell::nvim::asset_candidates
#
_shell::nvim::asset_candidates() {
	case "$(shell::os::type)/$(shell::os::arch)" in
	linux/amd64) printf 'nvim-linux-x86_64.tar.gz\nnvim-linux64.tar.gz\n' ;;
	linux/arm64) printf 'nvim-linux-arm64.tar.gz\n' ;;
	macos/amd64) printf 'nvim-macos-x86_64.tar.gz\n' ;;
	macos/arm64) printf 'nvim-macos-arm64.tar.gz\n' ;;
	*) return "$RETURN_NOT_SUPPORTED" ;;
	esac
}

# @internal
# @description Resolve a normalised target to a concrete release tag: `stable` becomes the tag of the latest release.
# @arg $1 string `stable`, `nightly` or `vX.Y.Z`.
# @stdout The tag.
# @exitcode 0 Resolved.
# @exitcode 1 GitHub could not be reached.
# @example
#   tag="$(_shell::nvim::resolve_tag stable)"   # v0.12.7
#
_shell::nvim::resolve_tag() {
	local url tag
	case "${1-}" in
	stable)
		url="$(curl -fsSIL -o /dev/null -w '%{url_effective}' --connect-timeout "$SHELL_NET_CONNECT_TIMEOUT" --max-time "$SHELL_NET_MAX_TIME" "$SHELL_NVIM_URL_RELEASES/latest" 2>/dev/null)" || return "$RETURN_FAILURE"
		tag="${url##*/}"
		_shell::nvim::norm_version "$tag" >/dev/null 2>&1 || return "$RETURN_FAILURE"
		printf '%s\n' "$tag"
		;;
	*) printf '%s\n' "$1" ;;
	esac
}

# @internal
# @description Print the published SHA-256 of a release asset.
#   Reads `shasum.txt` of the release when it has one (older releases), else the `digest` of the asset in
#   the GitHub release API.
# @arg $1 string Release tag.
# @arg $2 string Asset file name.
# @stdout 64 hex characters.
# @exitcode 0 Found.
# @exitcode 3 The release was not found (or GitHub is unreachable).
# @exitcode 8 The release has no checksum for that asset.
# @example
#   sum="$(_shell::nvim::checksum_for v0.11.4 nvim-linux-x86_64.tar.gz)"
#
_shell::nvim::checksum_for() {
	local tag="${1-}" asset="${2-}" tmp sum=""
	tmp="$(mktemp "$(shell::os::temp_dir)/shell-nvim-sum.XXXXXX")" || return "$RETURN_FAILURE"
	if _shell::nvim::fetch_quiet "$tmp" "$SHELL_NVIM_URL_RELEASES/download/$tag/shasum.txt"; then
		sum="$(awk -v a="$asset" '{ f = $2; sub(/^\*/, "", f); sub(/^\.\//, "", f); if (f == a) { print $1; exit } }' "$tmp")"
	fi
	if [ -z "$sum" ]; then
		if ! _shell::nvim::fetch_quiet "$tmp" "$SHELL_NVIM_URL_API/releases/tags/$tag"; then
			rm -f "$tmp"
			return "$RETURN_NOT_FOUND"
		fi
		sum="$(tr ',' '\n' <"$tmp" | awk -v a="$asset" '
			/"name":/ { n = $0; sub(/.*"name": *"/, "", n); sub(/".*/, "", n); cur = n }
			/"digest":/ { d = $0; sub(/.*"digest": *"sha256:/, "", d); sub(/".*/, "", d); if (cur == a) { print d; exit } }')"
	fi
	rm -f "$tmp"
	[ -n "$sum" ] || return "$RETURN_EMPTY"
	printf '%s\n' "$sum"
}

# @internal
# @description Download without printing the downloader's own messages (they are shown with `--verbose`).
# @arg $1 string Destination file.
# @arg $2 string URL.
# @exitcode 0 Downloaded.
# @exitcode 1 Failed.
# @example
#   _shell::nvim::fetch_quiet "$tmp" "$url" || return 1
#
_shell::nvim::fetch_quiet() {
	if [ "${verbose-}" = "true" ]; then
		shell::net::download -f "$1" "$2" >/dev/null
	else
		shell::net::download -f "$1" "$2" >/dev/null 2>&1
	fi
}

# @internal
# @description Print the tag of the version the toolkit has active (the target of `current`), or nothing.
# @arg $1 string The versions home (nv_home).
# @stdout The tag.
# @exitcode 0 Always.
# @example
#   cur="$(_shell::nvim::current_tag "$nv_home")"
#
_shell::nvim::current_tag() {
	local target=""
	[ -L "${1-}/current" ] && target="$(readlink "$1/current")"
	[ -n "$target" ] && printf '%s\n' "${target##*/}"
	return 0
}

# @internal
# @description Point `current` and the binary link at an installed version, remembering the old one in `previous`.
#   Refuses to replace a regular file named `nvim` in the bin directory.
# @arg $1 string nv_home.
# @arg $2 string nv_bin.
# @arg $3 string Tag to activate (must exist under versions/).
# @exitcode 0 Linked.
# @exitcode 1 A link could not be created.
# @exitcode 7 The bin directory holds a regular file called nvim.
# @example
#   _shell::nvim::activate "$nv_home" "$nv_bin" v0.11.4
#
_shell::nvim::activate() {
	local home="$1" bindir="$2" tag="$3" cur
	if [ -e "$bindir/nvim" ] && [ ! -L "$bindir/nvim" ]; then
		shell::logger::error "$bindir/nvim exists and is not a link: move it away or choose another --prefix"
		return "$RETURN_EXISTS"
	fi
	cur="$(_shell::nvim::current_tag "$home")"
	if [ -n "$cur" ] && [ "$cur" != "$tag" ]; then
		printf '%s\n' "$cur" >"$home/previous" || return "$RETURN_FAILURE"
	fi
	ln -sfn "versions/$tag" "$home/current" || return "$RETURN_FAILURE"
	mkdir -p "$bindir" && ln -sfn "$home/current/bin/nvim" "$bindir/nvim" || return "$RETURN_FAILURE"
	return "$RETURN_SUCCESS"
}

# @internal
# @description Warn when `nvim` on PATH is not the toolkit's link (another install comes first).
# @arg $1 string nv_bin.
# @exitcode 0 Always.
# @example
#   _shell::nvim::path_hint "$nv_bin"
#
_shell::nvim::path_hint() {
	local found
	found="$(command -v nvim 2>/dev/null)" || found=""
	if [ "$found" != "$1/nvim" ]; then
		shell::logger::warn "'nvim' on your PATH is '${found:-not found}', not $1/nvim: put $1 first in PATH."
	fi
	return 0
}

# @internal
# @description Download, verify, unpack and smoke-test a release into a staging directory.
#   Uses the caller's `verify`, `nv_home`, `dry_run` variables. Sets the caller's `stage_root` to the unpacked
#   directory and `stage_sum` to the checksum it was verified against.
# @arg $1 string Release tag.
# @arg $2 string Staging directory (inside nv_home).
# @exitcode 0 Staged and runnable.
# @exitcode 1 Download or verification failed (never retried with another method when it is a mismatch).
# @exitcode 3 The release does not exist.
# @exitcode 4 No tarball for this platform, or it does not run here (the caller may fall back).
# @example
#   _shell::nvim::stage_release v0.11.4 "$stage" || return $?
#
_shell::nvim::stage_release() {
	local tag="$1" stage="$2" asset="" candidate rc actual bad found="" bin
	stage_root=""
	stage_sum=""
	for candidate in $(_shell::nvim::asset_candidates); do
		if [ "$verify" = "true" ]; then
			stage_sum="$(_shell::nvim::checksum_for "$tag" "$candidate")"
			rc=$?
			case "$rc" in
			0) ;;
			"$RETURN_NOT_FOUND")
				shell::logger::error "Release $tag was not found (or GitHub is unreachable). See: $SHELL_NVIM_URL_RELEASES"
				return "$RETURN_NOT_FOUND"
				;;
			*) continue ;;
			esac
		fi
		_shell::nvim::debug "downloading $candidate ($tag)"
		if _shell::nvim::fetch "$stage/$candidate" "$SHELL_NVIM_URL_RELEASES/download/$tag/$candidate"; then
			asset="$candidate"
			break
		fi
		[ "$verify" = "true" ] && {
			shell::logger::error "Download of $candidate ($tag) failed."
			return "$RETURN_FAILURE"
		}
	done
	if [ -z "$asset" ]; then
		if [ "$verify" = "true" ] && [ -z "$stage_sum" ]; then
			shell::logger::error "No published checksum for a $(shell::os::type)/$(shell::os::arch) tarball of $tag. Use --no-verify to install it unverified (not recommended)."
			return "$RETURN_NOT_SUPPORTED"
		fi
		shell::logger::error "No downloadable tarball for $(shell::os::type)/$(shell::os::arch) in release $tag."
		return "$RETURN_NOT_SUPPORTED"
	fi

	actual="$(_shell::nvim::sha256 "$stage/$asset")" || {
		shell::logger::error "No SHA-256 tool (sha256sum, shasum or openssl) to verify the download."
		return "$RETURN_FAILURE"
	}
	if [ "$verify" = "true" ]; then
		if [ "$actual" != "$stage_sum" ]; then
			shell::logger::error "Checksum mismatch for $asset: expected $stage_sum, got $actual. Nothing was installed."
			return "$RETURN_FAILURE"
		fi
		_shell::nvim::debug "sha256 verified: $actual"
	else
		shell::logger::warn "Installing $asset without checksum verification (--no-verify)."
		stage_sum="$actual"
	fi

	bad="$(tar -tzf "$stage/$asset" 2>/dev/null | grep -E '^/|(^|/)\.\.(/|$)' | sed -n '1p')"
	if [ -n "$bad" ]; then
		shell::logger::error "Refusing the archive: it contains an unsafe path ($bad)."
		return "$RETURN_FAILURE"
	fi
	mkdir "$stage/x" && tar -xzf "$stage/$asset" -C "$stage/x" || {
		shell::logger::error "Could not unpack $asset."
		return "$RETURN_FAILURE"
	}
	bin="$(find "$stage/x" -type f -path '*/bin/nvim' 2>/dev/null | sed -n '1p')"
	if [ -z "$bin" ]; then
		shell::logger::error "The archive $asset holds no bin/nvim."
		return "$RETURN_FAILURE"
	fi
	if ! "$bin" --version >/dev/null 2>&1; then
		shell::logger::warn "The $tag build does not run on this system (libc or architecture mismatch)."
		return "$RETURN_NOT_SUPPORTED"
	fi
	found="${bin%/bin/nvim}"
	printf '%s\n' "$stage_sum" >"$found/.sha256"
	stage_root="$found"
	return "$RETURN_SUCCESS"
}

# @internal
# @description Install a release tarball: decide whether anything is to do, stage, move into place, link, verify, roll back on failure.
#   Uses the caller's variables: tag_req, force, verify, nv_home, nv_bin, dry_run, mode.
# @exitcode 0 Installed, switched, or already up to date.
# @exitcode 1 Failed (the previous version is active again).
# @exitcode 3 The release does not exist.
# @exitcode 4 Not available here: the caller may fall back to the package manager.
# @example
#   _shell::nvim::install_tarball || rc=$?
#
_shell::nvim::install_tarball() {
	local tag cur_tag target stage replaced="" prev_tag sys_ver rc stage_root="" stage_sum="" expected cur_ver cand
	_shell::nvim::asset_candidates >/dev/null || {
		shell::logger::warn "There is no official Neovim tarball for $(shell::os::type)/$(shell::os::arch)."
		return "$RETURN_NOT_SUPPORTED"
	}
	tag="$(_shell::nvim::resolve_tag "$tag_req")" || {
		if [ "$dry_run" = "true" ]; then
			tag="$tag_req"
		else
			shell::logger::error "Cannot resolve '$tag_req': is GitHub reachable? ($SHELL_NVIM_URL_RELEASES/latest)"
			return "$RETURN_FAILURE"
		fi
	}
	cur_tag="$(_shell::nvim::current_tag "$nv_home")"
	target="$nv_home/versions/$tag"
	if [ -e "$nv_bin/nvim" ] && [ ! -L "$nv_bin/nvim" ]; then
		shell::logger::error "$nv_bin/nvim exists and is not a link: move it away or choose another --prefix. Nothing was changed."
		return "$RETURN_EXISTS"
	fi

	# Already there?
	if [ "$force" != "true" ]; then
		if [ "$cur_tag" = "$tag" ]; then
			if [ "$tag" != "nightly" ]; then
				_shell::nvim::ok "Neovim $tag is already up to date ($nv_home/current)."
				return "$RETURN_SUCCESS"
			fi
			# nightly keeps its name: it is current when its tarball checksum is the one installed.
			if [ "$verify" = "true" ]; then
				expected=""
				for cand in $(_shell::nvim::asset_candidates); do
					expected="$(_shell::nvim::checksum_for "$tag" "$cand")" && break
					expected=""
				done
				if [ -n "$expected" ] && [ "$expected" = "$(cat "$target/.sha256" 2>/dev/null)" ]; then
					_shell::nvim::ok "Neovim nightly is already up to date."
					return "$RETURN_SUCCESS"
				fi
			fi
		elif [ "$tag" != "nightly" ] && [ -x "$target/bin/nvim" ]; then
			_shell::nvim::info "Neovim $tag is already unpacked: switching to it."
			if [ "$dry_run" = "true" ]; then
				shell::exec::command -n ln -sfn "versions/$tag" "$nv_home/current"
				return "$RETURN_SUCCESS"
			fi
			_shell::nvim::switch_checked "$tag" || return $?
			return "$RETURN_SUCCESS"
		elif [ -z "$cur_tag" ] && [ "$tag" != "nightly" ]; then
			sys_ver="$(_shell::nvim::version_of 2>/dev/null)"
			if [ -n "$sys_ver" ] && [ "$sys_ver" = "$tag" ]; then
				_shell::nvim::ok "Neovim $tag is already installed ($(_shell::nvim::bin)); use --force to install the official tarball anyway."
				return "$RETURN_SUCCESS"
			fi
		fi
	fi

	# Direction, for the log.
	cur_ver="${cur_tag:-$(_shell::nvim::version_of 2>/dev/null)}"
	case "$cur_ver" in
	v[0-9]*)
		case "$tag" in
		v[0-9]*)
			if [ "$(_shell::nvim::vcmp "$cur_ver" "$tag")" = "1" ]; then
				_shell::nvim::info "Downgrading Neovim $cur_ver -> $tag"
			else
				_shell::nvim::info "Upgrading Neovim $cur_ver -> $tag"
			fi
			;;
		esac
		;;
	esac

	if [ "$dry_run" = "true" ]; then
		local asset_first
		asset_first="$(_shell::nvim::asset_candidates | sed -n '1p')"
		shell::exec::command -n curl -fsSL -o "$nv_home/.staging/$asset_first" "$SHELL_NVIM_URL_RELEASES/download/$tag/$asset_first"
		shell::logger::command_clip "verify sha256 of $asset_first against the published checksum"
		shell::exec::command -n tar -xzf "$nv_home/.staging/$asset_first" -C "$nv_home/.staging/x"
		shell::exec::command -n mv "$nv_home/.staging/x/<release>" "$target"
		shell::exec::command -n ln -sfn "versions/$tag" "$nv_home/current"
		shell::exec::command -n ln -sfn "$nv_home/current/bin/nvim" "$nv_bin/nvim"
		return "$RETURN_SUCCESS"
	fi

	mkdir -p "$nv_home/versions" || {
		shell::logger::error "Cannot create $nv_home/versions"
		return "$RETURN_FAILURE"
	}
	stage="$(mktemp -d "$nv_home/.staging.XXXXXX")" || {
		shell::logger::error "Cannot create a staging directory in $nv_home"
		return "$RETURN_FAILURE"
	}
	_shell::nvim::info "Installing Neovim $tag into $target"
	_shell::nvim::stage_release "$tag" "$stage"
	rc=$?
	if [ "$rc" -ne 0 ]; then
		rm -rf "$stage"
		return "$rc"
	fi

	# One rename into place; a replaced directory (nightly, --force) is kept until the new one proves itself.
	if [ -e "$target" ]; then
		replaced="$nv_home/versions/.replaced.$$"
		mv "$target" "$replaced" || {
			rm -rf "$stage"
			shell::logger::error "Cannot replace $target"
			return "$RETURN_FAILURE"
		}
	fi
	if ! mv "$stage_root" "$target"; then
		[ -n "$replaced" ] && mv "$replaced" "$target"
		rm -rf "$stage"
		shell::logger::error "Cannot move the release into $target"
		return "$RETURN_FAILURE"
	fi
	rm -rf "$stage"

	prev_tag="$cur_tag"
	if ! _shell::nvim::activate "$nv_home" "$nv_bin" "$tag" || ! "$nv_bin/nvim" --version >/dev/null 2>&1; then
		shell::logger::error "Neovim $tag does not run after linking: rolling back."
		_shell::nvim::restore_link "$prev_tag"
		rm -rf "$target"
		[ -n "$replaced" ] && mv "$replaced" "$target"
		return "$RETURN_FAILURE"
	fi
	[ -n "$replaced" ] && rm -rf "$replaced"
	_shell::nvim::ok "Installed Neovim $tag ($("$nv_bin/nvim" --version | sed -n '1p'))."
	_shell::nvim::path_hint "$nv_bin"
	return "$RETURN_SUCCESS"
}

# @internal
# @description Put the links back to a tag after a failed switch; with no previous tag, remove the links.
#   Uses the caller's nv_home and nv_bin.
# @arg $1 string The tag to restore (empty: none).
# @exitcode 0 Always.
# @example
#   _shell::nvim::restore_link "$prev_tag"
#
_shell::nvim::restore_link() {
	if [ -n "${1-}" ] && [ -d "$nv_home/versions/$1" ]; then
		ln -sfn "versions/$1" "$nv_home/current"
		ln -sfn "$nv_home/current/bin/nvim" "$nv_bin/nvim"
	else
		rm -f "$nv_home/current"
		[ -L "$nv_bin/nvim" ] && rm -f "$nv_bin/nvim"
	fi
	return 0
}

# @internal
# @description Switch to an already unpacked version, checking that it runs and restoring the old link if it does not.
#   Uses the caller's nv_home and nv_bin.
# @arg $1 string The tag.
# @exitcode 0 Switched.
# @exitcode 1 It did not run; the previous version is active again.
# @example
#   _shell::nvim::switch_checked v0.10.4 || return $?
#
_shell::nvim::switch_checked() {
	local tag="$1" prev
	prev="$(_shell::nvim::current_tag "$nv_home")"
	if ! _shell::nvim::activate "$nv_home" "$nv_bin" "$tag" || ! "$nv_bin/nvim" --version >/dev/null 2>&1; then
		shell::logger::error "Neovim $tag does not run: rolling back to ${prev:-nothing}."
		_shell::nvim::restore_link "$prev"
		return "$RETURN_FAILURE"
	fi
	_shell::nvim::ok "Now using Neovim $tag."
	_shell::nvim::path_hint "$nv_bin"
	return "$RETURN_SUCCESS"
}

# @internal
# @description Install or upgrade Neovim through the native package manager.
#   Uses the caller's mode, dry_run, yes, quiet, verbose.
# @exitcode 0 Done.
# @exitcode 1 The package manager failed.
# @exitcode 3 No package manager.
# @example
#   _shell::nvim::install_package
#
_shell::nvim::install_package() {
	local manager sudo_cmd=""
	manager="$(shell::package::manager 2>/dev/null)" || manager="unknown"
	if [ "$manager" = "unknown" ]; then
		shell::logger::error "No supported package manager found to install neovim."
		return "$RETURN_NOT_FOUND"
	fi
	shell::logger::warn "Using the $manager package: its Neovim version may be older than the official release."
	_shell::nvim::confirm "Install/upgrade the 'neovim' package with $manager?" || return $?
	if [ "$mode" = "upgrade" ] && command -v nvim >/dev/null 2>&1; then
		sudo_cmd="$(_shell::package::sudo_prefix "$manager")" || return "$RETURN_NOT_FOUND"
		case "$manager" in
		brew) _shell::nvim::run brew upgrade neovim ;;
		apt) _shell::nvim::run ${sudo_cmd:+"$sudo_cmd"} apt-get install -y --only-upgrade neovim ;;
		dnf | yum) _shell::nvim::run ${sudo_cmd:+"$sudo_cmd"} "$manager" upgrade -y neovim ;;
		pacman) _shell::nvim::run ${sudo_cmd:+"$sudo_cmd"} pacman -S --noconfirm neovim ;;
		zypper) _shell::nvim::run ${sudo_cmd:+"$sudo_cmd"} zypper --non-interactive update neovim ;;
		apk) _shell::nvim::run ${sudo_cmd:+"$sudo_cmd"} apk add -u neovim ;;
		esac || return "$RETURN_FAILURE"
		return "$RETURN_SUCCESS"
	fi
	if [ "$dry_run" = "true" ]; then
		shell::package::install -n neovim
	else
		shell::package::install neovim || return "$RETURN_FAILURE"
	fi
}

# @internal
# @description Shared engine of `shell::nvim::install` and `shell::nvim::upgrade`: parse, validate, choose the method, fall back.
# @arg $1 string Mode: install or upgrade.
# @arg $@ string The public function's arguments.
# @exitcode 0 Installed, switched, or already up to date.
# @exitcode 1 Failed (the previous version stays active).
# @exitcode 2 Invalid option or version.
# @exitcode 3 Version not found, or nothing to upgrade.
# @exitcode 9 Declined.
# @example
#   _shell::nvim::deploy install "$@"
#
_shell::nvim::deploy() {
	local mode="$1" dry_run="false" yes="false" verbose="false" quiet="false"
	shift
	local spec="" method="auto" prefix="" verify="true" force="false" tag_req nv_home nv_bin rc cur_now
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--channel | --version | --method | --prefix)
			[ "$#" -ge 2 ] || {
				shell::logger::error "$1 needs a value"
				return "$RETURN_INVALID"
			}
			case "$1" in
			--channel | --version) spec="$2" ;;
			--method) method="$2" ;;
			--prefix) prefix="$2" ;;
			esac
			shift
			;;
		--no-verify) verify="false" ;;
		--force) force="true" ;;
		-*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		*)
			if [ -n "$spec" ]; then
				shell::logger::error "Only one version can be given."
				return "$RETURN_INVALID"
			fi
			spec="$1"
			;;
		esac
		shift
	done
	local explicit="$spec"
	if [ -z "$spec" ]; then
		spec="$SHELL_NVIM_CHANNEL"
	fi
	tag_req="$(_shell::nvim::norm_version "$spec")" || {
		shell::logger::error "Invalid version '$spec': use stable, nightly or a release tag such as v0.11.4"
		return "$RETURN_INVALID"
	}
	case "$method" in
	auto | tarball | package) ;;
	*)
		shell::logger::error "Invalid --method '$method': use auto, tarball or package"
		return "$RETURN_INVALID"
		;;
	esac
	case "$prefix" in
	"" | /?*) ;;
	*)
		shell::logger::error "--prefix must be an absolute path"
		return "$RETURN_INVALID"
		;;
	esac
	_shell::nvim::layout "$prefix"
	cur_now="$(_shell::nvim::current_tag "$nv_home")"
	# `upgrade` with no target follows the channel in use: nightly stays on nightly.
	if [ "$mode" = "upgrade" ] && [ "$tag_req" = "stable" ] && [ "$cur_now" = "nightly" ] && [ -z "$explicit" ]; then
		tag_req="nightly"
	fi

	if [ "$mode" = "upgrade" ] && [ -z "$(_shell::nvim::current_tag "$nv_home")" ] && ! _shell::nvim::bin >/dev/null 2>&1; then
		shell::logger::error "Neovim is not installed: run shell::nvim::install first."
		return "$RETURN_NOT_FOUND"
	fi
	if [ "$method" = "package" ] && [ "$tag_req" != "stable" ]; then
		shell::logger::error "The package manager cannot install '$tag_req'; use --method tarball."
		return "$RETURN_INVALID"
	fi

	if [ "$method" = "package" ]; then
		_shell::nvim::install_package
		return $?
	fi

	_shell::nvim::install_tarball
	rc=$?
	if [ "$rc" -eq "$RETURN_NOT_SUPPORTED" ] && [ "$method" = "auto" ]; then
		if [ "$tag_req" = "stable" ]; then
			shell::logger::warn "The official tarball is not usable here: falling back to the package manager."
			_shell::nvim::install_package
			return $?
		fi
		shell::logger::error "The official tarball of '$tag_req' is not usable here, and the package manager cannot install a pinned version or nightly."
	fi
	return "$rc"
}

# @description Install Neovim (a channel or an exact release) into a user-level prefix, verified and atomic.
#   Idempotent: reports "already up to date" when the target is what is active. Installing an older
#   version is a downgrade and is allowed; the previous version stays on disk for `shell::nvim::rollback`.
#   `stable` is the latest release; `nightly` is replaced in place and compared by checksum.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print the actions without executing them.
# @option -y | --yes Do not ask for confirmation (package fallback).
# @option -v | --verbose Show downloads and checks.
# @option -q | --quiet Print only warnings and errors.
# @option --channel stable|nightly (default: SHELL_NVIM_CHANNEL, stable).
# @option --version A release tag (v0.11.4 or 0.11.4); the same as the positional argument.
# @option --method auto (tarball, then package manager for stable), tarball or package.
# @option --prefix Install under <prefix>/share/shell-nvim and link <prefix>/bin/nvim (default ~/.local).
# @option --no-verify Install without a published checksum (not recommended).
# @option --force Reinstall even when the target is already active.
# @arg $1 string Optional version: stable, nightly or a release tag.
# @exitcode 0 Installed, switched, or already up to date.
# @exitcode 1 Failed (a failed switch is rolled back).
# @exitcode 2 Invalid option, version or prefix.
# @exitcode 3 The version does not exist, or the package manager is missing.
# @exitcode 9 Declined.
# @example
#   shell::nvim::install
#   shell::nvim::install v0.10.4
#   shell::nvim::install -n nightly
#
shell::nvim::install() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Install Neovim (stable, nightly or a release tag) into a user-level prefix, checksum-verified"
		shell::logger::usage "shell::nvim::install [-n] [-y] [-v|-q] [--channel stable|nightly] [--method auto|tarball|package] [--prefix DIR] [--no-verify] [--force] [version]"
		shell::logger::item "version" "stable (default), nightly, or a release tag such as v0.11.4"
		shell::logger::option "-n, --dry-run" "Print the actions without executing them"
		shell::logger::option "-y, --yes" "Do not ask for confirmation"
		shell::logger::option "-v, --verbose" "Show downloads and checks"
		shell::logger::option "-q, --quiet" "Print only warnings and errors"
		shell::logger::option "--method" "auto (default), tarball or package"
		shell::logger::option "--prefix" "Install under <prefix>/share/shell-nvim, link <prefix>/bin/nvim"
		shell::logger::option "--no-verify" "Skip checksum verification (not recommended)"
		shell::logger::option "--force" "Reinstall even when up to date"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::install v0.10.4"
		return "$RETURN_SUCCESS"
	fi
	_shell::nvim::deploy install "$@"
}

# @description Upgrade (or downgrade) an installed Neovim to a channel or an exact release.
#   The same engine and flags as `shell::nvim::install`, but it refuses to run when no Neovim is installed.
#   A failed upgrade restores the previous version; `shell::nvim::rollback` goes back to it later.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print the actions without executing them.
# @option -y | --yes Do not ask for confirmation.
# @option -v | --verbose Show downloads and checks.
# @option -q | --quiet Print only warnings and errors.
# @option --channel stable|nightly.
# @option --method auto, tarball or package.
# @option --prefix Prefix of the toolkit's install.
# @option --no-verify Skip checksum verification (not recommended).
# @option --force Reinstall even when up to date.
# @arg $1 string Optional version: stable (default), nightly or a release tag.
# @exitcode 0 Upgraded, or already up to date.
# @exitcode 1 Failed (rolled back).
# @exitcode 2 Invalid option or version.
# @exitcode 3 Nothing installed, or the version does not exist.
# @example
#   shell::nvim::upgrade
#   shell::nvim::upgrade nightly
#
shell::nvim::upgrade() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Upgrade or downgrade an installed Neovim; a failed upgrade is rolled back"
		shell::logger::usage "shell::nvim::upgrade [-n] [-y] [-v|-q] [--channel stable|nightly] [--method auto|tarball|package] [--prefix DIR] [--no-verify] [--force] [version]"
		shell::logger::option "-n, --dry-run" "Print the actions without executing them"
		shell::logger::option "-y, --yes" "Do not ask for confirmation"
		shell::logger::option "--force" "Reinstall even when up to date"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::upgrade"
		shell::logger::example "shell::nvim::upgrade v0.10.4"
		return "$RETURN_SUCCESS"
	fi
	_shell::nvim::deploy upgrade "$@"
}

# @description Go back to the version that was active before the last install, upgrade or rollback.
#   Rolling back twice returns to where you started. Nothing is downloaded: both versions are on disk.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print the actions without executing them.
# @option -q | --quiet Print only warnings and errors.
# @option --prefix Prefix of the toolkit's install.
# @exitcode 0 Switched.
# @exitcode 1 The previous version did not run (the current one stays active).
# @exitcode 2 Invalid option.
# @exitcode 3 There is no previous version.
# @example
#   shell::nvim::rollback
#
shell::nvim::rollback() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Switch back to the previously active Neovim version"
		shell::logger::usage "shell::nvim::rollback [-n] [-q] [--prefix DIR]"
		shell::logger::option "-n, --dry-run" "Print the actions without executing them"
		shell::logger::option "--prefix" "Prefix of the toolkit's install"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::rollback"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" prefix="" nv_home nv_bin
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--prefix)
			[ "$#" -ge 2 ] || {
				shell::logger::error "--prefix needs a value"
				return "$RETURN_INVALID"
			}
			prefix="$2"
			shift
			;;
		*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		esac
		shift
	done
	_shell::nvim::layout "$prefix"

	local prev cur
	prev=""
	[ -r "$nv_home/previous" ] && IFS= read -r prev <"$nv_home/previous"
	cur="$(_shell::nvim::current_tag "$nv_home")"
	if [ -z "$prev" ] || [ ! -x "$nv_home/versions/$prev/bin/nvim" ]; then
		shell::logger::error "There is no previous Neovim version to go back to (${nv_home}/previous)."
		return "$RETURN_NOT_FOUND"
	fi
	_shell::nvim::info "Rolling back Neovim ${cur:-?} -> $prev"
	if [ "$dry_run" = "true" ]; then
		shell::exec::command -n ln -sfn "versions/$prev" "$nv_home/current"
		return "$RETURN_SUCCESS"
	fi
	_shell::nvim::switch_checked "$prev"
}

# @description List the Neovim versions the toolkit has unpacked, marking the active and previous ones; optionally the releases on GitHub.
# @option -h | --help Show help and return.
# @option --remote List the latest release tags of the Neovim repository (needs git and network).
# @option --prefix Prefix of the toolkit's install.
# @stdout One version per line: `* v0.11.4` (active), `- v0.10.4 (previous)`, `  v0.9.5`.
# @exitcode 0 Success (an empty list is fine).
# @exitcode 1 `--remote`: the tags could not be read.
# @exitcode 2 Invalid option.
# @example
#   shell::nvim::versions
#   shell::nvim::versions --remote
#
shell::nvim::versions() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "List installed Neovim versions (and, with --remote, the releases on GitHub)"
		shell::logger::usage "shell::nvim::versions [--remote] [--prefix DIR]"
		shell::logger::option "--remote" "List the latest release tags of the Neovim repository"
		shell::logger::option "--prefix" "Prefix of the toolkit's install"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::versions"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" prefix="" remote="false" nv_home nv_bin
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--remote) remote="true" ;;
		--prefix)
			[ "$#" -ge 2 ] || {
				shell::logger::error "--prefix needs a value"
				return "$RETURN_INVALID"
			}
			prefix="$2"
			shift
			;;
		*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		esac
		shift
	done
	_shell::nvim::layout "$prefix"

	if [ "$remote" = "true" ]; then
		command -v git >/dev/null 2>&1 || {
			shell::logger::error "git is required for --remote"
			return "$RETURN_NOT_FOUND"
		}
		git ls-remote --tags --refs "$SHELL_NVIM_REPO_URL" 'v[0-9]*' 2>/dev/null |
			sed 's/.*refs\/tags\///' | sort -t. -k1.2,1n -k2,2n -k3,3n | tail -n 20 || return "$RETURN_FAILURE"
		return "$RETURN_SUCCESS"
	fi

	local cur prev="" d name mark
	cur="$(_shell::nvim::current_tag "$nv_home")"
	[ -r "$nv_home/previous" ] && IFS= read -r prev <"$nv_home/previous"
	[ -d "$nv_home/versions" ] || return "$RETURN_SUCCESS"
	# find, not a glob (an unmatched glob is an error in zsh); read line by line so paths may hold spaces.
	while IFS= read -r d; do
		[ -n "$d" ] && [ -d "$d" ] || continue
		name="${d##*/}"
		mark="  $name"
		[ "$name" = "$cur" ] && mark="* $name"
		[ "$name" = "$prev" ] && [ "$name" != "$cur" ] && mark="- $name (previous)"
		printf '%s\n' "$mark"
	done <<EOF
$(find "$nv_home/versions" -mindepth 1 -maxdepth 1 -not -name '.*' 2>/dev/null | sort)
EOF
	return "$RETURN_SUCCESS"
}
