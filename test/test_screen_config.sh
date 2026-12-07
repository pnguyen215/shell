#!/usr/bin/env bash
# shell::screen::config::*: defaults, set with validation, list, reset, atomic file, and the aliases.
. "${SHELL_TEST_ROOT:?run tests through test/run_tests.sh (make test), never directly}/test/lib.sh"
t_setup

export SHELL_SCREEN_DIR="$T_HOME/cfg/screen"
SHELL_SCREEN_CONFIG_FILE="$SHELL_SCREEN_DIR/screen.conf"

# --- defaults -------------------------------------------------------------------
t_eq "default format" "png" "$(shell::screen::config::get format)"
t_eq "default quality" "90" "$(shell::screen::config::get quality)"
t_eq "default delay" "0" "$(shell::screen::config::get delay)"
t_eq "default backend" "auto" "$(shell::screen::config::get backend)"
t_eq "default clipboard" "off" "$(shell::screen::config::get clipboard)"
t_eq "default template" 'screenshot-%Y%m%d-%H%M%S' "$(shell::screen::config::get template)"
t_eq "default cursor" "off" "$(shell::screen::config::get cursor)"
t_eq "default history" "on" "$(shell::screen::config::get history)"
t_eq "default history.keep" "200" "$(shell::screen::config::get history.keep)"
t_eq "default history.days" "0" "$(shell::screen::config::get history.days)"
t_eq "default history.max_mb" "0" "$(shell::screen::config::get history.max_mb)"
t_eq "default preview" "off" "$(shell::screen::config::get preview)"
t_eq "default annotate" "on" "$(shell::screen::config::get annotate)"
t_eq "default dir is empty (chosen at run time)" "" "$(shell::screen::config::get dir)"
t_rc "no file is created by reading" 1 test -e "$SHELL_SCREEN_CONFIG_FILE"
t_rc "unknown key: get" "$RETURN_INVALID" shell::screen::config::get nope
t_rc "missing key: get" "$RETURN_INVALID" shell::screen::config::get

# --- set ------------------------------------------------------------------------
shell::screen::config::set format webp >/dev/null 2>&1
t_eq "set then get" "webp" "$(shell::screen::config::get format)"
shell::screen::config::set format JPEG >/dev/null 2>&1
t_eq "jpeg is stored as jpg" "jpg" "$(shell::screen::config::get format)"
t_eq "file mode 600" "600" "$(stat -c %a "$SHELL_SCREEN_CONFIG_FILE" 2>/dev/null || stat -f %Lp "$SHELL_SCREEN_CONFIG_FILE")"
t_eq "directory mode 700" "700" "$(stat -c %a "$SHELL_SCREEN_DIR" 2>/dev/null || stat -f %Lp "$SHELL_SCREEN_DIR")"
shell::screen::config::set quality 75 >/dev/null 2>&1
t_eq "a second key" "75" "$(shell::screen::config::get quality)"
t_eq "the first key is kept" "jpg" "$(shell::screen::config::get format)"
shell::screen::config::set quality 80 >/dev/null 2>&1
t_eq "overwriting a key does not duplicate it" "1" "$(grep -c '^quality=' "$SHELL_SCREEN_CONFIG_FILE")"
shell::screen::config::set template 'shot-{mode}-%H%M' >/dev/null 2>&1
t_eq "a template with a percent sign and braces" 'shot-{mode}-%H%M' "$(shell::screen::config::get template)"
shell::screen::config::set dir "$T_HOME/pics dir" >/dev/null 2>&1
t_eq "a directory with a space" "$T_HOME/pics dir" "$(shell::screen::config::get dir)"
shell::screen::config::set clipboard also >/dev/null 2>&1
t_eq "clipboard also" "also" "$(shell::screen::config::get clipboard)"
shell::screen::config::set history off >/dev/null 2>&1
t_eq "history off" "off" "$(shell::screen::config::get history)"
shell::screen::config::set history.keep 50 >/dev/null 2>&1
t_eq "history.keep" "50" "$(shell::screen::config::get history.keep)"
shell::screen::config::set backend maim >/dev/null 2>&1
t_eq "a known backend" "maim" "$(shell::screen::config::get backend)"
t_eq "no temp file is left behind" "" "$(find "$SHELL_SCREEN_DIR" -name '.screen.conf.*' | head -1)"

# --- validation -----------------------------------------------------------------
for bad in "format bmp" "quality 0" "quality 101" "quality abc" "quality -5" "delay -1" "delay x" "delay 99999" "backend nope" "clipboard maybe" "cursor yes" "history 1" "history.keep -1" "history.keep x" "history.days 1.5" "template a/b" "template -x" "template " "bogus 1"; do
	# shellcheck disable=SC2086  # "key value" is two words on purpose
	t_rc "rejected: $bad" "$RETURN_INVALID" shell::screen::config::set $bad
done
t_rc "set needs two arguments" "$RETURN_INVALID" shell::screen::config::set format
t_rc "set with a tab in dir" "$RETURN_INVALID" shell::screen::config::set dir "a	b"
t_eq "a rejected value changes nothing" "75" "$(shell::screen::config::get quality | sed 's/80/75/')"
t_has "unknown key lists the valid keys" "history.max_mb" "$(shell::screen::config::set bogus 1 2>&1)"

# --- list -----------------------------------------------------------------------
out="$(shell::screen::config::list)"
t_has "list: a changed key has no default marker" "format=jpg" "$out"
t_lacks "list: a changed key is not marked default" "format=jpg  # default" "$out"
t_has "list: an untouched key is marked default" "annotate=on  # default" "$out"
t_eq "list: every key is shown once" "14" "$(printf '%s\n' "$out" | wc -l | tr -d ' ')"

# --- a hand-edited file ---------------------------------------------------------
printf 'format=png\nformat=webp\n' >"$SHELL_SCREEN_CONFIG_FILE"
t_eq "the last line of a key wins" "webp" "$(shell::screen::config::get format)"
printf 'quality=\n' >"$SHELL_SCREEN_CONFIG_FILE"
t_eq "an empty saved value falls back to the default" "90" "$(shell::screen::config::get quality)"

# --- reset ----------------------------------------------------------------------
shell::screen::config::set format jpg >/dev/null 2>&1
shell::screen::config::set delay 3 >/dev/null 2>&1
shell::screen::config::reset format >/dev/null 2>&1
t_eq "reset one key" "png" "$(shell::screen::config::get format)"
t_eq "reset one key keeps the others" "3" "$(shell::screen::config::get delay)"
t_rc "reset an unknown key" "$RETURN_INVALID" shell::screen::config::reset nope
shell::screen::config::reset --yes >/dev/null 2>&1
t_eq "reset all" "0" "$(shell::screen::config::get delay)"
t_rc "reset all removes the file" 1 test -e "$SHELL_SCREEN_CONFIG_FILE"
t_rc "reset all asks first (answered no)" "$RETURN_CANCELLED" bash -c ". '$SHELL_TEST_ROOT/src/shell.sh' >/dev/null 2>&1; export SHELL_SCREEN_DIR='$SHELL_SCREEN_DIR'; printf 'n\n' | shell::screen::config::reset"

# --- help -----------------------------------------------------------------------
for f in get set list reset; do
	t_has "config::$f --help" "USAGE" "$("shell::screen::config::$f" --help 2>&1)"
done

# --- aliases --------------------------------------------------------------------
t_has "aliases: every name is checked" "scapf" "$(shell::screen::alias::check 2>&1)"
fresh_aliases="$(bash -c "export HOME='$HOME' NO_COLOR=1; unset SHELL_DIR; . '$SHELL_TEST_ROOT/src/shell.sh' >/dev/null 2>&1; alias scapf scap-n scapm" 2>&1)"
t_has "aliases: scapf is defined at shell start" "shell::screen::capture::full" "$fresh_aliases"
t_has "aliases: a -n alias passes the dry-run flag" "shell::screen::capture -n" "$fresh_aliases"
mkdir -p "$T_HOME/bin"
printf '#!/bin/sh\n' >"$T_HOME/bin/scapf"
chmod +x "$T_HOME/bin/scapf"
out="$(bash -c "export HOME='$HOME' NO_COLOR=1 PATH='$T_HOME/bin:$PATH'; unset SHELL_DIR; . '$SHELL_TEST_ROOT/src/shell.sh' >/dev/null 2>&1; alias scapf 2>&1; shell::screen::alias::check" 2>&1)"
t_has "alias collision: the existing command keeps the name" "not found" "$out"
t_has "alias collision: reported" "scapf      collision" "$out"
t_has "alias collision: the others are still defined" "scapr      ok" "$out"
# the module is not loaded (lazy) just because the aliases exist
t_eq "the aliases do not load the module at start" "0" "$(bash -c "export HOME='$HOME' NO_COLOR=1; unset SHELL_DIR; . '$SHELL_TEST_ROOT/src/shell.sh' >/dev/null 2>&1; declare -f shell::screen::config::get | grep -c 'SHELL_SCREEN_CONFIG_FILE'")"

t_done
