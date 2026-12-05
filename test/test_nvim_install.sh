#!/usr/bin/env bash
# shell::nvim::install / upgrade / rollback / versions: channel and tag handling, checksum verification, idempotency,
# downgrade, dry-run, failed downloads, smoke-test fallback and rollback of a failed switch. The network is a fake curl
# serving fake release tarballs; the package manager is mocked. No real Neovim is downloaded or installed.
. "${SHELL_TEST_ROOT:?run tests through test/run_tests.sh (make test), never directly}/test/lib.sh"
t_setup
. "$SHELL_TEST_ROOT/test/support/nvim_toolkit.sh"
nv_fake_curl
unset NVIM_APPNAME
export SHELL_NVIM_BIN="$HOME/no-such-nvim"

PKG_LOG="$HOME/pkg.log"
: >"$PKG_LOG"
shell::package::manager() { printf 'apt\n'; }
shell::package::install() {
	printf '%s\n' "$*" >>"$PKG_LOG"
	return 0
}

P="$HOME/.local"
H="$P/share/shell-nvim"
B="$P/bin"
tarballs() { grep -c '\.tar\.gz$' "$FAKE_REL/curl.log"; }
tag_of() { basename "$(readlink "$H/current" 2>/dev/null)"; }
staging_left() { find "$H" -maxdepth 1 -name '.staging.*' 2>/dev/null | wc -l | tr -d ' '; }

nv_release v0.11.4
nv_release v0.12.0
nv_release v0.10.4
nv_latest v0.11.4

# --- bad input ----------------------------------------------------------------
t_rc "install: word is not a version" 2 shell::nvim::install banana
t_has "install: says what is accepted" "stable, nightly or a release tag" "$T_OUT"
t_rc "install: two numbers is not a tag" 2 shell::nvim::install 1.2
t_rc "install: four numbers is not a tag" 2 shell::nvim::install v1.2.3.4
t_rc "install: option-like version" 2 shell::nvim::install --bogus
t_rc "install: path in a version" 2 shell::nvim::install "../../etc"
t_rc "install: bad method" 2 shell::nvim::install --method magic
t_rc "install: relative prefix" 2 shell::nvim::install --prefix rel/dir
t_rc "install: option without value" 2 shell::nvim::install --prefix
t_rc "install: two versions" 2 shell::nvim::install v0.11.4 v0.12.0
t_rc "install: package cannot pin a version" 2 shell::nvim::install --method package v0.11.4
t_rc "install: help" 0 shell::nvim::install -h
t_eq "bad input changed nothing" "no" "$([ -e "$H" ] && echo yes || echo no)"

# --- not found ------------------------------------------------------------------
t_rc "install: a release that does not exist" 3 shell::nvim::install v9.9.9
t_has "install: names the version" "v9.9.9 was not found" "$T_OUT"
t_eq "not found: nothing installed" "" "$(tag_of)"
t_eq "not found: no staging directory left" "0" "$(staging_left)"

# --- dry-run --------------------------------------------------------------------
t_rc "install -n: succeeds" 0 shell::nvim::install -n
t_has "install -n: prints the download" "releases/download/v0.11.4/" "$T_OUT"
t_has "install -n: prints the link" "ln -sfn versions/v0.11.4" "$T_OUT"
t_eq "install -n: the tarball was not downloaded" "0" "$(tarballs)"
t_eq "install -n: nothing was linked" "no" "$([ -e "$H/current" ] || [ -e "$B/nvim" ] && echo yes || echo no)"

# --- happy path: stable ------------------------------------------------------------
t_rc "install stable" 0 shell::nvim::install
t_eq "install: current is the latest tag" "v0.11.4" "$(tag_of)"
t_eq "install: the link runs" "NVIM v0.11.4" "$("$B/nvim" --version)"
t_eq "install: the checksum is recorded" "yes" "$([ -s "$H/versions/v0.11.4/.sha256" ] && echo yes || echo no)"
t_eq "install: no staging directory left" "0" "$(staging_left)"
t_eq "install: one tarball downloaded" "1" "$(tarballs)"

# --- idempotent ---------------------------------------------------------------
t_rc "install again: already up to date" 0 shell::nvim::install
t_has "install again: says so" "already up to date" "$T_OUT"
t_eq "install again: nothing downloaded" "1" "$(tarballs)"
t_rc "install the same tag explicitly" 0 shell::nvim::install 0.11.4
t_has "install explicit: already up to date" "already up to date" "$T_OUT"
t_eq "install explicit: nothing downloaded" "1" "$(tarballs)"
t_rc "install --force: reinstalls" 0 shell::nvim::install --force
t_eq "install --force: downloaded again" "2" "$(tarballs)"
t_eq "install --force: still the same version" "v0.11.4" "$(tag_of)"

# --- upgrade, downgrade, rollback ------------------------------------------------
t_rc "upgrade to a newer tag" 0 shell::nvim::upgrade v0.12.0
t_has "upgrade: says upgrading" "Upgrading Neovim v0.11.4 -> v0.12.0" "$T_OUT"
t_eq "upgrade: new version active" "NVIM v0.12.0" "$("$B/nvim" --version)"
t_eq "upgrade: previous remembered" "v0.11.4" "$(cat "$H/previous")"

t_rc "downgrade to an older tag" 0 shell::nvim::install v0.10.4
t_has "downgrade: says downgrading" "Downgrading Neovim v0.12.0 -> v0.10.4" "$T_OUT"
t_eq "downgrade: old version active" "NVIM v0.10.4" "$("$B/nvim" --version)"

t_rc "rollback" 0 shell::nvim::rollback
t_eq "rollback: back on v0.12.0" "v0.12.0" "$(tag_of)"
t_rc "rollback again toggles" 0 shell::nvim::rollback
t_eq "rollback twice: v0.10.4 again" "v0.10.4" "$(tag_of)"
t_rc "rollback -n changes nothing" 0 shell::nvim::rollback -n
t_has "rollback -n prints the link" "ln -sfn versions/v0.12.0" "$T_OUT"
t_eq "rollback -n: still v0.10.4" "v0.10.4" "$(tag_of)"

t_rc "switching to an unpacked version downloads nothing" 0 shell::nvim::install v0.11.4
t_has "switch: says it was unpacked" "already unpacked" "$T_OUT"
n=$(tarballs)
t_rc "versions: list" 0 shell::nvim::versions
t_has "versions: marks the active one" "* v0.11.4" "$T_OUT"
t_has "versions: lists the others" "v0.12.0" "$T_OUT"
t_has "versions: marks the previous one" "(previous)" "$T_OUT"
t_eq "versions: no download" "$n" "$(tarballs)"

# --- failed download keeps the working install ----------------------------------------
nv_release v0.12.1
FAKE_DOWNLOAD_FAIL=1 t_rc "install: failed download" 1 shell::nvim::install v0.12.1
t_has "install: says the download failed" "failed" "$T_OUT"
t_eq "failed download: still on v0.11.4" "v0.11.4" "$(tag_of)"
t_eq "failed download: nothing unpacked" "no" "$([ -d "$H/versions/v0.12.1" ] && echo yes || echo no)"
t_eq "failed download: no staging directory left" "0" "$(staging_left)"

# --- checksum ----------------------------------------------------------------------------
nv_release v0.12.2 badsum
: >"$PKG_LOG"
t_rc "install: checksum mismatch" 1 shell::nvim::install v0.12.2
t_has "install: reports the mismatch" "Checksum mismatch" "$T_OUT"
t_eq "mismatch: still on v0.11.4" "v0.11.4" "$(tag_of)"
t_eq "mismatch: not retried through the package manager" "" "$(cat "$PKG_LOG")"
t_eq "mismatch: nothing unpacked" "no" "$([ -d "$H/versions/v0.12.2" ] && echo yes || echo no)"
t_eq "mismatch: no staging directory left" "0" "$(staging_left)"

nv_release v0.9.5 shasum
t_rc "install: older release verified through shasum.txt" 0 shell::nvim::install v0.9.5
t_eq "shasum.txt: installed" "v0.9.5" "$(tag_of)"

nv_release v0.9.4 none
t_rc "install: no published checksum is refused" 4 shell::nvim::install v0.9.4
t_has "no checksum: says how to proceed" "--no-verify" "$T_OUT"
t_eq "no checksum: still on v0.9.5" "v0.9.5" "$(tag_of)"
t_rc "install --no-verify" 0 shell::nvim::install --no-verify v0.9.4
t_has "no-verify: warns" "without checksum verification" "$T_OUT"
t_eq "no-verify: installed" "v0.9.4" "$(tag_of)"

# --- a build that does not run here ---------------------------------------------------------
: >"$PKG_LOG"
FAKE_NVIM_SMOKE_FAIL=1 t_rc "install a pinned tag that does not run" 4 shell::nvim::install v0.12.0 --force
t_has "smoke: says it does not run" "does not run on this system" "$T_OUT"
t_eq "smoke: pinned tags never fall back to the package manager" "" "$(cat "$PKG_LOG")"
t_eq "smoke: still on v0.9.4" "v0.9.4" "$(tag_of)"
FAKE_NVIM_SMOKE_FAIL=1 t_rc "install stable that does not run falls back" 0 shell::nvim::install -y --force
t_has "smoke: falls back to the package manager" "neovim" "$(cat "$PKG_LOG")"
t_rc "install --method package -n" 0 shell::nvim::install -n -y --method package
t_has "package -n: previewed" "-n neovim" "$(cat "$PKG_LOG")"

# --- a failed switch is rolled back ---------------------------------------------------------------
nv_release v0.12.3
t_eq "before: v0.9.4 runs" "NVIM v0.9.4" "$("$B/nvim" --version)"
FAKE_NVIM_BREAK=1 t_rc "install: new version does not run once linked" 1 shell::nvim::install v0.12.3
t_has "rollback: says so" "rolling back" "$T_OUT"
t_eq "rollback: the previous version is active again" "v0.9.4" "$(tag_of)"
t_eq "rollback: the link works again" "NVIM v0.9.4" "$("$B/nvim" --version)"
t_eq "rollback: the failed version was removed" "no" "$([ -d "$H/versions/v0.12.3" ] && echo yes || echo no)"
FAKE_NVIM_BREAK=1 t_rc "switch to an unpacked version that does not run" 1 shell::nvim::install v0.10.4
t_eq "switch: previous version kept" "v0.9.4" "$(tag_of)"

# --- nightly -----------------------------------------------------------------------------------------
nv_release nightly api "v0.13.0-dev-100+gaaa"
t_rc "install nightly" 0 shell::nvim::install nightly
t_eq "nightly: active" "nightly" "$(tag_of)"
t_eq "nightly: version text" "NVIM v0.13.0-dev-100+gaaa" "$("$B/nvim" --version)"
n=$(tarballs)
t_rc "nightly again: unchanged" 0 shell::nvim::install nightly
t_has "nightly again: already up to date" "already up to date" "$T_OUT"
t_eq "nightly again: no new tarball" "$n" "$(tarballs)"
nv_release nightly api "v0.13.0-dev-200+gbbb"
t_rc "nightly with a new build" 0 shell::nvim::install nightly
t_eq "nightly: replaced in place" "NVIM v0.13.0-dev-200+gbbb" "$("$B/nvim" --version)"
t_eq "nightly: the replaced copy is gone" "0" "$(find "$H/versions" -maxdepth 1 -name '.replaced*' | wc -l | tr -d ' ')"
t_rc "upgrade with no target stays on nightly" 0 shell::nvim::upgrade
t_has "upgrade nightly: already up to date" "already up to date" "$T_OUT"

# --- upgrade needs something installed; prefixes are separate --------------------------------------------
t_rc "upgrade: nothing installed" 3 shell::nvim::upgrade --prefix "$HOME/empty"
t_rc "rollback: nothing to go back to" 3 shell::nvim::rollback --prefix "$HOME/empty"
t_rc "install into another prefix" 0 shell::nvim::install --prefix "$HOME/other" v0.11.4
t_eq "prefix: binary linked there" "NVIM v0.11.4" "$("$HOME/other/bin/nvim" --version)"
t_rc "versions --prefix" 0 shell::nvim::versions --prefix "$HOME/other"
t_has "versions --prefix: lists it" "* v0.11.4" "$T_OUT"

# --- a regular file named nvim is never replaced -------------------------------------------------------------
mkdir -p "$HOME/third/bin"
printf 'mine\n' >"$HOME/third/bin/nvim"
t_rc "install: refuses to replace a real file" 7 shell::nvim::install --prefix "$HOME/third" v0.11.4
t_eq "real file: untouched" "mine" "$(cat "$HOME/third/bin/nvim")"
t_eq "real file: nothing was unpacked" "no" "$([ -d "$HOME/third/share/shell-nvim/versions/v0.11.4" ] && echo yes || echo no)"

# --- already installed by other means --------------------------------------------------------------------------------
nv_fake_nvim
export SHELL_NVIM_BIN="$HOME/fakebin/nvim" FAKE_NVIM_VERSION="v0.11.4"
n=$(tarballs)
t_rc "install: a system nvim of the same version counts" 0 shell::nvim::install --prefix "$HOME/fourth" v0.11.4
t_has "system nvim: already installed" "already installed" "$T_OUT"
t_eq "system nvim: nothing downloaded" "$n" "$(tarballs)"

# --- offline ----------------------------------------------------------------------------------------------------------------
export SHELL_NVIM_BIN="$HOME/no-such-nvim"
FAKE_OFFLINE=1 t_rc "install stable while offline" 1 shell::nvim::install --prefix "$HOME/fifth"
t_has "offline: says GitHub is unreachable" "reachable" "$T_OUT"

t_done
