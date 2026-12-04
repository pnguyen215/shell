#!/usr/bin/env bash
# @file nvim/backup.sh
# @brief Backup, restore, export and import of Neovim profiles as timestamped archives.
# @description
#   Two archive shapes, both `.tar.gz`, both created with mode 600 under SHELL_NVIM_BACKUP_DIR (mode 700):
#
#     full     made by `backup::create`: a `manifest` text file plus one inner tar per kind
#              (`config.tar`, `data.tar`, `state.tar`; `cache.tar` on request). Data holds the installed plugins
#              and Mason packages, so it can be large: `--what config` keeps only the config.
#     simple   made by `backup::export` and by the automatic backups of create, clone, rename, delete and
#              restore: one top-level directory (the profile's app name) holding the config.
#
#   Restoring and importing accept both. Archives are untrusted input: member names must be relative with no `..`,
#   links must not point outside the tree, and special files are refused. Extraction happens in a staging
#   directory next to the destination and is moved in with a rename; whatever it replaces is kept until every
#   part is in place, so a failure puts the old profile back. An existing profile is refused unless `--force`,
#   and `--force` archives its config first.

# @internal
# @description Validate an archive and print its first-level entry names (one per line).
#   Refuses absolute members, `..` components, links that point outside the tree and special files.
# @arg $1 string The archive (gzip-compressed or plain tar).
# @stdout First-level names.
# @exitcode 0 Safe.
# @exitcode 1 Not readable as a tar archive.
# @exitcode 2 Unsafe content.
# @example
#   names="$(_shell::nvim::archive_check "$file")" || return $?
#
_shell::nvim::archive_check() {
	local names verbose_list bad
	names="$(tar -tf "${1-}" 2>/dev/null)" || {
		shell::logger::error "Cannot read '${1-}' as a tar archive."
		return "$RETURN_FAILURE"
	}
	[ -n "$names" ] || {
		shell::logger::error "The archive '${1-}' is empty."
		return "$RETURN_FAILURE"
	}
	bad="$(printf '%s\n' "$names" | grep -E '^/|(^|/)\.\.(/|$)' | sed -n '1p')"
	if [ -n "$bad" ]; then
		shell::logger::error "Refusing the archive: unsafe member name '$bad'."
		return "$RETURN_INVALID"
	fi
	verbose_list="$(tar -tvf "$1" 2>/dev/null)" || return "$RETURN_FAILURE"
	bad="$(printf '%s\n' "$verbose_list" | awk '
		/^[cbp]/ { print "special file: " $0; exit }
		/^[lh]/ {
			t = $0
			if (t ~ / -> /) sub(/^.* -> /, "", t); else sub(/^.* link to /, "", t)
			if (t ~ /^\// || t ~ /(^|\/)\.\.(\/|$)/) { print "link outside the tree: " t; exit }
		}')"
	if [ -n "$bad" ]; then
		shell::logger::error "Refusing the archive: $bad"
		return "$RETURN_INVALID"
	fi
	printf '%s\n' "$names" | sed 's|^\./||; s|/.*||' | sed '/^$/d;/^\.$/d' | sort -u
}

# @internal
# @description Print the value of a `key=value` line of a backup manifest.
# @arg $1 string The manifest file.
# @arg $2 string The key.
# @stdout The value.
# @exitcode 0 Always.
# @example
#   app="$(_shell::nvim::manifest_get "$tmp/manifest" appname)"
#
_shell::nvim::manifest_get() {
	sed -n "s/^$2=//p" "$1" 2>/dev/null | sed -n '1p'
}

# @internal
# @description Archive one profile into a full backup. Uses the caller's dry_run, quiet, verbose.
# @arg $1 string Profile name.
# @arg $2 string Kinds, comma or space separated (config data state cache).
# @arg $3 string Output directory.
# @stdout The archive path.
# @exitcode 0 Archived.
# @exitcode 1 A tar step failed.
# @exitcode 3 The profile has no config directory.
# @example
#   _shell::nvim::backup_one work "config data state" "$SHELL_NVIM_BACKUP_DIR"
#
_shell::nvim::backup_one() {
	local profile="$1" kinds="$2" outdir="$3" app stage dest ts n=1 kind src base have="" ver
	app="$(_shell::nvim::appname "$profile")" || return "$RETURN_INVALID"
	_shell::nvim::profile_exists "$profile" || {
		shell::logger::error "Profile '$profile' does not exist."
		return "$RETURN_NOT_FOUND"
	}
	for kind in $(_shell::nvim::words "$kinds"); do
		src="$(_shell::nvim::profile_dir "$profile" "$kind")"
		[ -d "$src" ] && have="$have $kind"
	done
	ts="$(_shell::nvim::timestamp)"
	dest="$outdir/$app-$ts.tar.gz"
	while [ -e "$dest" ]; do
		n=$((n + 1))
		dest="$outdir/$app-$ts-$n.tar.gz"
	done
	if [ "$dry_run" = "true" ]; then
		for kind in $(_shell::nvim::words "$have"); do
			shell::exec::command -n tar -cf "<stage>/$kind.tar" -C "$(_shell::nvim::xdg "$kind")" "$app"
		done
		# shellcheck disable=SC2046 # one member per kind, split on purpose (a plain variable does not split in zsh)
		shell::exec::command -n tar -czf "$dest" -C "<stage>" manifest $(_shell::nvim::words "$have" | sed 's/$/.tar/' | tr '\n' ' ')
		printf '%s\n' "$dest"
		return "$RETURN_SUCCESS"
	fi
	(umask 077 && mkdir -p "$outdir") || return "$RETURN_FAILURE"
	stage="$(mktemp -d "$outdir/.backup.XXXXXX")" || return "$RETURN_FAILURE"
	for kind in $(_shell::nvim::words "$have"); do
		base="$(_shell::nvim::xdg "$kind")"
		_shell::nvim::debug "archiving $kind of $app"
		(umask 077 && tar -cf "$stage/$kind.tar" -C "$base" "$app") || {
			rm -rf "$stage"
			shell::logger::error "Could not archive the $kind directory of '$profile'."
			return "$RETURN_FAILURE"
		}
	done
	ver="$(_shell::nvim::version_of 2>/dev/null)"
	printf 'format=shell-nvim-backup-1\nprofile=%s\nappname=%s\nkinds=%s\ncreated=%s\nnvim=%s\n' \
		"$profile" "$app" "$(printf '%s' "$have" | sed 's/^ //')" "$ts" "${ver:-unknown}" >"$stage/manifest"
	# shellcheck disable=SC2046 # one member per kind, split on purpose
	if (umask 077 && tar -czf "$dest.part" -C "$stage" manifest $(_shell::nvim::words "$have" | sed 's/$/.tar/' | tr '\n' ' ') 2>/dev/null) && mv -f "$dest.part" "$dest"; then
		rm -rf "$stage"
		printf '%s\n' "$dest"
		return "$RETURN_SUCCESS"
	fi
	rm -rf "$stage" "$dest.part"
	shell::logger::error "Could not write the archive $dest"
	return "$RETURN_FAILURE"
}

# @description Back up a profile (or all of them) into timestamped archives: config, data and state by default.
#   Data holds the installed plugins and Mason packages and can be large; `--what config` keeps the config only
#   (plugins come back from the lockfile with `shell::nvim::plugin::restore`).
# @option -h | --help Show help and return.
# @option -n | --dry-run Print the actions and write nothing.
# @option -q | --quiet Print only the archive paths.
# @option -v | --verbose Show each part as it is archived.
# @option --profile Profile (default: the active one).
# @option --all Back up every profile.
# @option --what Parts to include, comma or space separated: config data state cache (default: config data state).
# @option --out Directory for the archives (default SHELL_NVIM_BACKUP_DIR).
# @stdout One archive path per profile.
# @exitcode 0 Archived.
# @exitcode 1 An archive could not be written.
# @exitcode 2 Invalid option, profile or part.
# @exitcode 3 The profile does not exist.
# @example
#   shell::nvim::backup::create --profile work
#   shell::nvim::backup::create --all --what config
#
shell::nvim::backup::create() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Back up a Neovim profile (config, data, state) into a timestamped archive"
		shell::logger::usage "shell::nvim::backup::create [-n] [-q] [--profile P | --all] [--what config,data,state,cache] [--out DIR]"
		shell::logger::option "-n, --dry-run" "Print the actions and write nothing"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--all" "Back up every profile"
		shell::logger::option "--what" "Parts: config data state cache (default: config data state)"
		shell::logger::option "--out" "Directory for the archives"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::backup::create --all --what config"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" all="false" what="config data state" out="$SHELL_NVIM_BACKUP_DIR"
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--profile | --what | --out)
			[ "$#" -ge 2 ] || {
				shell::logger::error "$1 needs a value"
				return "$RETURN_INVALID"
			}
			case "$1" in
			--profile) profile="$2" ;;
			--what) what="$2" ;;
			--out) out="$2" ;;
			esac
			shift
			;;
		--all) all="true" ;;
		*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		esac
		shift
	done
	local kind
	for kind in $(_shell::nvim::words "$what"); do
		case "$kind" in
		config | data | state | cache) ;;
		*)
			shell::logger::error "Unknown part '$kind': choose from config data state cache"
			return "$RETURN_INVALID"
			;;
		esac
	done
	case "$out" in
	/?*) ;;
	*)
		shell::logger::error "--out must be an absolute path"
		return "$RETURN_INVALID"
		;;
	esac
	if [ "$all" = "true" ]; then
		local name rc=0 any="false"
		for name in $(_shell::nvim::list_profiles); do
			any="true"
			_shell::nvim::backup_one "$name" "$what" "$out" || rc=1
		done
		[ "$any" = "true" ] || {
			shell::logger::error "There are no profiles to back up."
			return "$RETURN_NOT_FOUND"
		}
		return "$rc"
	fi
	profile="$(_shell::nvim::resolve_profile "$profile")"
	_shell::nvim::backup_one "$profile" "$what" "$out"
}

# @description List the backup archives, newest last (optionally only those of one profile).
# @option -h | --help Show help and return.
# @option --profile Only the archives of this profile.
# @option --out Directory to look in (default SHELL_NVIM_BACKUP_DIR).
# @stdout `<archive path>  <size in bytes>` per archive.
# @exitcode 0 Success (an empty list is fine).
# @exitcode 2 Invalid option.
# @example
#   shell::nvim::backup::list --profile work
#
shell::nvim::backup::list() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "List the Neovim backup archives"
		shell::logger::usage "shell::nvim::backup::list [--profile P] [--out DIR]"
		shell::logger::option "--profile" "Only the archives of this profile"
		shell::logger::option "--out" "Directory to look in"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::backup::list --profile work"
		return "$RETURN_SUCCESS"
	fi
	local profile="" dir="$SHELL_NVIM_BACKUP_DIR" app="" f
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--profile | --out)
			[ "$#" -ge 2 ] || {
				shell::logger::error "$1 needs a value"
				return "$RETURN_INVALID"
			}
			if [ "$1" = "--profile" ]; then profile="$2"; else dir="$2"; fi
			shift
			;;
		*)
			shell::logger::error "Unknown option: $1"
			return "$RETURN_INVALID"
			;;
		esac
		shift
	done
	[ -z "$profile" ] || app="$(_shell::nvim::appname "$profile")" || return "$RETURN_INVALID"
	[ -d "$dir" ] || return "$RETURN_SUCCESS"
	while IFS= read -r f; do
		[ -n "$f" ] || continue
		if [ -n "$app" ]; then
			printf '%s\n' "${f##*/}" | grep -Eq "^$(printf '%s' "$app" | sed 's/[.]/\\./g')-[0-9]{8}T[0-9]{6}Z(-[0-9A-Za-z._-]+)?\.tar\.gz$" || continue
		fi
		printf '%s  %s\n' "$f" "$(wc -c <"$f" | tr -d ' ')"
	done <<EOF
$(find "$dir" -maxdepth 1 -name '*.tar.gz' 2>/dev/null | sort)
EOF
	return "$RETURN_SUCCESS"
}

# @internal
# @description Move one extracted tree into place: the old one is kept in the staging directory until the caller is done.
#   Records `dest|saved` pairs in the caller's `moved` variable so a failure can put everything back.
# @arg $1 string The extracted directory.
# @arg $2 string Destination path.
# @arg $3 string Staging directory (same file system as the destination).
# @arg $4 string Label for the saved copy.
# @exitcode 0 Moved.
# @exitcode 1 A rename failed (nothing of this step is left half done).
# @example
#   _shell::nvim::swap_in "$stage/nvim" "$cfg" "$stage" config || return 1
#
_shell::nvim::swap_in() {
	local new="$1" dest="$2" stage="$3" label="$4" saved=""
	if [ -e "$dest" ] || [ -L "$dest" ]; then
		saved="$stage/old-$label"
		mv "$dest" "$saved" || return 1
	fi
	if ! mv "$new" "$dest"; then
		[ -n "$saved" ] && mv "$saved" "$dest"
		return 1
	fi
	moved="$moved
$dest|$saved"
	return 0
}

# @description Restore a profile from a backup archive (full or simple), refusing to overwrite without `--force`.
#   `--force` archives the current config first. The archive is checked (no absolute paths, `..`, outside links or
#   special files) and unpacked in a staging directory; if any part fails to move into place, the previous
#   profile is put back. The profile name comes from the archive unless `--profile` renames it.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print what would be restored and change nothing.
# @option -y | --yes Do not ask for confirmation (needed with --force without a terminal).
# @option -q | --quiet Print only warnings and errors.
# @option --profile Restore under this profile name.
# @option --what Parts to restore, comma or space separated (default: every part in the archive).
# @option --force Replace an existing profile after archiving its config.
# @arg $1 string The archive (`.tar.gz`).
# @exitcode 0 Restored.
# @exitcode 1 A step failed (previous state restored).
# @exitcode 2 Invalid option, name or an unsafe archive.
# @exitcode 3 The archive does not exist.
# @exitcode 7 The profile exists and `--force` was not given.
# @exitcode 9 Declined.
# @example
#   shell::nvim::backup::restore ~/.shell-config/backup/nvim/nvim-work-20261204T101500Z.tar.gz
#   shell::nvim::backup::restore --force --what config backup.tar.gz
#
shell::nvim::backup::restore() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Restore a Neovim profile from a backup archive"
		shell::logger::usage "shell::nvim::backup::restore [-n] [-y] [--profile NAME] [--what config,data,state] [--force] <archive>"
		shell::logger::option "-n, --dry-run" "Print what would be restored and change nothing"
		shell::logger::option "--profile" "Restore under this profile name"
		shell::logger::option "--what" "Parts to restore (default: all in the archive)"
		shell::logger::option "--force" "Replace an existing profile after a timestamped backup"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::backup::restore --force backup.tar.gz"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" what="" force="false" archive=""
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--profile | --what)
			[ "$#" -ge 2 ] || {
				shell::logger::error "$1 needs a value"
				return "$RETURN_INVALID"
			}
			if [ "$1" = "--profile" ]; then profile="$2"; else what="$what $2"; fi
			shift
			;;
		--force) force="true" ;;
		-*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		*)
			[ -z "$archive" ] || {
				shell::logger::error "Only one archive can be given."
				return "$RETURN_INVALID"
			}
			archive="$1"
			;;
		esac
		shift
	done
	[ -n "$archive" ] || {
		shell::logger::error "An archive is required."
		return "$RETURN_INVALID"
	}
	[ -f "$archive" ] && [ -r "$archive" ] || {
		shell::logger::error "Archive not found: $archive"
		return "$RETURN_NOT_FOUND"
	}
	local kind
	for kind in $(_shell::nvim::words "$what"); do
		case "$kind" in
		config | data | state | cache) ;;
		*)
			shell::logger::error "Unknown part '$kind': choose from config data state cache"
			return "$RETURN_INVALID"
			;;
		esac
	done
	local names rc
	names="$(_shell::nvim::archive_check "$archive")"
	rc=$?
	[ "$rc" -eq 0 ] || return "$rc"

	# Which shape is it, which profile, which parts?
	local tmp inner_app src_profile avail=""
	tmp="$(mktemp -d "$(shell::os::temp_dir)/shell-nvim-restore.XXXXXX")" || return "$RETURN_FAILURE"
	local full="false"
	if printf '%s\n' "$names" | grep -qx manifest; then
		full="true"
		tar -xf "$archive" -C "$tmp" manifest 2>/dev/null || {
			rm -rf "$tmp"
			return "$RETURN_FAILURE"
		}
		[ "$(_shell::nvim::manifest_get "$tmp/manifest" format)" = "shell-nvim-backup-1" ] || {
			rm -rf "$tmp"
			shell::logger::error "Unsupported backup format in $archive"
			return "$RETURN_INVALID"
		}
		inner_app="$(_shell::nvim::manifest_get "$tmp/manifest" appname)"
		for kind in config data state cache; do
			printf '%s\n' "$names" | grep -qx "$kind.tar" && avail="$avail $kind"
		done
	else
		if [ "$(printf '%s\n' "$names" | wc -l | tr -d ' ')" -ne 1 ]; then
			rm -rf "$tmp"
			shell::logger::error "Not a Neovim backup: expected one top-level directory, found: $(printf '%s' "$names" | tr '\n' ' ')"
			return "$RETURN_INVALID"
		fi
		inner_app="$names"
		avail=" config"
	fi
	src_profile="$(_shell::nvim::profile_name "$inner_app")"
	_shell::nvim::valid_name "$src_profile" || {
		rm -rf "$tmp"
		shell::logger::error "The archive names an invalid profile: '$inner_app'"
		return "$RETURN_INVALID"
	}
	[ -n "$profile" ] || profile="$src_profile"
	local app
	app="$(_shell::nvim::appname "$profile")" || {
		rm -rf "$tmp"
		return "$RETURN_INVALID"
	}
	profile="$(_shell::nvim::profile_name "$profile")"
	local want=""
	if [ -n "$what" ]; then
		for kind in $(_shell::nvim::words "$what"); do
			case "$avail " in *" $kind "*) want="$want $kind" ;; *) shell::logger::warn "The archive has no '$kind' part: skipped." ;; esac
		done
	else
		want="$avail"
	fi
	if [ -z "$(printf '%s' "$want" | tr -d ' ')" ]; then
		rm -rf "$tmp"
		shell::logger::error "Nothing to restore from $archive."
		return "$RETURN_EMPTY"
	fi

	# Refuse or make room before anything is touched.
	local dest base
	for kind in $(_shell::nvim::words "$want"); do
		dest="$(_shell::nvim::profile_dir "$profile" "$kind")"
		if [ "$kind" = "config" ]; then
			_shell::nvim::make_room "$profile" "$force" || {
				rc=$?
				rm -rf "$tmp"
				return "$rc"
			}
		elif [ -e "$dest" ] && [ "$force" != "true" ]; then
			rm -rf "$tmp"
			shell::logger::error "$dest already exists. Use --force to replace it."
			return "$RETURN_EXISTS"
		fi
	done
	_shell::nvim::info "Restoring $(printf '%s' "$want" | sed 's/^ //') of '$profile' ($app) from $archive"
	if [ "$dry_run" = "true" ]; then
		for kind in $(_shell::nvim::words "$want"); do
			shell::exec::command -n tar -xf "$archive" -C "$(_shell::nvim::xdg "$kind")/.nvim-restore.<random>"
			shell::exec::command -n mv "$(_shell::nvim::xdg "$kind")/.nvim-restore.<random>/$inner_app" "$(_shell::nvim::profile_dir "$profile" "$kind")"
		done
		rm -rf "$tmp"
		return "$RETURN_SUCCESS"
	fi

	local stage moved="" failed="false"
	for kind in $(_shell::nvim::words "$want"); do
		base="$(_shell::nvim::xdg "$kind")"
		dest="$(_shell::nvim::profile_dir "$profile" "$kind")"
		mkdir -p "$base" || {
			failed="true"
			break
		}
		stage="$(mktemp -d "$base/.nvim-restore.XXXXXX")" || {
			failed="true"
			break
		}
		if [ "$full" = "true" ]; then
			if ! tar -xf "$archive" -C "$tmp" "$kind.tar" 2>/dev/null || ! _shell::nvim::archive_check "$tmp/$kind.tar" >/dev/null || ! tar -xf "$tmp/$kind.tar" -C "$stage" 2>/dev/null; then
				shell::logger::error "Could not unpack the $kind part."
				rm -rf "$stage"
				failed="true"
				break
			fi
		elif ! tar -xf "$archive" -C "$stage" 2>/dev/null; then
			shell::logger::error "Could not unpack the archive."
			rm -rf "$stage"
			failed="true"
			break
		fi
		if [ ! -d "$stage/$inner_app" ]; then
			shell::logger::error "The $kind part holds no '$inner_app' directory."
			rm -rf "$stage"
			failed="true"
			break
		fi
		# The new tree is swapped in; the replaced one waits in a staging directory until every part is done.
		if ! _shell::nvim::swap_in "$stage/$inner_app" "$dest" "$stage" "$kind"; then
			shell::logger::error "Could not move the $kind part into $dest."
			rm -rf "$stage"
			failed="true"
			break
		fi
		_shell::nvim::debug "restored $kind -> $dest"
	done
	if [ "$failed" = "true" ]; then
		shell::logger::error "Restore failed: putting the previous profile back."
		local pair d s
		while IFS= read -r pair; do
			[ -n "$pair" ] || continue
			d="${pair%%|*}"
			s="${pair#*|}"
			rm -rf "$d"
			[ -n "$s" ] && [ -e "$s" ] && mv "$s" "$d"
		done <<EOF
$moved
EOF
		for kind in $(_shell::nvim::words "$want"); do
			find "$(_shell::nvim::xdg "$kind")" -maxdepth 1 -name '.nvim-restore.*' -exec rm -rf {} + 2>/dev/null
		done
		rm -rf "$tmp"
		return "$RETURN_FAILURE"
	fi
	for kind in $(_shell::nvim::words "$want"); do
		find "$(_shell::nvim::xdg "$kind")" -maxdepth 1 -name '.nvim-restore.*' -exec rm -rf {} + 2>/dev/null
	done
	rm -rf "$tmp"
	_shell::nvim::refresh_aliases
	_shell::nvim::ok "Restored profile '$profile' ($app)."
	return "$RETURN_SUCCESS"
}

# @description Export a profile's config as a portable archive (config only, one top-level directory).
#   Refuses to overwrite an existing file unless `--force`. The archive is mode 600. Import it elsewhere with
#   `shell::nvim::backup::import`.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print the tar command and write nothing.
# @option -q | --quiet Print only the archive path.
# @option --force Overwrite an existing output file.
# @option --no-git Leave out the `.git` directory.
# @arg $1 string Profile name (default: the active one).
# @arg $2 string Output file (default: ./<app name>-<timestamp>.tar.gz).
# @stdout The archive path.
# @exitcode 0 Exported.
# @exitcode 1 The archive could not be written.
# @exitcode 2 Invalid option or name.
# @exitcode 3 The profile does not exist.
# @exitcode 7 The output file exists and `--force` was not given.
# @example
#   shell::nvim::backup::export work work-config.tar.gz
#   shell::nvim::backup::export --no-git
#
shell::nvim::backup::export() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Export a profile's config as a portable .tar.gz"
		shell::logger::usage "shell::nvim::backup::export [-n] [--force] [--no-git] [profile] [file]"
		shell::logger::option "-n, --dry-run" "Print the tar command and write nothing"
		shell::logger::option "--force" "Overwrite an existing output file"
		shell::logger::option "--no-git" "Leave out the .git directory"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::backup::export work work-config.tar.gz"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" force="false" nogit="false" profile="" file=""
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--force) force="true" ;;
		--no-git) nogit="true" ;;
		-*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		*)
			if [ -z "$profile" ]; then profile="$1"; elif [ -z "$file" ]; then file="$1"; else
				shell::logger::error "Too many arguments."
				return "$RETURN_INVALID"
			fi
			;;
		esac
		shift
	done
	profile="$(_shell::nvim::resolve_profile "$profile")"
	local app cfg
	app="$(_shell::nvim::appname "$profile")" || return "$RETURN_INVALID"
	cfg="$(_shell::nvim::profile_dir "$profile" config)"
	_shell::nvim::profile_exists "$profile" || {
		shell::logger::error "Profile '$profile' does not exist."
		return "$RETURN_NOT_FOUND"
	}
	[ -n "$file" ] || file="$PWD/$app-$(_shell::nvim::timestamp).tar.gz"
	if [ -e "$file" ] && [ "$force" != "true" ]; then
		shell::logger::error "$file already exists: use --force to overwrite it."
		return "$RETURN_EXISTS"
	fi
	local -a targs=(-czf "$file.part")
	[ "$nogit" = "true" ] && targs=(${targs[@]+"${targs[@]}"} --exclude=.git)
	targs=(${targs[@]+"${targs[@]}"} -C "${cfg%/*}" "$app")
	if [ "$dry_run" = "true" ]; then
		shell::exec::command -n tar ${targs[@]+"${targs[@]}"}
		printf '%s\n' "$file"
		return "$RETURN_SUCCESS"
	fi
	if (umask 077 && tar ${targs[@]+"${targs[@]}"}) && mv -f "$file.part" "$file"; then
		printf '%s\n' "$file"
		_shell::nvim::info "Exported profile '$profile' to $file"
		return "$RETURN_SUCCESS"
	fi
	rm -f "$file.part"
	shell::logger::error "Could not write $file"
	return "$RETURN_FAILURE"
}

# @description Import a profile's config from an exported (or backup) archive; an existing profile needs `--force`.
#   The same checks and safety net as `shell::nvim::backup::restore`, restricted to the config part. Run
#   `shell::nvim::plugin::restore` afterwards to install the plugins pinned in the imported lockfile.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print what would happen and change nothing.
# @option -y | --yes Do not ask for confirmation (needed with --force without a terminal).
# @option -q | --quiet Print only warnings and errors.
# @option --profile Import under this profile name.
# @option --force Replace an existing profile after archiving its config.
# @arg $1 string The archive.
# @exitcode 0 Imported.
# @exitcode 1 A step failed (previous state restored).
# @exitcode 2 Invalid option, name or an unsafe archive.
# @exitcode 3 The archive does not exist.
# @exitcode 7 The profile exists and `--force` was not given.
# @example
#   shell::nvim::backup::import work-config.tar.gz --profile work2
#
shell::nvim::backup::import() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Import a profile's config from an exported archive"
		shell::logger::usage "shell::nvim::backup::import [-n] [-y] [--profile NAME] [--force] <archive>"
		shell::logger::option "-n, --dry-run" "Print what would happen and change nothing"
		shell::logger::option "--profile" "Import under this profile name"
		shell::logger::option "--force" "Replace an existing profile after a timestamped backup"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::backup::import work-config.tar.gz --profile work2"
		return "$RETURN_SUCCESS"
	fi
	shell::nvim::backup::restore --what config "$@"
}
