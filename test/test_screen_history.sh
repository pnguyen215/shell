#!/usr/bin/env bash
# shell::screen::history::*: recording, listing, selectors, delete, prune (every rule), clear, corrupt and missing
# entries, locking (stale, concurrent writers) and the config switch.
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
SHELL_SCREEN_HISTORY_FILE="$SHELL_SCREEN_DIR/history.tsv"
SHELL_SCREEN_HISTORY_LOCK="$SHELL_SCREEN_DIR/history.lock.d"
H="$SHELL_SCREEN_HISTORY_FILE"
W="$T_HOME/shots"
mkdir -p "$W"
log() { cat "$LOG"; }
reset_log() { : >"$LOG"; }
nlines() { grep -c '' "$H" 2>/dev/null || printf 0; }
mkpng() { {
	printf '\211PNG\r\n\032\n\0\0\0\rIHDR\0\0\0d\0\0\0002\010\006\0\0\0'
	awk -v n="${2:-100}" 'BEGIN { for (i = 0; i < n; i++) printf "x" }'
} >"$1"; }
# rec <epoch> <path>: a valid record
rec() { printf 'v1\t%s\t2026-01-01T00:00:00+0000\tfull\tmaim\tpng\t100x50\t%s\t%s\n' "$1" "${3:-124}" "$2"; }
leftovers() { find "$SHELL_SCREEN_DIR" -mindepth 1 -maxdepth 1 ! -name history.tsv ! -name screen.conf; }
reset_hist() { rm -rf "$H" "$SHELL_SCREEN_HISTORY_LOCK"; }

mkpng "$W/a.png"
mkpng "$W/b.png"
mkpng "$W/c.png"

# --- add ------------------------------------------------------------------------
t_rc "add records a capture" 0 _shell::screen::history::add "$W/a.png" full maim png
t_eq "one line" "1" "$(nlines)"
line="$(cat "$H")"
t_eq "nine fields" "9" "$(printf '%s' "$line" | awk -F'\t' '{ print NF }')"
t_eq "version tag" "v1" "$(printf '%s' "$line" | cut -f1)"
t_has "epoch is numeric" "" "$(printf '%s' "$line" | cut -f2 | grep -E '^[0-9]+$')"
t_eq "mode" "full" "$(printf '%s' "$line" | cut -f4)"
t_eq "backend" "maim" "$(printf '%s' "$line" | cut -f5)"
t_eq "format" "png" "$(printf '%s' "$line" | cut -f6)"
t_eq "pixel size read from the PNG header" "100x50" "$(printf '%s' "$line" | cut -f7)"
t_eq "bytes" "$(wc -c <"$W/a.png" | tr -d ' ')" "$(printf '%s' "$line" | cut -f8)"
t_eq "absolute path" "$W/a.png" "$(printf '%s' "$line" | cut -f9)"
t_eq "the index is private (600)" "600" "$(stat -c %a "$H" 2>/dev/null || stat -f %Lp "$H")"
t_eq "no temp or lock files remain" "" "$(leftovers)"
t_rc "a relative path is refused" "$RETURN_INVALID" _shell::screen::history::add "a.png" full maim png
t_rc "a path with a tab is refused" "$RETURN_INVALID" _shell::screen::history::add "$W/x	y.png" full maim png
t_eq "mode is sanitised" "fu_ll" "$(
	reset_hist
	_shell::screen::history::add "$W/a.png" 'fu	ll' maim png
	cut -f4 "$H"
)"
reset_hist

# the switch
shell::screen::config::set history off >/dev/null 2>&1
t_rc "history off: add succeeds and does nothing" 0 _shell::screen::history::add "$W/a.png" full maim png
t_rc "history off: no file" 1 test -e "$H"
shell::screen::config::set history on >/dev/null 2>&1

# --- list -----------------------------------------------------------------------
t_has "empty history says so" "empty" "$(shell::screen::history::list 2>&1)"
t_eq "empty --tsv prints nothing" "" "$(shell::screen::history::list --tsv 2>&1)"
{
	rec 1000 "$W/a.png"
	rec 2000 "$W/b.png"
	rec 3000 "$W/c.png"
} >"$H"
out="$(shell::screen::history::list 2>/dev/null)"
t_has "list: header" "STATE" "$out"
t_eq "list: newest first" "$W/c.png" "$(printf '%s\n' "$out" | sed -n '2p' | awk '{ print $NF }')"
t_eq "list: oldest last" "$W/a.png" "$(printf '%s\n' "$out" | sed -n '4p' | awk '{ print $NF }')"
t_has "list: shows pixel size" "100x50" "$out"
t_eq "list --tsv: position, record, state" "1	v1	3000" "$(shell::screen::history::list --tsv | sed -n '1p' | cut -f1-3)"
t_eq "list -n 1" "1" "$(shell::screen::history::list -n 1 --tsv | wc -l | tr -d ' ')"
t_has "list -n says there is more" "of 3" "$(shell::screen::history::list -n 1 2>&1)"
t_rc "list: bad -n" "$RETURN_INVALID" shell::screen::history::list -n x
rm -f "$W/b.png"
t_has "a missing file is flagged" "MISSING" "$(shell::screen::history::list 2>/dev/null)"
t_eq "--tsv state" "missing" "$(shell::screen::history::list --tsv | sed -n '2p' | awk -F'\t' '{ print $NF }')"
mkpng "$W/b.png"

# --- corrupt lines --------------------------------------------------------------
{
	cat "$H"
	printf 'garbage\n'
	printf 'v1\tx\n'
	printf 'v1\tabc\t2026\tfull\tmaim\tpng\t1x1\t5\t/x\n'
	printf 'v1\t5\t2026\tfull\tmaim\tpng\t1x1\t5\trelative.png\n'
} >"$H.new" && mv "$H.new" "$H"
out="$(shell::screen::history::list 2>&1)"
t_has "corrupt lines are counted" "4 unreadable" "$out"
t_eq "the valid records are still listed" "3" "$(shell::screen::history::list --tsv | wc -l | tr -d ' ')"
t_rc "list works on a corrupt index" 0 shell::screen::history::list

# --- selectors, show -----------------------------------------------------------
out="$(shell::screen::history::show last)"
t_has "show last = newest" "path: $W/c.png" "$out"
t_has "show by position" "path: $W/a.png" "$(shell::screen::history::show 3)"
t_has "show by path" "path: $W/b.png" "$(shell::screen::history::show "$W/b.png")"
t_has "show by relative path" "path: $W/b.png" "$(cd "$W" && shell::screen::history::show b.png)"
t_has "show reports the file state" "present" "$out"
t_rc "show: no such position" "$RETURN_NOT_FOUND" shell::screen::history::show 9
t_rc "show: not in the history" "$RETURN_NOT_FOUND" shell::screen::history::show /nowhere.png
t_rc "show: no selector" "$RETURN_INVALID" shell::screen::history::show

# --- open, copy -----------------------------------------------------------------
printf '#!/bin/sh\nprintf "xdg-open %%s\\n" "$*" >>"$FAKE_LOG"\n' >"$FAKES/xdg-open"
chmod +x "$FAKES/xdg-open"
reset_log
shell::screen::history::open last >/dev/null 2>&1
t_has "open uses the viewer on the path" "xdg-open $W/c.png" "$(log)"
t_has "open dry run prints the command" "xdg-open" "$(shell::screen::history::open -n last 2>&1)"
rm -f "$W/a.png"
t_rc "open a missing file" "$RETURN_NOT_FOUND" shell::screen::history::open 3
t_rc "copy a missing file" "$RETURN_NOT_FOUND" shell::screen::history::copy 3
mkpng "$W/a.png"
reset_log
shell::screen::history::copy last >/dev/null 2>&1
t_has "copy sends the image to the clipboard" "xclip" "$(log)"
reset_log
shell::screen::history::copy --path last >/dev/null 2>&1
t_has "copy --path puts the text on the clipboard" "wl-copy" "$(log)"

# --- delete ---------------------------------------------------------------------
reset_hist
{
	rec 1000 "$W/a.png"
	rec 2000 "$W/b.png"
	rec 3000 "$W/c.png"
} >"$H"
t_rc "delete --keep-files" 0 shell::screen::history::delete --keep-files 2 </dev/null
t_eq "the entry is gone" "2" "$(nlines)"
t_rc "the file is kept" 0 test -f "$W/b.png"
t_rc "delete without --yes and no terminal: refused" "$RETURN_FAILURE" shell::screen::history::delete last </dev/null
t_eq "refused: the index is unchanged" "2" "$(nlines)"
t_rc "refused: the file is kept" 0 test -f "$W/c.png"
t_rc "delete dry run" 0 shell::screen::history::delete -n --yes last </dev/null
t_eq "dry run: unchanged" "2" "$(nlines)"
t_rc "dry run: the file is kept" 0 test -f "$W/c.png"
t_rc "delete --yes" 0 shell::screen::history::delete --yes last </dev/null
t_eq "yes: entry removed" "1" "$(nlines)"
t_rc "yes: the file is deleted" 1 test -f "$W/c.png"
t_rc "delete: no such entry" "$RETURN_NOT_FOUND" shell::screen::history::delete 7
t_rc "delete: no selector" "$RETURN_INVALID" shell::screen::history::delete
t_rc "delete: unknown option" "$RETURN_INVALID" shell::screen::history::delete --bogus last
mkpng "$W/c.png"

# --- prune ----------------------------------------------------------------------
now="$(date +%s)"
old=$((now - 40 * 86400))
fresh=$((now - 1000))
reset_hist
{
	rec "$old" "$W/a.png"
	rec "$((fresh - 20))" "$W/b.png"
	rec "$fresh" "$W/c.png"
} >"$H"
out="$(shell::screen::history::prune --days 30 -n 2>&1 </dev/null)"
t_has "dry run lists the file it would delete" "$W/a.png" "$out"
t_has "dry run changes nothing" "Dry run" "$out"
t_eq "dry run: all entries remain" "3" "$(nlines)"
t_rc "prune deleting files without confirmation is refused" "$RETURN_FAILURE" shell::screen::history::prune --days 30 </dev/null
t_eq "refused: all entries remain" "3" "$(nlines)"
t_rc "refused: the file is kept" 0 test -f "$W/a.png"
t_rc "prune --keep-files needs no confirmation" 0 shell::screen::history::prune --days 30 --keep-files </dev/null
t_eq "keep-files: the old entry is gone" "2" "$(nlines)"
t_rc "keep-files: the file is still there" 0 test -f "$W/a.png"

reset_hist
{
	rec "$old" "$W/a.png"
	rec "$((fresh - 20))" "$W/b.png"
	rec "$fresh" "$W/c.png"
} >"$H"
t_rc "prune --keep 1 --yes" 0 shell::screen::history::prune --keep 1 --yes </dev/null
t_eq "keep 1: one entry remains" "1" "$(nlines)"
t_eq "keep 1: the newest remains" "$W/c.png" "$(cut -f9 "$H")"
t_rc "keep 1: the older files are deleted" 1 test -f "$W/b.png"
t_rc "keep 1: the newest file stays" 0 test -f "$W/c.png"
mkpng "$W/a.png"
mkpng "$W/b.png"

# max-mb: three 1 MB files, budget 2 MB -> the oldest goes
reset_hist
for n in a b c; do mkpng "$W/$n.png" 1000000; done
{
	rec 1000 "$W/a.png"
	rec 2000 "$W/b.png"
	rec 3000 "$W/c.png"
} >"$H"
out="$(shell::screen::history::prune --max-mb 2 -n 2>&1 </dev/null)"
t_has "max-mb: the oldest would go" "$W/a.png" "$out"
t_lacks "max-mb: the newer ones stay" "$W/c.png" "$out"
shell::screen::history::prune --max-mb 2 --yes </dev/null >/dev/null 2>&1
t_eq "max-mb: two entries remain" "2" "$(nlines)"
t_rc "max-mb: the oldest file is deleted" 1 test -f "$W/a.png"
for n in a b c; do mkpng "$W/$n.png"; done

# missing + invalid
reset_hist
rm -f "$W/b.png"
{
	rec 1000 "$W/a.png"
	rec 2000 "$W/b.png"
	printf 'junk line\n'
	rec 3000 "$W/c.png"
} >"$H"
t_rc "prune --missing --invalid" 0 shell::screen::history::prune --missing --invalid </dev/null
t_eq "only the two valid, present records remain" "2" "$(nlines)"
t_lacks "the missing entry is gone" "b.png" "$(cat "$H")"
t_lacks "the junk line is gone" "junk" "$(cat "$H")"
t_rc "the present files are untouched" 0 test -f "$W/a.png"
t_has "nothing to prune" "Nothing to prune" "$(shell::screen::history::prune --missing 2>&1 </dev/null)"
mkpng "$W/b.png"

# configured retention
reset_hist
{
	rec 1000 "$W/a.png"
	rec 2000 "$W/b.png"
	rec 3000 "$W/c.png"
} >"$H"
shell::screen::config::set history.keep 2 >/dev/null 2>&1
shell::screen::history::prune --keep-files </dev/null >/dev/null 2>&1
t_eq "no options: history.keep applies" "2" "$(nlines)"
shell::screen::config::set history.keep 200 >/dev/null 2>&1
t_rc "prune: bad number" "$RETURN_INVALID" shell::screen::history::prune --days x
t_rc "prune: option without a value" "$RETURN_INVALID" shell::screen::history::prune --keep
t_rc "prune: unknown option" "$RETURN_INVALID" shell::screen::history::prune --bogus

# add trims the index to history.keep (never the files)
reset_hist
shell::screen::config::set history.keep 2 >/dev/null 2>&1
for n in a b c; do
	_shell::screen::history::add "$W/$n.png" full maim png
	sleep 1
done
t_eq "keep 2: the index holds two" "2" "$(nlines)"
t_lacks "keep 2: the oldest entry was dropped" "a.png" "$(cat "$H")"
t_rc "keep 2: no file was deleted" 0 test -f "$W/a.png"
shell::screen::config::set history.keep 200 >/dev/null 2>&1

# --- clear ----------------------------------------------------------------------
reset_hist
{
	rec 1000 "$W/a.png"
	rec 2000 "$W/b.png"
} >"$H"
t_rc "clear without --yes and no terminal" "$RETURN_FAILURE" shell::screen::history::clear </dev/null
t_eq "refused: entries remain" "2" "$(nlines)"
t_rc "clear dry run" 0 shell::screen::history::clear -n </dev/null
t_eq "dry run: entries remain" "2" "$(nlines)"
t_rc "clear --yes" 0 shell::screen::history::clear --yes </dev/null
t_eq "cleared" "0" "$(grep -c '' "$H")"
t_rc "files stay after clear" 0 test -f "$W/a.png"
{
	rec 1000 "$W/a.png"
} >"$H"
t_rc "clear --files without --yes is refused" "$RETURN_FAILURE" shell::screen::history::clear --files </dev/null
t_rc "its file is kept" 0 test -f "$W/a.png"
t_rc "clear --files --yes" 0 shell::screen::history::clear --files --yes </dev/null
t_rc "the file is deleted" 1 test -f "$W/a.png"
mkpng "$W/a.png"

# --- locking --------------------------------------------------------------------
reset_hist
mkdir -p "$SHELL_SCREEN_HISTORY_LOCK"
echo 999999 >"$SHELL_SCREEN_HISTORY_LOCK/pid"
t_rc "a lock held by a dead process is taken over" 0 _shell::screen::history::add "$W/a.png" full maim png
t_eq "the record was written" "1" "$(nlines)"
t_rc "the lock is released" 1 test -e "$SHELL_SCREEN_HISTORY_LOCK"
mkdir -p "$SHELL_SCREEN_HISTORY_LOCK"
echo $$ >"$SHELL_SCREEN_HISTORY_LOCK/pid"
touch -t 202001010000 "$SHELL_SCREEN_HISTORY_LOCK"
t_rc "an old lock is taken over even with a live pid" 0 _shell::screen::history::add "$W/b.png" full maim png
t_eq "second record" "2" "$(nlines)"
t_eq "no stale lock leftovers" "" "$(leftovers | grep lock)"

# concurrent writers lose nothing
reset_hist
for i in 1 2 3 4 5 6; do
	(_shell::screen::history::add "$W/a.png" full maim png) &
done
wait
t_eq "six concurrent writers: six records" "6" "$(nlines)"
t_eq "every record is intact" "0" "$(shell::screen::history::list --tsv | awk -F'\t' 'NF != 11 { n++ } END { print n + 0 }')"
t_eq "no leftovers" "" "$(leftovers)"

# unwritable directory is reported, not fatal
chmod 500 "$SHELL_SCREEN_DIR"
t_rc "add in an unwritable directory fails cleanly" 1 _shell::screen::history::add "$W/a.png" full maim png
chmod 700 "$SHELL_SCREEN_DIR"

# --- help -----------------------------------------------------------------------
t_has "list help" "--tsv" "$(shell::screen::history::list -h)"
t_has "prune help" "--max-mb" "$(shell::screen::history::prune -h)"
t_has "clear help" "--files" "$(shell::screen::history::clear -h)"
t_has "browse help" "Ctrl-D" "$(shell::screen::history::browse -h)"

PATH="$SCREEN_ORIG_PATH"
t_done
