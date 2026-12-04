#!/usr/bin/env bash
# shell::nvim::tools::* : package presets, the profile's own list file, validation and the headless Mason call
# (a fake nvim records what it was asked to do: profile, packages, script).
. "${SHELL_TEST_ROOT:?run tests through test/run_tests.sh (make test), never directly}/test/lib.sh"
t_setup
. "$SHELL_TEST_ROOT/test/support/nvim_toolkit.sh"
unset NVIM_APPNAME XDG_CONFIG_HOME
nv_fake_nvim
export SHELL_NVIM_BIN="$HOME/fakebin/nvim"
shell::nvim::profile::create work >/dev/null 2>&1
W="$HOME/.config/nvim-work"
logged() { cat "$FAKE_NVIM_LOG"; }

# --- list ----------------------------------------------------------------------------
t_rc "list: default presets" 0 shell::nvim::tools::list --profile work
t_eq "list: lua and shell" "lua-language-server
stylua
bash-language-server
shellcheck
shfmt
bash-debug-adapter" "$T_OUT"
t_rc "list: a language" 0 shell::nvim::tools::list --profile work --lang python
t_has "list python: pyright" "pyright" "$T_OUT"
t_has "list python: ruff" "ruff" "$T_OUT"
t_lacks "list python: not lua" "stylua" "$T_OUT"
t_rc "list: several languages, comma and space" 0 shell::nvim::tools::list --profile work --lang "go,rust java"
t_has "list: go" "gopls" "$T_OUT"
t_has "list: rust" "rust-analyzer" "$T_OUT"
t_has "list: java" "jdtls" "$T_OUT"
t_rc "list: all" 0 shell::nvim::tools::list --profile work --lang all
t_has "list all: markdown" "marksman" "$T_OUT"
t_has "list all: docker" "hadolint" "$T_OUT"
t_eq "list: no duplicates" "$(printf '%s\n' "$T_OUT" | sort -u | wc -l | tr -d ' ')" "$(printf '%s\n' "$T_OUT" | wc -l | tr -d ' ')"
t_rc "list: unknown language" 2 shell::nvim::tools::list --profile work --lang cobol
t_has "list: names the choices" "choose from" "$T_OUT"
t_rc "list --langs" 0 shell::nvim::tools::list --langs
t_has "langs: python" "python" "$T_OUT"
t_rc "list: option without value" 2 shell::nvim::tools::list --lang
t_rc "list: unknown option" 2 shell::nvim::tools::list --bogus
t_rc "list: help" 0 shell::nvim::tools::list -h

# --- the profile's own list ------------------------------------------------------------
t_rc "add: nothing given" 2 shell::nvim::tools::add --profile work
t_rc "add: invalid name (space)" 2 shell::nvim::tools::add --profile work "a b"
t_rc "add: invalid name (semicolon)" 2 shell::nvim::tools::add --profile work 'x;rm'
t_rc "add: invalid name (upper case)" 2 shell::nvim::tools::add --profile work "Terraform"
t_rc "add: invalid name (leading dash)" 2 shell::nvim::tools::add --profile work -- "-x"
t_rc "add: invalid name (substitution)" 2 shell::nvim::tools::add --profile work '$(id)'
t_rc "add: missing profile" 3 shell::nvim::tools::add --profile nope terraform-ls
t_rc "add -n" 0 shell::nvim::tools::add -n --profile work terraform-ls
t_has "add -n: shows the line" "terraform-ls" "$T_OUT"
t_eq "add -n: wrote nothing" "no" "$(grep -q terraform-ls "$W/mason-tools.txt" 2>/dev/null && echo yes || echo no)"
printf '# mine\nterraform-ls  # infra\n\n' >"$W/mason-tools.txt"
t_rc "add: an already listed package" 0 shell::nvim::tools::add --profile work terraform-ls
t_has "add: says it is listed" "Already listed" "$T_OUT"
t_rc "add: new packages" 0 shell::nvim::tools::add --profile work tflint eslint_d clang-format
t_eq "add: appended, comments kept" "# mine
terraform-ls  # infra

tflint
eslint_d
clang-format" "$(cat "$W/mason-tools.txt")"
t_rc "add: idempotent" 0 shell::nvim::tools::add --profile work tflint
t_eq "add: not duplicated" "1" "$(grep -c '^tflint$' "$W/mason-tools.txt")"
t_rc "list: includes the file" 0 shell::nvim::tools::list --profile work
t_has "list: terraform-ls from the file" "terraform-ls" "$T_OUT"
t_has "list: eslint_d from the file" "eslint_d" "$T_OUT"
t_lacks "list: comments are not packages" "mine" "$T_OUT"
t_rc "list --no-file" 0 shell::nvim::tools::list --profile work --no-file
t_lacks "no-file: ignores the file" "terraform-ls" "$T_OUT"
printf 'good-one\nbad one;touch x\n' >"$W/mason-tools.txt"
t_rc "list: an invalid line in the file is refused" 2 shell::nvim::tools::list --profile work
printf 'good-one\n' >"$W/mason-tools.txt"

# --- sync --------------------------------------------------------------------------------
: >"$FAKE_NVIM_LOG"
t_rc "sync -n" 0 shell::nvim::tools::sync -n --profile work --lang python
t_has "sync -n: shows the packages" "pyright" "$T_OUT"
t_has "sync -n: shows the profile" "NVIM_APPNAME=nvim-work" "$T_OUT"
t_has "sync -n: shows the headless call" "--headless" "$T_OUT"
t_eq "sync -n: nvim was not started" "" "$(logged)"

t_rc "sync" 0 shell::nvim::tools::sync --profile work --lang python
t_has "sync: ran for the profile" "APP=nvim-work" "$(logged)"
t_has "sync: headless" "--headless" "$(logged)"
t_has "sync: the Mason script" "mason_sync.lua" "$(logged)"
t_has "sync: presets and the list file" "PKGS=pyright ruff debugpy good-one" "$(logged)"
t_has "sync: says it is done" "installed" "$T_OUT"

: >"$FAKE_NVIM_LOG"
t_rc "sync --only" 0 shell::nvim::tools::sync --profile work --only "stylua,shfmt"
t_has "only: just those" "PKGS=stylua shfmt " "$(logged)"
: >"$FAKE_NVIM_LOG"
t_rc "sync --only: invalid name" 2 shell::nvim::tools::sync --profile work --only 'x;y'
t_eq "only invalid: nvim not started" "" "$(logged)"
t_rc "sync: unknown language" 2 shell::nvim::tools::sync --profile work --lang cobol
t_rc "sync: bad timeout" 2 shell::nvim::tools::sync --profile work --timeout abc
t_rc "sync: missing profile" 3 shell::nvim::tools::sync --profile nope
t_rc "sync: unknown option" 2 shell::nvim::tools::sync --bogus
t_rc "sync: help" 0 shell::nvim::tools::sync -h

FAKE_NVIM_RC=1 FAKE_NVIM_OUT="FAIL     nope (boom)" t_rc "sync: a package fails" 1 shell::nvim::tools::sync --profile work
t_has "sync failure: shows the FAIL line" "FAIL     nope (boom)" "$T_OUT"
FAKE_NVIM_RC=3 t_rc "sync: mason.nvim missing" 3 shell::nvim::tools::sync --profile work
t_has "sync: tells to sync plugins first" "plugin::sync" "$T_OUT"
FAKE_NVIM_RC=124 t_rc "sync: timeout" 10 shell::nvim::tools::sync --profile work
SHELL_NVIM_BIN="$HOME/nothing" PATH="/usr/bin:/bin" t_rc "sync: nvim missing" 3 shell::nvim::tools::sync --profile work
t_has "sync: nvim missing hint" "shell::nvim::install" "$T_OUT"
: >"$W/mason-tools.txt"
t_rc "sync: nothing to install" 0 shell::nvim::tools::sync --profile work --lang lua --no-file
: >"$FAKE_NVIM_LOG"
t_rc "sync: the injection attempt in a file never reaches nvim" 2 shell::nvim::tools::sync --profile work --only '$(touch pwned)'
t_eq "no file was created by an injected name" "no" "$([ -e pwned ] && echo yes || echo no)"

t_done
