#!/usr/bin/env bash
# @file screen/clipboard.sh
# @brief Copy an image to the system clipboard (X11, Wayland, macOS).
# @description
#   The text clipboard helper (shell::clipboard::copy) cannot carry an image, so this module has its own:
#   `xclip -t image/png` on X11 (xsel cannot store images), `wl-copy --type image/png` on Wayland, and on
#   macOS `osascript` reading the PNG into the clipboard (`pbcopy` is text only; `screencapture -c` is
#   not used so that the saved file and the clipboard always hold the same picture). The clipboard always
#   receives a PNG; other formats are converted first.

# @internal
# @description Print the clipboard program for a session.
# @arg $1 string Session.
# @stdout xclip, wl-copy or osascript.
# @exitcode 0 Found.
# @exitcode 3 None is installed.
_shell::screen::clip::tool() {
	local tool
	case "${1-}" in
	macos) tool="osascript" ;;
	x11) tool="xclip" ;;
	wayland) tool="wl-copy" ;;
	*) return "$RETURN_NOT_FOUND" ;;
	esac
	command -v "$tool" >/dev/null 2>&1 || return "$RETURN_NOT_FOUND"
	printf '%s\n' "$tool"
}

# @internal
# @description Escape a path for an AppleScript string literal (backslash and double quote).
# @arg $1 string The path.
# @stdout The escaped path.
# @exitcode 0 Always.
_shell::screen::clip::applescript_escape() {
	printf '%s' "${1-}" | sed 's/\\/\\\\/g; s/"/\\"/g'
}

# @internal
# @description Copy a PNG file to the clipboard.
# @arg $1 string PNG file (absolute).
# @arg $2 string Session.
# @arg $3 string "true" in dry-run mode (print the command, copy nothing).
# @exitcode 0 Copied (or printed).
# @exitcode 3 No clipboard program for this session.
# @exitcode 1 The program failed.
_shell::screen::clip::copy() {
	local file="$1" session="$2" dry="${3-false}" tool esc script
	tool="$(_shell::screen::clip::tool "$session")" || {
		if [ "$dry" = "true" ]; then
			case "$session" in
			macos) tool="osascript" ;;
			x11) tool="xclip" ;;
			wayland) tool="wl-copy" ;;
			esac
		else
			case "$session" in
			x11) shell::logger::error "Copying an image needs xclip on X11 (xsel cannot store images). Run: shell::screen::install" ;;
			wayland) shell::logger::error "Copying an image needs wl-copy (package wl-clipboard). Run: shell::screen::install" ;;
			*) shell::logger::error "No image clipboard program found for $session" ;;
			esac
			return "$RETURN_NOT_FOUND"
		fi
	}
	case "$tool" in
	xclip)
		if [ "$dry" = "true" ]; then
			shell::logger::command_clip "$(_shell::screen::quote xclip -selection clipboard -t image/png -i "$file")"
			return "$RETURN_SUCCESS"
		fi
		xclip -selection clipboard -t image/png -i "$file" >/dev/null 2>&1 || return "$RETURN_FAILURE"
		;;
	wl-copy)
		if [ "$dry" = "true" ]; then
			shell::logger::command_clip "$(_shell::screen::quote wl-copy --type image/png) < $(_shell::screen::quote "$file")"
			return "$RETURN_SUCCESS"
		fi
		wl-copy --type image/png <"$file" >/dev/null 2>&1 || return "$RETURN_FAILURE"
		;;
	osascript)
		esc="$(_shell::screen::clip::applescript_escape "$file")"
		script="set the clipboard to (read (POSIX file \"$esc\") as «class PNGf»)"
		if [ "$dry" = "true" ]; then
			shell::logger::command_clip "$(_shell::screen::quote osascript -e "$script")"
			return "$RETURN_SUCCESS"
		fi
		osascript -e "$script" >/dev/null 2>&1 || return "$RETURN_FAILURE"
		;;
	esac
}

# @description Copy an image file to the clipboard (as PNG; JPG and WebP are converted first).
# @option -h | --help Show help and return.
# @option -n | --dry-run Print the command instead of running it.
# @arg $1 string Image file.
# @exitcode 0 Copied.
# @exitcode 2 Missing or unreadable file.
# @exitcode 3 No clipboard program (or converter) is installed.
# @exitcode 4 No display.
# @example
#   shell::screen::clipboard::copy ~/Pictures/shot.png
#
shell::screen::clipboard::copy() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Copy an image to the clipboard"
		shell::logger::usage "shell::screen::clipboard::copy [-n] <image>"
		shell::logger::option "-n, --dry-run" "Print the command instead of running it"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::screen::clipboard::copy ~/Pictures/shot.png"
		return "$RETURN_SUCCESS"
	fi
	local dry="false"
	if [ "${1-}" = "-n" ] || [ "${1-}" = "--dry-run" ]; then
		dry="true"
		shift
	fi
	local file="${1-}" session work png rc tool im
	if [ -z "$file" ] || [ ! -r "$file" ] || [ ! -f "$file" ]; then
		shell::logger::error "Not a readable image file: ${file:-<none>}"
		return "$RETURN_INVALID"
	fi
	case "$file" in
	/*) ;;
	*) file="$PWD/$file" ;;
	esac
	_shell::screen::valid::path "$file" || return $?
	session="$(_shell::screen::session)"
	_shell::screen::require_display "$session" || return $?
	png="$file"
	case "$(_shell::screen::ext_format "$file")" in
	jpg | webp)
		tool="$(_shell::screen::converter png)" || {
			shell::logger::error "Converting to PNG for the clipboard needs ImageMagick, sips or ffmpeg. Run: shell::screen::install"
			return "$RETURN_NOT_FOUND"
		}
		if [ "$dry" = "true" ]; then
			_shell::screen::say "The image would be converted to PNG with $tool first"
		else
			work="$(umask 077 && mktemp -d "$(shell::os::temp_dir)/shell-screen.XXXXXX")" || return "$RETURN_FAILURE"
			png="$work/clip.png"
			im="jpeg"
			[ "$(_shell::screen::ext_format "$file")" = "webp" ] && im="webp"
			case "$tool" in
			magick | convert) "$tool" "$im:$file" "png:$png" >/dev/null 2>&1 ;;
			sips) sips -s format png "$file" --out "$png" >/dev/null 2>&1 ;;
			ffmpeg) ffmpeg -v error -y -i "$file" -f image2 -c:v png "$png" >/dev/null 2>&1 ;;
			esac
			[ -s "$png" ] || {
				rm -rf -- "$work"
				shell::logger::error "Could not convert $file to PNG"
				return "$RETURN_FAILURE"
			}
		fi
		;;
	esac
	_shell::screen::clip::copy "$png" "$session" "$dry"
	rc=$?
	[ -n "${work-}" ] && rm -rf -- "$work"
	if [ "$rc" -eq 0 ] && [ "$dry" != "true" ]; then
		_shell::screen::ok "Copied to the clipboard"
	elif [ "$rc" -ne 0 ] && [ "$rc" -ne "$RETURN_NOT_FOUND" ]; then
		shell::logger::error "The clipboard program failed"
	fi
	return "$rc"
}
