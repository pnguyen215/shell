# Neovim toolkit

`shell::nvim::*` installs and manages a Neovim environment: the editor itself, isolated profiles, a starter Lua config, Mason tools, plugins, health checks, backups and clean removal. Every piece is a separate function; `shell::nvim::setup` strings them together.

Conventions shared by every function:

- `-h | --help` prints usage. Anything that changes state takes `-n | --dry-run` (print the actions, change nothing), `-y | --yes` (skip the confirmation; without a terminal a confirmation is an error, never a silent yes) and `-q | --quiet`; `-v | --verbose` shows the detail.
- Safe to repeat: a second run only fills in what is missing. Nothing you wrote is overwritten without `--force`, and `--force` archives the old config first.
- Exit codes follow the library: `0` success, `1` failure, `2` invalid input, `3` not found, `7` already exists, `9` declined.
- Nothing is installed system-wide and `sudo` is used only when a package manager is needed. Neovim goes under `~/.local` unless you pass `--prefix`.

## Getting started

```bash
shell::nvim::setup -n                      # see every step first
shell::nvim::setup --profile work --preset standard --lang "lua go python"
shell::nvim::profile::switch work          # make it the active profile in this shell
NVIM_APPNAME=nvim-work nvim
```

`setup` runs, in order: `env` (install missing dependencies) → `install` (Neovim) → `profile` (create it with a starter config, or fill in the missing files of an existing one) → `plugins` → `tools` → `health`. It stops at the first failure and prints a summary; run it again after fixing the cause. Use `--skip env,tools` to leave steps out and `--activate` to switch to the profile at the end.

Put the PATH line in your shell profile once: `export PATH="$HOME/.local/bin:$PATH"` (`install` tells you when it is missing).

## Profiles

A profile is a `NVIM_APPNAME`: its config, data, state and cache directories are separate. Profile `work` is app name `nvim-work`; `default` is plain `nvim`. A name is 1–64 characters of letters, digits, `.`, `_`, `-`.

```bash
shell::nvim::profile::create experimental --preset minimal
shell::nvim::profile::clone https://github.com/user/dotfiles.git lazy --branch main
shell::nvim::profile::list
shell::nvim::profile::switch lazy
shell::nvim::profile::alias                # writes ~/.shell-config/nvim/aliases.sh: `nvim-lazy` runs that profile
```

The active profile is stored in `~/.shell-config/nvim/active`; a `NVIM_APPNAME` already exported in your shell wins over it. Every function that takes `--profile` uses the active one when you leave it out.

## Backups

```bash
shell::nvim::backup::create --profile work             # config + data + state
shell::nvim::backup::create --all --what config
shell::nvim::backup::list --profile work
shell::nvim::backup::restore --force ~/.shell-config/backup/nvim/nvim-work-20261204T101500Z.tar.gz
shell::nvim::backup::restore --profile copy backup.tar.gz     # restore under another name
shell::nvim::backup::export work work-config.tar.gz --no-git  # portable, config only
shell::nvim::backup::import --profile laptop work-config.tar.gz
```

Archives are `.tar.gz` files in `~/.shell-config/backup/nvim` (directory mode 700, files 600). Restore and import treat the archive as untrusted: absolute paths, `..`, links pointing outside the tree and special files are refused. The new tree is unpacked next to its destination and swapped in with a rename; if any part fails, the previous profile is put back. After an import, run `shell::nvim::plugin::restore` to install the plugins pinned in the lockfile.

## Function reference

### Environment

| Function                              | What it does                                                                                                                                                                                  |
| ------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `env::check [--missing] [--optional]` | Report required tools (`git`, `curl`, a C compiler, `make`, `rg`, `fd`, `node`, `python3`, a clipboard tool) and optional ones (`lazygit`, `fzf`); exit 3 when something required is missing. |
| `env::install [--optional]`           | Install the missing ones with the detected package manager.                                                                                                                                   |
| `env::font`                           | Warn when no Nerd Font is installed (icons need one).                                                                                                                                         |

### Install and versions

| Function                                                                                                                         | What it does                                                                                                                                                                                                                                                                                                           |
| -------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `install [stable\|nightly\|vX.Y.Z] [--channel] [--version] [--method auto\|tarball\|package] [--prefix] [--no-verify] [--force]` | Download the release tarball, verify its SHA-256, unpack it next to the others and switch `current` with one rename. The new binary must run (`--version`) or the old link is restored. Already-active targets are a no-op. A package manager is the fallback for `stable` only; a checksum mismatch never falls back. |
| `upgrade [version]`                                                                                                              | `install` that only acts when something newer exists (nightly is compared by checksum).                                                                                                                                                                                                                                |
| `rollback`                                                                                                                       | Return to the version active before the last install, upgrade or rollback.                                                                                                                                                                                                                                             |
| `versions [--remote]`                                                                                                            | List unpacked versions, marking the active and previous ones; `--remote` lists release tags.                                                                                                                                                                                                                           |

Layout: `<prefix>/share/shell-nvim/versions/<tag>`, a `current` symlink, a `previous` file and `<prefix>/bin/nvim` linking to `current/bin/nvim`. Downgrading is `install v0.10.4`. The minimum supported version for the starter config is 0.11.0.

### Profiles

| Function                                                      | What it does                                                                                                                                                           |
| ------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `profile::create <name> [--preset] [--force]`                 | Create the profile directory, optionally with a starter config. An existing profile is refused; `--force` archives it first.                                           |
| `profile::list [--names]` / `profile::current [--appname]`    | Show profiles / the active one.                                                                                                                                        |
| `profile::switch <name>`                                      | Make a profile active and export `NVIM_APPNAME` in this shell.                                                                                                         |
| `profile::clone <url> [name] [--branch B] [--full] [--force]` | Clone a config repository (a branch or tag with `--branch`; shallow unless `--full`). Only `https`, `ssh`, `git@host:path`, `file://` and absolute paths are accepted. |
| `profile::rename <old> <new> [--force]`                       | Move config, data, state and cache together; undone if a step fails.                                                                                                   |
| `profile::delete <name> [--no-backup]`                        | Remove all four directories after archiving the config.                                                                                                                |
| `profile::alias [--print]`                                    | Generate an aliases file; your shell profile is never edited.                                                                                                          |

### Starter config

`scaffold [--profile P | --dir D] [--preset minimal|standard|full] [--picker telescope|fzf-lua] [--with G] [--without G] [--list] [--status]` writes a modular Lua config built on lazy.nvim with a lockfile (`init.lua`, `lua/core`, `lua/config`, `lua/plugins`, `lua/user`). It creates only files that are missing and records a checksum manifest, so `--status` can tell which generated files you have edited. Put your own overrides in `lua/user/init.lua`.

### Tools (Mason)

| Function                                                      | What it does                                                                                                                                     |
| ------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------ |
| `tools::list [--lang L] [--no-file] [--langs]`                | Show the packages that would be installed: the language presets plus the profile's `mason-tools.txt`.                                            |
| `tools::add <package>...`                                     | Append packages to `mason-tools.txt` (names are validated).                                                                                      |
| `tools::sync [--lang L] [--only P] [--no-file] [--timeout S]` | Install them in a headless Neovim. Presets: `lua shell python go js rust java c web yaml docker markdown` (see `tools::list --langs`), or `all`. |

### Plugins (lazy.nvim)

| Function                                                                                     | What it does                                                                                           |
| -------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------ |
| `plugin::sync` / `plugin::update`                                                            | Install and clean / update to the latest; the lockfile is snapshotted first (`--no-snapshot` to skip). |
| `plugin::restore`                                                                            | Install exactly what the lockfile pins.                                                                |
| `plugin::clean` / `plugin::list`                                                             | Remove unused plugins / list installed ones with their commits.                                        |
| `plugin::snapshot [--label L]`, `snapshot::list`, `snapshot::restore [id\|latest] [--apply]` | Save, list and put back lockfile snapshots.                                                            |

### Health

| Function                                                                          | What it does                                                                                                                  |
| --------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------- |
| `health::check [--strict] [--out FILE]`                                           | Run `:checkhealth` headlessly and summarise errors and warnings (exit 1 on errors; warnings too with `--strict`).             |
| `health::startup [--runs N] [--threshold MS] [--tolerance PCT] [--save-baseline]` | Median startup time over N runs; fails above the threshold or when slower than the saved baseline by more than the tolerance. |
| `info [--short]`                                                                  | Versions, paths, profiles, plugin and package counts.                                                                         |

### Backup

`backup::create`, `backup::list`, `backup::restore`, `backup::export`, `backup::import`: see [Backups](#backups). `--what` picks parts (`config`, `data`, `state`, `cache`); `restore` and `import` accept `--profile`, `--force`, `--what`.

### Uninstall

| Function                                                            | What it does                                                                                                                                                                  |
| ------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `uninstall::binary [--purge] [--prefix]`                            | Remove the `nvim` link and the `current`/`previous` pointers; `--purge` also deletes the unpacked versions. A `nvim` that is not a symlink into the toolkit is never touched. |
| `uninstall::profile <name>`                                         | Same as `profile::delete`.                                                                                                                                                    |
| `uninstall::clean [--profile P \| --all] [--what cache,state,data]` | Remove disposable files (cache and state by default). The config is never removed here.                                                                                       |

### Orchestrator

`setup [--channel C | --version V] [--profile P] [--preset minimal|standard|full] [--lang L] [--activate] [--skip STEPS]`: see [Getting started](#getting-started).

## Settings

Set before sourcing the library, or in your environment. All have defaults.

| Variable                                                   | Default                       | Meaning                                                       |
| ---------------------------------------------------------- | ----------------------------- | ------------------------------------------------------------- |
| `SHELL_NVIM_PREFIX`                                        | `~/.local`                    | Install prefix; `bin/` and `share/shell-nvim/` live under it. |
| `SHELL_NVIM_HOME` / `SHELL_NVIM_BIN_DIR`                   | under the prefix              | Override the two locations separately.                        |
| `SHELL_NVIM_CHANNEL`                                       | `stable`                      | Default channel for `install` and `upgrade`.                  |
| `SHELL_NVIM_MIN_VERSION`                                   | `0.11.0`                      | Oldest version the starter config supports.                   |
| `SHELL_NVIM_STATE_DIR`                                     | `~/.shell-config/nvim`        | Active profile, aliases file, startup baselines, snapshots.   |
| `SHELL_NVIM_BACKUP_DIR`                                    | `~/.shell-config/backup/nvim` | Where archives go.                                            |
| `SHELL_NVIM_DEFAULT_PROFILE` / `SHELL_NVIM_APPNAME_PREFIX` | `default` / `nvim-`           | Profile naming.                                               |
| `SHELL_NVIM_PRESET` / `SHELL_NVIM_PICKER`                  | `standard` / `telescope`      | Scaffold defaults.                                            |
| `SHELL_NVIM_TOOLS_LANGS`                                   | `lua shell`                   | Default Mason language presets.                               |
| `SHELL_NVIM_STARTUP_RUNS` / `SHELL_NVIM_STARTUP_TOLERANCE` | `5` / `20`                    | Startup measurement defaults.                                 |
| `SHELL_NVIM_HEADLESS_TIMEOUT` / `SHELL_NVIM_TOOLS_TIMEOUT` | `600` / `900`                 | Seconds a headless Neovim may run.                            |
| `SHELL_NVIM_ASSUME_YES=1`                                  | unset                         | Treat every confirmation as yes (for scripts).                |
| `SHELL_NVIM_QUIET=1`                                       | unset                         | Same as `-q` everywhere.                                      |

XDG variables (`XDG_CONFIG_HOME`, `XDG_DATA_HOME`, `XDG_STATE_HOME`, `XDG_CACHE_HOME`) are honoured when Neovim's directories are located.

## Notes and limits

- Checksums come from the GitHub release's published `digest` (the old `shasum.txt` asset is gone); a release without one is refused unless you pass `--no-verify`.
- The `current` symlink is switched with `ln -sfn`, which is not perfectly atomic; the post-switch `--version` check and rollback cover the gap.
- The starter config pins nvim-treesitter to its `master` branch, which matches the lockfile it ships with.
- The function reference under `docs/api/` is generated with `make docs` (needs `shdoc`).
