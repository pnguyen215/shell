#!/usr/bin/env bash
# shell::nvim::keymap::* : the keymaps features declare, and conflict detection between enabled features and the
# profile's core keymaps (drop-in registry features stand in for the plugins).
. "${SHELL_TEST_ROOT:?run tests through test/run_tests.sh (make test), never directly}/test/lib.sh"
t_setup
. "$SHELL_TEST_ROOT/test/support/nvim_toolkit.sh"
unset NVIM_APPNAME XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME
shell::nvim::plugin::sync() { return 0; }

C="$HOME/.config/nvim-work"
shell::nvim::profile::create work --preset standard >/dev/null 2>&1
mkdir -p "$SHELL_NVIM_REGISTRY_USER_DIR"
cat >"$SHELL_NVIM_REGISTRY_USER_DIR/keys.conf" <<'CONF'
[feature test.alpha]
group   = test
desc    = Alpha
default = off
key     = n <leader>zz Alpha does zz
key     = nx <Leader>za Alpha does za

[feature test.beta]
group   = test
desc    = Beta
default = off
key     = n <Leader>zz Beta wants the same key
key     = n <leader>zb Beta does zb

[feature test.gamma]
group   = test
desc    = Gamma, needs alpha
default = off
requires = test.alpha
key     = n <leader>w Gamma shadows a core key
CONF

for fn in list conflicts; do
	t_rc "$fn: help" 0 shell::nvim::keymap::$fn -h
	t_rc "$fn: unknown option" 2 shell::nvim::keymap::$fn --bogus
	t_rc "$fn: --profile without value" 2 shell::nvim::keymap::$fn --profile
done

t_rc "conflicts: none with nothing enabled" 0 shell::nvim::keymap::conflicts --profile work
t_has "conflicts: says so" "No keymap conflicts" "$T_OUT"
shell::nvim::feature::enable -y --profile work test.alpha >/dev/null 2>&1
t_rc "list: shows declared keys" 0 shell::nvim::keymap::list --profile work --feature test
t_has "list: key" "<leader>zz" "$T_OUT"
t_has "list: owner" "test.alpha" "$T_OUT"
t_has "list: multi-mode declaration expands" "x     <Leader>za" "$T_OUT"
t_lacks "list: disabled features absent" "test.beta" "$T_OUT"
t_rc "list: core keys included" 0 shell::nvim::keymap::list --profile work
t_has "list: core owner" "core" "$T_OUT"
t_rc "conflicts: one feature alone" 0 shell::nvim::keymap::conflicts --profile work
shell::nvim::feature::enable -y --profile work test.beta >/dev/null 2>&1
t_rc "conflicts: <leader> is case-insensitive" 7 shell::nvim::keymap::conflicts --profile work
t_has "conflicts: names the key" "<leader>zz" "$T_OUT"
t_has "conflicts: names both owners" "test.alpha test.beta" "$T_OUT"
t_lacks "conflicts: keys that differ are fine" "zb" "$T_OUT"
t_rc "conflicts -q still reports" 7 shell::nvim::keymap::conflicts --profile work -q
shell::nvim::feature::disable -y --profile work test.beta >/dev/null 2>&1
t_rc "conflicts: gone after disabling" 0 shell::nvim::keymap::conflicts --profile work -q
t_eq "conflicts -q: silent when clean" "" "$T_OUT"
shell::nvim::feature::enable -y --profile work test.gamma >/dev/null 2>&1
t_rc "conflicts: a feature against the core keymaps" 7 shell::nvim::keymap::conflicts --profile work
t_has "conflicts: core is named" "test.gamma core" "$T_OUT"
# A feature whose requirement is off is not in effect, so it cannot conflict.
shell::nvim::feature::disable -y --profile work test.alpha >/dev/null 2>&1
t_rc "conflicts: not in effect without its requirement" 0 shell::nvim::keymap::conflicts --profile work -q
t_done
