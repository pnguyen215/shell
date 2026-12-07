#!/bin/sh
# Terminal preview of a screenshot (shell::screen::preview, and the preview pane of shell::screen::history::browse).
#
# fzf runs a preview command in a separate process where the library's functions do not exist, so this is a standalone
# POSIX sh script with no dependency on the library.
#
# Usage: preview.sh [--fzf] [--protocol <auto|iterm2|kitty|sixel|symbols|system|none>] <image>
#   --fzf        pane mode: text-safe output sized by FZF_PREVIEW_COLUMNS / FZF_PREVIEW_LINES (chafa or viu symbols);
#                with no such tool, the file's name, size and type. Never uses graphics protocols or a system viewer.
#   (default)    terminal mode: needs a terminal on stderr; picks iTerm2 inline images, kitty, sixel, chafa, viu or imgcat
#                by what the terminal supports, else opens the system viewer. Raw escape sequences are only written to a
#                terminal that is known to understand them.
# Environment: SHELL_SCREEN_PREVIEW_PROTOCOL  same values as --protocol (the option wins).
#              SHELL_SCREEN_PREVIEW_TTY=1     treat stderr as a terminal even when it is not (tests, `script`).
# Exit: 0 shown, 2 not a readable image / bad usage, 3 no way to show an image here.
# Output: everything is written to stderr in terminal mode (stdout stays free for pipelines), to stdout in --fzf mode.

fzf=0
proto="${SHELL_SCREEN_PREVIEW_PROTOCOL:-auto}"
while [ "$#" -gt 0 ]; do
	case "$1" in
	--fzf) fzf=1 ;;
	--protocol)
		[ "$#" -ge 2 ] || {
			echo "preview: --protocol needs a value" >&2
			exit 2
		}
		proto="$2"
		shift
		;;
	--)
		shift
		break
		;;
	-*)
		echo "preview: unknown option: $1" >&2
		exit 2
		;;
	*) break ;;
	esac
	shift
done
file="${1-}"
case "$proto" in auto | iterm2 | kitty | sixel | symbols | system | none) ;; *)
	echo "preview: bad protocol: $proto" >&2
	exit 2
	;;
esac
[ -n "$file" ] && [ -f "$file" ] && [ -r "$file" ] || {
	echo "preview: not a readable file: ${file:-<none>}" >&2
	exit 2
}
# a leading dash must never become an option of the tools below
case "$file" in /*) ;; *) file="./$file" ;; esac

magic="$(od -An -tx1 -N12 "$file" 2>/dev/null | tr -d ' \n')"
case "$magic" in
89504e47* | ffd8ff* | 47494638* | 52494646????????57454250*) ;;
*)
	echo "preview: not an image: $file" >&2
	exit 2
	;;
esac

have() { command -v "$1" >/dev/null 2>&1; }

meta() {
	size="$(wc -c <"$file" | tr -d ' ')"
	echo "$(basename "$file")"
	echo "$size bytes"
	if have file; then file -b -- "$file" | cut -c1-120; fi
}

# --- fzf pane ---------------------------------------------------------------------
if [ "$fzf" -eq 1 ]; then
	cols="${FZF_PREVIEW_COLUMNS:-60}"
	lines="${FZF_PREVIEW_LINES:-20}"
	case "$cols$lines" in *[!0-9]*) cols=60 lines=20 ;; esac
	if [ "$proto" != "none" ] && have chafa; then
		chafa -f symbols -s "${cols}x${lines}" -- "$file" 2>/dev/null && exit 0
	fi
	if [ "$proto" != "none" ] && have viu; then
		viu -w "$cols" -h "$lines" -- "$file" 2>/dev/null && exit 0
	fi
	meta
	exit 0
fi

# --- terminal ---------------------------------------------------------------------
if [ ! -t 2 ] && [ "${SHELL_SCREEN_PREVIEW_TTY-}" != "1" ]; then
	echo "preview: not a terminal; use --fzf for a pane or run it in a terminal" >&2
	exit 3
fi

# What does this terminal understand? (never guess for an escape-sequence protocol)
if [ "$proto" = "auto" ]; then
	proto="symbols"
	if [ -n "${TMUX-}" ] || [ "${TERM-}" = "screen" ] || [ "${TERM_PROGRAM-}" = "tmux" ]; then
		proto="symbols"
	elif [ -n "${KITTY_WINDOW_ID-}" ] || [ "${TERM-}" = "xterm-kitty" ] || [ "${TERM_PROGRAM-}" = "ghostty" ]; then
		proto="kitty"
	elif [ "${TERM_PROGRAM-}" = "iTerm.app" ] || [ "${TERM_PROGRAM-}" = "WezTerm" ] || [ -n "${ITERM_SESSION_ID-}" ]; then
		proto="iterm2"
	else
		case "${TERM-}" in *sixel* | foot* | mlterm*) proto="sixel" ;; esac
	fi
fi

show_symbols() {
	if have chafa; then
		chafa -s "${COLUMNS:-80}x" -- "$file" >&2 && return 0
	fi
	if have viu; then
		viu -w "${COLUMNS:-80}" -- "$file" >&2 && return 0
	fi
	if have imgcat; then
		imgcat "$file" >&2 && return 0
	fi
	return 1
}

show_system() {
	case "${SHELL_OS_TYPE:-$(uname -s)}" in macos | Darwin) mac=1 ;; *) mac=0 ;; esac
	if [ "$mac" -eq 1 ]; then
		if have qlmanage; then
			qlmanage -p "$file" >/dev/null 2>&1 &
			return 0
		fi
		have open && { open -- "$file" && return 0; }
	elif { [ -n "${DISPLAY-}" ] || [ -n "${WAYLAND_DISPLAY-}" ]; } && have xdg-open; then
		xdg-open "$file" >/dev/null 2>&1 && return 0
	fi
	return 1
}

case "$proto" in
none)
	echo "preview: preview is switched off (protocol none)" >&2
	exit 3
	;;
iterm2)
	if have imgcat; then
		imgcat "$file" >&2 && exit 0
	elif have base64; then
		b64="$(base64 <"$file" | tr -d '\n')"
		printf '\033]1337;File=inline=1;preserveAspectRatio=1:%s\007\n' "$b64" >&2
		exit 0
	fi
	;;
kitty)
	if have kitten; then
		kitten icat -- "$file" >&2 && exit 0
	elif have kitty; then
		kitty +kitten icat -- "$file" >&2 && exit 0
	fi
	;;
sixel)
	if have chafa; then
		chafa -f sixel -s "${COLUMNS:-80}x" -- "$file" >&2 && exit 0
	fi
	;;
symbols) show_symbols && exit 0 ;;
system) show_system && exit 0 ;;
esac
# The chosen way is not available: fall back, in order, without ever printing raw escapes.
show_symbols && exit 0
show_system && exit 0
echo "preview: nothing can show an image in this terminal. Install chafa (shell::screen::install chafa), or open: $file" >&2
exit 3
