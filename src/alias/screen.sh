#!/usr/bin/env bash
# @file alias/screen.sh
# @brief Short aliases of the screenshot functions (scap, scapf, scapr, scapw, scapm, ...).
# @description
#   The names and targets are listed in SHELL_SCREEN_ALIASES (constant/screen.sh). Only builtins run here, so the
#   screen module itself is not loaded at shell start. A name that is already taken by an alias, function or command is
#   skipped; `shell::screen::alias::check` shows what was defined and what was skipped.

while IFS='=' read -r _shell_screen_name _shell_screen_target; do
	[ -n "$_shell_screen_name" ] || continue
	command -v "$_shell_screen_name" >/dev/null 2>&1 && continue
	# shellcheck disable=SC2139  # the target is expanded when the alias is defined, on purpose
	alias "$_shell_screen_name=$_shell_screen_target"
done <<EOF_SCREEN_ALIASES
$SHELL_SCREEN_ALIASES
EOF_SCREEN_ALIASES
unset _shell_screen_name _shell_screen_target
