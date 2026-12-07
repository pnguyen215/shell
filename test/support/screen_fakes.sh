#!/usr/bin/env bash
# Fake external tools for the screen tests: they log every call to $FAKE_LOG and write tiny "images", so no
# display, no X11/Wayland and no macOS are needed. Source it, then call screen_fakes_install <dir>.
#
# Behaviour switches (environment, read by the fakes):
#   FAKE_FAIL=<tool>      that tool exits 1 with "error" on stderr
#   FAKE_EMPTY=1          capture tools exit 0 but write an empty file
#   FAKE_NOFILE=1         capture tools exit 0 and write nothing (a cancelled native selection)
#   FAKE_SLOP=<x,y,w,h>   what slop / slurp print (default 10,20,300,200); FAKE_SLOP_CANCEL=1 makes them exit 1
#   FAKE_WINID=<id>       what xdotool prints for selectwindow / search (default 0x2a00003)

screen_fakes_install() {
	local dir="$1" tool
	mkdir -p "$dir"
	# capture tools: the output path is the last argument ("png:" prefix removed), or follows -f / -o
	for tool in maim scrot import grim screencapture gnome-screenshot spectacle; do
		cat >"$dir/$tool" <<FAKE
#!/bin/sh
printf '%s\n' "$tool \$*" >>"\$FAKE_LOG"
[ "\${FAKE_FAIL-}" = "$tool" ] && { echo "$tool: error" >&2; exit 1; }
out=""; prev=""
for a; do
	case "\$prev" in -f|-o) [ "$tool" = "gnome-screenshot" -o "$tool" = "spectacle" ] && out="\$a" ;; esac
	prev="\$a"; last="\$a"
done
[ -n "\$out" ] || out="\${last#png:}"
[ -n "\${FAKE_NOFILE-}" ] && exit 0
if [ -n "\${FAKE_EMPTY-}" ]; then : >"\$out"; else printf 'FAKEPNG-%s-%s' "$tool" "\$\$" >"\$out"; fi
exit 0
FAKE
	done
	cat >"$dir/slop" <<'FAKE'
#!/bin/sh
printf 'slop %s\n' "$*" >>"$FAKE_LOG"
[ -n "${FAKE_SLOP_CANCEL-}" ] && exit 1
printf '%s\n' "${FAKE_SLOP:-10,20,300,200}"
FAKE
	cp "$dir/slop" "$dir/slurp"
	sed -i.bak 's/^printf .slop/printf '"'"'slurp/' "$dir/slurp" && rm -f "$dir/slurp.bak"
	cat >"$dir/xdotool" <<'FAKE'
#!/bin/sh
printf 'xdotool %s\n' "$*" >>"$FAKE_LOG"
[ -n "${FAKE_NOWINDOW-}" ] && [ "$1" = "search" ] && exit 0
printf '%s\n' "${FAKE_WINID:-0x2a00003}"
FAKE
	cat >"$dir/xrandr" <<'FAKE'
#!/bin/sh
printf 'xrandr %s\n' "$*" >>"$FAKE_LOG"
cat <<'OUT'
Screen 0: minimum 320 x 200, current 3840 x 1080, maximum 16384 x 16384
HDMI-1 connected 1920x1080+1920+0 (normal left inverted right x axis y axis) 527mm x 296mm
   1920x1080     60.00*+
eDP-1 connected primary 1920x1080+0+0 (normal left inverted right x axis y axis) 344mm x 193mm
   1920x1080     60.00*+
DP-2 disconnected (normal left inverted right x axis y axis)
OUT
FAKE
	cat >"$dir/xclip" <<'FAKE'
#!/bin/sh
printf 'xclip %s\n' "$*" >>"$FAKE_LOG"
exit 0
FAKE
	cat >"$dir/wl-copy" <<'FAKE'
#!/bin/sh
printf 'wl-copy %s\n' "$*" >>"$FAKE_LOG"
cat >/dev/null
exit 0
FAKE
	cat >"$dir/osascript" <<'FAKE'
#!/bin/sh
printf 'osascript %s\n' "$*" >>"$FAKE_LOG"
exit 0
FAKE
	cat >"$dir/magick" <<'FAKE'
#!/bin/sh
printf 'magick %s\n' "$*" >>"$FAKE_LOG"
for a; do last="$a"; done
out="${last#*:}"
printf 'FAKECONVERTED' >"$out"
FAKE
	cat >"$dir/system_profiler" <<'FAKE'
#!/bin/sh
cat <<'OUT'
Graphics/Displays:

    Apple M1:

      Chipset Model: Apple M1
      Type: GPU
      Displays:
        Studio Display:
          Resolution: 5120 x 2880 Retina
          UI Looks like: 2560 x 1440 @ 60.00Hz
          Main Display: Yes
        Color LCD:
          Resolution: 3024 x 1964 Retina
          Mirror: Off
OUT
FAKE
	chmod +x "$dir"/*
}

# screen_env <fakes dir> <log file>: a hermetic PATH and a clean display environment. The PATH holds the fakes and a
# directory of links to the base tools the library needs, and nothing else: a real sips, jq, xclip or ImageMagick on the
# machine running the tests can never leak in.
screen_env() {
	local base="$1/../base" t p
	if [ ! -d "$base" ]; then
		mkdir -p "$base"
		for t in awk sed tr date mktemp cat head tail wc cut grep ls rm mv ln cp mkdir chmod stat id sleep sort basename dirname \
			uname find pgrep pkill kill env bash sh zsh dd test expr tee xargs hostname df du readlink od tput touch uniq nl \
			printf true false git; do
			p="$(command -v "$t" 2>/dev/null)"
			case "$p" in /*) ln -s "$p" "$base/$t" 2>/dev/null ;; esac
		done
	fi
	SCREEN_ORIG_PATH="${SCREEN_ORIG_PATH:-$PATH}"
	PATH="$1:$base"
	export PATH FAKE_LOG="$2"
	unset DISPLAY WAYLAND_DISPLAY XDG_SESSION_TYPE SSH_CONNECTION SSH_TTY FAKE_FAIL FAKE_EMPTY FAKE_NOFILE FAKE_SLOP FAKE_SLOP_CANCEL FAKE_WINID FAKE_NOWINDOW
	: >"$2"
}
