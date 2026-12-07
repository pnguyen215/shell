#!/usr/bin/env bash
# @file screen/util.sh
# @brief Shared helpers of the screenshot module: messages, validation, file names, output files, conversion.
# @description
#   stdout of every public capture function carries the final file path and nothing else, so the
#   module's own messages go to stderr (`_shell::screen::say`, `_shell::screen::ok`). Files are created
#   with a restrictive umask. Values that reach a tool (paths, formats, geometry, ids, delays) are
#   validated here first; nothing is ever passed to `eval`.

# @internal
# @description Print an informational message on stderr (the logger's info goes to stdout).
# @arg $@ string The message.
# @exitcode 0 Always.
_shell::screen::say() {
	shell::logger::info "$@" >&2
}

# @internal
# @description Print a success message on stderr.
# @arg $@ string The message.
# @exitcode 0 Always.
_shell::screen::ok() {
	shell::logger::success "$@" >&2
}

# @internal
# @description Print an argv as one shell-quoted line (dry-run output).
# @arg $@ string The words.
# @stdout The quoted command.
# @exitcode 0 Always.
_shell::screen::quote() {
	local word out=""
	for word in "$@"; do
		out="${out:+$out }$(printf '%q' "$word")"
	done
	printf '%s\n' "$out"
}

# @internal
# @description Tell whether a value is a non-negative integer.
# @arg $1 string The value.
# @exitcode 0 It is.
# @exitcode 1 It is not.
_shell::screen::valid::uint() {
	case "${1-}" in
	'' | *[!0-9]*) return "$RETURN_FAILURE" ;;
	esac
	return "$RETURN_SUCCESS"
}

# @internal
# @description Validate a delay in seconds (0 to SHELL_SCREEN_MAX_DELAY).
# @arg $1 string The delay.
# @exitcode 0 Valid.
# @exitcode 2 Not a number, negative, or too large.
_shell::screen::valid::delay() {
	if ! _shell::screen::valid::uint "${1-}" || [ "${#1}" -gt 5 ] || [ "$1" -gt "$SHELL_SCREEN_MAX_DELAY" ]; then
		shell::logger::error "Invalid delay '${1-}': use whole seconds from 0 to $SHELL_SCREEN_MAX_DELAY"
		return "$RETURN_INVALID"
	fi
}

# @internal
# @description Validate a region geometry `x,y,width,height`: four integers, width and height above zero.
# @arg $1 string The geometry.
# @exitcode 0 Valid.
# @exitcode 2 Malformed or zero-sized.
_shell::screen::valid::geometry() {
	if ! printf '%s\n' "${1-}" | awk -F, 'NF == 4 && $1 ~ /^[0-9]+$/ && $2 ~ /^[0-9]+$/ && $3 ~ /^[0-9]+$/ && $4 ~ /^[0-9]+$/ && $3 + 0 > 0 && $4 + 0 > 0 { ok = 1 } END { exit ok ? 0 : 1 }'; then
		shell::logger::error "Invalid region '${1-}': use x,y,width,height with whole numbers and a width and height above zero"
		return "$RETURN_INVALID"
	fi
}

# @internal
# @description Validate a window id: decimal or 0x-prefixed hexadecimal.
# @arg $1 string The id.
# @exitcode 0 Valid.
# @exitcode 2 Not an id.
_shell::screen::valid::window_id() {
	local id="${1-}" hex
	case "$id" in
	'') ;;
	0x*)
		hex="${id#0x}"
		case "$hex" in
		'' | *[!0-9a-fA-F]*) ;;
		*) return "$RETURN_SUCCESS" ;;
		esac
		;;
	*[!0-9]*) ;;
	*) return "$RETURN_SUCCESS" ;;
	esac
	shell::logger::error "Invalid window id '$id': use a decimal number or 0x<hex>"
	return "$RETURN_INVALID"
}

# @internal
# @description Normalise and validate an image format: png, jpg (jpeg), webp.
# @arg $1 string The format, any case.
# @stdout png, jpg or webp.
# @exitcode 0 Valid.
# @exitcode 2 Unsupported.
_shell::screen::valid::format() {
	local f
	f="$(printf '%s' "${1-}" | tr '[:upper:]' '[:lower:]')"
	case "$f" in
	png | webp) printf '%s\n' "$f" ;;
	jpg | jpeg) printf 'jpg\n' ;;
	*)
		shell::logger::error "Unsupported format '${1-}': use png, jpg or webp"
		return "$RETURN_INVALID"
		;;
	esac
}

# @internal
# @description Validate an image quality, 1 to 100.
# @arg $1 string The quality.
# @exitcode 0 Valid.
# @exitcode 2 Not 1-100.
_shell::screen::valid::quality() {
	if ! _shell::screen::valid::uint "${1-}" || [ "${#1}" -gt 3 ] || [ "$1" -lt 1 ] || [ "$1" -gt 100 ]; then
		shell::logger::error "Invalid quality '${1-}': use 1 to 100"
		return "$RETURN_INVALID"
	fi
}

# @internal
# @description Refuse a path that cannot be stored in the history index (tab or line break) or is empty.
# @arg $1 string The path.
# @exitcode 0 Acceptable.
# @exitcode 2 Not acceptable.
_shell::screen::valid::path() {
	local tab nl
	tab=$'\t'
	nl=$'\n'
	case "${1-}" in
	'' | *"$tab"* | *"$nl"*)
		shell::logger::error "Invalid path: it is empty or contains a tab or line break"
		return "$RETURN_INVALID"
		;;
	esac
}

# @internal
# @description Print the image format an output file name asks for, from its extension (png, jpg, webp), or nothing.
# @arg $1 string File name.
# @stdout The format, or nothing.
# @exitcode 0 Always.
_shell::screen::ext_format() {
	local ext
	case "${1-}" in
	*.*) ext="${1##*.}" ;;
	*) return "$RETURN_SUCCESS" ;;
	esac
	ext="$(printf '%s' "$ext" | tr '[:upper:]' '[:lower:]')"
	case "$ext" in
	png | webp) printf '%s\n' "$ext" ;;
	jpg | jpeg) printf 'jpg\n' ;;
	esac
}

# @internal
# @description Expand a file name template and make it safe as a file name.
#   Tokens: `{mode}` (full, region, window, monitor), `{monitor}` (monitor index or `all`), `{n}` (a counter,
#   resolved by _shell::screen::unique), plus every strftime field (`%Y%m%d-%H%M%S`). Characters outside
#   letters, digits and `._+=,@-` and space become `_`; leading dots and dashes are removed.
# @arg $1 string Template.
# @arg $2 string Mode.
# @arg $3 string Monitor.
# @stdout The file name stem (no extension).
# @exitcode 0 A name was produced.
# @exitcode 2 The template is empty or yields an empty name.
# @example
#   _shell::screen::filename 'screenshot-%Y%m%d-%H%M%S' full all
#
_shell::screen::filename() {
	local tpl="$1" mode="$2" mon="$3" name
	tpl="${tpl//\{mode\}/$mode}"
	tpl="${tpl//\{monitor\}/$mon}"
	tpl="${tpl//\{n\}/@N@}"
	# strftime knows no braces, and a leading '-' would be read as an option by date.
	case "$tpl" in
	-*) tpl="_$tpl" ;;
	esac
	name="$(date +"$tpl" 2>/dev/null)" || name=""
	name="$(printf '%s' "$name" | tr -c 'A-Za-z0-9._+=,@ -' '_' | sed 's/^[.-]*//')"
	if [ -z "$name" ]; then
		shell::logger::error "The file name template '$tpl' gives an empty name"
		return "$RETURN_INVALID"
	fi
	printf '%s\n' "$name"
}

# @internal
# @description Make a path unique: with a `@N@` counter token, replace it by the first free number; otherwise
#   append `-1`, `-2`, ... before the extension while the file exists. With force the path is kept.
# @arg $1 string Directory.
# @arg $2 string File name stem (may contain @N@).
# @arg $3 string Extension without the dot.
# @arg $4 string "true" to allow overwriting.
# @stdout The full path.
# @exitcode 0 A free path was found.
# @exitcode 1 No free name within 9999 tries.
_shell::screen::unique() {
	local dir="$1" stem="$2" ext="$3" force="${4-false}" n=1 cand
	case "$stem" in
	*@N@*)
		while [ "$n" -le 9999 ]; do
			cand="$dir/${stem//@N@/$n}.$ext"
			if [ "$force" = "true" ] || [ ! -e "$cand" ]; then
				printf '%s\n' "$cand"
				return "$RETURN_SUCCESS"
			fi
			n=$((n + 1))
		done
		return "$RETURN_FAILURE"
		;;
	esac
	cand="$dir/$stem.$ext"
	if [ "$force" = "true" ] || [ ! -e "$cand" ]; then
		printf '%s\n' "$cand"
		return "$RETURN_SUCCESS"
	fi
	while [ "$n" -le 9999 ]; do
		cand="$dir/$stem-$n.$ext"
		[ ! -e "$cand" ] && {
			printf '%s\n' "$cand"
			return "$RETURN_SUCCESS"
		}
		n=$((n + 1))
	done
	return "$RETURN_FAILURE"
}

# @internal
# @description Print the default output directory: the configured one, else ~/Pictures/Screenshots when it
#   exists, else ~/Pictures when it exists, else the current directory.
# @stdout The directory.
# @exitcode 0 Always.
_shell::screen::default_dir() {
	local dir
	dir="$(_shell::screen::config::get dir)"
	if [ -z "$dir" ]; then
		if [ -d "$HOME/Pictures/Screenshots" ]; then
			dir="$HOME/Pictures/Screenshots"
		elif [ -d "$HOME/Pictures" ]; then
			dir="$HOME/Pictures"
		else
			dir="$PWD"
		fi
	fi
	printf '%s\n' "$dir"
}

# @internal
# @description Work out where a screenshot goes.
#   An output ending in `/` or naming an existing directory is a directory (created when missing; the file name
#   comes from the template). Anything else is a file name; its extension may set the format. The path is made
#   absolute, so it never starts with `-`. An explicit file that exists is refused unless force is set.
# @arg $1 string Output (file or directory), or empty for the default directory.
# @arg $2 string Format given on the command line, or empty.
# @arg $3 string Mode.
# @arg $4 string Monitor.
# @arg $5 string "true" to overwrite.
# @arg $6 string "create" to create a missing directory; anything else only checks.
# @stdout Two lines: the final path, then the format.
# @exitcode 0 A path was chosen.
# @exitcode 2 Invalid path or format conflict.
# @exitcode 6 The directory cannot be created or written.
# @exitcode 7 An explicit file exists and force was not given.
# @example
#   _shell::screen::dest "" "" full all false
#
_shell::screen::dest() {
	local out="$1" fmt="$2" mode="$3" mon="$4" force="$5" create="${6-}" dir base="" stem extfmt target tpl
	if [ -z "$out" ]; then
		dir="$(_shell::screen::default_dir)"
	else
		case "$out" in
		*/)
			dir="${out%/}"
			[ -n "$dir" ] || dir="/"
			;;
		*)
			if [ -d "$out" ]; then
				dir="$out"
			else
				case "$out" in
				*/*) dir="${out%/*}" ;;
				*) dir="." ;;
				esac
				[ -n "$dir" ] || dir="/"
				base="${out##*/}"
			fi
			;;
		esac
	fi
	case "$dir" in
	/*) ;;
	.) dir="$PWD" ;;
	./*) dir="$PWD/${dir#./}" ;;
	*) dir="$PWD/$dir" ;;
	esac
	if [ ! -d "$dir" ] && [ "$create" = "create" ]; then
		if ! (umask 077 && mkdir -p -- "$dir") 2>/dev/null; then
			shell::logger::error "Cannot create the output directory: $dir"
			return "$RETURN_PERMISSION_DENIED"
		fi
	fi
	if [ -d "$dir" ] && [ ! -w "$dir" ]; then
		shell::logger::error "The output directory is not writable: $dir"
		return "$RETURN_PERMISSION_DENIED"
	fi

	if [ -n "$base" ]; then
		extfmt="$(_shell::screen::ext_format "$base")"
		if [ -n "$extfmt" ] && [ -n "$fmt" ] && [ "$extfmt" != "$fmt" ]; then
			shell::logger::error "The file name says $extfmt but --format says $fmt"
			return "$RETURN_INVALID"
		fi
		[ -n "$fmt" ] || fmt="$extfmt"
		[ -n "$fmt" ] || fmt="$(_shell::screen::config::get format)"
		if [ -n "$extfmt" ]; then
			stem="${base%.*}"
		else
			stem="$base"
		fi
		# The path is absolute, so a leading dash is harmless here; leading dots (hidden files) are not wanted.
		stem="$(printf '%s' "$stem" | tr -c 'A-Za-z0-9._+=,@ -' '_' | sed 's/^\.*//')"
		if [ -z "$stem" ]; then
			shell::logger::error "Invalid output file name: $out"
			return "$RETURN_INVALID"
		fi
		target="$dir/$stem.$fmt"
		if [ -e "$target" ] && [ "$force" != "true" ]; then
			shell::logger::error "$target already exists (use --force to overwrite it)"
			return "$RETURN_EXISTS"
		fi
	else
		[ -n "$fmt" ] || fmt="$(_shell::screen::config::get format)"
		tpl="$(_shell::screen::config::get template)"
		stem="$(_shell::screen::filename "$tpl" "$mode" "$mon")" || return $?
		target="$(_shell::screen::unique "$dir" "$stem" "$fmt" "$force")" || {
			shell::logger::error "No free file name in $dir"
			return "$RETURN_FAILURE"
		}
	fi
	_shell::screen::valid::path "$target" || return $?
	printf '%s\n%s\n' "$target" "$fmt"
}

# @internal
# @description Check where a screenshot would go (same rules as _shell::screen::dest) without creating anything.
# @arg $1 string Output, or empty.
# @arg $2 string Format, or empty.
# @arg $3 string Mode.
# @arg $4 string Monitor label.
# @arg $5 string "true" to overwrite.
# @stdout Two lines: the path and the format.
# @exitcode 0 The location is usable.
# @exitcode 2 Invalid.
# @exitcode 6 Not writable.
# @exitcode 7 An explicit file exists.
_shell::screen::dest_check() {
	_shell::screen::dest "$1" "$2" "$3" "$4" "$5" check
}

# @internal
# @description Pick the program that converts between image formats: magick, convert, sips (png/jpg only), ffmpeg,
#   cwebp (to webp, from png/jpg).
# @arg $1 string Target format: png, jpg or webp.
# @arg $2 string Source format (default png).
# @stdout The program name.
# @exitcode 0 One was found.
# @exitcode 3 None can do it.
_shell::screen::converter() {
	local fmt="$1" from="${2:-png}" tool
	for tool in magick convert sips ffmpeg cwebp; do
		command -v "$tool" >/dev/null 2>&1 || continue
		case "$tool" in
		sips)
			[ "$fmt" = "webp" ] && continue
			[ "$from" = "webp" ] && continue
			;;
		cwebp)
			[ "$fmt" = "webp" ] || continue
			[ "$from" = "webp" ] && continue
			;;
		esac
		printf '%s\n' "$tool"
		return "$RETURN_SUCCESS"
	done
	return "$RETURN_NOT_FOUND"
}

# @internal
# @description Convert an image between PNG, JPG and WebP with the first available tool. The files must have safe names
#   (this module copies user files into a private directory first); ImageMagick gets explicit format prefixes.
# @arg $1 string Source file.
# @arg $2 string Destination file.
# @arg $3 string Target format: png, jpg or webp.
# @arg $4 string Quality 1-100.
# @arg $5 string Source format (default png).
# @exitcode 0 Converted.
# @exitcode 3 No tool can write the format.
# @exitcode 1 The tool failed or wrote nothing.
# @example
#   _shell::screen::convert "$work/in.png" "$work/out.jpg" jpg 85 png
#
_shell::screen::convert() {
	local src="$1" dst="$2" fmt="$3" quality="$4" from="${5:-png}" tool in_im out_im
	tool="$(_shell::screen::converter "$fmt" "$from")" || {
		shell::logger::error "Cannot convert $from to $fmt: no converter found (install ImageMagick: shell::screen::install import)"
		return "$RETURN_NOT_FOUND"
	}
	in_im="$(_shell::screen::coder "$from")"
	out_im="$(_shell::screen::coder "$fmt")"
	case "$tool" in
	magick | convert) "$tool" "$in_im:$src" -quality "$quality" "$out_im:$dst" >/dev/null 2>&1 ;;
	sips) sips -s format "$out_im" -s formatOptions "$quality" "$src" --out "$dst" >/dev/null 2>&1 ;;
	ffmpeg)
		case "$fmt" in
		webp) ffmpeg -v error -y -i "$src" -quality "$quality" -f webp "$dst" >/dev/null 2>&1 ;;
		jpg) ffmpeg -v error -y -i "$src" -q:v "$(((100 - quality) * 29 / 100 + 2))" -f mjpeg "$dst" >/dev/null 2>&1 ;;
		*) ffmpeg -v error -y -i "$src" -f image2 -c:v png "$dst" >/dev/null 2>&1 ;;
		esac
		;;
	cwebp) cwebp -quiet -q "$quality" -- "$src" -o "$dst" >/dev/null 2>&1 ;;
	esac
	if [ ! -s "$dst" ]; then
		shell::logger::error "Conversion to $fmt with $tool failed"
		return "$RETURN_FAILURE"
	fi
}

# @internal
# @description Convert a PNG capture to another format (the capture pipeline's step).
# @arg $1 string Source PNG.
# @arg $2 string Destination.
# @arg $3 string Format: jpg or webp.
# @arg $4 string Quality 1-100.
# @exitcode 0 Converted.
# @exitcode 3 No tool can write the format.
# @exitcode 1 The tool failed.
_shell::screen::convert_png() {
	_shell::screen::convert "$1" "$2" "$3" "$4" png
}

# @internal
# @description Move a finished file into its destination atomically and never over an existing file.
#   The bytes are copied to a hidden temporary file in the destination directory (same file system), then
#   hard-linked to the final name (which fails when the name exists) and the temporary name is removed. With
#   force the temporary file is renamed over the destination.
# @arg $1 string Source file.
# @arg $2 string Destination path (absolute).
# @arg $3 string "true" to overwrite.
# @exitcode 0 Installed.
# @exitcode 1 Writing failed (disk full, permissions).
# @exitcode 7 The destination appeared meanwhile and force was not given.
_shell::screen::install_file() {
	local src="$1" dst="$2" force="${3-false}" dir tmp
	dir="${dst%/*}"
	tmp="$(umask 077 && mktemp "$dir/.shell-screen.XXXXXX")" || {
		shell::logger::error "Cannot create a file in $dir"
		return "$RETURN_FAILURE"
	}
	if ! (umask 077 && cat -- "$src" >"$tmp") 2>/dev/null; then
		rm -f -- "$tmp"
		shell::logger::error "Cannot write to $dir (disk full or no permission)"
		return "$RETURN_FAILURE"
	fi
	if [ "$force" = "true" ]; then
		mv -f -- "$tmp" "$dst" || {
			rm -f -- "$tmp"
			return "$RETURN_FAILURE"
		}
		return "$RETURN_SUCCESS"
	fi
	if ln -- "$tmp" "$dst" 2>/dev/null; then
		rm -f -- "$tmp"
		return "$RETURN_SUCCESS"
	fi
	if [ -e "$dst" ]; then
		rm -f -- "$tmp"
		shell::logger::error "$dst appeared while saving; nothing was overwritten"
		return "$RETURN_EXISTS"
	fi
	# No hard links on this file system: rename (atomic) after the existence check.
	mv -- "$tmp" "$dst" 2>/dev/null || {
		rm -f -- "$tmp"
		return "$RETURN_FAILURE"
	}
}

# @internal
# @description Count down on stderr before a capture. On a terminal the line is rewritten in place.
# @arg $1 string Seconds (already validated).
# @exitcode 0 The delay has passed.
_shell::screen::countdown() {
	local n="$1"
	while [ "$n" -gt 0 ]; do
		if [ -t 2 ]; then
			printf '\rCapturing in %s s... ' "$n" >&2
		else
			printf 'Capturing in %s s...\n' "$n" >&2
		fi
		sleep 1
		n=$((n - 1))
	done
	[ -t 2 ] && printf '\r\033[K' >&2
	return "$RETURN_SUCCESS"
}
