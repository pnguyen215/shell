#!/usr/bin/env bash
# shell::screen: session detection, backend selection (order and --backend override), helper checks, the doctor report.
. "${SHELL_TEST_ROOT:?run tests through test/run_tests.sh (make test), never directly}/test/lib.sh"
t_setup
. "$SHELL_TEST_ROOT/test/support/screen_fakes.sh"

FAKES="$T_HOME/fakes"
LOG="$T_HOME/fake.log"
screen_fakes_install "$FAKES"
screen_env "$FAKES" "$LOG"

# --- session --------------------------------------------------------------------
SHELL_OS_TYPE=macos
t_eq "macOS: session" "macos" "$(_shell::screen::session)"
SHELL_OS_TYPE=linux
t_rc "linux with no display: not supported" "$RETURN_NOT_SUPPORTED" _shell::screen::session
t_eq "linux with no display: none" "none" "$(_shell::screen::session)"
t_eq "DISPLAY only: x11" "x11" "$(DISPLAY=:0 _shell::screen::session)"
t_eq "WAYLAND_DISPLAY: wayland" "wayland" "$(WAYLAND_DISPLAY=wayland-0 _shell::screen::session)"
t_eq "wayland wins over XWayland's DISPLAY" "wayland" "$(DISPLAY=:0 WAYLAND_DISPLAY=wayland-0 _shell::screen::session)"
t_eq "XDG_SESSION_TYPE=x11 keeps x11 even with WAYLAND_DISPLAY" "x11" "$(XDG_SESSION_TYPE=x11 DISPLAY=:0 WAYLAND_DISPLAY=wayland-0 _shell::screen::session)"
t_eq "XDG_SESSION_TYPE=wayland" "wayland" "$(XDG_SESSION_TYPE=wayland _shell::screen::session)"

# --- headless / SSH -------------------------------------------------------------
t_rc "headless: fails early" "$RETURN_NOT_SUPPORTED" _shell::screen::require_display none
t_has "headless: says there is no display" "No display" "$(_shell::screen::require_display none 2>&1)"
t_has "ssh: says SSH" "SSH" "$(SSH_CONNECTION='1 2 3 4' _shell::screen::require_display none 2>&1)"
t_has "macOS over ssh: refuses" "SSH session" "$(SSH_CONNECTION='1 2 3 4' _shell::screen::require_display macos 2>&1)"
t_rc "macOS over ssh with the override: allowed" 0 env SHELL_SCREEN_ALLOW_SSH=1 SSH_CONNECTION='1 2 3 4' bash -c ". '$SHELL_TEST_ROOT/src/shell.sh' >/dev/null 2>&1; _shell::screen::require_display macos"
t_rc "x11 session: ok" 0 _shell::screen::require_display x11

# --- tool lists and keys --------------------------------------------------------
t_eq "macOS tools" "screencapture" "$(_shell::screen::tools_for macos)"
t_eq "x11 tools, in order" "maim scrot import" "$(_shell::screen::tools_for x11 | tr '\n' ' ' | sed 's/ $//')"
t_eq "wayland tools, in order" "grim gnome-screenshot spectacle" "$(_shell::screen::tools_for wayland | tr '\n' ' ' | sed 's/ $//')"
t_eq "gnome-screenshot key has no hyphen" "gnomeshot" "$(_shell::screen::tool::key gnome-screenshot)"

# --- backend selection ----------------------------------------------------------
t_eq "x11: maim is preferred" "maim" "$(_shell::screen::pick x11 full "" false)"
rm -f "$FAKES/maim"
t_eq "x11: scrot when maim is missing" "scrot" "$(_shell::screen::pick x11 full "" false)"
rm -f "$FAKES/scrot"
t_eq "x11: import when maim and scrot are missing" "import" "$(_shell::screen::pick x11 full "" false)"
rm -f "$FAKES/import"
t_rc "x11: no tool at all" "$RETURN_NOT_FOUND" _shell::screen::pick x11 full "" false
t_eq "x11: dry-run still names the first tool" "maim" "$(_shell::screen::pick x11 full "" true)"
screen_fakes_install "$FAKES"
t_eq "x11: forced backend" "scrot" "$(_shell::screen::pick x11 full scrot false)"
t_rc "forced backend of another session is refused" "$RETURN_INVALID" _shell::screen::pick x11 full grim false
t_eq "x11: scrot has no window by id, so maim wins even when forced order differs" "maim" "$(_shell::screen::pick x11 window "" false)"
t_eq "wayland: grim first" "grim" "$(_shell::screen::pick wayland full "" false)"
t_eq "wayland: monitor only with grim" "grim" "$(_shell::screen::pick wayland monitor "" false)"
rm -f "$FAKES/grim"
t_rc "wayland: no monitor capture without grim" "$RETURN_NOT_FOUND" _shell::screen::pick wayland monitor "" false
t_eq "wayland: gnome-screenshot serves full next" "gnome-screenshot" "$(_shell::screen::pick wayland full "" false)"
screen_fakes_install "$FAKES"
t_eq "macOS: screencapture" "screencapture" "$(_shell::screen::pick macos region "" false)"

# --- helper programs ------------------------------------------------------------
t_rc "maim region needs slop: present" 0 _shell::screen::helpers_ok maim region_select false
rm -f "$FAKES/slop"
t_rc "maim region needs slop: missing" "$RETURN_NOT_FOUND" _shell::screen::helpers_ok maim region_select false
t_has "the missing helper is named" "slop" "$(_shell::screen::helpers_ok maim region_select false 2>&1)"
t_rc "dry-run skips the helper check" 0 _shell::screen::helpers_ok maim region_select true
t_rc "maim window accepts xdotool or xwininfo" 0 _shell::screen::helpers_ok maim window_select false
screen_fakes_install "$FAKES"

# --- doctor ---------------------------------------------------------------------
export DISPLAY=:0
out="$(shell::screen::doctor --tsv 2>&1)"
t_has "doctor: full is ok" "full	ok	maim, scrot, import" "$out"
t_has "doctor: region" "region_select	ok	maim" "$out"
t_has "doctor: clipboard ok on x11 with xclip" "clipboard	ok	xclip" "$out"
t_has "doctor: convert ok with magick" "convert	ok	magick" "$out"
t_has "doctor: resize ok with magick" "resize	ok	magick" "$out"
t_has "doctor: compress ok with magick" "compress	ok	magick" "$out"
t_has "doctor: scripted annotation ok with magick" "annotate	ok	magick (scripted)" "$out"
t_has "doctor: no annotation UI is reported" "annotate_ui	missing" "$out"
t_has "doctor: no terminal image tool is only partial" "preview	partial" "$out"
rm -f "$FAKES/slop" "$FAKES/xclip"
out="$(shell::screen::doctor --tsv 2>&1)"
t_has "doctor: a capability with a missing helper is partial" "region_select	ok	scrot, import" "$out"
t_has "doctor: clipboard missing" "clipboard	missing	xclip" "$out"
unset DISPLAY
t_rc "doctor: no display is reported" "$RETURN_NOT_SUPPORTED" shell::screen::doctor --tsv
t_has "doctor --help" "USAGE" "$(shell::screen::doctor --help 2>&1)"

PATH="$SCREEN_ORIG_PATH"
t_done
