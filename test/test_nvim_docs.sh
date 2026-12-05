#!/usr/bin/env bash
# The documentation matches the code: every public shell::nvim:: function and every registered feature is in
# docs/features/nvim.md, and every function's --help names itself and only mentions options the guide knows.
. "${SHELL_TEST_ROOT:?run tests through test/run_tests.sh (make test), never directly}/test/lib.sh"
t_setup
unset NVIM_APPNAME XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME
DOC="$SHELL_TEST_ROOT/docs/features/nvim.md"
DOCTXT="$(cat "$DOC")"

FUNCS="$(grep -rhoE '^shell::nvim::[a-z_:]+\(\)' "$SHELL_TEST_ROOT"/src/nvim | sed 's/()//; s/^shell::nvim:://' | sort)"
t_eq "functions found" "yes" "$([ "$(printf '%s\n' "$FUNCS" | wc -l | tr -d ' ')" -gt 60 ] && echo yes || echo no)"

for f in $(printf '%s\n' "$FUNCS"); do
	case "$DOCTXT" in
	*"\`$f"[\ \`]* | *"\`$f\`"*) t_ok ;;
	*) t_bad "docs mention function $f" ;;
	esac
	out="$("shell::nvim::$f" -h 2>&1)"
	rc=$?
	if [ "$rc" -eq 0 ]; then t_ok; else t_bad "$f -h returns 0 (got $rc)"; fi
	case "$out" in
	*"shell::nvim::$f"*) t_ok ;;
	*) t_bad "help of $f names the function" ;;
	esac
	for opt in $(printf '%s\n' "$out" | grep -oE -e '--[a-z][a-z-]+' | sort -u); do
		case "$DOCTXT" in
		*"$opt"*) ;;
		*) t_bad "docs mention $opt (from the help of $f)" ;;
		esac
	done
done

for key in $(shell::nvim::feature::list --keys); do
	case "$DOCTXT" in
	*"\`$key\`"*) t_ok ;;
	*) t_bad "docs mention feature $key" ;;
	esac
done

t_has "docs: quick start" "## Quick start" "$DOCTXT"
t_has "docs: new laptop flow" "## New laptop from a backup" "$DOCTXT"
t_has "docs: keymap cheat sheet" "## Keymap cheat sheet" "$DOCTXT"
t_has "docs: troubleshooting" "## Troubleshooting" "$DOCTXT"
t_has "docs: flag reference" "## Feature flag reference" "$DOCTXT"
t_done
