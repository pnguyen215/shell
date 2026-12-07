#!/usr/bin/env bash
# shell::screen::image::resize|compress|convert: specs, tool choice and commands, new-file default, in-place backup,
# size report, odd file names, failures.
. "${SHELL_TEST_ROOT:?run tests through test/run_tests.sh (make test), never directly}/test/lib.sh"
t_setup
. "$SHELL_TEST_ROOT/test/support/screen_fakes.sh"

FAKES="$T_HOME/fakes"
LOG="$T_HOME/fake.log"
screen_fakes_install "$FAKES"
screen_env "$FAKES" "$LOG"
SHELL_OS_TYPE=linux
export SHELL_SCREEN_DIR="$T_HOME/cfg/screen"
SHELL_SCREEN_CONFIG_FILE="$SHELL_SCREEN_DIR/screen.conf"

# Fake image tools: log one bracketed argument each; write a small result so "smaller" is true. The output is the argument
# after -out/--output/--out, a "coder:" last argument, or stdout (jpegoptim).
mkfake() {
	cat >"$FAKES/$1" <<FAKE
#!/bin/sh
printf '$1' >>"\$FAKE_LOG"
for a; do printf ' [%s]' "\$a" >>"\$FAKE_LOG"; done
printf '\n' >>"\$FAKE_LOG"
[ "\${FAKE_FAIL-}" = "$1" ] && exit 1
[ -n "\${FAKE_NOFILE-}" ] && exit 0
out=""; prev=""
for a; do
	case "\$prev" in -out|--out|--output|-o) out="\$a" ;; esac
	prev="\$a"; last="\$a"
done
case "$1" in
	jpegoptim) printf '\377\330\377SMALL'; exit 0 ;;
	cwebp) : ;;
	*) [ -n "\$out" ] || out="\${last#*:}" ;;
esac
case "\$out" in
	*.png) printf '\211PNG\r\n\032\n\0\0\0\rIHDR\0\0\0002\0\0\0\031\010\006\0\0\0SMALL' >"\$out" ;;
	*.jpg) printf '\377\330\377SMALL' >"\$out" ;;
	*) printf 'RIFF\0\0\0\0WEBPSMALL' >"\$out" ;;
esac
FAKE
	chmod +x "$FAKES/$1"
}
mkfake magick
mkfake pngquant
mkfake oxipng
mkfake jpegoptim
mkfake cwebp

pad() { awk 'BEGIN { for (i = 0; i < 4000; i++) printf "x" }'; }
mkpng() { {
	printf '\211PNG\r\n\032\n\0\0\0\rIHDR\0\0\0d\0\0\0002\010\006\0\0\0'
	pad
} >"$1"; }
mkjpg() { {
	printf '\377\330\377\340'
	pad
} >"$1"; }
W="$T_HOME/work"
mkdir -p "$W"
mkpng "$W/shot.png"
mkjpg "$W/photo.jpg"
ORIG_SIZE="$(wc -c <"$W/shot.png" | tr -d ' ')"
log() { cat "$LOG"; }
reset_log() { : >"$LOG"; }
size() { wc -c <"$1" | tr -d ' '; }

# --- specs ----------------------------------------------------------------------
for ok in 50% 800x600 800x x600 max:1600; do t_rc "spec accepted: $ok" 0 _shell::screen::image::parse_spec "$ok" >/dev/null 2>&1; done
for bad in 0% x 0x5 abc max:0 max: -5% 5%% 1e3x2 "" 123456x1; do t_rc "spec rejected: '$bad'" "$RETURN_INVALID" _shell::screen::image::parse_spec "$bad" >/dev/null 2>&1; done
t_eq "target size: 50 percent" "50x25" "$(_shell::screen::image::target_size 100x50 pct 50 '' false)"
t_eq "target size: max never enlarges" "100x50" "$(_shell::screen::image::target_size 100x50 max 500 '' false)"
t_eq "target size: max shrinks" "40x20" "$(_shell::screen::image::target_size 100x50 max 40 '' false)"
t_eq "target size: width only" "20x10" "$(_shell::screen::image::target_size 100x50 wh 20 '' false)"
t_eq "target size: fit inside w x h" "40x20" "$(_shell::screen::image::target_size 100x50 wh 40 40 false)"
t_eq "target size: stretch" "40x40" "$(_shell::screen::image::target_size 100x50 wh 40 40 true)"

# --- magic bytes, not extensions ------------------------------------------------
t_eq "kind: png" "png" "$(_shell::screen::image::kind "$W/shot.png")"
t_eq "kind: jpg" "jpg" "$(_shell::screen::image::kind "$W/photo.jpg")"
printf 'RIFF\0\0\0\0WEBPxxxx' >"$W/w.webp"
t_eq "kind: webp" "webp" "$(_shell::screen::image::kind "$W/w.webp")"
printf 'hello' >"$W/lie.png"
t_rc "a text file named .png is refused" "$RETURN_INVALID" shell::screen::image::resize --pct 50 "$W/lie.png"
t_eq "png size from the header" "100x50" "$(_shell::screen::image::dims "$W/shot.png")"

# --- resize ---------------------------------------------------------------------
out="$(shell::screen::image::resize --pct 50 "$W/shot.png" 2>"$T_HOME/err")"
t_eq "resize: stdout is only the new path" "$W/shot-resized.png" "$out"
t_has "resize: ImageMagick with a percent geometry and explicit coders" "-resize] [50%]" "$(log)"
t_has "resize: the input uses the png: coder on a fixed name" "[png:" "$(log)"
t_eq "resize: the original keeps its size" "$ORIG_SIZE" "$(size "$W/shot.png")"
t_has "resize: sizes are reported" "->" "$(cat "$T_HOME/err")"
t_eq "resize: private output" "600" "$(stat -c %a "$out" 2>/dev/null || stat -f %Lp "$out")"
reset_log
shell::screen::image::resize --max 1600 -o "$W/m.png" "$W/shot.png" >/dev/null 2>&1
t_has "resize --max uses the shrink-only flag" "[1600x1600>]" "$(log)"
reset_log
shell::screen::image::resize --width 30 --height 20 -o "$W/f.png" "$W/shot.png" >/dev/null 2>&1
t_has "resize width and height fit inside" "[30x20]" "$(log)"
reset_log
shell::screen::image::resize --width 30 --height 20 --stretch -o "$W/s.png" "$W/shot.png" >/dev/null 2>&1
t_has "resize --stretch forces the size" "[30x20!]" "$(log)"
out2="$(shell::screen::image::resize --pct 50 "$W/shot.png" 2>/dev/null)"
t_eq "resize: never overwrites, makes a unique name" "$W/shot-resized-1.png" "$out2"

# in place keeps a backup
cp "$W/shot.png" "$W/ip.png"
out="$(shell::screen::image::resize --pct 50 --in-place "$W/ip.png" 2>/dev/null)"
t_eq "resize in place: same path" "$W/ip.png" "$out"
t_eq "resize in place: backup is the original" "$ORIG_SIZE" "$(size "$W/ip.png.bak")"
t_rc "resize in place: the file is the result" 0 test "$(size "$W/ip.png")" -lt 1000
t_rc "in-place with -o is refused" "$RETURN_INVALID" shell::screen::image::resize --pct 50 --in-place -o "$W/x.png" "$W/shot.png"
t_rc "no spec given" "$RETURN_INVALID" shell::screen::image::resize "$W/shot.png"
t_rc "bad spec" "$RETURN_INVALID" shell::screen::image::resize --pct abc "$W/shot.png"
t_rc "missing file" "$RETURN_INVALID" shell::screen::image::resize --pct 50 "$W/nope.png"
printf 'old' >"$W/ex.png"
t_rc "explicit output exists" "$RETURN_EXISTS" shell::screen::image::resize --pct 50 -o "$W/ex.png" "$W/shot.png"
t_eq "the existing output is untouched" "old" "$(cat "$W/ex.png")"
t_rc "--force overwrites" 0 shell::screen::image::resize --pct 50 --force -o "$W/ex.png" "$W/shot.png"

# odd names never reach the tools as-is
for name in 'msl:x.png' 'label:hi.png' 'shot[0].png' 'a%d.png' '-dash.png' 'with space.png' '@list.png'; do
	cp "$W/shot.png" "$W/$name"
	reset_log
	res="$(cd "$W" && shell::screen::image::resize --pct 50 -- "$name" 2>/dev/null)"
	t_rc "resized: $name" 0 test -s "$res"
	t_lacks "odd name not given to ImageMagick: $name" "[$name" "$(log)"
	t_lacks "odd name not behind a coder: $name" ":$name]" "$(log)"
done

# dry run
reset_log
out="$(shell::screen::image::resize -n --pct 25 -o "$W/dry.png" "$W/shot.png" 2>&1)"
t_has "resize dry run shows the command" "-resize" "$out"
t_lacks "resize dry run runs nothing" "magick" "$(log)"
t_rc "resize dry run writes nothing" 1 test -e "$W/dry.png"

# failure paths
FAKE_FAIL=magick t_rc "resize: tool fails" "$RETURN_FAILURE" shell::screen::image::resize --pct 50 -o "$W/fail.png" "$W/shot.png"
FAKE_NOFILE=1 t_rc "resize: tool exits 0 without a file" "$RETURN_FAILURE" shell::screen::image::resize --pct 50 -o "$W/fail.png" "$W/shot.png"
t_rc "resize failure leaves no output" 1 test -e "$W/fail.png"
t_eq "no temporary directory is left" "" "$(find "$T_HOME" -name 'shell-screen.*' 2>/dev/null | head -1)"
mv "$FAKES/magick" "$FAKES/magick.off"
t_rc "resize with no tool at all" "$RETURN_NOT_FOUND" shell::screen::image::resize --pct 50 -o "$W/nt.png" "$W/shot.png"
mv "$FAKES/magick.off" "$FAKES/magick"

# --- compress -------------------------------------------------------------------
reset_log
out="$(shell::screen::image::compress "$W/shot.png" 2>"$T_HOME/err")"
t_eq "compress: new -compressed file" "$W/shot-compressed.png" "$out"
t_has "compress: png uses pngquant first, quality range from config" "pngquant [--quality=0-90]" "$(log)"
t_has "compress: the result is smaller" "Compressed with pngquant" "$(cat "$T_HOME/err")"
t_rc "compress: smaller than the original" 0 test "$(size "$out")" -lt "$(size "$W/shot.png")"
reset_log
shell::screen::image::compress --lossless -o "$W/ll.png" "$W/shot.png" >/dev/null 2>&1
t_lacks "lossless skips pngquant" "pngquant" "$(log)"
t_has "lossless uses oxipng" "oxipng" "$(log)"
reset_log
shell::screen::image::compress --strip -q 60 -o "$W/st.png" "$W/shot.png" >/dev/null 2>&1
t_has "quality is applied" "--quality=0-60" "$(log)"
t_has "strip is applied" "[--strip]" "$(log)"
reset_log
out="$(shell::screen::image::compress -q 70 "$W/photo.jpg" 2>/dev/null)"
t_eq "jpg result path" "$W/photo-compressed.jpg" "$out"
t_has "jpg uses jpegoptim with the quality cap" "[--max=70]" "$(log)"
rm -f "$FAKES/pngquant" "$FAKES/oxipng"
reset_log
shell::screen::image::compress -o "$W/im.png" "$W/shot.png" >/dev/null 2>&1
t_has "png falls back to ImageMagick" "-define] [png:compression-level=9]" "$(log)"
# several files, output directory
reset_log
mkdir -p "$W/outdir"
res="$(shell::screen::image::compress -o "$W/outdir/" "$W/shot.png" "$W/photo.jpg" 2>/dev/null)"
t_eq "several files: one path each" "2" "$(printf '%s\n' "$res" | wc -l | tr -d ' ')"
t_rc "several files into a directory" 0 test -s "$W/outdir/photo-compressed.jpg"
t_rc "several files to a single -o file is refused" "$RETURN_INVALID" shell::screen::image::compress -o "$W/one.png" "$W/shot.png" "$W/photo.jpg"
# one bad file does not stop the rest
res="$(shell::screen::image::compress "$W/lie.png" "$W/photo.jpg" 2>/dev/null)"
t_rc "a bad file makes the status non-zero" "$RETURN_INVALID" shell::screen::image::compress "$W/lie.png" "$W/photo.jpg"
t_has "the good file is still processed" "photo-compressed" "$res"
# not smaller -> nothing written
mkpng "$W/tiny.png"
head -c 30 "$W/tiny.png" >"$W/tiny2.png"
cat >"$FAKES/magick" <<'FAKE'
#!/bin/sh
for a; do last="$a"; done
{ printf '\211PNG\r\n\032\n\0\0\0\rIHDR\0\0\0002\0\0\0\031\010\006\0\0\0'; awk 'BEGIN { for (i = 0; i < 9000; i++) printf "y" }'; } >"${last#*:}"
FAKE
out="$(shell::screen::image::compress "$W/shot.png" -o "$W/big.png" 2>"$T_HOME/err")"
t_has "bigger result is not written" "nothing written" "$(cat "$T_HOME/err")"
t_rc "no file is created when it would be larger" 1 test -e "$W/big.png"
t_eq "the original path is printed instead" "$W/shot.png" "$out"
mkfake magick
# in place keeps a backup
cp "$W/photo.jpg" "$W/ipj.jpg"
shell::screen::image::compress --in-place "$W/ipj.jpg" >/dev/null 2>&1
t_rc "compress in place: backup exists" 0 test -s "$W/ipj.jpg.bak"
t_rc "compress in place: the file shrank" 0 test "$(size "$W/ipj.jpg")" -lt "$(size "$W/ipj.jpg.bak")"
# failures and validation
mv "$FAKES/jpegoptim" "$FAKES/jpegoptim.off"
mv "$FAKES/magick" "$FAKES/magick.off"
t_rc "compress with no tool for jpg" "$RETURN_NOT_FOUND" shell::screen::image::compress -o "$W/nt.jpg" "$W/photo.jpg"
mv "$FAKES/jpegoptim.off" "$FAKES/jpegoptim"
mv "$FAKES/magick.off" "$FAKES/magick"
FAKE_FAIL=jpegoptim t_rc "compress: tool fails" "$RETURN_FAILURE" shell::screen::image::compress -o "$W/ff.jpg" "$W/photo.jpg"
t_rc "compress: bad quality" "$RETURN_INVALID" shell::screen::image::compress -q 0 "$W/photo.jpg"
t_rc "compress: no file" "$RETURN_INVALID" shell::screen::image::compress
t_rc "compress: unknown option" "$RETURN_INVALID" shell::screen::image::compress --bogus "$W/photo.jpg"
reset_log
out="$(shell::screen::image::compress -n -q 50 "$W/photo.jpg" 2>&1)"
t_has "compress dry run prints the command" "jpegoptim" "$out"
t_lacks "compress dry run runs nothing" "jpegoptim [" "$(log)"

# --- convert --------------------------------------------------------------------
reset_log
out="$(shell::screen::image::convert "$W/shot.png" webp -q 80 2>/dev/null)"
t_eq "convert: new file next to the original" "$W/shot.webp" "$out"
t_eq "convert: the original is kept" "$ORIG_SIZE" "$(size "$W/shot.png")"
t_has "convert: quality passed" "[80]" "$(log)"
out="$(shell::screen::image::convert "$W/shot.png" webp 2>/dev/null)"
t_eq "convert: unique name on collision" "$W/shot-1.webp" "$out"
t_rc "convert to the same format" "$RETURN_INVALID" shell::screen::image::convert "$W/shot.png" png
t_rc "convert to an unknown format" "$RETURN_INVALID" shell::screen::image::convert "$W/shot.png" bmp
t_rc "convert without a format" "$RETURN_INVALID" shell::screen::image::convert "$W/shot.png"
t_rc "convert a non-image" "$RETURN_INVALID" shell::screen::image::convert "$W/lie.png" jpg
t_rc "convert: bad quality" "$RETURN_INVALID" shell::screen::image::convert "$W/shot.png" jpg -q 500
out="$(shell::screen::image::convert -n "$W/shot.png" jpg 2>&1)"
t_has "convert dry run" "-quality" "$out"

# --- help -----------------------------------------------------------------------
t_has "resize help" "--max" "$(shell::screen::image::resize -h)"
t_has "compress help" "--strip" "$(shell::screen::image::compress -h)"
t_has "convert help" "png|jpg|webp" "$(shell::screen::image::convert -h)"

PATH="$SCREEN_ORIG_PATH"
t_done
