#!/usr/bin/env bash
# @file constant/nvim.sh
# @brief Settings of the Neovim toolkit (shell::nvim::*): paths, release endpoints, presets, tool lists.
# @description
#   Every value can be overridden from the environment before sourcing the library.
#
#   Paths (user level, no root needed):
#     SHELL_NVIM_PREFIX        install prefix (default ~/.local); binary link in <prefix>/bin
#     SHELL_NVIM_HOME          where versions are unpacked: <home>/versions/<tag>, <home>/current, <home>/previous
#     SHELL_NVIM_BIN_DIR       where the `nvim` link is created
#     SHELL_NVIM_STATE_DIR     toolkit state: active profile, aliases file, startup baselines, plugin snapshots
#     SHELL_NVIM_BACKUP_DIR    timestamped archives of profiles
#     SHELL_NVIM_BIN           use this nvim binary instead of the one on PATH (also used by tests)
#   Profiles are Neovim NVIM_APPNAME directories: profile `work` is the app name `nvim-work`
#   (prefix SHELL_NVIM_APPNAME_PREFIX), so a profile can never take over an unrelated ~/.config/<dir>.
#   The profile `default` is the plain `nvim`. XDG_CONFIG_HOME / DATA / STATE / CACHE are honoured.

# --- Paths -------------------------------------------------------------------
# constant/*.sh load alphabetically and nvim.sh comes before paths.sh, so the config dir keeps
# its own fallback (the same pattern as constant/skill.sh).
: "${SHELL_NVIM_PREFIX:=$HOME/.local}"
: "${SHELL_NVIM_HOME:=$SHELL_NVIM_PREFIX/share/shell-nvim}"
: "${SHELL_NVIM_BIN_DIR:=$SHELL_NVIM_PREFIX/bin}"
: "${SHELL_NVIM_STATE_DIR:=${SHELL_CONFIG_DIR:-$HOME/.shell-config}/nvim}"
: "${SHELL_NVIM_BACKUP_DIR:=${SHELL_CONFIG_DIR:-$HOME/.shell-config}/backup/nvim}"
# Backups kept per profile after `backup::create` (0 = keep all).
: "${SHELL_NVIM_BACKUP_KEEP:=0}"
SHELL_NVIM_ACTIVE_FILE="$SHELL_NVIM_STATE_DIR/active"
SHELL_NVIM_ALIASES_FILE="$SHELL_NVIM_STATE_DIR/profiles.sh"
SHELL_NVIM_SNAPSHOT_DIR="$SHELL_NVIM_STATE_DIR/snapshots"
SHELL_NVIM_STARTUP_DIR="$SHELL_NVIM_STATE_DIR/startup"

# --- Feature registry and flags ----------------------------------------------
# Registry files (INI-like, read and never sourced): the shipped ones, then your drop-ins (a later file wins for a key).
: "${SHELL_NVIM_REGISTRY_DIR:=$SHELL_SRC_DIR/data/nvim/registry}"
: "${SHELL_NVIM_REGISTRY_USER_DIR:=$SHELL_NVIM_STATE_DIR/registry.d}"
# Per-profile state: <profile>/features.conf (key=on|off) and the theme choice.
: "${SHELL_NVIM_PROFILES_DIR:=$SHELL_NVIM_STATE_DIR/profiles}"

# --- IDE mode ----------------------------------------------------------------
# State of the IDE workspace lives under the toolkit state dir (and so in every backup): registered project roots,
# the recent-projects list and one session folder per profile. The chosen preset of a profile is
# <profiles>/<profile>/ide.conf.
: "${SHELL_NVIM_IDE_DIR:=$SHELL_NVIM_STATE_DIR/ide}"
SHELL_NVIM_IDE_PROJECTS_FILE="$SHELL_NVIM_IDE_DIR/projects.conf"
SHELL_NVIM_IDE_RECENT_FILE="$SHELL_NVIM_IDE_DIR/recent"
SHELL_NVIM_IDE_LIMITS_FILE="$SHELL_NVIM_IDE_DIR/limits.conf"
SHELL_NVIM_IDE_ALIASES_FILE="$SHELL_NVIM_IDE_DIR/aliases.sh"
SHELL_NVIM_IDE_SESSION_DIR="$SHELL_NVIM_IDE_DIR/sessions"
# Preset used until a profile chooses one: minimal | standard | full.
: "${SHELL_NVIM_IDE_PRESET:=standard}"
# Components of each IDE preset (registry feature keys). Applying a preset enables its members and switches the other
# ide.* features off; ui.statusline and tools.git are shared with the starter config and are only ever switched on.
SHELL_NVIM_IDE_PRESET_MINIMAL="ide.tree ui.statusline"
SHELL_NVIM_IDE_PRESET_STANDARD="$SHELL_NVIM_IDE_PRESET_MINIMAL ide.terminal ide.buffers ide.sessions nav.goto nav.hover perf.bigfile"
SHELL_NVIM_IDE_PRESET_FULL="$SHELL_NVIM_IDE_PRESET_STANDARD ide.diagnostics ide.root tools.git nav.calls gitview.history gitview.blame gitview.graph gitview.diff perf.memory"
# Extra project roots, separated by colons (read only; `project::register` manages the generated list).
: "${SHELL_NVIM_PROJECT_ROOTS:=}"
# Recent projects kept.
: "${SHELL_NVIM_IDE_RECENT_MAX:=20}"
# Files and folders that mark a project root (project picker and root detection).
: "${SHELL_NVIM_IDE_ROOT_MARKERS:=.git .hg package.json go.mod Cargo.toml pyproject.toml Makefile}"

# --- Profiles ----------------------------------------------------------------
: "${SHELL_NVIM_DEFAULT_PROFILE:=default}"
: "${SHELL_NVIM_APPNAME_PREFIX:=nvim-}"

# --- Release endpoints (mirror or air-gapped use: override these) ------------
: "${SHELL_NVIM_URL_RELEASES:=https://github.com/neovim/neovim/releases}"
: "${SHELL_NVIM_URL_API:=https://api.github.com/repos/neovim/neovim}"
: "${SHELL_NVIM_REPO_URL:=https://github.com/neovim/neovim.git}"
# Channel used when no version is given: stable | nightly.
: "${SHELL_NVIM_CHANNEL:=stable}"
# Oldest Neovim the generated config supports (mason-lspconfig 2.x, vim.lsp.config).
: "${SHELL_NVIM_MIN_VERSION:=0.11.0}"

# --- Config scaffold ---------------------------------------------------------
: "${SHELL_NVIM_TEMPLATE_DIR:=$SHELL_SRC_DIR/data/nvim}"
: "${SHELL_NVIM_PRESET:=standard}"
: "${SHELL_NVIM_PICKER:=telescope}"
# Plugin groups of each preset (one lua/plugins/<group>.lua template each). `picker` is telescope or fzf-lua.
SHELL_NVIM_PRESET_MINIMAL="treesitter picker whichkey statusline"
SHELL_NVIM_PRESET_STANDARD="$SHELL_NVIM_PRESET_MINIMAL lsp completion git format lint"
SHELL_NVIM_PRESET_FULL="$SHELL_NVIM_PRESET_STANDARD dap"
# Every group a user may add with --with / drop with --without.
SHELL_NVIM_GROUPS="treesitter picker whichkey statusline lsp completion git format lint dap"

# --- Tooling (Mason package names), per language ------------------------------
: "${SHELL_NVIM_TOOLS_LANGS:=lua shell}"
: "${SHELL_NVIM_TOOLS_FILE_NAME:=mason-tools.txt}"
SHELL_NVIM_TOOLS_LUA="lua-language-server stylua"
SHELL_NVIM_TOOLS_SHELL="bash-language-server shellcheck shfmt bash-debug-adapter"
SHELL_NVIM_TOOLS_PYTHON="pyright ruff debugpy"
SHELL_NVIM_TOOLS_GO="gopls gofumpt goimports delve golangci-lint"
SHELL_NVIM_TOOLS_JS="typescript-language-server prettier eslint_d js-debug-adapter"
SHELL_NVIM_TOOLS_RUST="rust-analyzer codelldb"
SHELL_NVIM_TOOLS_JAVA="jdtls google-java-format java-debug-adapter"
SHELL_NVIM_TOOLS_C="clangd clang-format codelldb"
SHELL_NVIM_TOOLS_WEB="html-lsp css-lsp json-lsp prettier"
SHELL_NVIM_TOOLS_YAML="yaml-language-server yamllint"
SHELL_NVIM_TOOLS_DOCKER="dockerfile-language-server hadolint docker-compose-language-service"
SHELL_NVIM_TOOLS_MARKDOWN="marksman markdownlint"
SHELL_NVIM_TOOLS_ALL_LANGS="lua shell python go js rust java c web yaml docker markdown"
# Seconds a headless Mason sync may run.
: "${SHELL_NVIM_TOOLS_TIMEOUT:=900}"

# --- Health ------------------------------------------------------------------
: "${SHELL_NVIM_STARTUP_RUNS:=5}"
# A startup slower than the saved baseline by more than this percentage is a regression.
: "${SHELL_NVIM_STARTUP_TOLERANCE:=20}"
# Seconds a headless nvim call (sync, health, startup) may run before it is stopped.
: "${SHELL_NVIM_HEADLESS_TIMEOUT:=600}"

# --- Dependencies checked by shell::nvim::env::check -------------------------
SHELL_NVIM_DEPS_REQUIRED="git curl cc make rg fd node python3 clipboard"
SHELL_NVIM_DEPS_OPTIONAL="lazygit fzf"
