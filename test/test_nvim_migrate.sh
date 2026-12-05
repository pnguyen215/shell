#!/usr/bin/env bash
# Backup, restore and migration of the whole Neovim setup: the managed part (feature flags, theme, profile definition,
# registry extras), secret exclusion, retention, the fzf archive picker, restore with a safety backup, export/import to
# "another machine" (other OS, other home, other profile name, global files kept), rollback of a half-done restore,
# dry-run. The plugin restore is a recorder; fzf is a fake.
. "${SHELL_TEST_ROOT:?run tests through test/run_tests.sh (make test), never directly}/test/lib.sh"
t_setup
. "$SHELL_TEST_ROOT/test/support/nvim_toolkit.sh"
unset NVIM_APPNAME XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME
nv_fake_fzf
nv_fake_nvim
export SHELL_NVIM_BIN="$HOME/no-such-nvim"

CALLS="$HOME/calls.log"
: >"$CALLS"
shell::nvim::plugin::restore() {
	printf 'prestore %s\n' "$*" >>"$CALLS"
	return 0
}
shell::nvim::plugin::sync() { return 0; }

C="$HOME/.config/nvim-work"
BK="$SHELL_NVIM_BACKUP_DIR"
PS="$SHELL_NVIM_PROFILES_DIR"
exists() { [ -e "$1" ] && echo yes || echo no; }
count() { find "$BK" -maxdepth 1 -name "$1" 2>/dev/null | wc -l | tr -d ' '; }
fz() { cat "$FAKE_FZF_DIR/$1.$2" 2>/dev/null; }
newest() { find "$BK" -maxdepth 1 -name "$1" | sort | tail -n 1; }
inner() { tar -xzOf "$1" "$2" | tar -tf - 2>/dev/null; }
clear_backups() { find "$BK" -maxdepth 1 -name '*.tar.gz' -delete; }
reset() {
	: >"$CALLS"
	find "$FAKE_FZF_DIR" -type f -delete
	FAKE_FZF_PICKS=""
}

shell::nvim::profile::create work --preset standard >/dev/null 2>&1
printf '{"lazy.nvim": {"commit": "abc"}}\n' >"$C/lazy-lock.json"
printf 'KEY=1\n' >"$C/.env"
printf 'x\n' >"$C/lua/user/api_token.lua"
printf 's\n' >"$C/secrets.json"
mkdir -p "$C/.git"
printf 'ref\n' >"$C/.git/HEAD"
shell::nvim::feature::disable --profile work tools.lint >/dev/null 2>&1
shell::nvim::theme::apply dracula --profile work --no-sync >/dev/null 2>&1

# --- create: managed part, secrets, extras -----------------------------------------------------------------
t_rc "create" 0 shell::nvim::backup::create --profile work
A="$(printf '%s\n' "$T_OUT" | tail -n 1)"
t_has "create: config part" "config.tar" "$(tar -tzf "$A")"
t_has "create: managed part" "managed.tar" "$(tar -tzf "$A")"
t_lacks "create: no data by default" "data.tar" "$(tar -tzf "$A")"
M="$(tar -xzOf "$A" manifest)"
t_has "manifest: os" "os=$(shell::os::type)" "$M"
t_has "manifest: arch" "arch=$(shell::os::arch)" "$M"
t_has "manifest: home" "home=$HOME" "$M"
t_has "manifest: managed paths" "nvim/profiles/work" "$M"
t_has "manifest: secrets excluded" "secrets=excluded" "$M"
t_has "config: lockfile" "lazy-lock.json" "$(inner "$A" config.tar)"
t_has "config: init" "init.lua" "$(inner "$A" config.tar)"
t_lacks "config: .env left out" ".env" "$(inner "$A" config.tar)"
t_lacks "config: token file left out" "api_token" "$(inner "$A" config.tar)"
t_lacks "config: secrets.json left out" "secrets.json" "$(inner "$A" config.tar)"
t_has "managed: feature flags" "nvim/profiles/work/features.conf" "$(inner "$A" managed.tar)"
t_rc "create --include-secrets" 0 shell::nvim::backup::create --profile work --include-secrets
t_has "secrets: warning" "Secrets are included" "$T_OUT"
AS="$(printf '%s\n' "$T_OUT" | tail -n 1)"
t_has "secrets: .env kept" ".env" "$(inner "$AS" config.tar)"
t_has "secrets: manifest" "secrets=included" "$(tar -xzOf "$AS" manifest)"
t_rc "create: unknown part" 2 shell::nvim::backup::create --profile work --what bogus
t_rc "create: --keep needs a number" 2 shell::nvim::backup::create --profile work --keep x
t_rc "create: only managed" 0 shell::nvim::backup::create --profile work --what managed
t_lacks "managed only: no config" "config.tar" "$(tar -tzf "$(printf '%s\n' "$T_OUT" | tail -n 1)")"
t_rc "create: nothing to back up" 8 shell::nvim::backup::create --profile work --what data

RD="$SHELL_NVIM_REGISTRY_USER_DIR"
mkdir -p "$RD" "$SHELL_CONFIG_DIR/ai" "$SHELL_CONFIG_DIR/notes"
printf 'key=1\n' >"$SHELL_CONFIG_DIR/ai/keys.conf"
printf 'hello\n' >"$SHELL_CONFIG_DIR/notes/readme.txt"
cat >"$RD/extras.conf" <<'REG'
[backup extra/ai]
path = ai/keys.conf
secret = yes

[backup extra/notes]
path = notes/readme.txt

[backup extra/escape]
path = ../outside

[backup extra/badchars]
path = notes/a b
REG
t_rc "extras: create" 0 shell::nvim::backup::create --profile work
AE="$(printf '%s\n' "$T_OUT" | tail -n 1)"
t_has "extras: a registered file is included" "notes/readme.txt" "$(inner "$AE" managed.tar)"
t_lacks "extras: a secret one is not" "ai/keys.conf" "$(inner "$AE" managed.tar)"
t_has "extras: invalid paths are reported" "ignoring the path" "$T_OUT"
t_rc "extras: with secrets" 0 shell::nvim::backup::create --profile work --include-secrets
t_has "extras: secret included on request" "ai/keys.conf" "$(inner "$(printf '%s\n' "$T_OUT" | tail -n 1)" managed.tar)"
t_rc "create -n" 0 shell::nvim::backup::create -n --profile work
t_has "create -n: shows the managed tar" "managed.tar" "$T_OUT"
before="$(count '*.tar.gz')"
shell::nvim::backup::create -n --profile work >/dev/null 2>&1
t_eq "create -n: wrote nothing" "$before" "$(count '*.tar.gz')"

# --- retention ----------------------------------------------------------------------------------------------
clear_backups
for i in 1 2 3 4; do shell::nvim::backup::create --profile work --what config >/dev/null 2>&1; done
t_eq "four backups" "4" "$(count 'nvim-work-????????T??????Z*.tar.gz')"
printf 'x\n' >"$BK/nvim-work-2-20200101T000000Z.tar.gz"
printf 'x\n' >"$BK/random.tar.gz"
t_rc "prune: needs --keep" 2 shell::nvim::backup::prune --profile work
t_rc "prune: --keep 0 is refused" 2 shell::nvim::backup::prune --profile work --keep 0
t_rc "prune -n" 0 shell::nvim::backup::prune -n --profile work --keep 2
t_has "prune -n: says what it would delete" "would delete" "$T_OUT"
t_eq "prune -n: nothing deleted" "4" "$(count 'nvim-work-????????T??????Z*.tar.gz')"
last="$(find "$BK" -maxdepth 1 -name 'nvim-work-????????T??????Z*.tar.gz' | sed 's/\.tar\.gz$//' | sort | tail -n 1).tar.gz"
t_rc "prune --keep 2" 0 shell::nvim::backup::prune --profile work --keep 2
t_eq "prune: two left for the profile" "2" "$(count 'nvim-work-????????T??????Z*.tar.gz')"
t_eq "prune: the newest survived" "yes" "$(exists "$last")"
t_eq "prune: another profile's archive untouched" "yes" "$(exists "$BK/nvim-work-2-20200101T000000Z.tar.gz")"
t_eq "prune: a foreign file untouched" "yes" "$(exists "$BK/random.tar.gz")"
t_rc "create --keep" 0 shell::nvim::backup::create --profile work --what config --keep 1
t_eq "create --keep 1: one left" "1" "$(count 'nvim-work-????????T??????Z*.tar.gz')"
clear_backups

# --- picker -----------------------------------------------------------------------------------------------------
t_rc "list --fzf: no backups" 8 shell::nvim::backup::list --fzf
shell::nvim::backup::create --profile work >/dev/null 2>&1
shell::nvim::backup::create --profile work --what "config managed data" >/dev/null 2>&1
reset
FAKE_FZF_PICKS=""
t_rc "list --fzf: Esc is a cancel" 9 shell::nvim::backup::list --fzf
t_has "list --fzf: rows show the parts" "config managed" "$(fz stdin 1)"
t_has "list --fzf: preview is configured" "--preview=sh " "$(fz args 1)"
reset
FAKE_FZF_PICKS="@first"
t_rc "list --fzf: pick" 0 shell::nvim::backup::list --fzf
PICK="$T_OUT"
t_eq "list --fzf: prints an archive path" "yes" "$(exists "$PICK")"

# --- restore (full state) -------------------------------------------------------------------------------------
A="$(newest 'nvim-work-*.tar.gz')"
printf 'changed\n' >"$C/init.lua"
shell::nvim::feature::enable --profile work tools.lint >/dev/null 2>&1
before="$(count 'nvim-work-*.tar.gz')"
t_rc "restore: existing profile refused" 7 shell::nvim::backup::restore "$A"
t_eq "restore: refusal changed nothing" "changed" "$(cat "$C/init.lua")"
t_rc "restore -n --force" 0 shell::nvim::backup::restore -n --force -y "$A"
t_eq "restore -n: nothing changed" "changed" "$(cat "$C/init.lua")"
t_rc "restore --force: needs a yes without a terminal" 2 shell::nvim::backup::restore --force "$A" </dev/null
reset
FAKE_FZF_PICKS="@first"
t_rc "restore --pick -y" 0 shell::nvim::backup::restore --pick -y --force
t_eq "restore --pick: config is back" "no" "$([ "$(cat "$C/init.lua")" = changed ] && echo yes || echo no)"
t_eq "restore: a safety backup of the current state was made" "$((before + 1))" "$(count 'nvim-work-*.tar.gz')"
SB="$(newest 'nvim-work-*.tar.gz')"
t_has "safety backup holds the managed files" "managed.tar" "$(tar -tzf "$SB")"
t_has "restore: the flags came back" "tools.lint=off" "$(cat "$PS/work/features.conf")"
t_eq "restore: managed Lua regenerated" "yes" "$(exists "$C/lua/plugins/zz_managed.lua")"
t_has "restore: theme is in the generated Lua" 'colorscheme, "dracula"' "$(cat "$C/lua/plugins/zz_managed.lua")"
t_eq "restore: no staging left" "0" "$(find "$HOME/.config" "$SHELL_CONFIG_DIR" -maxdepth 1 -name '.nvim-restore.*' | wc -l | tr -d ' ')"

# --- export / import to another machine -------------------------------------------------------------------------------
X="$HOME/work-setup.tar.gz"
t_rc "export: full archive" 0 shell::nvim::backup::export work "$X"
t_has "export: manifest" "manifest" "$(tar -tzf "$X")"
t_has "export: managed part" "managed.tar" "$(tar -tzf "$X")"
t_lacks "export: no plugins" "data.tar" "$(tar -tzf "$X")"
t_lacks "export: no secrets" ".env" "$(inner "$X" config.tar)"
t_has "export: lockfile" "lazy-lock.json" "$(inner "$X" config.tar)"
t_eq "export: private" "600" "$(stat -f %Lp "$X" 2>/dev/null || stat -c %a "$X")"
t_rc "export: existing file refused" 7 shell::nvim::backup::export work "$X"
t_rc "export --no-git --force" 0 shell::nvim::backup::export --no-git --force work "$X"
t_lacks "export --no-git" ".git/HEAD" "$(inner "$X" config.tar)"
t_rc "export: relative file name" 0 shell::nvim::backup::export --force work rel-export.tar.gz
t_eq "export: relative name lands in the current directory" "yes" "$(exists "$PWD/rel-export.tar.gz")"
rm -f "$PWD/rel-export.tar.gz"
t_rc "export -n" 0 shell::nvim::backup::export -n --force work "$HOME/never.tar.gz"
t_eq "export -n: nothing written" "no" "$(exists "$HOME/never.tar.gz")"

# a fresh laptop: no profile at all
rm -rf "${C:?}" "${PS:?}" "${HOME:?}/.local/share/nvim-work"
: >"$CALLS"
t_rc "import -n" 0 shell::nvim::backup::import -n "$X"
t_eq "import -n: nothing created" "no" "$(exists "$C")"
t_rc "import" 0 shell::nvim::backup::import -y "$X"
t_eq "import: config" "yes" "$(exists "$C/init.lua")"
t_has "import: lockfile" '"commit": "abc"' "$(cat "$C/lazy-lock.json")"
t_has "import: flags" "tools.lint=off" "$(cat "$PS/work/features.conf")"
t_eq "import: theme" "dracula" "$(shell::nvim::theme::current --profile work)"
t_has "import: managed Lua regenerated" 'colorscheme, "dracula"' "$(cat "$C/lua/plugins/zz_managed.lua")"
t_has "import: Neovim missing is explained" "Neovim is not installed" "$T_OUT"
t_eq "import: no plugin restore without Neovim" "" "$(cat "$CALLS")"
t_rc "import: existing profile refused" 7 shell::nvim::backup::import -y "$X"
before="$(count 'nvim-work-*.tar.gz')"
export SHELL_NVIM_BIN="$HOME/fakebin/nvim"
t_rc "import --force: replaces after a safety backup" 0 shell::nvim::backup::import -y --force "$X"
t_eq "import --force: safety backup" "$((before + 1))" "$(count 'nvim-work-*.tar.gz')"
t_has "import: plugins restored from the lockfile" "prestore --profile work" "$(cat "$CALLS")"
: >"$CALLS"
t_rc "import --no-sync" 0 shell::nvim::backup::import -y --force --no-sync "$X"
t_eq "import --no-sync: no plugin restore" "" "$(cat "$CALLS")"

# another profile name: the profile-scoped managed files follow
t_rc "import under another name" 0 shell::nvim::backup::import -y --profile laptop --no-sync "$X"
t_eq "rename: config" "yes" "$(exists "$HOME/.config/nvim-laptop/init.lua")"
t_has "rename: flags moved to the new profile" "tools.lint=off" "$(cat "$PS/laptop/features.conf")"
t_eq "rename: theme follows" "dracula" "$(shell::nvim::theme::current --profile laptop)"
t_eq "rename: the original is untouched" "yes" "$(exists "$PS/work/features.conf")"

# global files: kept unless --force
printf '# mine\n' >"$RD/mine.conf"
t_rc "export with registry drop-ins" 0 shell::nvim::backup::export --force work "$X"
printf '# changed locally\n' >"$RD/mine.conf"
t_rc "import: global files already there are kept" 0 shell::nvim::backup::import -y --profile third --no-sync "$X"
t_has "import: says so" "Kept the existing nvim/registry.d" "$T_OUT"
t_has "import: local drop-in untouched" "changed locally" "$(cat "$RD/mine.conf")"
t_rc "import --force: global files replaced" 0 shell::nvim::backup::import -y --force --profile third --no-sync "$X"
t_has "import --force: drop-in from the archive" "# mine" "$(cat "$RD/mine.conf")"

# --- another OS, another home ----------------------------------------------------------------------------------------
TMPX="$HOME/retag"
mkdir -p "$TMPX/c"
tar -xzf "$X" -C "$TMPX"
sed -i.bak 's/^os=.*/os=plan9/; s|^home=.*|home=/old/home|' "$TMPX/manifest" && rm -f "$TMPX/manifest.bak"
tar -xf "$TMPX/config.tar" -C "$TMPX/c"
printf 'path = /old/home/.local/bin\n' >"$TMPX/c/nvim-work/lua/user/paths.lua"
tar -cf "$TMPX/config.tar" -C "$TMPX/c" nvim-work
Y="$HOME/other-os.tar.gz"
tar -czf "$Y" -C "$TMPX" manifest config.tar managed.tar
t_rc "other OS: needs a yes without a terminal" 2 shell::nvim::backup::import --profile far --no-sync "$Y" </dev/null
t_has "other OS: says why" "made on plan9" "$T_OUT"
t_eq "other OS: nothing created" "no" "$(exists "$HOME/.config/nvim-far")"
t_rc "other OS: with -y" 0 shell::nvim::backup::import -y --profile far --no-sync "$Y"
t_has "other home: files naming the old home are reported" "old home directory /old/home" "$T_OUT"
t_has "other home: the file is named" "paths.lua" "$T_OUT"

# --- a half-done restore puts everything back ---------------------------------------------------------------------
printf 'precious\n' >"$C/init.lua"
BAD="$HOME/bad"
mkdir -p "$BAD/cfg/nvim-work"
printf 'from-archive\n' >"$BAD/cfg/nvim-work/init.lua"
tar -cf "$BAD/config.tar" -C "$BAD/cfg" nvim-work
printf 'not a tar\n' >"$BAD/managed.tar"
printf 'format=shell-nvim-backup-1\nprofile=work\nappname=nvim-work\nkinds=config managed\ncreated=x\nnvim=x\nmanaged=nvim/profiles/work\n' >"$BAD/manifest"
tar -czf "$HOME/half.tar.gz" -C "$BAD" manifest config.tar managed.tar
t_rc "half way: managed part is corrupt" 1 shell::nvim::backup::restore -y --force "$HOME/half.tar.gz"
t_eq "half way: config rolled back" "precious" "$(cat "$C/init.lua")"
t_eq "half way: no staging left" "0" "$(find "$HOME/.config" "$SHELL_CONFIG_DIR" -maxdepth 1 -name '.nvim-restore.*' | wc -l | tr -d ' ')"

t_done
