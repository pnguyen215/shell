#!/usr/bin/env bash
# shell::screen::annotate: command construction, arrow geometry, text and file-name injection guards, in-place backup.
. "${SHELL_TEST_ROOT:?run tests through test/run_tests.sh (make test), never directly}/test/lib.sh"
t_setup
. "$SHELL_TEST_ROOT/test/support/screen_fakes.sh"

FAKES="$T_HOME/fakes"
LOG="$T_HOME/fake.log"
screen_fakes_install "$FAKES"
screen_env "$FAKES" "$LOG"
SHELL_OS_TYPE=linux
export DISPLAY=:0
export SHELL_SCREEN_DIR="$T_HOME/cfg/screen"
SHELL_SCREEN_CONFIG_FILE="$SHELL_SCREEN_DIR/screen.conf"

# A fake magick that records one argument per line and writes a PNG header (so the result is a valid image).
cat >"$FAKES/magick" <<'FAKE'
#!/bin/sh
printf 'magick' >>"$FAKE_LOG"
for a; do printf ' [%s]' "$a" >>"$FAKE_LOG"; last="$a"; done
printf '\n' >>"$FAKE_LOG"
[ "${FAKE_FAIL-}" = "magick" ] && exit 1
[ -n "${FAKE_NOFILE-}" ] && exit 0
printf '\211PNG\r\n\032\n\0\0\0\rIHDR\0\0\0d\0\0\0002\010\006\0\0\0RESULT' >"${last#*:}"
FAKE
chmod +x "$FAKES/magick"

IMG="$T_HOME/work/shot.png"
mkdir -p "$T_HOME/work"
printf '\211PNG\r\n\032\n\0\0\0\rIHDR\0\0\0d\0\0\0002\010\006\0\0\0ORIGINAL' >"$IMG"
log() { cat "$LOG"; }
reset_log() { : >"$LOG"; }
count() { ls "$T_HOME/work" | wc -l | tr -d ' '; }

# --- a rectangle: new file, original untouched ----------------------------------
out="$(shell::screen::annotate --rect 10,20,30,40 "$IMG" 2>/dev/null)"
t_eq "stdout is only the new path" "$T_HOME/work/shot-annotated.png" "$out"
t_has "the original is not modified" "ORIGINAL" "$(LC_ALL=C tr -d '\000' <"$IMG")"
t_has "the result is the new image" "RESULT" "$(LC_ALL=C tr -d '\000' <"$out")"
t_has "rectangle uses -draw with the corner points" "[rectangle 10,20 39,59]" "$(log)"
t_has "the input is addressed with an explicit coder" "[png:" "$(log)"
t_has "default colour red with full opacity" "[#ff0000ff]" "$(log)"
t_eq "the output is private (600)" "600" "$(stat -c %a "$out" 2>/dev/null || stat -f %Lp "$out")"
reset_log

# --- never overwrites silently: second run gets a unique name -------------------
out2="$(shell::screen::annotate --rect 1,1,5,5 "$IMG" 2>/dev/null)"
t_eq "second run does not overwrite" "$T_HOME/work/shot-annotated-1.png" "$out2"
reset_log

# --- styles apply to the operations after them, left to right -------------------
shell::screen::annotate --color blue --thickness 7 --rect 1,2,3,4 --color '#0f0' --highlight 5,6,7,8 -o "$T_HOME/work/mix.png" "$IMG" >/dev/null 2>&1
l="$(log)"
t_has "first operation uses blue" "[#0050ffff]" "$l"
t_has "thickness applied" "[7]" "$l"
t_has "short hex expanded; highlight default opacity 40%" "[#00ff0066]" "$l"
t_eq "blue comes before green" "1" "$(printf '%s' "$l" | awk '{ if (index($0,"#0050ffff") < index($0,"#00ff0066")) print 1; else print 0 }')"
reset_log

# --- arrow geometry (awk) -------------------------------------------------------
t_eq "arrow along x: line stops behind the head" "90,50 100,50 89,55 89,45" "$(_shell::screen::annotate::arrow 0 50 100 50 3)"
t_eq "arrow along y" "50,10 50,0 55,11 45,11" "$(_shell::screen::annotate::arrow 50 100 50 0 3)"
t_rc "arrow with identical points" 1 _shell::screen::annotate::arrow 5 5 5 5 3
shell::screen::annotate --arrow 0,50,100,50 -o "$T_HOME/work/arrow.png" "$IMG" >/dev/null 2>&1
t_has "arrow draws a line and a polygon" "[line 0,50 " "$(log)"
t_has "arrow head polygon" "[polygon " "$(log)"
t_rc "arrow with identical points is invalid" "$RETURN_INVALID" shell::screen::annotate --arrow 5,5,5,5 -o "$T_HOME/work/a2.png" "$IMG"
reset_log

# --- text: injection guards -----------------------------------------------------
shell::screen::annotate --text 5,6,'hello, world' -o "$T_HOME/work/t1.png" "$IMG" >/dev/null 2>&1
t_has "text keeps commas after the second one" "[hello, world]" "$(log)"
t_has "text position" "[+5+6]" "$(log)"
reset_log
shell::screen::annotate --text 1,1,'@/etc/passwd' -o "$T_HOME/work/t2.png" "$IMG" >/dev/null 2>&1
t_has "a leading @ is neutralised with a space" "[ @/etc/passwd]" "$(log)"
t_lacks "no argument starts with @" "[@" "$(log)"
reset_log
shell::screen::annotate --text 1,1,'100% %[fx:1] \n' -o "$T_HOME/work/t3.png" "$IMG" >/dev/null 2>&1
t_has "percent signs and backslashes are doubled" '[100%% %%[fx:1] \\n]' "$(log)"
reset_log
shell::screen::annotate --text 1,1,'$(touch '"$T_HOME"'/pwned) `id` "q" '"'s'" -o "$T_HOME/work/t4.png" "$IMG" >/dev/null 2>&1
t_rc "shell metacharacters in text are not executed" 1 test -e "$T_HOME/pwned"
t_has "the text is passed through verbatim as one argument" '[$(touch' "$(log)"
reset_log
shell::screen::annotate --text 1,1,"$(printf 'a\001b\033c')" -o "$T_HOME/work/t5.png" "$IMG" >/dev/null 2>&1
t_has "control characters are removed" "[abc]" "$(log)"
reset_log
t_rc "empty text" "$RETURN_INVALID" shell::screen::annotate --text 1,1, "$IMG"
t_rc "text without a position" "$RETURN_INVALID" shell::screen::annotate --text hello "$IMG"
t_rc "text too long" "$RETURN_INVALID" shell::screen::annotate --text "1,1,$(awk 'BEGIN { for (i = 0; i < 301; i++) printf "x" }')" "$IMG"

# --- blur and pixelate crop, process and composite the region -------------------
shell::screen::annotate --blur 4,5,20,10 --pixelate 1,2,3,4 -o "$T_HOME/work/b.png" "$IMG" >/dev/null 2>&1
l="$(log)"
t_has "blur crops the region" "[20x10+4+5]" "$l"
t_has "blur filter" "[-blur] [0x12]" "$l"
t_has "pixelate scales down and back up" "[-scale] [8%]" "$l"
t_has "composited at the region" "[+4+5]" "$l"
reset_log

# --- file names are never interpreted by ImageMagick ----------------------------
for name in 'msl:x.png' 'label:hi.png' 'ephemeral:x.png' 'shot[0].png' 'a%d.png' '-dash.png' 'with space.png' '@list.png'; do
	cp "$IMG" "$T_HOME/work/$name"
	reset_log
	res="$(cd "$T_HOME/work" && shell::screen::annotate --rect 1,1,5,5 -- "$name" 2>/dev/null)"
	t_rc "annotated: $name" 0 test -s "$res"
	t_lacks "the odd name never reaches ImageMagick: $name" "[$name" "$(log)"
	t_lacks "no coder-prefixed user name: $name" ":$name]" "$(log)"
done

# --- in-place keeps a backup ----------------------------------------------------
cp "$IMG" "$T_HOME/work/ip.png"
out="$(shell::screen::annotate --rect 1,1,5,5 --in-place "$T_HOME/work/ip.png" 2>/dev/null)"
t_eq "in-place writes the original path" "$T_HOME/work/ip.png" "$out"
t_has "in-place: the file is replaced" "RESULT" "$(LC_ALL=C tr -d '\000' <"$T_HOME/work/ip.png")"
t_has "in-place: backup holds the original" "ORIGINAL" "$(LC_ALL=C tr -d '\000' <"$T_HOME/work/ip.png.bak")"
t_rc "in-place with -o" "$RETURN_INVALID" shell::screen::annotate --rect 1,1,5,5 --in-place -o "$T_HOME/work/x.png" "$IMG"

# --- explicit output: exists -> refused; --force overwrites ---------------------
printf 'old' >"$T_HOME/work/exists.png"
t_rc "existing -o refused" "$RETURN_EXISTS" shell::screen::annotate --rect 1,1,5,5 -o "$T_HOME/work/exists.png" "$IMG"
t_eq "existing file untouched" "old" "$(cat "$T_HOME/work/exists.png")"
t_rc "--force overwrites" 0 shell::screen::annotate --rect 1,1,5,5 --force -o "$T_HOME/work/exists.png" "$IMG"

# --- validation -----------------------------------------------------------------
for bad in "--rect 1,2,3" "--rect a,b,c,d" "--rect 1,2,0,4" "--rect 1,2,3,-4" "--rect 1,2,3,4,5" "--color pink" "--color #12" "--thickness 0" "--thickness 99" "--opacity 101" "--font-size 3" "--bogus"; do
	# shellcheck disable=SC2086
	t_rc "rejected: $bad" "$RETURN_INVALID" shell::screen::annotate $bad "$IMG"
done
t_rc "nothing to draw" "$RETURN_INVALID" shell::screen::annotate "$IMG"
t_rc "missing file" "$RETURN_INVALID" shell::screen::annotate --rect 1,1,2,2 "$T_HOME/nope.png"
printf 'not an image' >"$T_HOME/work/fake.png"
t_rc "not an image (magic bytes)" "$RETURN_INVALID" shell::screen::annotate --rect 1,1,2,2 "$T_HOME/work/fake.png"
t_rc "option without value" "$RETURN_INVALID" shell::screen::annotate --rect

# --- failures -------------------------------------------------------------------
n="$(count)"
FAKE_FAIL=magick t_rc "magick failing" "$RETURN_FAILURE" shell::screen::annotate --rect 1,1,5,5 -o "$T_HOME/work/f.png" "$IMG"
FAKE_NOFILE=1 t_rc "magick exits 0 with no file" "$RETURN_FAILURE" shell::screen::annotate --rect 1,1,5,5 -o "$T_HOME/work/f.png" "$IMG"
t_rc "no result left behind after failure" 1 test -e "$T_HOME/work/f.png"
t_eq "no temporary directory is left" "" "$(find "$T_HOME" -maxdepth 3 -name 'shell-screen.*' 2>/dev/null | head -1)"
mv "$FAKES/magick" "$FAKES/magick.off"
t_rc "ImageMagick missing" "$RETURN_NOT_FOUND" shell::screen::annotate --rect 1,1,5,5 -o "$T_HOME/work/g.png" "$IMG"
out="$(shell::screen::annotate -n --rect 1,1,5,5 -o "$T_HOME/work/g.png" "$IMG" 2>&1)"
t_has "dry run still prints a command without ImageMagick" "-draw" "$out"
mv "$FAKES/magick.off" "$FAKES/magick"

# --- dry run --------------------------------------------------------------------
reset_log
out="$(shell::screen::annotate -n --rect 1,2,3,4 -o "$T_HOME/work/dry.png" "$IMG" 2>&1)"
t_has "dry run prints the exact command" "-draw" "$out"
t_has "dry run shows the stroke width" "strokewidth 3" "$out"
t_lacks "dry run runs nothing" "magick" "$(log)"
t_rc "dry run writes nothing" 1 test -e "$T_HOME/work/dry.png"

# --- feature switch -------------------------------------------------------------
shell::screen::config::set annotate off >/dev/null 2>&1
t_rc "annotate off refuses" "$RETURN_NOT_SUPPORTED" shell::screen::annotate --rect 1,1,2,2 "$IMG"
shell::screen::config::set annotate on >/dev/null 2>&1

# --- interactive ----------------------------------------------------------------
t_rc "interactive without any tool" "$RETURN_NOT_FOUND" shell::screen::annotate --interactive "$IMG"
printf '#!/bin/sh\nprintf "swappy %%s\\n" "$*" >>"$FAKE_LOG"\n' >"$FAKES/swappy"
chmod +x "$FAKES/swappy"
reset_log
out="$(shell::screen::annotate --interactive -n "$IMG" 2>&1)"
t_has "interactive dry run: swappy command" "swappy -f" "$out"
shell::screen::annotate --interactive "$IMG" >/dev/null 2>&1
t_has "interactive launches swappy with an output file" "-o $T_HOME/work/shot-annotated" "$(log)"
rm -f "$FAKES/swappy"
unset DISPLAY
t_rc "interactive with no display" "$RETURN_NOT_SUPPORTED" shell::screen::annotate --interactive "$IMG"

# --- help -----------------------------------------------------------------------
t_has "help lists the operations" "--rect" "$(shell::screen::annotate --help)"

PATH="$SCREEN_ORIG_PATH"
t_done
