#!/usr/bin/env bash
# shell::screen::capture*: the command each mode builds, output paths and names, formats, delay, clipboard,
# cancellation and the failure cases, all with fake tools (no display needed).
. "${SHELL_TEST_ROOT:?run tests through test/run_tests.sh (make test), never directly}/test/lib.sh"
t_setup
. "$SHELL_TEST_ROOT/test/support/screen_fakes.sh"

FAKES="$T_HOME/fakes"
LOG="$T_HOME/fake.log"
OUT="$T_HOME/shots"
screen_fakes_install "$FAKES"
screen_env "$FAKES" "$LOG"
SHELL_OS_TYPE=linux
export DISPLAY=:0
export SHELL_SCREEN_DIR="$T_HOME/cfg/screen"
SHELL_SCREEN_CONFIG_FILE="$SHELL_SCREEN_DIR/screen.conf"

log() { cat "$LOG"; }
reset_log() { : >"$LOG"; }

# --- stdout carries the path alone ----------------------------------------------
out="$(shell::screen::capture::full -o "$OUT/one.png" 2>/dev/null)"
t_eq "full: stdout is only the path" "$OUT/one.png" "$out"
t_rc "full: the file exists" 0 test -s "$OUT/one.png"
t_eq "full: the file is private (600)" "600" "$(stat -c %a "$OUT/one.png" 2>/dev/null || stat -f %Lp "$OUT/one.png")"
t_has "full: maim got a png and no cursor (-u)" "maim -f png -u " "$(log)"
t_eq "full: messages went to stderr" "" "$(shell::screen::capture::full -o "$OUT/two.png" 2>&1 >/dev/null | grep -c '^$' | grep -v '^0$')"
reset_log

# --- cursor ---------------------------------------------------------------------
shell::screen::capture::full --cursor -o "$OUT/cur.png" >/dev/null 2>&1
t_has "cursor: maim without -u" "maim -f png /" "$(log)"
reset_log

# --- each mode builds the right command (dry run, nothing runs) -----------------
out="$(shell::screen::capture::full -n 2>&1)"
t_has "dry-run full: maim command" "maim -f png -u" "$out"
t_lacks "dry-run: no capture tool was run" "maim " "$(log)"
out="$(shell::screen::capture::region -n -g 5,6,300,200 2>&1)"
t_has "dry-run region: geometry in maim form" "-g 300x200+5+6" "$out"
out="$(shell::screen::capture::region -n 2>&1)"
t_has "dry-run region: shows slop" "slop -f %x,%y,%w,%h" "$out"
out="$(shell::screen::capture::window -n --id 0x2a 2>&1)"
t_has "dry-run window --id: maim -i" "-i 0x2a" "$out"
out="$(shell::screen::capture::monitor -n 1 2>&1)"
t_has "dry-run monitor 1: geometry of the primary monitor" "-g 1920x1080+0+0" "$out"
out="$(shell::screen::capture::monitor -n 2 2>&1)"
t_has "dry-run monitor 2: geometry of the second monitor" "-g 1920x1080+1920+0" "$out"
out="$(shell::screen::capture::full -n -m HDMI-1 2>&1)"
t_has "dry-run full --monitor by name" "-g 1920x1080+1920+0" "$out"
out="$(shell::screen::capture::full -n -b scrot -c 2>&1)"
t_has "dry-run: backend override" "scrot" "$out"
t_has "dry-run: clipboard step is shown" "clipboard" "$out"

# --- region selection -----------------------------------------------------------
reset_log
FAKE_SLOP="11,22,333,444" shell::screen::capture::region -o "$OUT/reg.png" >/dev/null 2>&1
t_has "region: slop ran first" "slop -f %x,%y,%w,%h" "$(log)"
t_has "region: the selection reached maim" "-g 333x444+11+22" "$(log)"
reset_log
out="$(FAKE_SLOP_CANCEL=1 shell::screen::capture::region -o "$OUT/cancel.png" 2>&1)"
t_eq "region cancelled: exit 0" "0" "$?"
t_rc "region cancelled: exit status" 0 env FAKE_SLOP_CANCEL=1 bash -c ". '$SHELL_TEST_ROOT/src/shell.sh' >/dev/null 2>&1; SHELL_OS_TYPE=linux DISPLAY=:0 PATH='$PATH' FAKE_LOG='$LOG' shell::screen::capture::region -o '$OUT/cancel.png'"
t_rc "region cancelled: no file" 1 test -e "$OUT/cancel.png"
t_has "region cancelled: says so" "cancelled" "$out"
t_lacks "region cancelled: maim never ran" "maim" "$(log)"
t_rc "region zero width is rejected" "$RETURN_INVALID" shell::screen::capture::region -g 0,0,0,50 -o "$OUT/z.png"
t_rc "region zero height is rejected" "$RETURN_INVALID" shell::screen::capture::region -g 0,0,50,0 -o "$OUT/z.png"
t_rc "region malformed" "$RETURN_INVALID" shell::screen::capture::region -g 1,2,3 -o "$OUT/z.png"
t_rc "region negative" "$RETURN_INVALID" shell::screen::capture::region -g -1,2,3,4 -o "$OUT/z.png"

# --- window ---------------------------------------------------------------------
reset_log
FAKE_WINID=0xabc shell::screen::capture::window -o "$OUT/win.png" >/dev/null 2>&1
t_has "window click: xdotool selectwindow" "xdotool selectwindow" "$(log)"
t_has "window click: the id reached maim" "-i 0xabc" "$(log)"
reset_log
FAKE_WINID=0x99 shell::screen::capture::window --title "My Window" -o "$OUT/win2.png" >/dev/null 2>&1
t_has "window by title: xdotool search, regex characters escaped" "xdotool search --onlyvisible --name My Window" "$(log)"
t_has "window by title: maim -i with the found id" "-i 0x99" "$(log)"
t_rc "window by title: no match" "$RETURN_NOT_FOUND" env FAKE_NOWINDOW=1 bash -c ". '$SHELL_TEST_ROOT/src/shell.sh' >/dev/null 2>&1; SHELL_OS_TYPE=linux DISPLAY=:0 PATH='$PATH' FAKE_LOG='$LOG' shell::screen::capture::window --title Nope -o '$OUT/w3.png'"
t_rc "window id: invalid" "$RETURN_INVALID" shell::screen::capture::window --id 'abc;rm' -o "$OUT/w.png"
t_rc "window id: 0x alone is invalid" "$RETURN_INVALID" shell::screen::capture::window --id 0x -o "$OUT/w.png"
t_rc "window id: decimal is valid in dry-run" 0 shell::screen::capture::window --id 12345 -n

# --- monitors -------------------------------------------------------------------
t_eq "monitor list: tsv, primary first" "1	eDP-1	1920x1080	0,0	yes
2	HDMI-1	1920x1080	1920,0	no" "$(shell::screen::monitor::list --tsv 2>&1)"
t_has "monitor list: table" "eDP-1" "$(shell::screen::monitor::list 2>&1)"
t_rc "monitor index 0 is out of range" "$RETURN_INVALID" shell::screen::capture::monitor 0 -o "$OUT/m.png"
t_rc "monitor index 3 is out of range" "$RETURN_INVALID" shell::screen::capture::monitor 3 -o "$OUT/m.png"
t_has "monitor index out of range: message" "out of range (1 to 2)" "$(shell::screen::capture::monitor 9 -o "$OUT/m.png" 2>&1)"
t_rc "monitor unknown name" "$RETURN_INVALID" shell::screen::capture::monitor nope -o "$OUT/m.png"
t_rc "monitor without a selection, no terminal" "$RETURN_INVALID" shell::screen::capture::monitor -o "$OUT/m.png"
reset_log
shell::screen::capture::monitor HDMI-1 -o "$OUT/m1.png" >/dev/null 2>&1
t_has "monitor by name: maim with the monitor's geometry" "-g 1920x1080+1920+0" "$(log)"

# --- output paths ---------------------------------------------------------------
t_rc "a directory output gets an automatic name" 0 bash -c ". '$SHELL_TEST_ROOT/src/shell.sh' >/dev/null 2>&1; SHELL_OS_TYPE=linux DISPLAY=:0 PATH='$PATH' FAKE_LOG='$LOG' shell::screen::capture::full -o '$T_HOME/newdir/deeper/' >/dev/null 2>&1"
t_eq "the directory was created" "1" "$(find "$T_HOME/newdir/deeper" -name 'screenshot-????????-??????.png' | wc -l | tr -d ' ')"
t_eq "created directory is private (700)" "700" "$(stat -c %a "$T_HOME/newdir" 2>/dev/null || stat -f %Lp "$T_HOME/newdir")"
d="$T_HOME/auto"
mkdir -p "$d"
p1="$(shell::screen::capture::full -o "$d" 2>/dev/null)"
t_has "existing directory: name from the template" "$d/screenshot-" "$p1"
SHELL_SCREEN_TEMPLATE=x
shell::screen::config::set template 'fixed-{mode}-{monitor}' >/dev/null 2>&1
a="$(shell::screen::capture::full -o "$d/" 2>/dev/null)"
b="$(shell::screen::capture::full -o "$d/" 2>/dev/null)"
c="$(shell::screen::capture::full -o "$d/" 2>/dev/null)"
t_eq "template tokens: mode and monitor" "$d/fixed-full-all.png" "$a"
t_eq "no silent overwrite: -1 suffix" "$d/fixed-full-all-1.png" "$b"
t_eq "no silent overwrite: -2 suffix" "$d/fixed-full-all-2.png" "$c"
shell::screen::config::set template 'n{n}-%Y' >/dev/null 2>&1
a="$(shell::screen::capture::full -o "$d/" 2>/dev/null)"
b="$(shell::screen::capture::full -o "$d/" 2>/dev/null)"
t_eq "{n} counter: first" "$d/n1-$(date +%Y).png" "$a"
t_eq "{n} counter: second" "$d/n2-$(date +%Y).png" "$b"
shell::screen::config::reset template >/dev/null 2>&1
echo old >"$d/keep.png"
t_rc "explicit existing file: refused" "$RETURN_EXISTS" shell::screen::capture::full -o "$d/keep.png"
t_eq "explicit existing file: untouched" "old" "$(cat "$d/keep.png")"
shell::screen::capture::full -o "$d/keep.png" --force >/dev/null 2>&1
t_has "--force overwrites" "FAKEPNG" "$(cat "$d/keep.png")"
cd "$d" || exit 1
p="$(shell::screen::capture::full -o rel.png 2>/dev/null)"
t_eq "a relative output becomes absolute" "$d/rel.png" "$p"
p="$(shell::screen::capture::full -o ./-dash.png 2>/dev/null)"
t_eq "a name starting with a dash is safe" "$d/-dash.png" "$p"
t_rc "dash file exists" 0 test -s "$d/-dash.png"
p="$(shell::screen::capture::full -o 'with space.png' 2>/dev/null)"
t_eq "a path with a space" "$d/with space.png" "$p"
cd "$T_HOME" || exit 1
t_rc "a tab in the path is rejected" "$RETURN_INVALID" shell::screen::capture::full -o "$d/a	b.png"
mkdir -p "$T_HOME/ro"
chmod 500 "$T_HOME/ro"
if [ "$(id -u)" != "0" ]; then
	t_rc "unwritable directory: permission denied" "$RETURN_PERMISSION_DENIED" shell::screen::capture::full -o "$T_HOME/ro/x.png"
	t_rc "unwritable parent of a new directory" "$RETURN_PERMISSION_DENIED" shell::screen::capture::full -o "$T_HOME/ro/new/"
	reset_log
	shell::screen::capture::full -o "$T_HOME/ro/x.png" >/dev/null 2>&1
	t_eq "unwritable: the tool never ran" "" "$(log)"
fi
chmod 700 "$T_HOME/ro"

# --- default directory ----------------------------------------------------------
mkdir -p "$HOME/Pictures/Screenshots"
p="$(shell::screen::capture::full 2>/dev/null)"
t_has "default: ~/Pictures/Screenshots when it exists" "$HOME/Pictures/Screenshots/screenshot-" "$p"
shell::screen::config::set dir "$T_HOME/configured" >/dev/null 2>&1
p="$(shell::screen::capture::full 2>/dev/null)"
t_has "default: the configured directory wins" "$T_HOME/configured/screenshot-" "$p"
shell::screen::config::reset dir >/dev/null 2>&1

# --- formats --------------------------------------------------------------------
reset_log
p="$(shell::screen::capture::full -o "$d/f.jpg" 2>/dev/null)"
t_eq "format from the extension: jpg" "$d/f.jpg" "$p"
t_has "jpg is converted with magick, quality 90, explicit coders" "magick png:" "$(log)"
t_has "jpg: quality passed" "-quality 90 jpeg:" "$(log)"
t_has "converted file content" "FAKECONVERTED" "$(cat "$d/f.jpg")"
p="$(shell::screen::capture::full -o "$d/q" -f webp -q 40 2>/dev/null)"
t_eq "-f webp appends the extension" "$d/q.webp" "$p"
t_has "webp: quality 40" "-quality 40 webp:" "$(log)"
p="$(shell::screen::capture::full -o "$d/j" -f JPEG 2>/dev/null)"
t_eq "jpeg is stored as jpg" "$d/j.jpg" "$p"
t_rc "format conflicts with the extension" "$RETURN_INVALID" shell::screen::capture::full -o "$d/c.png" -f jpg
t_rc "unsupported format" "$RETURN_INVALID" shell::screen::capture::full -o "$d/c.bmp" -f bmp
t_rc "quality out of range" "$RETURN_INVALID" shell::screen::capture::full -o "$d/c.jpg" -q 0
t_rc "quality not a number" "$RETURN_INVALID" shell::screen::capture::full -o "$d/c.jpg" -q high
rm -f "$FAKES/magick"
t_rc "jpg without a converter: clear failure" "$RETURN_NOT_FOUND" shell::screen::capture::full -o "$d/nc.jpg"
t_has "jpg without a converter: message" "no converter" "$(shell::screen::capture::full -o "$d/nc.jpg" 2>&1)"
t_rc "jpg without a converter: no partial file" 1 test -e "$d/nc.jpg"
p="$(shell::screen::capture::full -o "$d/still.png" 2>/dev/null)"
t_eq "png needs no converter" "$d/still.png" "$p"
screen_fakes_install "$FAKES"

# --- delay and interrupt --------------------------------------------------------
start="$(date +%s)"
out="$(shell::screen::capture::full -d 2 -o "$d/delay.png" 2>&1 >/dev/null)"
end="$(date +%s)"
t_has "delay: countdown on stderr" "Capturing in 2 s" "$out"
t_rc "delay: waited at least a second" 0 test "$((end - start))" -ge 1
t_rc "delay negative" "$RETURN_INVALID" shell::screen::capture::full -d -1 -o "$d/x.png"
t_rc "delay not a number" "$RETURN_INVALID" shell::screen::capture::full -d soon -o "$d/x.png"
t_rc "delay too large" "$RETURN_INVALID" shell::screen::capture::full -d 99999 -o "$d/x.png"
t_rc "delay with a fraction" "$RETURN_INVALID" shell::screen::capture::full -d 1.5 -o "$d/x.png"
# Ctrl+C during the countdown: exit 130, temp files removed, no output file, the tool never ran
before="$(find "$(shell::os::temp_dir)" -maxdepth 1 -name 'shell-screen.*' 2>/dev/null | wc -l | tr -d ' ')"
reset_log
(
	. "$SHELL_TEST_ROOT/src/shell.sh" >/dev/null 2>&1
	SHELL_OS_TYPE=linux
	shell::screen::capture::full -d 30 -o "$d/interrupted.png" >/dev/null 2>&1
	echo "$?" >"$T_HOME/int.rc"
) &
bgpid=$!
sleep 1
pkill -INT -P "$bgpid" 2>/dev/null
# the subshell of the capture is a child of the background shell: signal every descendant that is a bash
for cpid in $(pgrep -P "$bgpid" 2>/dev/null); do kill -INT "$cpid" 2>/dev/null; done
wait "$bgpid" 2>/dev/null
after="$(find "$(shell::os::temp_dir)" -maxdepth 1 -name 'shell-screen.*' 2>/dev/null | wc -l | tr -d ' ')"
t_rc "interrupt: no output file" 1 test -e "$d/interrupted.png"
t_eq "interrupt: temporary directory removed" "$before" "$after"
t_eq "interrupt: the tool never ran" "" "$(log)"

# --- clipboard ------------------------------------------------------------------
reset_log
p="$(shell::screen::capture::full -c -o "$d/clip.png" 2>/dev/null)"
t_eq "clipboard also: the file is saved and printed" "$d/clip.png" "$p"
t_has "clipboard on x11: xclip with the png type" "xclip -selection clipboard -t image/png -i " "$(log)"
reset_log
before="$(ls "$d" | wc -l | tr -d ' ')"
out="$(shell::screen::capture::full --copy-only 2>/dev/null)"
t_eq "copy-only: nothing on stdout" "" "$out"
t_eq "copy-only: no file left behind" "$before" "$(ls "$d" | wc -l | tr -d ' ')"
t_has "copy-only: the clipboard was filled" "xclip" "$(log)"
t_eq "copy-only: no stray temp directory" "$after" "$(find "$(shell::os::temp_dir)" -maxdepth 1 -name 'shell-screen.*' 2>/dev/null | wc -l | tr -d ' ')"
t_rc "copy-only without a default dir being writable still works" 0 shell::screen::capture::full --copy-only
rm -f "$FAKES/xclip"
t_rc "clipboard without xclip: error" "$RETURN_FAILURE" shell::screen::capture::full --copy-only
screen_fakes_install "$FAKES"
export WAYLAND_DISPLAY=wayland-0
reset_log
shell::screen::capture::full --copy-only >/dev/null 2>&1
t_has "clipboard on wayland: wl-copy with the png type" "wl-copy --type image/png" "$(log)"
unset WAYLAND_DISPLAY

# --- wayland --------------------------------------------------------------------
export XDG_SESSION_TYPE=wayland WAYLAND_DISPLAY=wayland-0
reset_log
shell::screen::capture::full -o "$d/w.png" >/dev/null 2>&1
t_has "wayland full: grim" "grim -t png /" "$(log)"
reset_log
FAKE_SLOP="1,2,30,40" shell::screen::capture::region -o "$d/wr.png" >/dev/null 2>&1
t_has "wayland region: slurp then grim -g" "slurp -f %x,%y,%w,%h" "$(log)"
t_has "wayland region: geometry in grim form" "grim -t png -g 1,2 30x40 " "$(log)"
shell::screen::capture::full --cursor -o "$d/wc.png" >/dev/null 2>&1
t_has "wayland cursor: grim -c" "grim -t png -c " "$(log)"
reset_log
shell::screen::capture::monitor -n HDMI-1 2>&1 | grep -q . || true
rm -f "$FAKES/swaymsg" "$FAKES/hyprctl" "$FAKES/wlr-randr"
t_rc "wayland monitor list without a tool: not found" "$RETURN_NOT_FOUND" shell::screen::monitor::list
cat >"$FAKES/swaymsg" <<'FAKE'
#!/bin/sh
cat <<'OUT'
Output eDP-1 'Unknown 0x0 0x0' (focused)
  Current mode: 1920x1080 @ 60.000 Hz
  Position: 0,0
Output HDMI-A-1 'Dell U2720Q' 
  Current mode: 2560x1440 @ 60.000 Hz
  Position: 1920,0
OUT
FAKE
chmod +x "$FAKES/swaymsg"
t_eq "wayland monitors from swaymsg" "1	eDP-1	1920x1080	0,0	yes
2	HDMI-A-1	2560x1440	1920,0	no" "$(shell::screen::monitor::list --tsv 2>&1)"
reset_log
shell::screen::capture::monitor HDMI-A-1 -o "$d/wm.png" >/dev/null 2>&1
t_has "wayland monitor: grim -o <name>" "grim -t png -o HDMI-A-1 " "$(log)"
rm -f "$FAKES/jq"
t_has "wayland window needs jq" "needs jq" "$(shell::screen::capture::window -o "$d/ww.png" 2>&1)"
unset XDG_SESSION_TYPE WAYLAND_DISPLAY

# --- backend failures -----------------------------------------------------------
t_rc "the tool fails: failure" "$RETURN_FAILURE" env FAKE_FAIL=maim bash -c ". '$SHELL_TEST_ROOT/src/shell.sh' >/dev/null 2>&1; SHELL_OS_TYPE=linux DISPLAY=:0 PATH='$PATH' FAKE_LOG='$LOG' shell::screen::capture::full -o '$d/fail.png' 2>/dev/null"
t_rc "the tool fails: no file" 1 test -e "$d/fail.png"
t_rc "tool exits 0 with an empty file: failure" "$RETURN_FAILURE" env FAKE_EMPTY=1 bash -c ". '$SHELL_TEST_ROOT/src/shell.sh' >/dev/null 2>&1; SHELL_OS_TYPE=linux DISPLAY=:0 PATH='$PATH' FAKE_LOG='$LOG' shell::screen::capture::full -o '$d/empty.png' 2>/dev/null"
t_rc "tool exits 0 with an empty file: nothing saved" 1 test -e "$d/empty.png"
t_has "tool writes no file: message" "wrote no image" "$(FAKE_NOFILE=1 shell::screen::capture::full -o "$d/nofile.png" 2>&1)"
t_rc "no display" "$RETURN_NOT_SUPPORTED" env -u DISPLAY bash -c ". '$SHELL_TEST_ROOT/src/shell.sh' >/dev/null 2>&1; SHELL_OS_TYPE=linux shell::screen::capture::full -o '$d/nd.png' 2>/dev/null"
rm -f "$FAKES/maim" "$FAKES/scrot" "$FAKES/import"
t_rc "no capture tool installed" "$RETURN_NOT_FOUND" shell::screen::capture::full -o "$d/nt.png"
t_has "no capture tool: points to the doctor" "shell::screen::doctor" "$(shell::screen::capture::full -o "$d/nt.png" 2>&1)"
screen_fakes_install "$FAKES"
rm -f "$FAKES/slop"
t_rc "region without slop: helper missing" "$RETURN_NOT_FOUND" shell::screen::capture::region -o "$d/ns.png"
screen_fakes_install "$FAKES"

# --- macOS ----------------------------------------------------------------------
SHELL_OS_TYPE=macos
unset DISPLAY
reset_log
p="$(shell::screen::capture::full -o "$d/mac.png" 2>/dev/null)"
t_eq "macOS full: path" "$d/mac.png" "$p"
t_has "macOS full: screencapture -x -t png" "screencapture -x -t png /" "$(log)"
reset_log
shell::screen::capture::full --cursor -o "$d/macc.png" >/dev/null 2>&1
t_has "macOS cursor: -C" "screencapture -x -C -t png" "$(log)"
reset_log
shell::screen::capture::region -g 1,2,30,40 -o "$d/macr.png" >/dev/null 2>&1
t_has "macOS region: -R x,y,w,h" "screencapture -x -R 1,2,30,40 -t png" "$(log)"
reset_log
shell::screen::capture::region -o "$d/macrs.png" >/dev/null 2>&1
t_has "macOS region by mouse: -i -s" "screencapture -x -i -s -t png" "$(log)"
reset_log
shell::screen::capture::window -o "$d/macw.png" >/dev/null 2>&1
t_has "macOS window by click: -i -W" "screencapture -x -i -W -t png" "$(log)"
reset_log
shell::screen::capture::window --id 4242 -o "$d/macwi.png" >/dev/null 2>&1
t_has "macOS window by id: -l" "screencapture -x -l 4242 -t png" "$(log)"
t_has "macOS window by title: explained, not guessed" "cannot select a window by title" "$(shell::screen::capture::window --title Safari -o "$d/mt.png" 2>&1)"
t_eq "macOS monitors from system_profiler" "1	Studio Display	5120x2880	-	yes
2	Color LCD	3024x1964	-	no" "$(shell::screen::monitor::list --tsv 2>&1)"
reset_log
shell::screen::capture::monitor 2 -o "$d/macm.png" >/dev/null 2>&1
t_has "macOS monitor: -D <index>" "screencapture -x -D 2 -t png" "$(log)"
reset_log
shell::screen::capture::full -c -o "$d/macclip.png" >/dev/null 2>&1
t_has "macOS clipboard: osascript sets the clipboard from a POSIX file" 'osascript -e set the clipboard to (read (POSIX file "' "$(log)"
t_has "macOS clipboard: the PNG class" "as «class PNGf»" "$(log)"
# a native selection the user cancels: no image, no error text
out="$(FAKE_NOFILE=1 shell::screen::capture::region -o "$d/mc.png" 2>&1)"
t_eq "macOS cancelled selection: exit 0" "0" "$?"
t_has "macOS cancelled selection: says so" "cancelled" "$out"
# a failing capture: the permission advice
out="$(FAKE_FAIL=screencapture shell::screen::capture::full -o "$d/perm.png" 2>&1)"
t_has "macOS failure: Screen Recording advice" "Screen Recording" "$out"
t_has "macOS failure: the settings path" "Privacy & Security" "$out"
out="$(FAKE_NOFILE=1 shell::screen::capture::full -o "$d/perm2.png" 2>&1)"
t_has "macOS no image: permission advice" "Screen Recording" "$out"
# a tiny image: a warning, the file is kept
out="$(shell::screen::capture::full -o "$d/tiny.png" 2>&1)"
t_has "macOS tiny image: warns about the permission" "tiny" "$out"
t_rc "macOS tiny image: the file is kept" 0 test -s "$d/tiny.png"
t_rc "macOS over ssh is refused early" "$RETURN_NOT_SUPPORTED" env SSH_CONNECTION='1 2 3 4' bash -c ". '$SHELL_TEST_ROOT/src/shell.sh' >/dev/null 2>&1; SHELL_OS_TYPE=macos shell::screen::capture::full -o '$d/ssh.png' 2>/dev/null"

# --- the entry point ------------------------------------------------------------
SHELL_OS_TYPE=linux
export DISPLAY=:0
reset_log
p="$(shell::screen::capture -o "$d/entry.png" 2>/dev/null)"
t_eq "capture with no mode and no terminal: full screen" "$d/entry.png" "$p"
p="$(shell::screen::capture full -o "$d/entry2.png" 2>/dev/null)"
t_eq "capture full: same as ::full" "$d/entry2.png" "$p"
t_rc "unknown option" "$RETURN_INVALID" shell::screen::capture::full --bogus
t_rc "option without a value" "$RETURN_INVALID" shell::screen::capture::full -o
t_rc "an unexpected argument" "$RETURN_INVALID" shell::screen::capture::full extra
for f in shell::screen::capture shell::screen::capture::full shell::screen::capture::region shell::screen::capture::window shell::screen::capture::monitor; do
	t_has "$f --help" "USAGE" "$("$f" --help 2>&1)"
done

PATH="$SCREEN_ORIG_PATH"
t_done
