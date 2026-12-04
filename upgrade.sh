#!/usr/bin/env bash
# @file upgrade.sh
# @brief Upgrade (or downgrade) the shell library to the latest master or to a specific tag.
# @description
#   Thin wrapper over install.sh, which already performs a safe, staged,
#   rollback-capable replacement of an existing installation.
#
#   The previous version ran `rm -rf ~/shell` *before* downloading anything, so
#   a dropped connection destroyed the installation. That ordering is gone:
#   nothing is removed until the new version is downloaded and verified.
#
#       /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/pnguyen215/shell/master/upgrade.sh)"
#       /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/pnguyen215/shell/master/upgrade.sh)" bash v2.0.10
#
#   Usage:  upgrade.sh [-h|--help] [version]
#
#   `version` is a git tag (semver, with or without the leading `v`); older tags downgrade.
#   Without it, the latest master is installed. Already on the target? Reports "already up to
#   date" and exits 0. An unknown tag exits non-zero and changes nothing; a failed upgrade
#   restores the previous installation. The work (and every rule above) is install.sh's.
#
#   Environment: SHELL_REPO_SLUG, SHELL_REPO_BRANCH, SHELL_INSTALLER_URL (where to fetch
#   install.sh from; default: the branch on raw.githubusercontent.com), plus install.sh's own.

set -u

SLUG="${SHELL_REPO_SLUG:-pnguyen215/shell}"
BRANCH="${SHELL_REPO_BRANCH:-master}"

case "${1-}" in
-h | --help)
	printf 'Usage: upgrade.sh [-h|--help] [version]\n'
	printf '  version  git tag to upgrade or downgrade to (e.g. v2.0.10); default: latest master.\n'
	exit 0
	;;
esac

printf '↻ Upgrading shell...\n'

# Always use the *latest* installer, not whatever copy is lying around locally.
installer="$(mktemp "${TMPDIR:-/tmp}/shell-install.XXXXXX")" || exit 1
trap 'rm -f "$installer"' EXIT

curl -fsSL --connect-timeout 15 --max-time 300 -o "$installer" \
	"${SHELL_INSTALLER_URL:-https://raw.githubusercontent.com/$SLUG/$BRANCH/install.sh}" || {
	printf 'ERR: Could not download the installer; your installation was left untouched.\n' >&2
	exit 1
}

# install.sh reports the outcome ("upgraded", or "already up to date"); its exit code is ours.
SHELL_ACTION=upgrade bash "$installer" "$@" || exit 1
