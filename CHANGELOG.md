# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- **Version-aware install and upgrade**: `install.sh [version]`, `upgrade.sh [version]` and `shell::upgrade [version]`
  take a git tag (semver, with or without `v`; normalized to `vX.Y.Z`). The tag is verified with
  `git ls-remote --tags` before anything is changed (malformed: exit 2, unknown or unreachable: exit 1);
  without a version the latest `master` is installed. Upgrades are idempotent ("already up to date", exit 0),
  can downgrade, and restore the previous installation on any failure after the swap. The installed version
  (a tag, or `master@<short-sha>`) is recorded in `<install dir>/.version` and printed by `shell::version --current`.
  New: `SHELL_REPO_URL`, `SHELL_INSTALLER_URL`.

## [2.0.11] - 2026-11-26

### Added

- `shell::git::diff::fzf --pick` renders the commit list with ANSI colors on
  terminals that support at least 8 colors: hash yellow, author cyan and relative
  date green, with `--ansi` passed to fzf. The plain `%h %s (%an, %ar)` format is
  kept when colors are unavailable, so piped or low-color output is unchanged.

### Changed

- `shell::git::commit::pick::fzf`: source-branch rows now show the commit time
  (`HH:MM`) next to the date, color `[local]` rows green and `[remote]` rows cyan,
  and pad branch names so the date/time and subject columns line up. The full ref
  in the second, tab-separated column is unchanged, so selection behavior is the
  same.
- `README.md` is organized into collapsible sections with a table of contents and
  stable anchors; the configuration and dependency reference moved into their own
  subsections, and the development commands moved under "Testing & Benchmarks".
- The test suite now refuses to run unless it is started through
  `test/run_tests.sh` (for example `make test`), and pins `GIT_CONFIG_GLOBAL` and
  `GIT_CONFIG_NOSYSTEM` inside its sandbox, so a test run can no longer read or
  write your real `~/.gitconfig`.

### Fixed

- `shell::git::history` function and line scopes now walk `HEAD` instead of
  `--all`, fixing `git log -L` failing with `fatal: More than one commit to dig
from` when no branch was given. File, search and regex scopes still walk every
  branch.

[2.0.11]: https://github.com/pnguyen215/shell/compare/v2.0.10...v2.0.11
