#!/usr/bin/env bash
# @file nvim/backup.sh
# @brief Backup, restore, export and import of Neovim profiles as timestamped archives.
# @description
#   Two archive shapes, both `.tar.gz`, both created with mode 600 under SHELL_NVIM_BACKUP_DIR (mode 700):
#
#     full     made by `backup::create` and `backup::export`: a `manifest` text file plus one inner tar per part:
#              `config.tar` (the Neovim config with its lockfile), `managed.tar` (feature flags, theme choice, profile
#              definition, registry drop-ins and lockfile snapshots, as listed by the registry's `[backup ...]` entries)
#              and, on request, `data.tar`, `state.tar`, `cache.tar`. Data holds the installed plugins and Mason
#              packages and can be large; the lockfile reinstalls them. Secret-looking files are left out by default.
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
# @description Print the paths (relative to SHELL_CONFIG_DIR) that belong to the `managed` part of a backup: the
#   registry's `[backup ...]` entries that exist (`{profile}` and `{appname}` are replaced). Entries marked
#   `secret = yes` are left out unless secrets are included. Nothing outside SHELL_CONFIG_DIR is ever listed.
# @arg $1 string Profile name.
# @arg $2 string `true` to include secret entries.
# @stdout One relative path per line.
# @exitcode 0 Always.
# @example
#   units="$(_shell::nvim::backup_units work false)"
#
_shell::nvim::backup_units() {
	local profile="$1" secrets="$2" app rec rel secret seen=""
	app="$(_shell::nvim::appname "$profile")" || return 0
	while IFS= read -r rec; do
		[ -n "$rec" ] || continue
		rel="$(_shell::nvim::rec_field "$rec" 3 | sed "s|{profile}|$profile|g; s|{appname}|$app|g")"
		secret="$(_shell::nvim::rec_field "$rec" 4)"
		case "$rel" in
		'' | /* | *..* | *[!A-Za-z0-9._/-]*)
			shell::logger::warn "Backup entry '$(_shell::nvim::rec_field "$rec" 2)': ignoring the path '$rel'."
			continue
			;;
		esac
		if [ "$secret" = "yes" ] && [ "$secrets" != "true" ]; then continue; fi
		[ -e "$SHELL_CONFIG_DIR/$rel" ] && [ ! -L "$SHELL_CONFIG_DIR/$rel" ] || continue
		case "
$seen
" in *"
$rel
"*) continue ;; esac
		seen="$seen
$rel"
		printf '%s\n' "$rel"
	done <<EOF
$(_shell::nvim::registry backup)
EOF
	return 0
}

# @internal
# @description Print the file name patterns that look like secrets (keys, tokens, credentials), one per line. They are
#   passed to tar as `--exclude` unless secrets are included.
# @stdout The patterns.
# @exitcode 0 Always.
# @example
#   _shell::nvim::secret_patterns
#
_shell::nvim::secret_patterns() {
	printf '%s\n' '.env' '.env.*' '*.pem' '*.key' '*.p12' '*.pfx' 'id_rsa*' 'id_ed25519*' 'auth.json' '.netrc' \
		'*[Ss]ecret*' '*[Tt]oken*' '*[Cc]redential*' '*[Aa]pi_key*' '*[Aa]pi-key*'
}

# @internal
# @description Archive one profile into a full backup. Uses the caller's dry_run, quiet, verbose and, when set,
#   `secrets` (`true` keeps secret-looking files) and `no_git` (`true` leaves out `.git`).
# @arg $1 string Profile name.
# @arg $2 string Parts, comma or space separated (config data state cache managed).
# @arg $3 string Output directory.
# @arg $4 string Optional exact file name for the archive (default: <app>-<timestamp>.tar.gz in the directory).
# @stdout The archive path.
# @exitcode 0 Archived.
# @exitcode 1 A tar step failed.
# @exitcode 3 The profile does not exist.
# @exitcode 8 None of the parts exists.
# @example
#   _shell::nvim::backup_one work "config managed" "$SHELL_NVIM_BACKUP_DIR"
#
_shell::nvim::backup_one() {
	local profile="$1" kinds="$2" outdir="$3" dest="${4-}" app stage ts n=1 kind src base have="" ver u units p
	app="$(_shell::nvim::appname "$profile")" || return "$RETURN_INVALID"
	_shell::nvim::profile_exists "$profile" || {
		shell::logger::error "Profile '$profile' does not exist."
		return "$RETURN_NOT_FOUND"
	}
	units="$(_shell::nvim::backup_units "$profile" "${secrets:-false}")"
	for kind in $(_shell::nvim::words "$kinds"); do
		if [ "$kind" = "managed" ]; then
			[ -n "$units" ] && have="$have managed"
			continue
		fi
		src="$(_shell::nvim::profile_dir "$profile" "$kind")"
		[ -d "$src" ] && have="$have $kind"
	done
	if [ -z "$(printf '%s' "$have" | tr -d ' ')" ]; then
		shell::logger::error "Nothing to back up for profile '$profile' (parts: $kinds)."
		return "$RETURN_EMPTY"
	fi
	ts="$(_shell::nvim::timestamp)"
	if [ -z "$dest" ]; then
		dest="$outdir/$app-$ts.tar.gz"
		while [ -e "$dest" ]; do
			n=$((n + 1))
			dest="$outdir/$app-$ts-$n.tar.gz"
		done
	else
		outdir="${dest%/*}"
	fi
	# The registry lock of shell::nvim::project::register is transient state: never archived.
	local -a excl=("--exclude=.lock")
	if [ "${secrets:-false}" != "true" ]; then
		while IFS= read -r p; do
			[ -n "$p" ] && excl+=("--exclude=$p")
		done <<EOF
$(_shell::nvim::secret_patterns)
EOF
	fi
	[ "${no_git:-false}" = "true" ] && excl+=("--exclude=.git")
	local -a unit_args=()
	while IFS= read -r u; do
		[ -n "$u" ] && unit_args+=("$u")
	done <<EOF
$units
EOF
	if [ "$dry_run" = "true" ]; then
		for kind in $(_shell::nvim::words "$have"); do
			if [ "$kind" = "managed" ]; then
				shell::exec::command -n tar -cf "<stage>/managed.tar" ${excl[@]+"${excl[@]}"} -C "$SHELL_CONFIG_DIR" "${unit_args[@]}"
			else
				shell::exec::command -n tar -cf "<stage>/$kind.tar" ${excl[@]+"${excl[@]}"} -C "$(_shell::nvim::xdg "$kind")" "$app"
			fi
		done
		# shellcheck disable=SC2046 # one member per kind, split on purpose (a plain variable does not split in zsh)
		shell::exec::command -n tar -czf "$dest" -C "<stage>" manifest $(_shell::nvim::words "$have" | sed 's/$/.tar/' | tr '\n' ' ')
		printf '%s\n' "$dest"
		return "$RETURN_SUCCESS"
	fi
	(umask 077 && mkdir -p "$outdir") || return "$RETURN_FAILURE"
	stage="$(mktemp -d "$outdir/.backup.XXXXXX")" || return "$RETURN_FAILURE"
	for kind in $(_shell::nvim::words "$have"); do
		_shell::nvim::debug "archiving $kind of $app"
		if [ "$kind" = "managed" ]; then
			(umask 077 && tar -cf "$stage/managed.tar" ${excl[@]+"${excl[@]}"} -C "$SHELL_CONFIG_DIR" "${unit_args[@]}")
		else
			base="$(_shell::nvim::xdg "$kind")"
			(umask 077 && tar -cf "$stage/$kind.tar" ${excl[@]+"${excl[@]}"} -C "$base" "$app")
		fi || {
			rm -rf "$stage"
			shell::logger::error "Could not archive the $kind part of '$profile'."
			return "$RETURN_FAILURE"
		}
	done
	ver="$(_shell::nvim::version_of 2>/dev/null)"
	printf 'format=shell-nvim-backup-1\nprofile=%s\nappname=%s\nkinds=%s\ncreated=%s\nnvim=%s\nos=%s\narch=%s\nhome=%s\nmanaged=%s\nsecrets=%s\n' \
		"$profile" "$app" "$(printf '%s' "$have" | sed 's/^ //')" "$ts" "${ver:-unknown}" "$(shell::os::type)" "$(shell::os::arch)" "$HOME" \
		"$(printf '%s' "$units" | tr '\n' ',' | sed 's/,$//')" "$([ "${secrets:-false}" = "true" ] && printf included || printf excluded)" >"$stage/manifest"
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

# @internal
# @description Delete the oldest archives of an app, keeping the newest N. Only names of the form
#   `<app>-<timestamp>[-n].tar.gz` are considered. Uses the caller's dry_run.
# @arg $1 string App name (for example nvim-work).
# @arg $2 number How many to keep.
# @arg $3 string Directory of the archives.
# @exitcode 0 Done.
# @exitcode 1 A deletion failed.
# @example
#   _shell::nvim::backup_prune nvim-work 5 "$SHELL_NVIM_BACKUP_DIR"
#
_shell::nvim::backup_prune() {
	local app="$1" keep="$2" dir="$3" f list total extra re rc=0
	re="^$(printf '%s' "$app" | sed 's/[.]/\\./g')-[0-9]{8}T[0-9]{6}Z(-[0-9]+)?\\.tar\\.gz\$"
	list="$(find "$dir" -maxdepth 1 -name "$app-*.tar.gz" 2>/dev/null | while IFS= read -r f; do
		printf '%s\n' "${f##*/}" | grep -Eq "$re" && printf '%s\n' "$f"
	done | sed 's/\.tar\.gz$//' | sort | sed 's/$/.tar.gz/')"
	[ -n "$list" ] || return 0
	total="$(printf '%s\n' "$list" | wc -l | tr -d ' ')"
	extra=$((total - keep))
	[ "$extra" -gt 0 ] || return 0
	while IFS= read -r f; do
		[ -n "$f" ] || continue
		if [ "$dry_run" = "true" ]; then
			_shell::nvim::info "[dry-run] would delete the old backup $f"
		else
			rm -f -- "$f" && _shell::nvim::debug "pruned $f" || rc=1
		fi
	done <<EOF
$(printf '%s\n' "$list" | head -n "$extra")
EOF
	return "$rc"
}

# @internal
# @description Let the user pick a backup archive with fzf. The list shows when it was made, which parts it holds and
#   its size; the preview pane shows its manifest and contents.
# @arg $1 string Profile name to filter on (empty: every archive).
# @arg $2 string Directory of the archives.
# @stdout The chosen archive path.
# @exitcode 0 Chosen.
# @exitcode 3 fzf is missing.
# @exitcode 8 There are no archives.
# @exitcode 9 Cancelled.
# @example
#   archive="$(_shell::nvim::backup_pick "" "$SHELL_NVIM_BACKUP_DIR")" || return $?
#
_shell::nvim::backup_pick() {
	local profile="$1" dir="$2" work tab rows f name kinds size sel rc entry
	local -a largs=(--out "$dir")
	[ -n "$profile" ] && largs+=(--profile "$profile")
	entry="$(shell::nvim::backup::list "${largs[@]}")"
	if [ -z "$entry" ]; then
		shell::logger::error "There are no backups in $dir."
		return "$RETURN_EMPTY"
	fi
	shell::dependency::fzf::ensure || return "$RETURN_NOT_FOUND"
	tab="$(printf '\t')"
	work="$(mktemp -d "$(shell::os::temp_dir)/shell-nvim-bk.XXXXXX")" || return "$RETURN_FAILURE"
	printf '#!/bin/sh\nf="$1"\ntar -xzOf "$f" manifest 2>/dev/null\nprintf "\\nContents:\\n"\ntar -tzf "$f" 2>/dev/null | head -40\n' >"$work/preview.sh"
	rows=""
	while IFS= read -r entry; do
		[ -n "$entry" ] || continue
		f="${entry%  *}"
		size="${entry##*  }"
		name="${f##*/}"
		kinds="$(tar -xzOf "$f" manifest 2>/dev/null | sed -n 's/^kinds=//p' | sed -n '1p')"
		[ -n "$kinds" ] || kinds="config"
		rows="$rows
$f$tab$(printf '%-44s' "${name%.tar.gz}") $(printf '%-24s' "$kinds") $size bytes"
	done <<EOF
$(shell::nvim::backup::list "${largs[@]}" | sort -r)
EOF
	sel="$(printf '%s\n' "${rows#?}" | shell::fzf::select --prompt="Backup: " --header="Newest first. The preview shows what is inside." --delimiter="$tab" --with-nth=2.. "--preview=sh $(_shell::conf::sq "$work/preview.sh") {1}" --preview-window="right:55%:wrap" --height=70%)"
	rc=$?
	rm -rf "$work"
	[ "$rc" -eq 0 ] || return "$RETURN_CANCELLED"
	printf '%s\n' "$sel" | cut -f1
}

# @description Back up a profile (or all of them) into timestamped archives: config, managed files (feature flags,
#   theme choice, profile definitions, registry drop-ins, lockfile snapshots) and, on request, data, state and cache.
#   Plugins and Mason packages live in `data` and come back from the lockfile with `shell::nvim::plugin::restore`,
#   so they are left out by default. Files that look like secrets (keys, tokens, credentials, `.env`) are left out
#   unless you pass `--include-secrets`. The set of managed files comes from the registry (`[backup ...]` entries).
# @option -h | --help Show help and return.
# @option -n | --dry-run Print the actions and write nothing.
# @option -q | --quiet Print only the archive paths.
# @option -v | --verbose Show each part as it is archived.
# @option --profile Profile (default: the active one).
# @option --all Back up every profile.
# @option --what Parts, comma or space separated: config managed data state cache (default: config managed).
# @option --out Directory for the archives (default SHELL_NVIM_BACKUP_DIR).
# @option --keep Afterwards keep only the newest N archives of the profile (default SHELL_NVIM_BACKUP_KEEP, 0 = all).
# @option --include-secrets Keep secret-looking files in the archive (the archive is mode 600; protect it).
# @stdout One archive path per profile.
# @exitcode 0 Archived.
# @exitcode 1 An archive could not be written.
# @exitcode 2 Invalid option, profile or part.
# @exitcode 3 The profile does not exist.
# @exitcode 8 None of the requested parts exists.
# @example
#   shell::nvim::backup::create --profile work
#   shell::nvim::backup::create --all --what "config managed data" --keep 5
#
shell::nvim::backup::create() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Back up a Neovim profile (config, feature flags, theme, lockfile, profile definition)"
		shell::logger::usage "shell::nvim::backup::create [-n] [-q] [--profile P | --all] [--what config,managed,data,state,cache] [--out DIR] [--keep N] [--include-secrets]"
		shell::logger::option "-n, --dry-run" "Print the actions and write nothing"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--all" "Back up every profile"
		shell::logger::option "--what" "Parts: config managed data state cache (default: config managed)"
		shell::logger::option "--out" "Directory for the archives"
		shell::logger::option "--keep" "Keep only the newest N archives of the profile afterwards"
		shell::logger::option "--include-secrets" "Keep keys, tokens and credentials in the archive (see the warning)"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::backup::create --all --keep 5"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" all="false" what="config managed" out="$SHELL_NVIM_BACKUP_DIR"
	local keep="${SHELL_NVIM_BACKUP_KEEP:-0}" secrets="false" no_git="false"
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--profile | --what | --out | --keep)
			[ "$#" -ge 2 ] || {
				shell::logger::error "$1 needs a value"
				return "$RETURN_INVALID"
			}
			case "$1" in
			--profile) profile="$2" ;;
			--what) what="$2" ;;
			--out) out="$2" ;;
			--keep) keep="$2" ;;
			esac
			shift
			;;
		--all) all="true" ;;
		--include-secrets) secrets="true" ;;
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
		config | managed | data | state | cache) ;;
		*)
			shell::logger::error "Unknown part '$kind': choose from config managed data state cache"
			return "$RETURN_INVALID"
			;;
		esac
	done
	case "$keep" in
	'' | *[!0-9]*)
		shell::logger::error "--keep needs a number"
		return "$RETURN_INVALID"
		;;
	esac
	case "$out" in
	/?*) ;;
	*)
		shell::logger::error "--out must be an absolute path"
		return "$RETURN_INVALID"
		;;
	esac
	[ "$secrets" = "true" ] && shell::logger::warn "Secrets are included: the archive may hold keys and tokens. Keep it private and do not share it."
	local name rc=0 any="false" archive
	if [ "$all" = "true" ]; then
		for name in $(_shell::nvim::list_profiles); do
			any="true"
			_shell::nvim::backup_one "$name" "$what" "$out" || {
				rc=1
				continue
			}
			[ "$keep" -gt 0 ] && _shell::nvim::backup_prune "$(_shell::nvim::appname "$name")" "$keep" "$out"
		done
		[ "$any" = "true" ] || {
			shell::logger::error "There are no profiles to back up."
			return "$RETURN_NOT_FOUND"
		}
		return "$rc"
	fi
	profile="$(_shell::nvim::resolve_profile "$profile")"
	archive="$(_shell::nvim::backup_one "$profile" "$what" "$out")" || return $?
	printf '%s\n' "$archive"
	[ "$keep" -gt 0 ] && _shell::nvim::backup_prune "$(_shell::nvim::appname "$profile")" "$keep" "$out"
	return "$RETURN_SUCCESS"
}

# @description Delete the oldest backups of a profile (or of all), keeping the newest N. Only archives named
#   `<app>-<timestamp>.tar.gz` in the backup directory are touched.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print what would be deleted.
# @option --profile Profile (default: the active one).
# @option --all Every profile that has backups.
# @option --keep How many to keep (default SHELL_NVIM_BACKUP_KEEP).
# @option --out Directory of the archives (default SHELL_NVIM_BACKUP_DIR).
# @exitcode 0 Done.
# @exitcode 1 A deletion failed.
# @exitcode 2 Invalid option, or no --keep value.
# @example
#   shell::nvim::backup::prune --keep 5 --all
#
shell::nvim::backup::prune() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Delete the oldest Neovim backups, keeping the newest N"
		shell::logger::usage "shell::nvim::backup::prune [-n] [--profile P | --all] --keep N [--out DIR]"
		shell::logger::option "-n, --dry-run" "Print what would be deleted"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--all" "Every profile that has backups"
		shell::logger::option "--keep" "How many to keep"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::backup::prune --all --keep 5"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" all="false" keep="${SHELL_NVIM_BACKUP_KEEP:-0}" out="$SHELL_NVIM_BACKUP_DIR"
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--profile | --keep | --out)
			[ "$#" -ge 2 ] || {
				shell::logger::error "$1 needs a value"
				return "$RETURN_INVALID"
			}
			case "$1" in
			--profile) profile="$2" ;;
			--keep) keep="$2" ;;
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
	case "$keep" in
	'' | *[!0-9]* | 0)
		shell::logger::error "--keep needs a number of at least 1 (or set SHELL_NVIM_BACKUP_KEEP)."
		return "$RETURN_INVALID"
		;;
	esac
	local name rc=0
	if [ "$all" = "true" ]; then
		for name in $(_shell::nvim::list_profiles); do
			_shell::nvim::backup_prune "$(_shell::nvim::appname "$name")" "$keep" "$out" || rc=1
		done
		# Profiles that were deleted still have archives: prune those by name too.
		for name in $(find "$out" -maxdepth 1 -name '*.tar.gz' 2>/dev/null | sed 's|.*/||; s|-[0-9]\{8\}T[0-9]\{6\}Z.*||' | sort -u); do
			_shell::nvim::backup_prune "$name" "$keep" "$out" || rc=1
		done
		return "$rc"
	fi
	profile="$(_shell::nvim::resolve_profile "$profile")"
	_shell::nvim::appname "$profile" >/dev/null || return "$RETURN_INVALID"
	_shell::nvim::backup_prune "$(_shell::nvim::appname "$profile")" "$keep" "$out"
}

# @description List the backup archives, oldest first (optionally only those of one profile). With `--fzf`, pick one
#   from a list that shows what is inside and print its path.
# @option -h | --help Show help and return.
# @option --profile Only the archives of this profile.
# @option --out Directory to look in (default SHELL_NVIM_BACKUP_DIR).
# @option --fzf Pick one with fzf (preview: manifest and contents) and print its path.
# @stdout `<archive path>  <size in bytes>` per archive, or the chosen path with `--fzf`.
# @exitcode 0 Success (an empty list is fine).
# @exitcode 2 Invalid option.
# @exitcode 3 `--fzf` without fzf.
# @exitcode 8 `--fzf` with no archives.
# @exitcode 9 `--fzf` cancelled.
# @example
#   shell::nvim::backup::list --profile work
#   shell::nvim::backup::list --fzf
#
shell::nvim::backup::list() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "List the Neovim backup archives"
		shell::logger::usage "shell::nvim::backup::list [--profile P] [--out DIR] [--fzf]"
		shell::logger::option "--profile" "Only the archives of this profile"
		shell::logger::option "--out" "Directory to look in"
		shell::logger::option "--fzf" "Pick one with a preview and print its path"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::backup::list --profile work"
		return "$RETURN_SUCCESS"
	fi
	local profile="" dir="$SHELL_NVIM_BACKUP_DIR" app="" f pick="false"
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
		--fzf) pick="true" ;;
		*)
			shell::logger::error "Unknown option: $1"
			return "$RETURN_INVALID"
			;;
		esac
		shift
	done
	if [ "$pick" = "true" ]; then
		_shell::nvim::backup_pick "$profile" "$dir"
		return $?
	fi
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
#   With `--force` (or after a yes in `--pick`) the current state (config and managed files) is archived first, so
#   the restore itself can be undone. The archive is checked (no absolute paths, `..`, outside links or special
#   files) and unpacked in a staging directory; if any part fails to move into place, the previous profile is put
#   back. The profile name comes from the archive unless `--profile` renames it. An archive made on another OS or
#   architecture asks for confirmation; config files that mention the old home directory are reported.
#   Afterwards the managed Lua layer is regenerated from the restored feature flags.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print what would be restored and change nothing.
# @option -y | --yes Do not ask for confirmation (needed without a terminal).
# @option -q | --quiet Print only warnings and errors.
# @option --pick Choose the archive with fzf (no archive argument), with a preview of its contents.
# @option --profile Restore under this profile name.
# @option --what Parts to restore, comma or space separated (default: every part in the archive).
# @option --force Replace an existing profile after archiving its current state.
# @option --sync Afterwards run `shell::nvim::plugin::restore` to install the plugins pinned in the lockfile.
# @arg $1 string The archive (`.tar.gz`); not needed with `--pick`.
# @exitcode 0 Restored.
# @exitcode 1 A step failed (previous state restored).
# @exitcode 2 Invalid option, name or an unsafe archive.
# @exitcode 3 The archive does not exist.
# @exitcode 7 The profile exists and `--force` was not given.
# @exitcode 9 Declined.
# @example
#   shell::nvim::backup::restore --pick
#   shell::nvim::backup::restore --force --what config backup.tar.gz
#   shell::nvim::backup::restore --profile copy --sync backup.tar.gz
#
shell::nvim::backup::restore() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Restore a Neovim profile from a backup archive"
		shell::logger::usage "shell::nvim::backup::restore [-n] [-y] [--pick] [--profile NAME] [--what config,managed,data,state] [--force] [--sync] [<archive>]"
		shell::logger::option "-n, --dry-run" "Print what would be restored and change nothing"
		shell::logger::option "--pick" "Choose the archive with fzf"
		shell::logger::option "--profile" "Restore under this profile name"
		shell::logger::option "--what" "Parts to restore (default: all in the archive)"
		shell::logger::option "--force" "Replace an existing profile after a safety backup of the current state"
		shell::logger::option "--sync" "Then install the plugins pinned in the lockfile"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::backup::restore --pick"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" what="" force="false" archive="" pick="false" sync="false" lenient="false"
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
		--pick) pick="true" ;;
		--sync) sync="true" ;;
		--lenient) lenient="true" ;;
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
	local kind rc
	for kind in $(_shell::nvim::words "$what"); do
		case "$kind" in
		config | managed | data | state | cache) ;;
		*)
			shell::logger::error "Unknown part '$kind': choose from config managed data state cache"
			return "$RETURN_INVALID"
			;;
		esac
	done
	if [ -z "$archive" ] && [ "$pick" = "true" ]; then
		archive="$(_shell::nvim::backup_pick "" "$SHELL_NVIM_BACKUP_DIR")"
		rc=$?
		[ "$rc" -eq 0 ] || return "$rc"
	fi
	[ -n "$archive" ] || {
		shell::logger::error "An archive is required (or use --pick)."
		return "$RETURN_INVALID"
	}
	[ -f "$archive" ] && [ -r "$archive" ] || {
		shell::logger::error "Archive not found: $archive"
		return "$RETURN_NOT_FOUND"
	}
	local names
	names="$(_shell::nvim::archive_check "$archive")"
	rc=$?
	[ "$rc" -eq 0 ] || return "$rc"

	# Which shape is it, which profile, which parts?
	local tmp inner_app src_profile avail="" src_os="" src_arch="" src_home="" src_units="" full="false"
	tmp="$(mktemp -d "$(shell::os::temp_dir)/shell-nvim-restore.XXXXXX")" || return "$RETURN_FAILURE"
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
		src_os="$(_shell::nvim::manifest_get "$tmp/manifest" os)"
		src_arch="$(_shell::nvim::manifest_get "$tmp/manifest" arch)"
		src_home="$(_shell::nvim::manifest_get "$tmp/manifest" home)"
		src_units="$(_shell::nvim::manifest_get "$tmp/manifest" managed)"
		for kind in config managed data state cache; do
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
			case "$avail " in
			*" $kind "*) want="$want $kind" ;;
			*) [ "$lenient" = "true" ] || shell::logger::warn "The archive has no '$kind' part: skipped." ;;
			esac
		done
	else
		want="$avail"
	fi
	if [ -z "$(printf '%s' "$want" | tr -d ' ')" ]; then
		rm -rf "$tmp"
		shell::logger::error "Nothing to restore from $archive."
		return "$RETURN_EMPTY"
	fi

	# Where was it made? A different OS or architecture is allowed, after a yes.
	if [ -n "$src_os" ]; then
		if [ "$src_os" != "$(shell::os::type)" ] || { [ -n "$src_arch" ] && [ "$src_arch" != "$(shell::os::arch)" ]; }; then
			shell::logger::warn "This backup was made on $src_os/$src_arch; this machine is $(shell::os::type)/$(shell::os::arch). Compiled plugin parts do not carry over: run shell::nvim::plugin::restore afterwards."
			_shell::nvim::confirm "Restore it anyway?" || {
				rc=$?
				rm -rf "$tmp"
				return "$rc"
			}
		fi
	fi

	# Refuse or make room before anything is touched.
	local dest base cfg
	cfg="$(_shell::nvim::profile_dir "$profile" config)"
	local has_config="false"
	case " $want " in *" config "*) has_config="true" ;; esac
	local cfg_busy="false"
	if [ -d "$cfg" ] && [ -n "$(find "$cfg" -mindepth 1 -maxdepth 1 2>/dev/null | sed -n '1p')" ]; then cfg_busy="true"; fi
	if [ "$pick" = "true" ] && [ "$force" != "true" ] && [ "$has_config" = "true" ] && [ "$cfg_busy" = "true" ]; then
		_shell::nvim::confirm "Profile '$profile' already exists. Replace it? (its current state is archived first)" || {
			rc=$?
			rm -rf "$tmp"
			return "$rc"
		}
		force="true"
	fi
	for kind in $(_shell::nvim::words "$want"); do
		case "$kind" in
		managed) dest="$SHELL_NVIM_PROFILES_DIR/$profile" ;;
		*) dest="$(_shell::nvim::profile_dir "$profile" "$kind")" ;;
		esac
		if [ "$kind" = "config" ]; then
			if [ "$cfg_busy" = "true" ] && [ "$force" != "true" ]; then
				rm -rf "$tmp"
				shell::logger::error "Profile '$profile' already exists ($cfg). Use --force to replace it; its current state is archived first."
				return "$RETURN_EXISTS"
			fi
		elif [ -e "$dest" ] && [ "$force" != "true" ]; then
			rm -rf "$tmp"
			shell::logger::error "$dest already exists. Use --force to replace it."
			return "$RETURN_EXISTS"
		fi
	done
	if [ "$force" = "true" ]; then
		local replacing="false"
		[ "$cfg_busy" = "true" ] && replacing="true"
		[ -e "$SHELL_NVIM_PROFILES_DIR/$profile" ] && replacing="true"
		if [ "$replacing" = "true" ]; then
			_shell::nvim::confirm "Replace the current state of profile '$profile'? It is archived first." || {
				rc=$?
				rm -rf "$tmp"
				return "$rc"
			}
			local safety
			if [ "$dry_run" = "true" ]; then
				_shell::nvim::backup_one "$profile" "config managed" "$SHELL_NVIM_BACKUP_DIR" >/dev/null 2>&1
			else
				safety="$(_shell::nvim::backup_one "$profile" "config managed" "$SHELL_NVIM_BACKUP_DIR")" || {
					rm -rf "$tmp"
					shell::logger::error "Could not back up the current state: nothing was replaced."
					return "$RETURN_FAILURE"
				}
				_shell::nvim::info "Safety backup of the current state: $safety"
			fi
		fi
	fi
	_shell::nvim::info "Restoring $(printf '%s' "$want" | sed 's/^ //') of '$profile' ($app) from $archive"
	if [ "$dry_run" = "true" ]; then
		for kind in $(_shell::nvim::words "$want"); do
			if [ "$kind" = "managed" ]; then
				shell::exec::command -n tar -xf "$archive" -C "$SHELL_CONFIG_DIR/.nvim-restore.<random>"
			else
				shell::exec::command -n tar -xf "$archive" -C "$(_shell::nvim::xdg "$kind")/.nvim-restore.<random>"
				shell::exec::command -n mv "$(_shell::nvim::xdg "$kind")/.nvim-restore.<random>/$inner_app" "$(_shell::nvim::profile_dir "$profile" "$kind")"
			fi
		done
		rm -rf "$tmp"
		return "$RETURN_SUCCESS"
	fi

	local stage moved="" failed="false" u target dest_u i hits
	for kind in $(_shell::nvim::words "$want"); do
		if [ "$kind" = "managed" ]; then
			base="$SHELL_CONFIG_DIR"
		else
			base="$(_shell::nvim::xdg "$kind")"
		fi
		dest="$(_shell::nvim::profile_dir "$profile" "$kind" 2>/dev/null)"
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
		if [ "$kind" = "managed" ]; then
			i=0
			for u in $(printf '%s' "$src_units" | tr ',' ' '); do
				case "$u" in
				'' | /* | *..* | *[!A-Za-z0-9._/-]*)
					shell::logger::warn "Skipping a managed path with unsafe characters: '$u'"
					continue
					;;
				esac
				[ -e "$stage/$u" ] || continue
				target="$u"
				case "$u" in
				nvim/profiles/*) [ "${u##*/}" = "$src_profile" ] && target="${u%/*}/$profile" ;;
				*) [ "${u##*/}" = "$inner_app" ] && target="${u%/*}/$app" ;;
				esac
				dest_u="$SHELL_CONFIG_DIR/$target"
				case "$u" in
				nvim/profiles/* | */"$inner_app") ;;
				*)
					if [ -e "$dest_u" ] && [ "$force" != "true" ]; then
						_shell::nvim::info "Kept the existing $target (use --force to replace it)."
						continue
					fi
					;;
				esac
				mkdir -p "${dest_u%/*}" || {
					failed="true"
					break
				}
				i=$((i + 1))
				if ! _shell::nvim::swap_in "$stage/$u" "$dest_u" "$stage" "m$i"; then
					shell::logger::error "Could not move $u into $dest_u."
					failed="true"
					break
				fi
				_shell::nvim::debug "restored managed $u -> $dest_u"
			done
			[ "$failed" = "true" ] && break
			continue
		fi
		if [ ! -d "$stage/$inner_app" ]; then
			shell::logger::error "The $kind part holds no '$inner_app' directory."
			rm -rf "$stage"
			failed="true"
			break
		fi
		if [ "$kind" = "config" ] && [ -n "$src_home" ] && [ "$src_home" != "$HOME" ]; then
			hits="$(grep -rIlF -- "$src_home" "$stage/$inner_app" 2>/dev/null | sed -n '1,5p')"
			if [ -n "$hits" ]; then
				shell::logger::warn "These config files mention the old home directory $src_home; check them:"
				printf '%s\n' "$hits" | sed "s|^$stage/$inner_app/|    |" >&2
			fi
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
	local k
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
		for k in config data state cache; do
			find "$(_shell::nvim::xdg "$k")" -maxdepth 1 -name '.nvim-restore.*' -exec rm -rf {} + 2>/dev/null
		done
		find "$SHELL_CONFIG_DIR" -maxdepth 1 -name '.nvim-restore.*' -exec rm -rf {} + 2>/dev/null
		rm -rf "$tmp"
		return "$RETURN_FAILURE"
	fi
	for k in config data state cache; do
		find "$(_shell::nvim::xdg "$k")" -maxdepth 1 -name '.nvim-restore.*' -exec rm -rf {} + 2>/dev/null
	done
	find "$SHELL_CONFIG_DIR" -maxdepth 1 -name '.nvim-restore.*' -exec rm -rf {} + 2>/dev/null
	rm -rf "$tmp"
	_shell::nvim::refresh_aliases
	[ -f "$(_shell::nvim::flags_file "$profile")" ] && _shell::nvim::managed_write "$profile"
	_shell::nvim::ok "Restored profile '$profile' ($app)."
	if [ "$sync" = "true" ]; then
		if _shell::nvim::bin >/dev/null 2>&1; then
			shell::nvim::plugin::restore --profile "$profile" || shell::logger::warn "The plugin restore failed: run shell::nvim::plugin::restore --profile $profile when you are online."
		else
			shell::logger::warn "Neovim is not installed yet: run shell::nvim::install, then shell::nvim::plugin::restore --profile $profile."
		fi
	fi
	return "$RETURN_SUCCESS"
}

# @description Export a profile as one portable archive for another machine: the config (with its lockfile) and the
#   managed files (feature flags, theme choice, profile definition, registry drop-ins). Plugins are not included: they come
#   back from the lockfile on import. Secret-looking files are left out unless `--include-secrets`. Refuses to
#   overwrite an existing file unless `--force`. The archive is mode 600. `--simple` writes the older config-only shape
#   (one top-level directory). Import it with `shell::nvim::backup::import`.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print the tar commands and write nothing.
# @option -q | --quiet Print only the archive path.
# @option --force Overwrite an existing output file.
# @option --no-git Leave out the `.git` directory.
# @option --simple Config only, one top-level directory (no managed files).
# @option --include-secrets Keep keys, tokens and credentials in the archive.
# @arg $1 string Profile name (default: the active one).
# @arg $2 string Output file (default: ./<app name>-<timestamp>.tar.gz).
# @stdout The archive path.
# @exitcode 0 Exported.
# @exitcode 1 The archive could not be written.
# @exitcode 2 Invalid option or name.
# @exitcode 3 The profile does not exist.
# @exitcode 7 The output file exists and `--force` was not given.
# @example
#   shell::nvim::backup::export work work-setup.tar.gz
#   shell::nvim::backup::export --no-git --simple
#
shell::nvim::backup::export() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Export a profile as a portable .tar.gz (config, lockfile, feature flags, theme)"
		shell::logger::usage "shell::nvim::backup::export [-n] [--force] [--no-git] [--simple] [--include-secrets] [profile] [file]"
		shell::logger::option "-n, --dry-run" "Print the tar commands and write nothing"
		shell::logger::option "--force" "Overwrite an existing output file"
		shell::logger::option "--no-git" "Leave out the .git directory"
		shell::logger::option "--simple" "Config only, one top-level directory"
		shell::logger::option "--include-secrets" "Keep keys, tokens and credentials in the archive"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::backup::export work work-setup.tar.gz"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" force="false" no_git="false" simple="false" secrets="false" profile="" file=""
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--force) force="true" ;;
		--no-git) no_git="true" ;;
		--simple) simple="true" ;;
		--include-secrets) secrets="true" ;;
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
	case "$file" in /*) ;; *) file="$PWD/$file" ;; esac
	if [ -e "$file" ] && [ "$force" != "true" ]; then
		shell::logger::error "$file already exists: use --force to overwrite it."
		return "$RETURN_EXISTS"
	fi
	[ "$secrets" = "true" ] && shell::logger::warn "Secrets are included: the archive may hold keys and tokens. Keep it private and do not share it."
	if [ "$simple" != "true" ]; then
		if [ "$dry_run" != "true" ]; then rm -f "$file.part"; fi
		local out
		out="$(_shell::nvim::backup_one "$profile" "config managed" "${file%/*}" "$file")" || return $?
		printf '%s\n' "$out"
		[ "$dry_run" = "true" ] || _shell::nvim::info "Exported profile '$profile' to $file"
		return "$RETURN_SUCCESS"
	fi
	local -a targs=(-czf "$file.part")
	[ "$no_git" = "true" ] && targs=(${targs[@]+"${targs[@]}"} --exclude=.git)
	if [ "$secrets" != "true" ]; then
		local p
		while IFS= read -r p; do
			[ -n "$p" ] && targs=(${targs[@]+"${targs[@]}"} "--exclude=$p")
		done <<EOF
$(_shell::nvim::secret_patterns)
EOF
	fi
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

# @description Import a profile on this machine from an exported (or backup) archive: config, lockfile, feature flags,
#   theme choice and profile definition. The checks of `shell::nvim::backup::restore` apply (safe archive, existing
#   profile needs `--force` and is archived first, other OS or architecture asks first, old home paths are reported).
#   Then the plugins pinned in the lockfile are installed headlessly when Neovim is installed (`--no-sync` skips that),
#   which reproduces the environment of the other machine.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print what would happen and change nothing.
# @option -y | --yes Do not ask for confirmation (needed without a terminal).
# @option -q | --quiet Print only warnings and errors.
# @option --profile Import under this profile name.
# @option --force Replace an existing profile after archiving its current state.
# @option --no-sync Do not install the plugins afterwards.
# @arg $1 string The archive.
# @exitcode 0 Imported.
# @exitcode 1 A step failed (previous state restored).
# @exitcode 2 Invalid option, name or an unsafe archive.
# @exitcode 3 The archive does not exist.
# @exitcode 7 The profile exists and `--force` was not given.
# @exitcode 9 Declined.
# @example
#   shell::nvim::backup::import work-setup.tar.gz
#   shell::nvim::backup::import --profile work2 --no-sync work-setup.tar.gz
#
shell::nvim::backup::import() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Import a profile from an exported archive and reinstall its plugins from the lockfile"
		shell::logger::usage "shell::nvim::backup::import [-n] [-y] [--profile NAME] [--force] [--no-sync] <archive>"
		shell::logger::option "-n, --dry-run" "Print what would happen and change nothing"
		shell::logger::option "--profile" "Import under this profile name"
		shell::logger::option "--force" "Replace an existing profile after a safety backup"
		shell::logger::option "--no-sync" "Do not install the plugins afterwards"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::backup::import work-setup.tar.gz"
		return "$RETURN_SUCCESS"
	fi
	local -a pass=()
	local sync="--sync"
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--no-sync) sync="" ;;
		*) pass+=("$1") ;;
		esac
		shift
	done
	shell::nvim::backup::restore --what config --what managed --lenient ${sync:+"$sync"} ${pass[@]+"${pass[@]}"}
}
