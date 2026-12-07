# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [2.0.16] - 2026-12-07

### Added

- **`shell::screen::*`, a lazy-loaded screenshot module** (`docs/features/screen.md`): full screen,
  region, window and monitor capture on macOS (`screencapture`), X11 (`maim`, `scrot`, `import`) and
  Wayland (`grim`, `gnome-screenshot`, `spectacle`), with delay, cursor control, clipboard, formats
  (png, jpg, webp), a filename template, never-overwrite output and `--dry-run`; `doctor` and a
  confirm-first `install`; saved settings (`config::get|set|list|reset`); a capture history index with
  list, show, open, copy, delete, prune, clear and an fzf browser; terminal and fzf image preview;
  `image::resize|compress|convert`; scripted annotation (rectangle, arrow, highlight, text, blur,
  pixelate) and interactive annotation tools; collision-safe `scap*` aliases. Nothing loads at shell
  start and nothing uses the network. OCR and screen recording are not included.
- `screen` is a module group (`SHELL_MODULE_GROUPS`), a doc group in `scripts/gen_docs.sh`, and
  `src/data/screen/preview.sh` is a standalone preview script for fzf. Upgrading needs no step:
  `upgrade.sh` swaps the tree, so the module arrives with it.
- `shell::fs::stat` accepts `epoch` (modification time in seconds since 1970) on both GNU and
  BSD/macOS `stat`, so callers such as the screenshot history no longer branch per platform.
- New test coverage: `test/test_screen_annotate.sh`, `test/test_screen_capture.sh`,
  `test/test_screen_config.sh`, `test/test_screen_detect.sh`, `test/test_screen_history.sh`,
  `test/test_screen_image.sh`, `test/test_screen_post.sh`, `test/test_screen_preview.sh` and
  `test/test_screen_upgrade.sh`, plus `test/support/screen_fakes.sh` for the capture backends.

### Changed

- `scripts/lint.sh` no longer reports global functions or `exit` calls under `src/data`, which holds
  standalone scripts run in their own process (the screenshot fzf preview is one); the naming, shdoc
  and constant checks still cover every other source file.

## [2.0.15] - 2026-12-07

This release includes every change documented under `2.0.15-rc1`; the entries below are what it
adds on top of that pre-release.

### Changed

- **`src/data` is grouped by domain**: the function-discovery awk programs and preview script moved
  to `src/data/function/`, the commit message templates to `src/data/git/` and the zsh awk programs
  to `src/data/zsh/`; `src/data/nvim` did not move. `SHELL_DATA_LAYOUT` (also recorded in
  `src/data/.layout`) marks layout 2, and the `SHELL_*_AWK`, `SHELL_FUNCTION_*` and
  `SHELL_GIT_COMMIT_MESSAGES_*` variables keep their names — only their values changed. Existing
  installs need no manual step: `install.sh` / `upgrade.sh` swap the tree whole, so the old files are
  replaced rather than orphaned, and `shell::upgrade <tag>` or `~/shell.bak` restores the old layout.
  The old-to-new table is in "Layout change and upgrade notes" in
  `docs/development/architecture.md`.

### Added

- `_shell::data::resolve` and `_shell::data::counterpart` (`src/core/data.sh`) look a data file up at
  the new path first and at the old flat path as a fallback (and the reverse), logging one debug
  notice per session, so a shell opened before the upgrade keeps working. `install.sh` also looks
  for the commit message template at both locations, so a downgrade still installs it.
- `test/test_data.sh` and `test/test_data_upgrade.sh`: unit coverage for the resolver, plus real
  `install.sh` / `upgrade.sh` runs across a fresh install, an upgrade, a repeat, skipped versions and
  a downgrade.

## [2.0.15-rc1] - 2026-12-07

### Added

- **IDE navigation and keymap profiles** (`shell::nvim::ide::keymap`): `nav.goto` for type
  definition and signature help (`gy`, `gK`), `nav.calls` for incoming/outgoing calls and
  references (`<leader>ci`, `<leader>co`, `<leader>cR`), `nav.hover` for documentation in a
  floating window (`K`, `<C-d>`/`<C-u>`, `q`/`<Esc>`) and optional `nav.mouse` (hover after
  `nav.hover_delay`, Ctrl/Alt+Click to the definition). `keymap.vscode` and
  `keymap.intellij` cover file/symbol search, definition, references, rename, code actions,
  formatting, line moves, buffers, tree, terminal and git, with a terminal-safe fallback for
  every key a terminal cannot send. Switch with `ide::keymap list|use|cheat|conflicts|pick`,
  `:ShellKeys` or `:ShellKeymap`; everything is off by default, and the navigation features
  need `lsp.core`.
- **Git history in Neovim**: `gitview.history` (repository, current file and selected lines),
  `gitview.blame` (line popup, whole-file toggle, open the commit), `gitview.graph` and
  `gitview.diff` (against HEAD or a revision, commit details) reuse `shell::git::history::fzf`,
  `shell::git::log::blame`, `shell::git::log::graph` and `shell::git::diff::fzf`, and load at
  most `git.max_commits` commits (default 300) in a terminal job.
- **IDE performance and limits**: `perf.bigfile` turns syntax, treesitter, LSP, hover and git
  signs off above the size thresholds; `perf.memory` caps terminals and hidden buffers,
  releases idle buffers and servers, and bounds undo and sessions; `shell::nvim::ide::perf`
  compares startup, first usable editor and the slowest plugins against budgets;
  `shell::nvim::ide::status` and `ide::clean` report and release buffers, servers and
  terminals; `shell::nvim::ide::limits list|get|set|reset` edits every limit, with
  `SHELL_NVIM_LIMIT_<KEY>` for a one-run override and a warning on invalid values.
- **Short aliases and diagnostics**: `shell::nvim::ide::alias list|enable|disable` writes a
  generated `~/.shell-config/nvim/ide/aliases.sh` (`snepo`, `snepf`, `sneia`, ...) only for
  names that are free across commands, functions and aliases, with `-n` and `--rename`, and
  `src/alias/nvim.sh` loads it when it carries the generated header. `ide::doctor` prints a
  read-only report (system, terminal, PATH, features, tools, startup, health) without
  secrets, `ide::bisect` starts Neovim from a throw-away config copy with selected features
  or groups off (`--safe`), and `ide::termkeys` lists Terminal-mode keymaps and autocmds.
- **Branch picker copy**: `shell::git::branch::all::fzf` adds Ctrl-Y and right-click to copy
  the branch under the cursor through `pbcopy`, `wl-copy` or `xclip`, with the copied name
  shown in the picker header.
- New test coverage: `test/test_nvim_alias.sh`, `test/test_nvim_backup_ide.sh`,
  `test/test_nvim_doctor.sh`, `test/test_nvim_gitview.sh`, `test/test_nvim_nav.sh`,
  `test/test_nvim_optimizer_menu.sh`, `test/test_nvim_perf.sh`,
  `test/test_nvim_project_registry.sh` and `test/test_nvim_terminal.sh`.

### Changed

- **IDE presets** now include the new features: `standard` also enables `nav.goto`,
  `nav.hover` and `perf.bigfile`, and `full` adds `nav.calls`, `gitview.history`,
  `gitview.blame`, `gitview.graph`, `gitview.diff` and `perf.memory`.
- **Project registration** stores one canonical path (symlinks, trailing `/`, `.` and `..`
  resolved), so `register` and `unregister` accept any spelling and a root cannot be added
  twice; `unregister` also removes the root's recent entries and, after confirmation, its
  saved sessions, and `unregister --pick` multi-selects roots. Writes take a lock
  (`SHELL_NVIM_LOCK_WAIT`, default 5 s), re-registering is idempotent, and the lock is kept
  out of backups. On case-insensitive volumes two case spellings resolve to the registered
  root.

### Fixed

- **Branch removal and stale refs**: `shell::git::branch::remove` checks both sides before
  deleting, skips the side missing locally or on origin, continues with the remaining
  branches after a failure, and deletes a stale `refs/remotes/origin/<branch>`. Both the
  picker and removal prune stale worktree records, and the picker fetches with `--prune`
  and lists remote heads with `git ls-remote --heads origin`, so branches deleted on origin
  disappear instead of lingering.
- **Terminal panel**: `<Esc><Esc>` returns to Normal mode from every terminal buffer and no
  keymap profile binds Terminal mode; if toggleterm is missing or fails, the terminal keys
  open the built-in `:terminal` and say why. Idle cleanup only releases a terminal whose job
  has ended or whose shell has no child process, and never a toggleterm-owned terminal.
- **Portability**: headless Neovim runs use a built-in watchdog when neither `timeout` nor
  `gtimeout` exists, so a stuck instance no longer hangs `health`, `tools` or `doctor` on
  macOS. Name validation now uses POSIX character classes, so bash 3.2 applies the
  documented case rules for environment variables, keymap profiles and menu entries.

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

[2.0.16]: https://github.com/pnguyen215/shell/compare/v2.0.15...v2.0.16
[2.0.15]: https://github.com/pnguyen215/shell/compare/v2.0.14...v2.0.15
[2.0.15-rc1]: https://github.com/pnguyen215/shell/compare/v2.0.14...v2.0.15-rc1
[2.0.14]: https://github.com/pnguyen215/shell/compare/v2.0.13...v2.0.14
[2.0.13]: https://github.com/pnguyen215/shell/compare/v2.0.12...v2.0.13
[2.0.12]: https://github.com/pnguyen215/shell/compare/v2.0.11...v2.0.12
[2.0.11]: https://github.com/pnguyen215/shell/compare/v2.0.10...v2.0.11
