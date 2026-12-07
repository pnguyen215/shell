#!/usr/bin/env bash
# _shell::data::resolve: new layout first, other layout as a fallback, nothing invented.
. "${SHELL_TEST_ROOT:?run tests through test/run_tests.sh (make test), never directly}/test/lib.sh"
t_setup

real_src="$SHELL_SRC_DIR"
fake="$T_HOME/fake"
mkdir -p "$fake/src/data/zsh" "$fake/src/data/function"
SHELL_SRC_DIR="$fake/src"

# --- the marker ---------------------------------------------------------------
t_eq "SHELL_DATA_LAYOUT is 2" "2" "$SHELL_DATA_LAYOUT"

# --- the table is symmetric ---------------------------------------------------
bad=""
for rel in function/catalog.awk function/doc.awk function/preview.sh git/git-commit-messages.txt \
	zsh/history.awk zsh/hook.awk zsh/process.awk zsh/ssh-block.awk; do
	flat="$(_shell::data::counterpart "$rel")"
	back="$(_shell::data::counterpart "$flat")"
	[ "$back" = "$rel" ] || bad="$bad $rel"
done
t_eq "counterpart maps every file both ways" "" "$bad"
t_rc "counterpart rejects an unknown file" 1 _shell::data::counterpart nothing.awk

# --- resolution ---------------------------------------------------------------
: >"$fake/src/data/zsh/hook.awk"
t_eq "an existing path is returned unchanged" "$fake/src/data/zsh/hook.awk" "$(_shell::data::resolve "$fake/src/data/zsh/hook.awk")"
t_eq "a stale flat path finds the grouped file" "$fake/src/data/zsh/hook.awk" "$(_shell::data::resolve "$fake/src/data/zsh-hook.awk")"

: >"$fake/src/data/function-doc.awk"
t_eq "a grouped path falls back to the flat file" "$fake/src/data/function-doc.awk" "$(_shell::data::resolve "$fake/src/data/function/doc.awk")"

t_eq "a missing file is returned unchanged" "$fake/src/data/zsh/process.awk" "$(_shell::data::resolve "$fake/src/data/zsh/process.awk")"
t_eq "a path outside src/data is returned unchanged" "/elsewhere/zsh-hook.awk" "$(_shell::data::resolve /elsewhere/zsh-hook.awk)"
t_eq "an unknown file in src/data is returned unchanged" "$fake/src/data/other.awk" "$(_shell::data::resolve "$fake/src/data/other.awk")"
t_eq "an empty path stays empty" "" "$(_shell::data::resolve "")"

# --- the notice is shown once per session -------------------------------------
unset SHELL_DATA_LEGACY_NOTED
# Run in this shell (not a command substitution) to observe the flag.
_shell::data::resolve "$fake/src/data/zsh-hook.awk" >/dev/null 2>&1
t_eq "the notice flag is set after a fallback" "1" "${SHELL_DATA_LEGACY_NOTED-}"
out="$(_shell::data::resolve "$fake/src/data/zsh-hook.awk" 2>&1)"
t_lacks "the notice is not repeated" "now lives at" "$out"

SHELL_SRC_DIR="$real_src"
t_done
