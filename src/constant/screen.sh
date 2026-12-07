#!/usr/bin/env bash
# @file constant/screen.sh
# @brief Settings of the screenshot module (shell::screen::*): paths, formats, backends, limits.
# @description
#   Everything the module writes lives under SHELL_SCREEN_DIR (mode 700, files 600):
#     ~/.shell-config/screen/
#     ├── screen.conf     key=value, one per line (shell::screen::config::*)
#     ├── history.tsv     one record per screenshot (shell::screen::history::*)
#     └── history.lock.d  lock directory held while history.tsv is rewritten
#   The configuration keys and their defaults are documented in docs/features/screen.md and listed by
#   `shell::screen::config::list`. Command-line options always override the saved values.

# The config dir keeps its own fallback so this file does not depend on load order (as constant/nvim.sh).
: "${SHELL_SCREEN_DIR:=${SHELL_CONFIG_DIR:-$HOME/.shell-config}/screen}"
SHELL_SCREEN_CONFIG_FILE="$SHELL_SCREEN_DIR/screen.conf"
SHELL_SCREEN_HISTORY_FILE="$SHELL_SCREEN_DIR/history.tsv"
SHELL_SCREEN_HISTORY_LOCK="$SHELL_SCREEN_DIR/history.lock.d"

# Standalone preview script (fzf runs it in its own process, where the library is not loaded).
SHELL_SCREEN_PREVIEW_SH="$SHELL_SRC_DIR/data/screen/preview.sh"

# Every key shell::screen::config::set accepts.
SHELL_SCREEN_CONFIG_KEYS="dir format quality delay backend clipboard template cursor history history.keep history.days history.max_mb preview annotate"

# Image formats a capture can be saved as (jpeg is accepted and stored as jpg).
SHELL_SCREEN_FORMATS="png jpg webp"

# Largest --delay accepted, in seconds.
SHELL_SCREEN_MAX_DELAY=3600

# A capture smaller than this many bytes is suspicious (macOS without the Screen Recording permission
# often yields a nearly empty image); a warning is printed, the file is kept.
SHELL_SCREEN_MIN_BYTES=1500

# Seconds after which a history lock is considered abandoned and is taken over.
SHELL_SCREEN_LOCK_STALE=30

# Short aliases (src/alias/screen.sh), one `name=target` per line. An alias is only defined when nothing of that
# name exists yet (an alias, function or command), so it can never shadow something of yours;
# `shell::screen::alias::check` reports which ones were skipped.
SHELL_SCREEN_ALIASES="scap=shell::screen::capture
scapf=shell::screen::capture::full
scapr=shell::screen::capture::region
scapw=shell::screen::capture::window
scapm=shell::screen::capture::monitor
scapfc=shell::screen::capture::full --copy-only
scaprc=shell::screen::capture::region --copy-only
scap-n=shell::screen::capture -n
scapf-n=shell::screen::capture::full -n
scapr-n=shell::screen::capture::region -n
scapw-n=shell::screen::capture::window -n
scapm-n=shell::screen::capture::monitor -n"
