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

## Recommended order of use

1. `shell::nvim::setup` (or the individual steps in [Getting started](#getting-started)): Neovim, a profile, plugins.
2. `shell::nvim::feature::status`: see what is on. Turn off what you do not use (`feature::disable tools.lint`), or open the picker with `shell::nvim::feature::fzf` (alias `snvf`).
3. `shell::nvim::theme::fzf`: pick a colour scheme; it is installed and applied for you.
4. `shell::nvim::backup::create --keep 5`: take a first backup (add it to a cron job or run it before big changes).
5. `shell::nvim::manage` (alias `snvim`): from now on, one menu for everything above and the rest of this guide.
6. `shell::nvim::health::check`: when something looks wrong.

## The control panel

`shell::nvim::manage` opens an fzf menu: first the groups (Install and Upgrade, Profiles, Themes, Feature Toggles, Backup and Restore, Health and Diagnostics, Uninstall and Cleanup), then the entries of the group you pick. Every row has a one-sentence description, the preview pane explains what Enter will run, and the header shows the profile, the active theme, how many features are on and when the last backup was made. Esc steps back, then leaves. The menu only calls the functions documented below.

Without the menu: `shell::nvim::manage --list` prints every entry; `shell::nvim::manage --run 20-profiles/switch work` runs one (extra arguments go to its function); `-n` prints the command instead of running it. If fzf is missing, `manage` offers to install it and otherwise prints the entries and how to run them.

## Feature toggles

A feature is a named switch for one part of the config: `lsp.completion`, `tools.git`, `theme.dracula`, ... State is one file per profile, `~/.shell-config/nvim/profiles/<profile>/features.conf`:

```
# Neovim feature flags. One key per line: <feature>=on|off.
tools.lint=off
theme.dracula=on
```

You can edit it by hand (comments and unknown keys are kept) and run `shell::nvim::feature::sync`, or use the functions. From it the toolkit generates a managed Lua layer in the profile's config: `lua/shell_managed/init.lua` (the flags, and `require("shell_managed").on("tools.git")` for your own specs) and `lua/plugins/zz_managed.lua`, which switches the plugins of disabled features off with lazy.nvim's `enabled = false`, adds the specs of enabled features (themes) and applies the theme. Both start with a `GENERATED` header and are rewritten atomically; a file of that name without the header is yours and is never touched. Your own files are never edited.

```bash
shell::nvim::feature::status                       # FEATURE  GROUP  STATE  DESCRIPTION
shell::nvim::feature::disable tools.lint
shell::nvim::feature::enable lsp.completion        # offers to enable lsp.core if it is off
shell::nvim::feature::disable lsp.core --cascade   # also disables what depends on it
shell::nvim::feature::toggle ui.statusline --sync  # and run the headless plugin sync now
```

Changes take effect at the next Neovim start. `--sync` also installs the plugins of newly enabled features and removes the unused ones. Enabling a feature that needs others (`requires`) lists them and asks; disabling one that enabled features depend on warns and asks (`--cascade` disables those too). Features that exclude each other (themes) switch the other one off. Until a profile has an explicit setting, a feature is on when its starter-config file exists (for example `lua/plugins/dap.lua` for `debug.dap`) and otherwise follows the registry default, so profiles made before this feature keep what they have.

## Themes

```bash
shell::nvim::theme::list
shell::nvim::theme::fzf            # description and plugin in the preview; Enter applies
shell::nvim::theme::apply dracula  # install the plugin (headless sync) and apply
shell::nvim::theme::current
shell::nvim::theme::reset          # back to your config's own colorscheme
```

Presets: `dracula`, `monokai` (the Sublime Text look), `tokyonight`, `catppuccin`, `gruvbox`, `onedark`, `nord`. A theme is the feature `theme.<name>`, so the choice is kept in `features.conf` and travels in backups. The colorscheme is applied once every plugin has loaded (`User LazyDone`), so it wins over the colorscheme of the starter config. `theme.statusline_follow` (off by default) forces lualine to `theme = "auto"` so the statusline follows the theme even if you set one by hand.

## Migrating to a new laptop

On the old machine:

```bash
shell::nvim::backup::export work work-setup.tar.gz     # config, lockfile, feature flags, theme, profile definition; no secrets
```

Copy the file over, then on the new machine:

```bash
# 1. the library, then Neovim itself
shell::nvim::install
# 2. recreate the profile and reinstall the plugins pinned in the lockfile
shell::nvim::backup::import work-setup.tar.gz
shell::nvim::profile::switch work
shell::nvim::health::check
```

`import` checks the archive (safe paths only), warns when it came from another OS or architecture (compiled plugin parts are rebuilt by the plugin restore) and lists config files that still mention the old home directory. If the profile already exists, add `--force`: its current state is archived first. Use `--profile NAME` to import under another name, and `--no-sync` to skip the plugin install. Secrets are not exported; copy them yourself or export with `--include-secrets` over a channel you trust.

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
shell::nvim::backup::create --profile work             # config + managed files
shell::nvim::backup::create --all --what "config managed data" --keep 5
shell::nvim::backup::list --fzf                        # browse: manifest and contents in the preview
shell::nvim::backup::restore --pick                    # choose, confirm, restore (current state archived first)
shell::nvim::backup::restore --profile copy backup.tar.gz     # restore under another name
shell::nvim::backup::export work work-setup.tar.gz     # one portable archive for another machine
shell::nvim::backup::import work-setup.tar.gz          # recreate it and reinstall the plugins from the lockfile
shell::nvim::backup::prune --all --keep 5
```

An archive is a `.tar.gz` with a `manifest` and one inner tar per part: `config` (the Neovim config with its `lazy-lock.json`), `managed` (the files the toolkit keeps under `~/.shell-config`: feature flags, theme choice, profile definition, your registry drop-ins and lockfile snapshots) and, on request, `data` (installed plugins and Mason packages), `state` and `cache`. Plugins are left out by default because the lockfile reinstalls them. Files that look like secrets (`.env`, `*.pem`, `*.key`, names containing `secret`, `token` or `credential`, `auth.json`, `.netrc`, ssh keys) are left out unless you pass `--include-secrets`, which prints a warning.

Archives live in `~/.shell-config/backup/nvim` (directory mode 700, files 600). Restore and import treat the archive as untrusted: absolute paths, `..`, links pointing outside the tree and special files are refused. Each part is unpacked next to its destination and swapped in with a rename; if any part fails, everything is put back. Replacing an existing profile needs `--force` (or a yes in `--pick`) and archives its current state first. An archive made on another OS or architecture asks before restoring, and config files that mention the old home directory are reported.

The set of managed files is not hard-coded: it is the registry's `[backup ...]` entries (see [Extending](#extending-the-toolkit)).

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

| Function | What it does |
| --- | --- |
| `backup::create [--profile P \| --all] [--what config,managed,data,state,cache] [--keep N] [--include-secrets] [--out DIR]` | Timestamped archive per profile; `--keep` prunes the older ones afterwards. |
| `backup::list [--profile P] [--fzf]` | List archives; `--fzf` picks one (preview: manifest and contents) and prints its path. |
| `backup::restore [--pick] [--profile NAME] [--what PARTS] [--force] [--sync] [archive]` | Restore after a safety backup of the current state; rolls back on failure. |
| `backup::export [profile] [file] [--simple] [--no-git] [--include-secrets] [--force]` | Portable archive of config + managed files (`--simple`: config only). |
| `backup::import [--profile NAME] [--force] [--no-sync] <archive>` | Restore config and managed files, then `plugin::restore` from the lockfile when Neovim is installed. |
| `backup::prune --keep N [--profile P \| --all]` | Delete the oldest archives. |

### Features

| Function | What it does | Flags |
| --- | --- | --- |
| `feature::enable <key>...` | Turn features on; offers to enable what they need. | `--profile -n -y --sync` |
| `feature::disable <key>...` | Turn features off; warns about dependents. | `--cascade` plus the above |
| `feature::toggle <key>...` | Flip features. | same |
| `feature::status` | Table of feature, group, state and description. | `--profile --group --format table\|keys` |
| `feature::list` | The registered features with default, requirements and plugins. | `--group --keys` |
| `feature::sync` | Regenerate the managed Lua layer from the flags. | `--profile -n --plugins` |
| `feature::fzf` | Multi-select picker (Tab marks, Enter flips) with a description preview. | `--profile --group -n -y --sync` |

### Themes

| Function | What it does | Flags |
| --- | --- | --- |
| `theme::list` | Themes with a description; the active one is marked. | `--profile --names` |
| `theme::apply <name>` | Turn the theme on (others off), write the managed config, install the plugin. | `--profile -n --no-sync` |
| `theme::current` | Name of the active theme, or `none`. | `--profile` |
| `theme::reset` | Turn the managed theme off. | `--profile -n` |
| `theme::fzf` | Pick with a preview and apply. | `--profile -n --no-sync` |

### Control panel

`manage [--list | --run <id> [args...]] [-n] [--profile P]`: see [The control panel](#the-control-panel).

### Uninstall

| Function                                                            | What it does                                                                                                                                                                  |
| ------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `uninstall::binary [--purge] [--prefix]`                            | Remove the `nvim` link and the `current`/`previous` pointers; `--purge` also deletes the unpacked versions. A `nvim` that is not a symlink into the toolkit is never touched. |
| `uninstall::profile <name>`                                         | Same as `profile::delete`.                                                                                                                                                    |
| `uninstall::clean [--profile P \| --all] [--what cache,state,data]` | Remove disposable files (cache and state by default). The config is never removed here.                                                                                       |

### Orchestrator

`setup [--channel C | --version V] [--profile P] [--preset minimal|standard|full] [--lang L] [--activate] [--skip STEPS]`: see [Getting started](#getting-started).

## Feature flag reference

| Key | Group | Default | Needs | Controls |
| --- | --- | --- | --- | --- |
| `editor.treesitter` | editor | on* | | nvim-treesitter |
| `editor.picker` | editor | on | | telescope (and its fzf extension) or fzf-lua |
| `editor.whichkey` | editor | on* | | which-key |
| `ui.statusline` | ui | on* | | lualine |
| `lsp.core` | lsp | on* | | nvim-lspconfig, mason-lspconfig |
| `lsp.completion` | lsp | on* | `lsp.core` | blink.cmp and friendly-snippets |
| `tools.git` | tools | on* | | gitsigns, lazygit |
| `tools.format` | tools | on* | | conform.nvim |
| `tools.lint` | tools | on* | | nvim-lint |
| `debug.dap` | debug | off* | | nvim-dap, dap-ui, nvim-nio, mason-nvim-dap |
| `theme.dracula` `theme.monokai` `theme.tokyonight` `theme.catppuccin` `theme.gruvbox` `theme.onedark` `theme.nord` | theme | off | | the theme's plugin and colorscheme (one at a time) |
| `theme.statusline_follow` | theme | off | `ui.statusline` | lualine `theme = "auto"` |

\* While a profile has no explicit setting, the feature is on when its starter-config file exists (`lua/plugins/<name>.lua`) and off when it does not.

Disabling a feature disables its plugins in lazy.nvim. Plugins that your own specs or `lua/plugins/mason.lua` also need are not listed under a feature, so they stay available.

## Extending the toolkit

Features, menu entries and backup contents are declared in registry files: INI-like data that is read, never sourced. The shipped ones are in `src/data/nvim/registry/`; yours go in `~/.shell-config/nvim/registry.d/*.conf` (a later file wins for the same id). Invalid sections are skipped and reported by `shell::nvim::feature::list`.

```ini
[feature search.grep]            # group.name; letters, digits . _ -
group     = search
desc      = Project-wide search and replace
default   = off
requires  = editor.picker
plugin    = nvim-pack/nvim-spectre   # repeatable
spec      = specs/spectre.lua        # optional file: return { "owner/repo", ... } (a lazy.nvim spec), injected when on

[menu 80-search/open]            # id sorts the menu; the part before / is the group
group = Search and Replace
label = Open search
desc  = Search and replace across the project
run   = shell::nvim::search::open   # must be a shell::nvim:: function; never run through eval
ask   = Pattern                     # or: pick = shell::nvim::something --names

[backup search/history]          # included in backups
path   = nvim/search-history
secret = no
```

A registered feature shows up in `feature::status`, the feature picker, the generated Lua and (through `[backup ...]`) in backups, with no change to the core.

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
