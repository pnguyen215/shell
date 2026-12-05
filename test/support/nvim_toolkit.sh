#!/usr/bin/env bash
# Shared fixtures for the Neovim toolkit tests (src/nvim). Source it after t_setup, in bash or zsh:
#
#   . "$SHELL_TEST_ROOT/test/lib.sh"; t_setup
#   . "$SHELL_TEST_ROOT/test/support/nvim_toolkit.sh"
#
# Provides (all state lives under $HOME, which t_setup points at a throwaway directory):
#   nv_fake_curl                   a `curl` on PATH that serves $FAKE_REL instead of the network
#   nv_release <tag> [mode] [txt]  publish a fake release: tarballs for every platform name plus its checksum
#                                  mode: api (default, digest in the release JSON), shasum (shasum.txt),
#                                  none (no checksum at all), badsum (a wrong digest)
#   nv_latest <tag>                what github.com/.../releases/latest redirects to
#   nv_fake_nvim [name]            a fake `nvim` on PATH that records its arguments in $FAKE_NVIM_LOG (headless tests)
#
# The fake nvim inside a release prints `NVIM <txt>` for --version. FAKE_NVIM_SMOKE_FAIL=1 makes it fail while
# it is still in the staging directory; FAKE_NVIM_BREAK=1 makes it fail once it is installed (after linking).
# $FAKE_DOWNLOAD_FAIL=1 fails every tarball download, $FAKE_OFFLINE=1 every request. $FAKE_REL/curl.log lists the URLs.

FAKE_REL="$HOME/fake-releases"
export FAKE_REL
mkdir -p "$FAKE_REL/download" "$FAKE_REL/api" "$HOME/fakebin"
: >"$FAKE_REL/curl.log"

nv_fake_curl() {
	cat >"$HOME/fakebin/curl" <<'CURL'
#!/bin/sh
R="${FAKE_REL:?}"
out=""; url=""
while [ $# -gt 0 ]; do
	case "$1" in
	-o) out="$2"; shift ;;
	-w | --connect-timeout | --max-time) shift ;;
	-*) ;;
	*) url="$1" ;;
	esac
	shift
done
printf '%s\n' "$url" >>"$R/curl.log"
[ -n "${FAKE_OFFLINE-}" ] && exit 6
case "$url" in
*/releases/latest)
	[ -f "$R/latest" ] || exit 22
	printf 'https://github.com/neovim/neovim/releases/tag/%s' "$(cat "$R/latest")"
	exit 0 ;;
*/releases/download/*)
	case "$url" in *.tar.gz) [ -n "${FAKE_DOWNLOAD_FAIL-}" ] && exit 56 ;; esac
	rel="${url#*/releases/download/}"
	[ -f "$R/download/$rel" ] || exit 22
	cp "$R/download/$rel" "$out" ;;
*/releases/tags/*)
	tag="${url##*/}"
	[ -f "$R/api/$tag" ] || exit 22
	cp "$R/api/$tag" "$out" ;;
*) exit 22 ;;
esac
CURL
	chmod +x "$HOME/fakebin/curl"
	case ":$PATH:" in *":$HOME/fakebin:"*) ;; *) PATH="$HOME/fakebin:$PATH" ;; esac
	export PATH
}

nv_latest() { printf '%s\n' "$1" >"$FAKE_REL/latest"; }

nv_release() {
	local tag="$1" mode="${2:-api}" txt="${3:-$1}" dir pkg asset sum json="" first="true"
	dir="$FAKE_REL/download/$tag"
	rm -rf "$dir" "$FAKE_REL/api/$tag"
	mkdir -p "$dir" "$FAKE_REL/build.$$/nvim-pkg/bin"
	pkg="$FAKE_REL/build.$$"
	cat >"$pkg/nvim-pkg/bin/nvim" <<NVIM
#!/bin/sh
case "\$0" in
*.staging.*) [ -n "\${FAKE_NVIM_SMOKE_FAIL-}" ] && exit 1 ;;
*) [ -n "\${FAKE_NVIM_BREAK-}" ] && exit 1 ;;
esac
echo "NVIM $txt"
NVIM
	chmod +x "$pkg/nvim-pkg/bin/nvim"
	for asset in nvim-linux-x86_64.tar.gz nvim-linux64.tar.gz nvim-linux-arm64.tar.gz nvim-macos-x86_64.tar.gz nvim-macos-arm64.tar.gz; do
		tar -czf "$dir/$asset" -C "$pkg" nvim-pkg
		sum="$(_shell::nvim::sha256 "$dir/$asset")"
		[ "$mode" = "badsum" ] && sum="0000000000000000000000000000000000000000000000000000000000000000"
		case "$mode" in
		shasum) printf '%s  %s\n' "$sum" "$asset" >>"$dir/shasum.txt" ;;
		none) ;;
		*)
			[ "$first" = "true" ] || json="$json,"
			first="false"
			json="$json{\"url\": \"x\", \"name\": \"$asset\", \"uploader\": {\"login\": \"bot\"}, \"digest\": \"sha256:$sum\"}"
			;;
		esac
	done
	rm -rf "$pkg"
	if [ "$mode" = "none" ]; then
		printf '{"name": "NVIM %s", "assets": []}\n' "$txt" >"$FAKE_REL/api/$tag"
	elif [ "$mode" != "shasum" ]; then
		printf '{"name": "NVIM %s", "assets": [%s]}\n' "$txt" "$json" >"$FAKE_REL/api/$tag"
	else
		printf '{"name": "NVIM %s", "assets": []}\n' "$txt" >"$FAKE_REL/api/$tag"
	fi
}

nv_fake_nvim() {
	local name="${1:-nvim}"
	export FAKE_NVIM_LOG="$HOME/nvim.log"
	: >"$FAKE_NVIM_LOG"
	cat >"$HOME/fakebin/$name" <<'NVIM'
#!/bin/sh
printf 'APP=%s PKGS=%s ARGS=%s\n' "${NVIM_APPNAME-}" "${SHELL_NVIM_MASON_PACKAGES-}" "$*" >>"${FAKE_NVIM_LOG:?}"
case "$*" in
*--version*) echo "NVIM ${FAKE_NVIM_VERSION:-v0.11.4}"; exit 0 ;;
esac
[ -n "${FAKE_NVIM_OUT-}" ] && printf '%s\n' "$FAKE_NVIM_OUT"
[ -n "${FAKE_NVIM_HOOK-}" ] && . "$FAKE_NVIM_HOOK"
exit "${FAKE_NVIM_RC:-0}"
NVIM
	chmod +x "$HOME/fakebin/$name"
	case ":$PATH:" in *":$HOME/fakebin:"*) ;; *) PATH="$HOME/fakebin:$PATH" ;; esac
	export PATH
}

# nv_health_hook: make the fake nvim answer :checkhealth with $FAKE_HEALTH and --startuptime with $FAKE_STARTUP_MS
# (a space separated list: the Nth run reports the Nth value, the last one repeats).
nv_health_hook() {
	export FAKE_NVIM_HOOK="$HOME/fakebin/health-hook.sh" FAKE_RUN_COUNT="$HOME/run-count"
	: >"$FAKE_RUN_COUNT"
	cat >"$FAKE_NVIM_HOOK" <<'HOOK'
case "$*" in
*checkhealth*) [ -n "${SHELL_NVIM_HEALTH_OUT-}" ] && cp "$FAKE_HEALTH" "$SHELL_NVIM_HEALTH_OUT" ;;
*--startuptime*)
	prev=""
	for a in "$@"; do
		[ "$prev" = "--startuptime" ] && log="$a"
		prev="$a"
	done
	echo x >>"$FAKE_RUN_COUNT"
	n="$(wc -l <"$FAKE_RUN_COUNT" | tr -d ' ')"
	ms="$(printf '%s\n' $FAKE_STARTUP_MS | sed -n "${n}p")"
	[ -n "$ms" ] || ms="$(printf '%s\n' $FAKE_STARTUP_MS | tail -n 1)"
	printf '000.010  000.010: init\n%s  000.001: --- NVIM STARTED ---\n' "$ms" >"$log"
	;;
esac
HOOK
}

# nv_fake_fzf   a fake `fzf` on PATH. FAKE_FZF_PICKS holds one block per fzf call, blocks separated by a `---` line (a single
#               block answers every call). Each line of a block selects the first input line that contains it (every
#               input line for @all, the first for @first); `@rc=N` exits N; an empty block exits 130 (Esc). Input and
#               arguments of call N are kept in $FAKE_FZF_DIR/stdin.N and args.N. With FAKE_FZF_PREVIEW=<first field>, the
#               --preview command is run for that field and its output kept in preview.N. Needs t_setup ($HOME is a sandbox).
nv_fake_fzf() {
	mkdir -p "$HOME/fakebin"
	cat >"$HOME/fakebin/fzf" <<'FAKE'
#!/bin/sh
case "$1" in --version) echo "0.64.0 (fake)"; exit 0 ;; esac
dir="${FAKE_FZF_DIR:?}"
n="$(cat "$dir/count" 2>/dev/null || echo 0)"; n=$((n + 1)); echo "$n" >"$dir/count"
printf '%s\n' "$@" >"$dir/args.$n"
cat >"$dir/stdin.$n"
# FAKE_FZF_PREVIEW=<first field>: run the --preview command for that field now (the picker deletes its files on exit).
if [ -n "${FAKE_FZF_PREVIEW-}" ]; then
	for a in "$@"; do
		case "$a" in
		--preview=*) sh -c "$(printf '%s' "${a#--preview=}" | sed "s/{1}/$FAKE_FZF_PREVIEW/")" >"$dir/preview.$n" 2>&1 ;;
		esac
	done
fi
bn="$n"
printf '%s\n' "${FAKE_FZF_PICKS-}" | grep -qx -- '---' || bn=1
block="$(printf '%s\n' "${FAKE_FZF_PICKS-}" | awk -v n="$bn" 'BEGIN { c = 1 } /^---$/ { c++; next } c == n { print }')"
[ -z "$block" ] && exit 130
case "$block" in @rc=*) exit "${block#@rc=}" ;; esac
printf '%s\n' "$block" | while IFS= read -r want; do
	[ -z "$want" ] && continue
	case "$want" in
	@all) cat "$dir/stdin.$n" ;;
	@first) head -n 1 "$dir/stdin.$n" ;;
	*) grep -F -m 1 -- "$want" "$dir/stdin.$n" ;;
	esac
done
exit 0
FAKE
	chmod +x "$HOME/fakebin/fzf"
	FAKE_FZF_DIR="$HOME/fake-fzf"
	mkdir -p "$FAKE_FZF_DIR"
	find "$FAKE_FZF_DIR" -type f -delete
	export FAKE_FZF_DIR FAKE_FZF_PICKS=""
	case ":$PATH:" in *":$HOME/fakebin:"*) ;; *) PATH="$HOME/fakebin:$PATH" ;; esac
	export PATH
}
