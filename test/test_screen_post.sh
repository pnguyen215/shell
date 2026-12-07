#!/usr/bin/env bash
# shell::screen::capture post-capture steps: history recording, --resize, --compress, --preview, --open, --annotate,
# and that none of them can lose a screenshot or put anything but the path on stdout.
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
SHELL_SCREEN_HISTORY_FILE="$SHELL_SCREEN_DIR/history.tsv"
SHELL_SCREEN_HISTORY_LOCK="$SHELL_SCREEN_DIR/history.lock.d"
H="$SHELL_SCREEN_HISTORY_FILE"
unset TMUX TERM_PROGRAM KITTY_WINDOW_ID ITERM_SESSION_ID SHELL_SCREEN_PREVIEW_PROTOCOL
export TERM=xterm-256color COLUMNS=80

# magick: write a tiny result and log the arguments, one bracket each
cat >"$FAKES/magick" <<'FAKE'
#!/bin/sh
printf 'magick' >>"$FAKE_LOG"
for a; do printf ' [%s]' "$a" >>"$FAKE_LOG"; last="$a"; done
printf '\n' >>"$FAKE_LOG"
[ "${FAKE_FAIL-}" = "magick" ] && exit 1
printf 'SMALL' >"${last#*:}"
FAKE
# maim: log the call and write a real PNG header, so the preview and annotation steps accept the file
cat >"$FAKES/maim" <<'FAKE'
#!/bin/sh
printf 'maim %s\n' "$*" >>"$FAKE_LOG"
for a; do last="$a"; done
printf '\211PNG\r\n\032\n\0\0\0\rIHDR\0\0\0d\0\0\0002\010\006\0\0\0FAKEPNG' >"$last"
FAKE
for t in chafa swappy xdg-open; do
	printf '#!/bin/sh\nprintf "%s %%s\\n" "$*" >>"$FAKE_LOG"\n' "$t" >"$FAKES/$t"
done
chmod +x "$FAKES"/*
log() { cat "$LOG"; }
reset_log() { : >"$LOG"; }
nlines() { grep -c '' "$H" 2>/dev/null || printf 0; }
reset_hist() { rm -rf "$H" "$SHELL_SCREEN_HISTORY_LOCK"; }

# --- history ----------------------------------------------------------------------
out="$(shell::screen::capture::full -o "$OUT/h1.png" 2>/dev/null)"
t_eq "history: one record" "1" "$(nlines)"
t_eq "history: the path is the capture's" "$out" "$(cut -f9 "$H")"
t_eq "history: mode" "full" "$(cut -f4 "$H")"
t_eq "history: backend" "maim" "$(cut -f5 "$H")"
t_eq "history: format" "png" "$(cut -f6 "$H")"
shell::screen::capture::region -g 1,2,30,40 -o "$OUT/h2.jpg" >/dev/null 2>&1
t_eq "history: second record" "2" "$(nlines)"
t_eq "history: its mode and format" "region	jpg" "$(sed -n '2p' "$H" | cut -f4,6)"
shell::screen::capture::full -n -o "$OUT/h3.png" >/dev/null 2>&1
t_eq "a dry run records nothing" "2" "$(nlines)"
shell::screen::capture::full --copy-only >/dev/null 2>&1
t_eq "--copy-only records nothing (no file)" "2" "$(nlines)"
shell::screen::config::set history off >/dev/null 2>&1
shell::screen::capture::full -o "$OUT/h4.png" >/dev/null 2>&1
t_eq "history off records nothing" "2" "$(nlines)"
t_rc "the screenshot is still saved" 0 test -s "$OUT/h4.png"
shell::screen::config::set history on >/dev/null 2>&1
# a broken history never loses the screenshot
reset_hist
chmod 500 "$SHELL_SCREEN_DIR"
out="$(shell::screen::capture::full -o "$OUT/h5.png" 2>"$T_HOME/err")"
rc=$?
chmod 700 "$SHELL_SCREEN_DIR"
t_eq "history failure: the capture succeeds" "0" "$rc"
t_eq "history failure: stdout still is the path" "$OUT/h5.png" "$out"
t_has "history failure: a warning is shown" "history" "$(cat "$T_HOME/err")"

# --- resize -----------------------------------------------------------------------
reset_log
out="$(shell::screen::capture::full --resize 50% -o "$OUT/r1.png" 2>/dev/null)"
t_eq "resize: stdout is only the path" "$OUT/r1.png" "$out"
t_has "resize: ImageMagick resized to 50%" "[-resize] [50%]" "$(log)"
t_eq "resize: the saved file is the resized one" "SMALL" "$(cat "$OUT/r1.png")"
reset_log
shell::screen::capture::full --resize max:800 -o "$OUT/r2.png" >/dev/null 2>&1
t_has "resize max" "[800x800>]" "$(log)"
reset_log
t_rc "resize: a bad spec is refused" "$RETURN_INVALID" shell::screen::capture::full --resize big -o "$OUT/r3.png"
t_lacks "resize: a bad spec captures nothing" "maim" "$(log)"
t_rc "resize: a bad spec leaves no file" 1 test -e "$OUT/r3.png"
t_rc "resize: option without a value" "$RETURN_INVALID" shell::screen::capture::full --resize
FAKE_FAIL=magick shell::screen::capture::full --resize 50% -o "$OUT/r4.png" >/dev/null 2>"$T_HOME/err"
t_rc "resize failing: the screenshot is still saved" 0 test -s "$OUT/r4.png"
t_has "resize failing: original size kept" "FAKEPNG" "$(LC_ALL=C tr -d '\000' <"$OUT/r4.png")"
t_has "resize failing: a warning" "original size" "$(cat "$T_HOME/err")"
out="$(shell::screen::capture::full -n --resize 50% -o "$OUT/r5.png" 2>&1)"
t_has "dry run mentions the resize" "resized" "$out"
t_rc "dry run: nothing saved" 1 test -e "$OUT/r5.png"

# --- compress ---------------------------------------------------------------------
reset_log
shell::screen::capture::full --compress -o "$OUT/c1.png" >/dev/null 2>"$T_HOME/err"
t_has "compress: ImageMagick used when no PNG optimiser is installed" "png:compression-level=9" "$(log)"
t_eq "compress: the saved file is the smaller one" "SMALL" "$(cat "$OUT/c1.png")"
t_has "compress: sizes reported on stderr" "Compressed with" "$(cat "$T_HOME/err")"
# result not smaller -> the capture is saved as is
cat >"$FAKES/magick" <<'FAKE'
#!/bin/sh
for a; do last="$a"; done
awk 'BEGIN { for (i = 0; i < 500; i++) printf "B" }' >"${last#*:}"
FAKE
shell::screen::capture::full --compress -o "$OUT/c2.png" >/dev/null 2>"$T_HOME/err"
t_has "compress: a larger result is not used" "FAKEPNG" "$(LC_ALL=C tr -d '\000' <"$OUT/c2.png")"
t_has "compress: says so" "could not make" "$(cat "$T_HOME/err")"
rm -f "$FAKES/magick"
shell::screen::capture::full --compress -o "$OUT/c3.png" >/dev/null 2>"$T_HOME/err"
t_rc "compress without any tool: still saved" 0 test -s "$OUT/c3.png"
t_has "compress without any tool: a warning" "compress" "$(cat "$T_HOME/err")"

# --- preview ----------------------------------------------------------------------
export SHELL_SCREEN_PREVIEW_TTY=1
reset_log
out="$(shell::screen::capture::full --preview -o "$OUT/p1.png" 2>/dev/null)"
t_eq "preview: stdout is only the path" "$OUT/p1.png" "$out"
t_has "preview: chafa shows the image" "chafa" "$(log)"
reset_log
shell::screen::capture::full -o "$OUT/p2.png" >/dev/null 2>&1
t_lacks "no preview by default" "chafa" "$(log)"
shell::screen::config::set preview on >/dev/null 2>&1
reset_log
shell::screen::capture::full -o "$OUT/p3.png" >/dev/null 2>&1
t_has "preview on in the settings" "chafa" "$(log)"
reset_log
shell::screen::capture::full --no-preview -o "$OUT/p4.png" >/dev/null 2>&1
t_lacks "--no-preview wins over the setting" "chafa" "$(log)"
shell::screen::config::set preview off >/dev/null 2>&1
rm -f "$FAKES/chafa"
t_rc "preview impossible: the capture still succeeds" 0 shell::screen::capture::full --preview -o "$OUT/p5.png"
unset SHELL_SCREEN_PREVIEW_TTY

# --- open and annotate ------------------------------------------------------------
reset_log
out="$(shell::screen::capture::full --open -o "$OUT/o1.png" 2>/dev/null)"
t_eq "open: stdout is only the path" "$OUT/o1.png" "$out"
t_has "open: the system viewer is used" "xdg-open $OUT/o1.png" "$(log)"
reset_log
out="$(shell::screen::capture::full --annotate -o "$OUT/a1.png" 2>/dev/null)"
t_eq "annotate: stdout is only the captured path" "$OUT/a1.png" "$out"
t_has "annotate: the tool gets the saved image" "swappy -f $OUT/a1.png -o $OUT/a1-annotated.png" "$(log)"
rm -f "$FAKES/swappy"
t_rc "annotate without a tool: the screenshot is kept" 0 shell::screen::capture::full --annotate -o "$OUT/a2.png"
t_rc "annotate without a tool: the file exists" 0 test -s "$OUT/a2.png"
# clipboard only: nothing to post-process
out="$(shell::screen::capture::full --copy-only --resize 50% --open 2>&1)"
t_has "copy-only ignores the file steps" "ignored with --copy-only" "$out"
t_has "help lists the new options" "--resize" "$(shell::screen::capture::full -h)"

PATH="$SCREEN_ORIG_PATH"
t_done
