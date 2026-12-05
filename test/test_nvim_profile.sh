#!/usr/bin/env bash
# shell::nvim::profile::* : create, list, current, switch, clone, rename, delete and alias generation on an isolated HOME
# (XDG directories included). Covers name validation, dry-run, refusal to overwrite, timestamped backups and undo of a
# failed rename. Clones come from a local repository; no network.
. "${SHELL_TEST_ROOT:?run tests through test/run_tests.sh (make test), never directly}/test/lib.sh"
t_setup
unset NVIM_APPNAME XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME

C="$HOME/.config"
D="$HOME/.local/share"
S="$HOME/.local/state"
K="$HOME/.cache"
BK="$SHELL_NVIM_BACKUP_DIR"
backups() { find "$BK" -name "$1-*.tar.gz" 2>/dev/null | wc -l | tr -d ' '; }

# --- create ---------------------------------------------------------------------
t_rc "create: help" 0 shell::nvim::profile::create -h
t_rc "create: no name" 2 shell::nvim::profile::create
t_rc "create: name with a slash" 2 shell::nvim::profile::create "a/b"
t_rc "create: parent path" 2 shell::nvim::profile::create ".."
t_rc "create: leading dash is an option" 2 shell::nvim::profile::create "-x"
t_rc "create: name with a space" 2 shell::nvim::profile::create "my work"
t_rc "create: name with a dollar" 2 shell::nvim::profile::create 'a$b'
t_rc "create: too long" 2 shell::nvim::profile::create "$(printf 'a%.0s' $(seq 1 70))"
t_rc "create: two names" 2 shell::nvim::profile::create a b
t_rc "create: --preset without value" 2 shell::nvim::profile::create work --preset
t_eq "invalid names created nothing" "0" "$(find "$C" -maxdepth 1 2>/dev/null | grep -c nvim)"

t_rc "create -n: prints only" 0 shell::nvim::profile::create -n work
t_has "create -n: shows the directory" "mkdir -p $C/nvim-work" "$T_OUT"
t_eq "create -n: nothing created" "no" "$([ -e "$C/nvim-work" ] && echo yes || echo no)"

t_rc "create work" 0 shell::nvim::profile::create work
t_eq "create: config directory" "yes" "$([ -d "$C/nvim-work" ] && echo yes || echo no)"
mkdir -p "$C/nvim-work/lua"
printf 'my config\n' >"$C/nvim-work/init.lua"
t_rc "create: nvim- prefix is the same profile" 7 shell::nvim::profile::create nvim-work
t_rc "create: existing profile is refused" 7 shell::nvim::profile::create work
t_has "create: tells how to replace it" "--force" "$T_OUT"
t_eq "create: refusal kept the file" "my config" "$(cat "$C/nvim-work/init.lua")"
t_eq "create: refusal made no backup" "0" "$(backups nvim-work)"

t_rc "create --force: refused without a terminal and without --yes" 2 shell::nvim::profile::create work --force </dev/null
t_eq "force without --yes kept the file" "my config" "$(cat "$C/nvim-work/init.lua")"
t_rc "create --force -n: prints the backup, changes nothing" 0 shell::nvim::profile::create -n work --force
t_eq "force -n kept the file" "my config" "$(cat "$C/nvim-work/init.lua")"
t_rc "create --force -y: replaces after a backup" 0 shell::nvim::profile::create -y work --force
t_eq "force: one timestamped backup" "1" "$(backups nvim-work)"
archive="$(find "$BK" -name 'nvim-work-*.tar.gz' | sed -n 1p)"
t_has "force: the backup holds the old config" "nvim-work/init.lua" "$(tar -tzf "$archive")"
t_eq "force: the profile is fresh" "no" "$([ -e "$C/nvim-work/init.lua" ] && echo yes || echo no)"
t_eq "backup directory is private" "700" "$(stat -f %Lp "$BK" 2>/dev/null || stat -c %a "$BK")"

mkdir -p "$C/nvim-empty"
t_rc "create: an empty existing directory is fine" 0 shell::nvim::profile::create empty

# --- list / current ------------------------------------------------------------------
mkdir -p "$C/nvim" "$C/not-a-profile" "$C/nvim-bad name"
t_rc "list" 0 shell::nvim::profile::list
t_has "list: default" "default  nvim" "$T_OUT"
t_has "list: work" "work  nvim-work" "$T_OUT"
t_lacks "list: other config directories are not profiles" "not-a-profile" "$T_OUT"
t_lacks "list: invalid names are skipped" "bad name" "$T_OUT"
t_has "list: the default is active" "* default" "$T_OUT"
t_rc "list --names" 0 shell::nvim::profile::list --names
t_eq "list --names: bare names" "default
empty
work" "$T_OUT"
t_rc "list: unknown option" 2 shell::nvim::profile::list --bogus
t_rc "current: default" 0 shell::nvim::profile::current
t_eq "current: default name" "default" "$T_OUT"

# --- switch --------------------------------------------------------------------------------
t_rc "switch: missing profile" 3 shell::nvim::profile::switch nope
t_rc "switch: invalid name" 2 shell::nvim::profile::switch "a/b"
t_rc "switch: no name" 2 shell::nvim::profile::switch
t_rc "switch -n" 0 shell::nvim::profile::switch -n work
t_has "switch -n: prints the export" "NVIM_APPNAME=nvim-work" "$T_OUT"
t_eq "switch -n: nothing saved" "no" "$([ -e "$SHELL_NVIM_ACTIVE_FILE" ] && echo yes || echo no)"
shell::nvim::profile::switch work >/dev/null 2>&1
t_eq "switch: exported in this shell" "nvim-work" "${NVIM_APPNAME-}"
t_eq "switch: saved" "work" "$(cat "$SHELL_NVIM_ACTIVE_FILE")"
t_eq "current: work" "work" "$(shell::nvim::profile::current)"
t_eq "current --appname" "nvim-work" "$(shell::nvim::profile::current --appname)"
t_has "list: work is active" "* work" "$(shell::nvim::profile::list)"
t_eq "switch is atomic: no temp file left" "0" "$(find "$SHELL_NVIM_STATE_DIR" -name 'active.*' | wc -l | tr -d ' ')"
shell::nvim::profile::switch default >/dev/null 2>&1
t_eq "switch default: NVIM_APPNAME unset" "unset" "${NVIM_APPNAME-unset}"

# --- aliases -------------------------------------------------------------------------------------
t_rc "alias --print" 0 shell::nvim::profile::alias --print
t_has "alias: one per profile" "alias nvim-work='NVIM_APPNAME=nvim-work nvim'" "$T_OUT"
t_lacks "alias: no alias for the default" "alias nvim-default" "$T_OUT"
t_eq "alias --print writes nothing" "no" "$([ -e "$SHELL_NVIM_ALIASES_FILE" ] && echo yes || echo no)"
t_rc "alias: writes the file" 0 shell::nvim::profile::alias
t_has "alias file: has the alias" "alias nvim-work=" "$(cat "$SHELL_NVIM_ALIASES_FILE")"
t_eq "alias file: the shell profile is untouched" "no" "$([ -e "$HOME/.zshrc" ] || [ -e "$HOME/.bashrc" ] && echo yes || echo no)"
shell::nvim::profile::switch work >/dev/null 2>&1
t_has "alias file follows switch" "export NVIM_APPNAME='nvim-work'" "$(cat "$SHELL_NVIM_ALIASES_FILE")"
(. "$SHELL_NVIM_ALIASES_FILE" && [ "$NVIM_APPNAME" = "nvim-work" ]) && t_ok || t_bad "alias file can be sourced"
shell::nvim::profile::switch default >/dev/null 2>&1

# --- clone ----------------------------------------------------------------------------------------
src="$HOME/srcrepo"
mkdir -p "$src" && (
	cd "$src" && git init -q . && git symbolic-ref HEAD refs/heads/main &&
		printf 'main\n' >init.lua && git add . &&
		git -c user.name=t -c user.email=t@e.c -c commit.gpgsign=false commit -q -m one &&
		git tag v1 && git checkout -q -b dev && printf 'dev\n' >init.lua &&
		git -c user.name=t -c user.email=t@e.c -c commit.gpgsign=false commit -qam two && git checkout -q main
)
t_rc "clone: no url" 2 shell::nvim::profile::clone
t_rc "clone: option as url" 2 shell::nvim::profile::clone --upload-pack=evil work
t_rc "clone: url with a space" 2 shell::nvim::profile::clone "https://x/y z" work
t_rc "clone: command transport" 2 shell::nvim::profile::clone "ext::sh -c id" work
t_rc "clone: not a url" 2 shell::nvim::profile::clone "justaword" work
t_rc "clone: bad ref" 2 shell::nvim::profile::clone "$src" work --branch "-x"
t_rc "clone: bad ref with dots" 2 shell::nvim::profile::clone "$src" work --branch "a..b"
t_rc "clone: bad profile name" 2 shell::nvim::profile::clone "$src" "../x"
t_rc "clone -n: prints the git command" 0 shell::nvim::profile::clone -n "file://$src" cl1 --branch dev
t_has "clone -n: shallow, branch, no command transports" "protocol.ext.allow=never clone --quiet --depth 1 --branch dev" "$T_OUT"
t_rc "clone -n --full: no depth" 0 shell::nvim::profile::clone -n --full "file://$src" cl1
t_lacks "clone --full: full history" "--depth" "$T_OUT"
t_eq "clone -n: nothing cloned" "no" "$([ -e "$C/nvim-cl1" ] && echo yes || echo no)"
t_rc "clone" 0 shell::nvim::profile::clone "$src" cl1
t_eq "clone: content" "main" "$(cat "$C/nvim-cl1/init.lua")"
t_rc "clone: branch" 0 shell::nvim::profile::clone "$src" cl2 --branch dev
t_eq "clone: branch content" "dev" "$(cat "$C/nvim-cl2/init.lua")"
t_rc "clone: tag" 0 shell::nvim::profile::clone "$src" cl3 --tag v1
t_eq "clone: tag content" "main" "$(cat "$C/nvim-cl3/init.lua")"
t_rc "clone: existing profile refused" 7 shell::nvim::profile::clone "$src" cl1
t_rc "clone: unknown branch fails cleanly" 1 shell::nvim::profile::clone "$src" cl4 --branch nope
t_eq "failed clone left nothing" "no" "$([ -e "$C/nvim-cl4" ] && echo yes || echo no)"
t_eq "failed clone left no temp directory" "0" "$(find "$C" -maxdepth 1 -name '.nvim-clone.*' | wc -l | tr -d ' ')"
printf 'local edit\n' >"$C/nvim-cl1/init.lua"
t_rc "clone --force -y: replaces after a backup" 0 shell::nvim::profile::clone -y --force "$src" cl1 --branch dev
t_eq "clone --force: new content" "dev" "$(cat "$C/nvim-cl1/init.lua")"
t_eq "clone --force: backup made" "1" "$(backups nvim-cl1)"
t_eq "clone: name defaults to the repository" "yes" "$(
	shell::nvim::profile::clone "$src" 2>&1 >/dev/null
	[ -d "$C/nvim-srcrepo" ] && echo yes || echo no
)"
t_rc "clone: git failure" 1 shell::nvim::profile::clone "$HOME/does-not-exist" cl5

# --- rename ---------------------------------------------------------------------------------------------
mkdir -p "$D/nvim-cl2" "$S/nvim-cl2" "$K/nvim-cl2"
printf 'plugin\n' >"$D/nvim-cl2/p"
t_rc "rename: same name" 2 shell::nvim::profile::rename cl2 cl2
t_rc "rename: missing source" 3 shell::nvim::profile::rename nope zzz
t_rc "rename: bad target" 2 shell::nvim::profile::rename cl2 "a/b"
t_rc "rename: one argument" 2 shell::nvim::profile::rename cl2
t_rc "rename: target exists" 7 shell::nvim::profile::rename cl2 cl1
t_eq "rename refusal moved nothing" "dev" "$(cat "$C/nvim-cl2/init.lua")"
t_rc "rename -n" 0 shell::nvim::profile::rename -n cl2 renamed
t_has "rename -n: prints the moves" "mv $C/nvim-cl2 $C/nvim-renamed" "$T_OUT"
t_eq "rename -n: nothing moved" "yes" "$([ -d "$C/nvim-cl2" ] && echo yes || echo no)"
shell::nvim::profile::switch cl2 >/dev/null 2>&1
# Run directly: the rename updates NVIM_APPNAME of this shell, which a $(...) subshell would lose.
shell::nvim::profile::rename cl2 renamed >/dev/null 2>&1
t_eq "rename" "0" "$?"
t_eq "rename: config moved" "dev" "$(cat "$C/nvim-renamed/init.lua")"
t_eq "rename: data moved" "plugin" "$(cat "$D/nvim-renamed/p")"
t_eq "rename: state moved" "yes" "$([ -d "$S/nvim-renamed" ] && echo yes || echo no)"
t_eq "rename: cache moved" "yes" "$([ -d "$K/nvim-renamed" ] && echo yes || echo no)"
t_eq "rename: old directories gone" "no" "$([ -e "$C/nvim-cl2" ] || [ -e "$D/nvim-cl2" ] && echo yes || echo no)"
t_eq "rename: the active profile followed" "renamed" "$(cat "$SHELL_NVIM_ACTIVE_FILE")"
t_eq "rename: NVIM_APPNAME followed" "nvim-renamed" "${NVIM_APPNAME-}"
shell::nvim::profile::switch default >/dev/null 2>&1
# a data directory in the way: refused and undone
mkdir -p "$D/nvim-taken"
t_rc "rename: a data directory is in the way" 7 shell::nvim::profile::rename renamed taken
t_eq "rename undone: config is back" "yes" "$([ -d "$C/nvim-renamed" ] && echo yes || echo no)"
t_eq "rename undone: target config absent" "no" "$([ -e "$C/nvim-taken" ] && echo yes || echo no)"

# --- delete ------------------------------------------------------------------------------------------------------
t_rc "delete: missing" 3 shell::nvim::profile::delete nope
t_rc "delete: invalid" 2 shell::nvim::profile::delete "a/b"
t_rc "delete: no name" 2 shell::nvim::profile::delete
t_rc "delete: refused without a terminal and without --yes" 2 shell::nvim::profile::delete renamed </dev/null
t_eq "delete refusal kept it" "yes" "$([ -d "$C/nvim-renamed" ] && echo yes || echo no)"
t_rc "delete -n" 0 shell::nvim::profile::delete -n renamed
t_has "delete -n: prints the removals" "rm -rf -- $C/nvim-renamed" "$T_OUT"
t_eq "delete -n kept it" "yes" "$([ -d "$C/nvim-renamed" ] && echo yes || echo no)"
t_eq "delete -n made no backup" "0" "$(backups nvim-renamed)"
shell::nvim::profile::switch renamed >/dev/null 2>&1
shell::nvim::profile::delete -y renamed >/dev/null 2>&1
t_eq "delete -y" "0" "$?"
t_eq "delete: config gone" "no" "$([ -e "$C/nvim-renamed" ] && echo yes || echo no)"
t_eq "delete: data gone" "no" "$([ -e "$D/nvim-renamed" ] && echo yes || echo no)"
t_eq "delete: state gone" "no" "$([ -e "$S/nvim-renamed" ] && echo yes || echo no)"
t_eq "delete: cache gone" "no" "$([ -e "$K/nvim-renamed" ] && echo yes || echo no)"
t_eq "delete: backed up first" "1" "$(backups nvim-renamed)"
t_eq "delete: the active profile fell back" "default" "$(shell::nvim::profile::current)"
t_eq "delete: NVIM_APPNAME cleared" "unset" "${NVIM_APPNAME-unset}"
t_eq "delete: unrelated directories untouched" "yes" "$([ -d "$C/not-a-profile" ] && echo yes || echo no)"
t_rc "delete --no-backup" 0 shell::nvim::profile::delete -y --no-backup cl3
t_eq "delete --no-backup: no archive" "0" "$(backups nvim-cl3)"

# --- XDG overrides ------------------------------------------------------------------------------------------------------
export XDG_CONFIG_HOME="$HOME/xdg conf"
t_rc "create under XDG_CONFIG_HOME (with a space)" 0 shell::nvim::profile::create spaced
t_eq "xdg: created there" "yes" "$([ -d "$XDG_CONFIG_HOME/nvim-spaced" ] && echo yes || echo no)"
t_has "xdg: listed" "spaced" "$(shell::nvim::profile::list --names)"
unset XDG_CONFIG_HOME

t_done
