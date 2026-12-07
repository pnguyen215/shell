#!/usr/bin/env bash
# shell::screen::preview and the standalone preview script: protocol choice, fzf pane mode, and that raw escape
# sequences never reach a terminal that does not understand them.
. "${SHELL_TEST_ROOT:?run tests through test/run_tests.sh (make test), never directly}/test/lib.sh"
t_setup
. "$SHELL_TEST_ROOT/test/support/screen_fakes.sh"

FAKES="$T_HOME/fakes"
LOG="$T_HOME/fake.log"
screen_fakes_install "$FAKES"
screen_env "$FAKES" "$LOG"
SHELL_OS_TYPE=linux
unset TMUX TERM_PROGRAM KITTY_WINDOW_ID ITERM_SESSION_ID SHELL_SCREEN_PREVIEW_PROTOCOL
export TERM=xterm-256color COLUMNS=80
export SHELL_SCREEN_PREVIEW_TTY=1

mkfake() {
	cat >"$FAKES/$1" <<FAKE
#!/bin/sh
printf '$1' >>"\$FAKE_LOG"
for a; do printf ' [%s]' "\$a" >>"\$FAKE_LOG"; done
printf '\n' >>"\$FAKE_LOG"
[ "\${FAKE_FAIL-}" = "$1" ] && exit 1
printf 'ART-$1\n'
FAKE
	chmod +x "$FAKES/$1"
}
log() { cat "$LOG"; }
reset_log() { : >"$LOG"; }

W="$T_HOME/work"
mkdir -p "$W"
printf '\211PNG\r\n\032\n\0\0\0\rIHDR\0\0\0d\0\0\0002\010\006\0\0\0xxxx' >"$W/shot.png"
printf 'just text' >"$W/note.png"
cp "$W/shot.png" "$W/-dash.png"
SCRIPT="$(shell::screen::preview --script)"
t_rc "the script exists" 0 test -r "$SCRIPT"
t_has "the script is under data/screen" "data/screen/preview.sh" "$SCRIPT"

# --- validation -----------------------------------------------------------------
t_rc "not an image" "$RETURN_INVALID" shell::screen::preview --fzf "$W/note.png"
t_rc "missing file" "$RETURN_INVALID" shell::screen::preview --fzf "$W/none.png"
t_rc "no argument" "$RETURN_INVALID" shell::screen::preview --fzf
t_rc "bad protocol" "$RETURN_INVALID" shell::screen::preview --protocol nope "$W/shot.png"
t_rc "unknown option" "$RETURN_INVALID" shell::screen::preview --bogus "$W/shot.png"
t_has "help" "--fzf" "$(shell::screen::preview -h)"

# --- fzf pane: text only, sized to the pane --------------------------------------
reset_log
out="$(shell::screen::preview --fzf "$W/shot.png")"
t_has "no tool: metadata only" "shot.png" "$out"
t_has "no tool: size shown" "bytes" "$out"
t_lacks "no escape bytes in the pane" "$(printf '\033')" "$out"
mkfake chafa
out="$(FZF_PREVIEW_COLUMNS=50 FZF_PREVIEW_LINES=12 shell::screen::preview --fzf "$W/shot.png")"
t_has "chafa draws in symbols" "[-f] [symbols]" "$(log)"
t_has "chafa is sized by the pane" "[50x12]" "$(log)"
t_has "its output is passed through" "ART-chafa" "$out"
reset_log
FZF_PREVIEW_COLUMNS=abc shell::screen::preview --fzf "$W/shot.png" >/dev/null
t_has "a bad pane size falls back to a default" "[60x20]" "$(log)"
reset_log
(cd "$W" && shell::screen::preview --fzf -- -dash.png >/dev/null)
t_has "a leading dash never becomes an option" "[./-dash.png]" "$(log)"
rm -f "$FAKES/chafa"
mkfake viu
shell::screen::preview --fzf "$W/shot.png" >/dev/null
t_has "viu is the second choice" "viu [-w]" "$(log)"
rm -f "$FAKES/viu"
FAKE_FAIL=none t_rc "fzf mode always succeeds on an image" 0 shell::screen::preview --fzf "$W/shot.png"

# --- terminal mode ---------------------------------------------------------------
unset SHELL_SCREEN_PREVIEW_TTY
t_rc "not a terminal: refused, nothing printed" "$RETURN_NOT_FOUND" shell::screen::preview "$W/shot.png"
export SHELL_SCREEN_PREVIEW_TTY=1
t_eq "not a terminal: no output on stdout" "" "$(shell::screen::preview "$W/shot.png" 2>/dev/null)"
# no capability at all: refuse, and never print an escape
out="$(shell::screen::preview "$W/shot.png" 2>&1)"
t_rc "nothing available" "$RETURN_NOT_FOUND" shell::screen::preview "$W/shot.png"
t_lacks "no escape sequences when nothing is supported" "$(printf '\033')" "$out"
t_has "the message names a fix" "chafa" "$out"

ln -s "$(PATH="$SCREEN_ORIG_PATH" command -v base64)" "$FAKES/base64"
mkfake chafa
reset_log
out="$(shell::screen::preview "$W/shot.png" 2>&1)"
t_has "plain terminal: chafa symbols at the terminal width" "[-s] [80x]" "$(log)"
t_eq "terminal mode writes to stderr, not stdout" "" "$(shell::screen::preview "$W/shot.png" 2>/dev/null)"

reset_log
TERM_PROGRAM=iTerm.app shell::screen::preview "$W/shot.png" >/dev/null 2>"$T_HOME/e"
t_has "iTerm2 inline image escape" "1337;File=inline=1" "$(cat "$T_HOME/e")"
mkfake imgcat
reset_log
TERM_PROGRAM=iTerm.app shell::screen::preview "$W/shot.png" >/dev/null 2>&1
t_has "iTerm2 with imgcat installed uses it" "imgcat [" "$(log)"
rm -f "$FAKES/imgcat"

mkfake kitten
reset_log
KITTY_WINDOW_ID=3 shell::screen::preview "$W/shot.png" >/dev/null 2>&1
t_has "kitty uses kitten icat" "kitten [icat]" "$(log)"
rm -f "$FAKES/kitten"
reset_log
KITTY_WINDOW_ID=3 shell::screen::preview "$W/shot.png" >/dev/null 2>&1
t_lacks "kitty without kitten does not print raw escapes (falls back to chafa symbols)" "kitten" "$(log)"
t_has "kitty without kitten falls back to chafa" "chafa" "$(log)"

reset_log
TERM=foot shell::screen::preview "$W/shot.png" >/dev/null 2>&1
t_has "a sixel terminal gets chafa sixel" "[-f] [sixel]" "$(log)"
reset_log
TMUX=/tmp/x,1,0 TERM_PROGRAM=iTerm.app shell::screen::preview "$W/shot.png" >/dev/null 2>&1
t_has "inside tmux: character art" "chafa [-s]" "$(log)"

reset_log
shell::screen::preview --protocol none "$W/shot.png" >/dev/null 2>&1
t_rc "protocol none refuses" "$RETURN_NOT_FOUND" shell::screen::preview --protocol none "$W/shot.png"
SHELL_SCREEN_PREVIEW_PROTOCOL=none t_rc "the environment sets the protocol too" "$RETURN_NOT_FOUND" shell::screen::preview "$W/shot.png"

# --- system viewer fallback -----------------------------------------------------
rm -f "$FAKES/chafa"
mkfake xdg-open
reset_log
t_rc "no display: xdg-open is not used" "$RETURN_NOT_FOUND" shell::screen::preview "$W/shot.png"
DISPLAY=:0 shell::screen::preview "$W/shot.png" >/dev/null 2>&1
t_has "with a display: xdg-open" "xdg-open [" "$(log)"
rm -f "$FAKES/xdg-open"

PATH="$SCREEN_ORIG_PATH"
t_done
