#!/usr/bin/env bash
# @file install.sh
# @brief Install (or upgrade, or downgrade, in place) the shell library.
# @description
#   Run it straight from GitHub:
#
#       /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/pnguyen215/shell/master/install.sh)"
#       /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/pnguyen215/shell/master/install.sh)" bash v2.0.10
#
#   Usage:  install.sh [-h|--help] [version]
#
#   `version` is a git tag: semver with or without the leading `v` (`2.0.10` and `v2.0.10`
#   both mean the tag `v2.0.10`; pre-releases such as `v2.0.7-rc1` work too). Without it the
#   latest state of the branch (master) is installed.
#
#   What it does:
#     1. With a version: validates it and checks the tag exists on the remote
#        (`git ls-remote --tags`) before doing anything else. A bad or unknown
#        version exits 1 (2 for a malformed one) and changes nothing.
#     2. Already on the target version? Says so and exits 0 without touching anything.
#     3. Downloads the tarball of the tag (or branch) to a staging directory next to the
#        install location (so the final `mv` stays on one filesystem).
#     4. Verifies the download actually contains src/shell.sh and records the installed
#        version in `<dir>/.version` (the tag, or `master@<short-sha>`).
#     5. Swaps it into place, keeping the previous installation as `<dir>.bak`
#        and restoring it automatically if anything after the swap fails (or the
#        script is interrupted halfway).
#     6. Adds `source <dir>/src/shell.sh` to the right shell profile, once.
#     7. Copies the data files the library reads (the git commit message
#        templates) to `~/.shell-config/git/`. The repository is the source of
#        truth, so the copy is refreshed on every install/upgrade; a copy that
#        differs is kept as `<file>.bak`. Never fatal: without the copy the
#        library reads the file inside the installation.
#
#   Environment overrides:
#     SHELL_INSTALL_DIR  install location          (default: $HOME/shell)
#     SHELL_CONFIG_DIR   user data location        (default: $HOME/.shell-config)
#     SHELL_REPO_SLUG    GitHub owner/repo         (default: pnguyen215/shell)
#     SHELL_REPO_BRANCH  branch to install         (default: master)
#     SHELL_NO_PROFILE   set to 1 to leave dotfiles untouched
#     SHELL_REPO_URL     git remote used to look up tags/branch (default: https://github.com/<slug>.git)
#     SHELL_ARCHIVE_URL  tarball to install (default: the GitHub archive of the tag or branch)
#     SHELL_ACTION       `upgrade` only changes the wording of the messages (set by upgrade.sh)
#
#   Only `curl` and `tar` are required (plus `git` when a version is given or to record the
#   commit of master); both ship with macOS and with every
#   mainstream Linux distribution (the previous version needed `unzip`).
#   Compatible with bash 3.2 (macOS system bash).

set -u

SLUG="${SHELL_REPO_SLUG:-pnguyen215/shell}"
BRANCH="${SHELL_REPO_BRANCH:-master}"
INSTALL_DIR="${SHELL_INSTALL_DIR:-$HOME/shell}"
REPO_URL="${SHELL_REPO_URL:-https://github.com/$SLUG.git}"
ACTION="${SHELL_ACTION:-install}"
VERSION_FILE="$INSTALL_DIR/.version"
MARKER_BEGIN="# >>> shell >>>"
MARKER_END="# <<< shell <<<"

say() { printf '%s\n' "$*"; }
die() {
	printf 'ERR: %s\n' "$*" >&2
	exit 1
}

usage() {
	say "Usage: install.sh [-h|--help] [version]"
	say "  version  git tag to install, semver with or without a leading 'v' (e.g. v2.0.10 or 2.0.10)."
	say "           Omit it to install the latest master."
}

# normalize_version <raw>: print the tag name (`v<semver>`) for a semver string with or without
# the leading `v`; fail (print nothing) when it is not semver. The pattern is a fixed grep -E
# expression and the value is only ever passed as data, never evaluated.
normalize_version() {
	local bare="${1#v}"
	printf '%s\n' "$bare" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?(\+[0-9A-Za-z.-]+)?$' || return 1
	printf 'v%s\n' "$bare"
}

# installed_version: the recorded version of the current installation (empty when unknown).
installed_version() {
	[ -f "$VERSION_FILE" ] && [ -f "$INSTALL_DIR/src/shell.sh" ] || return 0
	head -n 1 "$VERSION_FILE" 2>/dev/null
}

# --- Preconditions -----------------------------------------------------------
for tool in curl tar; do
	command -v "$tool" >/dev/null 2>&1 ||
		die "$tool is required but not installed (e.g. 'sudo apt install $tool' on Ubuntu, 'brew install $tool' on macOS)."
done

# --- Arguments ---------------------------------------------------------------
requested=""
have_version=0
case "$#" in
0) ;;
1)
	case "$1" in
	-h | --help)
		usage
		exit 0
		;;
	-*)
		usage >&2
		printf 'ERR: Unknown option: %s\n' "$1" >&2
		exit 2
		;;
	esac
	requested="$1"
	have_version=1
	;;
*)
	usage >&2
	printf 'ERR: Expected at most one version argument, got %s.\n' "$#" >&2
	exit 2
	;;
esac

tag=""
if [ "$have_version" = "1" ]; then
	tag="$(normalize_version "$requested")" ||
		{
			usage >&2
			printf 'ERR: "%s" is not a valid version; expected semver such as v1.2.3 or 1.2.3.\n' "$requested" >&2
			exit 2
		}
fi

# Refuse locations that would make later `rm -rf` / `mv` operations dangerous.
case "$INSTALL_DIR" in
"" | "/" | "$HOME" | "$HOME/")
	die "Refusing to install into '$INSTALL_DIR'. Set SHELL_INSTALL_DIR to a dedicated directory."
	;;
esac

# --- Resolve the target (before anything is created or changed) --------------
if [ -n "$tag" ]; then
	command -v git >/dev/null 2>&1 ||
		die "git is required to verify version $tag (e.g. 'sudo apt install git' on Ubuntu, 'brew install git' on macOS)."
	remote_tags="$(git ls-remote --tags "$REPO_URL" "refs/tags/$tag" 2>/dev/null)" ||
		die "Cannot reach $REPO_URL to verify version $tag; nothing was changed."
	printf '%s\n' "$remote_tags" | grep -Eq "[[:space:]]refs/tags/$(printf '%s' "$tag" | sed 's/[.+]/\\&/g')(\^\{\})?\$" ||
		die "Version $tag does not exist in $REPO_URL (no such tag); nothing was changed."
	target="$tag"
	default_url="https://github.com/$SLUG/archive/refs/tags/$tag.tar.gz"
else
	# Latest master. The commit is only used to name the version, so an unreachable remote
	# is not fatal here (the version is then recorded without a commit and never "up to date").
	sha=""
	if command -v git >/dev/null 2>&1; then
		sha="$(git ls-remote "$REPO_URL" "refs/heads/$BRANCH" 2>/dev/null | head -n 1 | cut -c1-7)"
	fi
	target="$BRANCH@${sha:-unknown}"
	default_url="https://github.com/$SLUG/archive/refs/heads/$BRANCH.tar.gz"
fi

current="$(installed_version)"
# An unknown commit proves nothing, so "master@unknown" never counts as up to date.
if [ -n "$current" ] && [ "$current" = "$target" ] && [ "${target#*@unknown}" = "$target" ]; then
	say "[▸] shell is already up to date ($current)."
	exit 0
fi

if [ "$ACTION" = "upgrade" ]; then verb="Upgrading"; else verb="Installing"; fi
if [ -n "$current" ]; then
	say "📦 $verb shell in $INSTALL_DIR: $current -> $target ..."
else
	say "📦 $verb shell $target into $INSTALL_DIR ..."
fi

# --- Stage the download ------------------------------------------------------
parent="$(dirname "$INSTALL_DIR")"
mkdir -p "$parent" || die "Cannot create $parent."
stage="$(mktemp -d "$parent/.shell-install.XXXXXX")" || die "Cannot create a staging directory in $parent."
backup="${INSTALL_DIR}.bak"
# swap_pending=1 while the previous installation is moved aside and the new one is not yet in place.
swap_pending=0
had_previous=0

# restore_previous: put the previous installation back (no-op for a first install).
restore_previous() {
	[ "$had_previous" = "1" ] && [ -e "$backup" ] || return 0
	rm -rf "$INSTALL_DIR"
	mv "$backup" "$INSTALL_DIR"
}

# Always clean the staging area and never leave a half-swapped installation, whatever happens.
cleanup() {
	[ "$swap_pending" = "1" ] && [ ! -e "$INSTALL_DIR" ] && restore_previous
	rm -rf "$stage"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# SHELL_ARCHIVE_URL lets tests (and mirrors) point at any tarball, even file://.
url="${SHELL_ARCHIVE_URL:-$default_url}"
# -f: fail on HTTP errors (a 404 must not be treated as an archive).
curl -fsSL --connect-timeout 15 --max-time 300 -o "$stage/shell.tar.gz" "$url" ||
	die "Download failed: $url"

mkdir "$stage/extract" || die "Cannot create $stage/extract."
# GitHub wraps the tree in "<repo>-<branch>/"; --strip-components=1 removes it.
tar -xzf "$stage/shell.tar.gz" -C "$stage/extract" --strip-components=1 ||
	die "Extraction failed (corrupt download?)."

[ -f "$stage/extract/src/shell.sh" ] ||
	die "The downloaded archive does not contain src/shell.sh; aborting before touching your installation."

# Record the version inside the staged tree, so it is swapped in together with the code.
printf '%s\n' "$target" >"$stage/extract/.version" || die "Cannot record the version in the staging directory."

# --- Swap into place (with rollback) -----------------------------------------
if [ -e "$INSTALL_DIR" ]; then
	rm -rf "$backup"
	mv "$INSTALL_DIR" "$backup" || die "Cannot move the existing installation aside."
	had_previous=1
	swap_pending=1
fi

if ! mv "$stage/extract" "$INSTALL_DIR"; then
	# Roll back so the user keeps a working installation.
	restore_previous
	swap_pending=0
	die "Could not move the new version into place; the previous version was restored."
fi
swap_pending=0

# --- Data files ----------------------------------------------------------------
CONFIG_DIR="${SHELL_CONFIG_DIR:-$HOME/.shell-config}"

# install_data <source> <destination>: copy a data file shipped in the repository
# into the config directory. Replaced only when it differs (the old one is kept as
# <destination>.bak); written next to the destination and moved into place, so a
# failure never leaves a half-written file.
install_data() {
	local src="$1" dest="$2" tmp
	[ -f "$src" ] || return 0
	if [ -f "$dest" ] && cmp -s "$src" "$dest"; then
		return 0
	fi
	(umask 077 && mkdir -p "$(dirname "$dest")") || return 1
	if [ -f "$dest" ]; then
		cp -p "$dest" "$dest.bak" || return 1
	fi
	tmp="$dest.tmp.$$"
	if ! cp "$src" "$tmp" || ! mv -f "$tmp" "$dest"; then
		rm -f "$tmp"
		return 1
	fi
}

# The template is at src/data/git/ since data layout 2. Installing an older tag (a downgrade) ships it
# flat in src/data/, so look there when the grouped file is absent.
tpl_src="$INSTALL_DIR/src/data/git/git-commit-messages.txt"
[ -f "$tpl_src" ] || tpl_src="$INSTALL_DIR/src/data/git-commit-messages.txt"

if install_data "$tpl_src" "$CONFIG_DIR/git/git-commit-messages.txt"; then
	say "[▸] Commit message templates: $CONFIG_DIR/git/git-commit-messages.txt"
else
	say "[!] Could not copy the commit message templates to $CONFIG_DIR/git; the copy inside $INSTALL_DIR is used instead."
fi

# --- Hook into the shell profile ---------------------------------------------

# Choose the profile the user's login shell actually reads.
pick_profile() {
	local login_shell
	login_shell="$(basename "${SHELL:-}")"
	case "$login_shell" in
	zsh) printf '%s\n' "$HOME/.zshrc" ;;
	bash)
		# macOS Terminal starts bash as a *login* shell, which reads
		# ~/.bash_profile, not ~/.bashrc.
		if [ "$(uname -s)" = "Darwin" ]; then
			printf '%s\n' "$HOME/.bash_profile"
		else
			printf '%s\n' "$HOME/.bashrc"
		fi
		;;
	*)
		if [ -f "$HOME/.zshrc" ]; then
			printf '%s\n' "$HOME/.zshrc"
		else
			printf '%s\n' "$HOME/.bashrc"
		fi
		;;
	esac
}

profile=""
if [ "${SHELL_NO_PROFILE:-0}" != "1" ]; then
	profile="$(pick_profile)"
	# Any existing mention of src/shell.sh (including the legacy one-liner) means
	# the hook is already there.
	if [ -f "$profile" ] && grep -qF "src/shell.sh" "$profile" 2>/dev/null; then
		say "[▸] $profile already sources shell."
	else
		{
			printf '\n%s\n' "$MARKER_BEGIN"
			printf 'source "%s/src/shell.sh"\n' "$INSTALL_DIR"
			printf '%s\n' "$MARKER_END"
		} >>"$profile" || {
			restore_previous
			die "Cannot write to $profile; the previous installation was restored."
		}
		say "[▸] Added shell to $profile"
	fi
fi

if [ "$ACTION" = "upgrade" ]; then done_word="upgraded"; else done_word="installed"; fi
say "[▸] shell $done_word ($target). Restart your terminal${profile:+ or run: source $profile}"
