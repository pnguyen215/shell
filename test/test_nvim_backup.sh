#!/usr/bin/env bash
# shell::nvim::backup::* : create, list, restore, export and import on an isolated HOME. Covers parts selection,
# dry-run, refusal to overwrite, --force with a safety backup, restore under another name, unsafe archives
# (absolute path, `..`, outside symlink, special entries) and rollback of a restore that fails half way.
. "${SHELL_TEST_ROOT:?run tests through test/run_tests.sh (make test), never directly}/test/lib.sh"
t_setup
unset NVIM_APPNAME XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME

C="$HOME/.config"
D="$HOME/.local/share"
S="$HOME/.local/state"
BK="$SHELL_NVIM_BACKUP_DIR"
count() { find "$BK" -maxdepth 1 -name "$1" 2>/dev/null | wc -l | tr -d ' '; }
exists() { [ -e "$1" ] && echo yes || echo no; }

mkdir -p "$C/nvim-work/lua" "$D/nvim-work/lazy" "$S/nvim-work"
printf 'my config\n' >"$C/nvim-work/init.lua"
printf 'lock\n' >"$C/nvim-work/lazy-lock.json"
printf 'plugin\n' >"$D/nvim-work/lazy/p.txt"
printf 'log\n' >"$S/nvim-work/log"

# --- create ---------------------------------------------------------------------
t_rc "create: help" 0 shell::nvim::backup::create -h
t_rc "create: unknown option" 2 shell::nvim::backup::create --bogus
t_rc "create: unknown part" 2 shell::nvim::backup::create --profile work --what junk
t_rc "create: --what without value" 2 shell::nvim::backup::create --what
t_rc "create: relative --out" 2 shell::nvim::backup::create --profile work --out rel
t_rc "create: missing profile" 3 shell::nvim::backup::create --profile ghost
t_rc "create -n: prints only" 0 shell::nvim::backup::create -n --profile work --what "config data state"
t_has "create -n: shows a tar command" "tar" "$T_OUT"
t_eq "create -n: nothing written" "0" "$(count '*.tar.gz')"

t_rc "create work" 0 shell::nvim::backup::create --profile work --what "config managed data state"
A1="$(printf '%s\n' "$T_OUT" | tail -n 1)"
t_eq "create: one archive" "1" "$(count 'nvim-work-*.tar.gz')"
t_eq "create: path printed exists" "yes" "$(exists "$A1")"
t_has "create: manifest inside" "manifest" "$(tar -tzf "$A1")"
t_has "create: config part" "config.tar" "$(tar -tzf "$A1")"
t_has "create: data part" "data.tar" "$(tar -tzf "$A1")"
t_has "create: state part" "state.tar" "$(tar -tzf "$A1")"
t_eq "create: archive is private" "600" "$(stat -f %Lp "$A1" 2>/dev/null || stat -c %a "$A1")"
t_eq "create: no staging left" "0" "$(find "$BK" -maxdepth 1 -name '.backup.*' | wc -l | tr -d ' ')"

t_rc "create --what config" 0 shell::nvim::backup::create --profile work --what config
A2="$(printf '%s\n' "$T_OUT" | tail -n 1)"
t_lacks "config only: no data part" "data.tar" "$(tar -tzf "$A2")"
t_has "config only: has config part" "config.tar" "$(tar -tzf "$A2")"

mkdir -p "$C/nvim-other"
printf 'x\n' >"$C/nvim-other/init.lua"
t_rc "create --all" 0 shell::nvim::backup::create --all --what config
t_eq "create --all: other profile archived" "1" "$(count 'nvim-other-*.tar.gz')"

# --- list -------------------------------------------------------------------------
t_rc "list: help" 0 shell::nvim::backup::list -h
t_rc "list: unknown option" 2 shell::nvim::backup::list --x
t_rc "list: all" 0 shell::nvim::backup::list
t_has "list: shows work" "nvim-work-" "$T_OUT"
t_has "list: shows other" "nvim-other-" "$T_OUT"
t_rc "list: one profile" 0 shell::nvim::backup::list --profile other
t_lacks "list: filter excludes work" "nvim-work-" "$T_OUT"
t_rc "list: empty dir is fine" 0 shell::nvim::backup::list --out "$HOME/nowhere"

# --- restore ----------------------------------------------------------------------
t_rc "restore: help" 0 shell::nvim::backup::restore -h
t_rc "restore: no archive" 2 shell::nvim::backup::restore
t_rc "restore: missing archive" 3 shell::nvim::backup::restore "$HOME/none.tar.gz"
t_rc "restore: unknown option" 2 shell::nvim::backup::restore --x "$A1"
t_rc "restore: existing profile refused" 7 shell::nvim::backup::restore "$A1"
printf 'changed\n' >"$C/nvim-work/init.lua"
printf 'newer\n' >"$D/nvim-work/lazy/p.txt"
t_rc "restore --force -n: prints only" 0 shell::nvim::backup::restore -n --force "$A1"
t_eq "restore -n: nothing changed" "changed" "$(cat "$C/nvim-work/init.lua")"
before="$(count 'nvim-work-*.tar.gz')"
t_rc "restore --force -y" 0 shell::nvim::backup::restore -y --force "$A1"
t_eq "restore: config back" "my config" "$(cat "$C/nvim-work/init.lua")"
t_eq "restore: data back" "plugin" "$(cat "$D/nvim-work/lazy/p.txt")"
t_eq "restore: a safety backup was made" "$((before + 1))" "$(count 'nvim-work-*.tar.gz')"
t_eq "restore: no staging left in config" "0" "$(find "$C" -maxdepth 1 -name '.nvim-restore.*' | wc -l | tr -d ' ')"
t_eq "restore: no staging left in data" "0" "$(find "$D" -maxdepth 1 -name '.nvim-restore.*' | wc -l | tr -d ' ')"

t_rc "restore under another name" 0 shell::nvim::backup::restore --profile copy "$A1"
t_eq "restore copy: config" "my config" "$(cat "$C/nvim-copy/init.lua")"
t_eq "restore copy: data" "plugin" "$(cat "$D/nvim-copy/lazy/p.txt")"
t_rc "restore: --what config only" 0 shell::nvim::backup::restore --profile conly --what config "$A1"
t_eq "restore conly: config" "my config" "$(cat "$C/nvim-conly/init.lua")"
t_eq "restore conly: no data" "no" "$(exists "$D/nvim-conly")"
t_rc "restore: a part the archive lacks" 8 shell::nvim::backup::restore --profile nodata --what data "$A2"
t_rc "restore: invalid new name" 2 shell::nvim::backup::restore --profile 'a/b' "$A1"

# --- export / import ----------------------------------------------------------------
t_rc "export: help" 0 shell::nvim::backup::export -h
t_rc "export: missing profile" 3 shell::nvim::backup::export ghost "$HOME/g.tar.gz"
t_rc "export: three arguments" 2 shell::nvim::backup::export work "$HOME/a.tar.gz" extra
t_rc "export -n" 0 shell::nvim::backup::export -n work "$HOME/w.tar.gz"
t_eq "export -n: nothing written" "no" "$(exists "$HOME/w.tar.gz")"
mkdir -p "$C/nvim-work/.git"
printf 'g\n' >"$C/nvim-work/.git/HEAD"
t_rc "export --simple" 0 shell::nvim::backup::export --simple work "$HOME/w.tar.gz"
t_has "export: one top-level directory" "nvim-work/init.lua" "$(tar -tzf "$HOME/w.tar.gz")"
t_has "export: includes .git by default" ".git/HEAD" "$(tar -tzf "$HOME/w.tar.gz")"
t_eq "export: private" "600" "$(stat -f %Lp "$HOME/w.tar.gz" 2>/dev/null || stat -c %a "$HOME/w.tar.gz")"
t_rc "export: existing file refused" 7 shell::nvim::backup::export --simple work "$HOME/w.tar.gz"
t_rc "export --simple --force --no-git" 0 shell::nvim::backup::export --simple --force --no-git work "$HOME/w.tar.gz"
t_lacks "export --no-git" ".git/HEAD" "$(tar -tzf "$HOME/w.tar.gz")"

t_rc "import: help" 0 shell::nvim::backup::import -h
t_rc "import: existing refused" 7 shell::nvim::backup::import "$HOME/w.tar.gz"
t_rc "import under another name" 0 shell::nvim::backup::import --profile imported "$HOME/w.tar.gz"
t_eq "import: config" "my config" "$(cat "$C/nvim-imported/init.lua")"
t_eq "import: lockfile" "lock" "$(cat "$C/nvim-imported/lazy-lock.json")"
t_rc "import: a full backup only brings the config" 0 shell::nvim::backup::import --profile fromfull "$A1"
t_eq "import full: config" "my config" "$(cat "$C/nvim-fromfull/init.lua")"
t_eq "import full: no data" "no" "$(exists "$D/nvim-fromfull")"

# --- unsafe archives -----------------------------------------------------------------
EV="$HOME/evil"
mkdir -p "$EV/abs" "$EV/dots/nvim-evil" "$EV/link/nvim-evil" "$EV/multi/one" "$EV/multi/two"
printf 'x\n' >"$EV/dots/nvim-evil/init.lua"
printf 'x\n' >"$EV/dots/escape.txt"
(cd "$EV/dots/nvim-evil" && tar -czf "$EV/dots.tar.gz" -P ../escape.txt nvim-evil) 2>/dev/null
ln -s /etc "$EV/link/nvim-evil/out"
tar -czf "$EV/link.tar.gz" -C "$EV/link" nvim-evil
printf 'a\n' >"$EV/multi/one/f"
printf 'b\n' >"$EV/multi/two/f"
tar -czf "$EV/multi.tar.gz" -C "$EV/multi" one two
printf 'junk\n' >"$EV/notatar.tar.gz"

t_rc "unsafe: '..' member" 2 shell::nvim::backup::restore --profile evil "$EV/dots.tar.gz"
t_eq "unsafe: nothing written" "no" "$(exists "$C/nvim-evil")"
t_eq "unsafe: nothing escaped" "no" "$(exists "$C/escape.txt")"
t_rc "unsafe: link outside the tree" 2 shell::nvim::backup::restore --profile evil "$EV/link.tar.gz"
t_eq "unsafe link: nothing written" "no" "$(exists "$C/nvim-evil")"
t_rc "not a tar" 1 shell::nvim::backup::restore --profile evil "$EV/notatar.tar.gz"
t_rc "not a Neovim backup (two top-level dirs)" 2 shell::nvim::backup::restore --profile evil "$EV/multi.tar.gz"

# --- a restore that fails half way puts the old profile back ----------------------------
printf 'precious\n' >"$C/nvim-work/init.lua"
printf 'precious-data\n' >"$D/nvim-work/lazy/p.txt"
# Corrupt only the data part: config swaps in, data fails, config must be rolled back.
BAD="$HOME/bad"
mkdir -p "$BAD/cfg/nvim-work" "$BAD/d"
printf 'from-archive\n' >"$BAD/cfg/nvim-work/init.lua"
tar -cf "$BAD/config.tar" -C "$BAD/cfg" nvim-work
printf 'not a tar\n' >"$BAD/data.tar"
printf 'format=shell-nvim-backup-1\nprofile=work\nappname=nvim-work\nkinds=config data\ncreated=x\nnvim=x\n' >"$BAD/manifest"
tar -czf "$HOME/half.tar.gz" -C "$BAD" manifest config.tar data.tar
t_rc "half way: restore fails" 1 shell::nvim::backup::restore -y --force "$HOME/half.tar.gz"
t_eq "half way: config rolled back" "precious" "$(cat "$C/nvim-work/init.lua")"
t_eq "half way: data untouched" "precious-data" "$(cat "$D/nvim-work/lazy/p.txt")"
t_eq "half way: no staging left" "0" "$(find "$C" "$D" -maxdepth 1 -name '.nvim-restore.*' | wc -l | tr -d ' ')"

t_done
