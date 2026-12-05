# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [2.0.14] - 2026-12-05

### Added

- **Neovim toolkit** (`src/nvim/`, `shell::nvim::*`): installs and manages Neovim without a
  system-wide change — checksum-verified install, upgrade and rollback under `~/.local`;
  isolated profiles (`NVIM_APPNAME`) with create, clone, rename, switch and per-profile
  aliases; a starter Lua config scaffold; feature flags; seven theme presets; language presets
  for Python, Go, Java, CSS, HTML, JavaScript, React, Bash and C/C++ (Mason servers, formatters,
  linters and debug adapters); search and replace presets (Telescope or fzf-lua, grug-far or
  Spectre, Flash, quickfix); Claude and OpenCode integration that keeps credentials in the
  environment or the key store, never in a config file or backup; IDE mode (file tree, terminal,
  buffer tabs, sessions, diagnostics, project roots); registered projects with a recent-project
  picker; plugin and Mason tool management; health and keymap-conflict checks; backups with
  `export`/`import` for a new machine, secret filtering and atomic restore; and uninstall.
  `shell::nvim::setup` chains env → install → profile → plugins → tools → health, and
  `shell::nvim::manage` (`snvim`) is the fzf control panel; `snvf` toggles features.
  See `docs/features/nvim.md`.
- New test coverage: `test/test_nvim_*.sh` and `test/support/nvim_toolkit.sh`.

### Changed

- The loader now sources the `nvim` module group (`SHELL_MODULE_GROUPS`), and
  `scripts/gen_docs.sh`, `docs/development/architecture.md`, `README.md` and `docs/README.md`
  list the new module and its feature page.

### Fixed

- `shell::git::branch::checkout` now fetches `refs/remotes/origin/<branch>` before checking
  out. A refspec fetch into the local branch (`git fetch origin <b>:<b>`) was rejected as
  non-fast-forward when local and remote had diverged; the new order writes only the
  remote-tracking ref, creates the local branch with `--track origin/<branch>` when it is
  missing, and lets the existing sync step resolve divergence. The command order printed by
  `-n` and `docs/api/lang-git.md` match.

## [2.0.13] - 2026-12-04

### Added

- **Git toolkit** (`src/lang/git/`, one public function per file): `branch::{pick,recent,cleanup,compare}`,
  `commit::{pick,fixup,squash,revert}`, `stage::{pick,patch,unstage,discard}`,
  `log::{pick,search,file,graph,blame}`, `remote::{sync,compare,fetch,prune}`,
  `stash::{pick,save,apply,drop}`, `repo::{health,stats,size,summary}` and
  `flow::{feature,release,hotfix,sync}`. Pickers use fzf with a numbered fallback; mutating functions
  support `-n` dry-run and explicit confirmation; history rewrites and discards record `refs/shell-backup/*`
  recovery refs; documented exit codes are 0-7 (plus 130 on interrupt). See `docs/features/git-toolkit.md`.
  `branch::sync` and `commit::amend` already existed and are unchanged.
- New test coverage: `test/test_startup.sh`, `test/test_git_*.sh` and `test/test_install_toolkit.sh`.

### Changed

- **Git sources reorganized** into the toolkit layout: `src/lang/git.sh`, `git_manage.sh`, `git_isolate.sh`,
  `git_isolate_fzf.sh`, `git_history.sh` and `git_branch_review.sh` are now `src/lang/git/<group>/<action>.sh`,
  listed in `src/lang/git/index.sh`; the `tag config diff patch isolate open notify manage` groups hold the
  functions that existed before. Function names, options and behavior are unchanged; only the file that
  defines them moved.
- **Start-up is about 60 ms faster** (bash +69 ms to about +11 ms over an empty shell, zsh +79 ms to about +10 ms,
  zero external processes on a cache hit): modules that only define functions are loaded lazily through a cache
  in `<install dir>/.cache/lazy.sh`; user overrides of library functions keep working. `SHELL_LAZY=0` restores
  eager loading. `SHELL_DIR`, the OS and the logger style are resolved without forks at load; the logger style
  is read on the first message.

## [2.0.12] - 2026-12-04

### Added

- **Version-aware install and upgrade**: `install.sh [version]`, `upgrade.sh [version]` and `shell::upgrade [version]`
  take a git tag (semver, with or without `v`; normalized to `vX.Y.Z`). The tag is verified with
  `git ls-remote --tags` before anything is changed (malformed: exit 2, unknown or unreachable: exit 1);
  without a version the latest `master` is installed. Nothing in the existing installation is touched until
  the new archive is downloaded and verified. Upgrades are idempotent ("already up to date", exit 0),
  can downgrade, and restore the previous installation on any failure after the swap. The installed version
  (a tag, or `master@<short-sha>`) is recorded in `<install dir>/.version` and printed by `shell::version --current`.
  New: `SHELL_REPO_URL`, `SHELL_INSTALLER_URL`.
- **Merged and stale branch reports**: `shell::git::branch::merged` lists local branches already merged into
  the detected base branch, excluding the base, the current branch, `SHELL_GIT_PROTECTED_BRANCHES` (default
  `main master develop`) and branches checked out in a worktree; squash-merged branches are not detected.
  `shell::git::branch::stale` lists local branches whose last commit is older than `SHELL_GIT_STALE_DAYS`
  (default 90 days), excluding the current branch and oldest first. Both are report-only and never delete
  anything. `merged` accepts `-b|--base`; `stale` accepts `-d|--days` and `-q|--plain`. The base defaults
  to `SHELL_GIT_BASE_BRANCH`, then `origin/HEAD`, then the first of `main`, `master`, `develop` that exists.
  Each report is built from a single `git for-each-ref` call; `merged` also reads `git worktree list` once.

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

[2.0.14]: https://github.com/pnguyen215/shell/compare/v2.0.13...v2.0.14
[2.0.13]: https://github.com/pnguyen215/shell/compare/v2.0.12...v2.0.13
[2.0.12]: https://github.com/pnguyen215/shell/compare/v2.0.11...v2.0.12
[2.0.11]: https://github.com/pnguyen215/shell/compare/v2.0.10...v2.0.11
