#!/usr/bin/env bash
# @file constant/paths.sh
# @brief Locations of the user-level configuration, data and backups.
# @description
#   Everything the library WRITES lives under SHELL_CONFIG_DIR. Override
#   SHELL_CONFIG_DIR (before sourcing) to relocate all of it at once.
#
#   Layout:
#     ~/.shell-config/
#     ├── key.conf            key=base64(value) entries
#     ├── protected.conf      keys that interactive removal must refuse
#     ├── group.conf          group=key1,key2,... definitions
#     ├── backup/             automatic backups
#     ├── bookmarks/.bookmarks
#     ├── prompts/            reusable AI prompts, one <slug>.md each (+ .history/<slug>/<UTC-stamp>.md)
#     ├── git/
#     │   ├── git-commit-messages.txt       installed copy of src/data/git/ (see git::commit::message::sync)
#     │   └── git-commit-messages.user.txt  your own commit message templates (never overwritten)
#     ├── git-isolate/        linked worktrees made by shell::git::isolate::* (one folder per repository)
#     └── workspace/          one INI file per workspace

: "${SHELL_CONFIG_DIR:=$HOME/.shell-config}"
SHELL_CONFIG_BACKUP_DIR="$SHELL_CONFIG_DIR/backup"
SHELL_WORKSPACE_DIR="$SHELL_CONFIG_DIR/workspace"
SHELL_BOOKMARK_DIR="$SHELL_CONFIG_DIR/bookmarks"
: "${SHELL_GIT_ISOLATE_DIR:=$SHELL_CONFIG_DIR/git-isolate}"

# Key/value store (values are Base64 encoded, newlines stripped).
SHELL_KEY_FILE="$SHELL_CONFIG_DIR/key.conf"
SHELL_KEY_PROTECTED_FILE="$SHELL_CONFIG_DIR/protected.conf"
SHELL_KEY_GROUP_FILE="$SHELL_CONFIG_DIR/group.conf"
SHELL_KEY_GROUP_BACKUP_FILE="$SHELL_CONFIG_BACKUP_DIR/group.conf.bak"

# Saved logger style (written by shell::logger::style::set).
SHELL_LOGGER_CONF_FILE="$SHELL_CONFIG_DIR/logger.conf"

# Bookmarks: one "name=/absolute/path" per line.
SHELL_BOOKMARK_FILE="$SHELL_BOOKMARK_DIR/.bookmarks"

# SSH material managed by shell::ssh::*.
#   CONFIG / KNOWN_HOSTS   the files ssh itself reads.
#   SOCKET_DIR             where multiplexed connections keep their control sockets (mode 700).
#   CONFIG_BACKUP_FILE     copy of the config taken before shell::ssh::config::* rewrites it.
: "${SHELL_SSH_DIR:=$HOME/.ssh}"
SHELL_SSH_CONFIG_FILE="$SHELL_SSH_DIR/config"
SHELL_SSH_KNOWN_HOSTS_FILE="$SHELL_SSH_DIR/known_hosts"
SHELL_SSH_SOCKET_DIR="$SHELL_SSH_DIR/sockets"
SHELL_SSH_CONFIG_BACKUP_FILE="$SHELL_CONFIG_BACKUP_DIR/ssh_config.bak"

# Git commit message templates (shell::git::commit::message::*).
#   SOURCE     the file shipped in the repository (source of truth).
#   INSTALLED  the copy install.sh / upgrade.sh / ::sync place under SHELL_CONFIG_DIR.
#   FILE       the file that is read; defaults to the installed copy. When that
#              copy does not exist yet, the default path falls back to SOURCE.
#   USER_FILE  optional templates of your own, merged after the built-in ones.
SHELL_GIT_COMMIT_MESSAGES_SOURCE="$SHELL_SRC_DIR/data/git/git-commit-messages.txt"
SHELL_GIT_COMMIT_MESSAGES_INSTALLED="$SHELL_CONFIG_DIR/git/git-commit-messages.txt"
: "${SHELL_GIT_COMMIT_MESSAGES_FILE:=$SHELL_GIT_COMMIT_MESSAGES_INSTALLED}"
: "${SHELL_GIT_COMMIT_MESSAGES_USER_FILE:=$SHELL_CONFIG_DIR/git/git-commit-messages.user.txt}"

# Function discovery (src/lib/function.sh): the awk programs that read the shdoc blocks of the source tree, and the explorer's preview script.
SHELL_FUNCTION_CATALOG_AWK="$SHELL_SRC_DIR/data/function/catalog.awk"
SHELL_FUNCTION_DOC_AWK="$SHELL_SRC_DIR/data/function/doc.awk"
SHELL_FUNCTION_PREVIEW_SH="$SHELL_SRC_DIR/data/function/preview.sh"

# Prompt store (shell::prompt::*): one Markdown file per prompt.
#   DIR            global store, available from any directory (dirs 700, files 600).
#   LOCAL_NAME     name of the optional per-project store, looked up in the current directory.
#   HISTORY_LIMIT  snapshots kept per prompt (taken before every edit, overwrite and removal).
#   MAX_BYTES      largest prompt file accepted by add / import.
: "${SHELL_PROMPT_DIR:=$SHELL_CONFIG_DIR/prompts}"
: "${SHELL_PROMPT_LOCAL_NAME:=.prompts}"
: "${SHELL_PROMPT_HISTORY_LIMIT:=20}"
: "${SHELL_PROMPT_MAX_BYTES:=1048576}"

# Prompt Skills Sync (shell::prompt::skills::*): prompts downloaded from a GitHub repository.
#   REPO        owner/repo that is the source of truth.         BRANCH   branch to read (flag --branch wins).
#   PATH        directory of the repo that holds the prompts.   CACHE_TTL seconds an index is trusted without asking GitHub.
#   BULK_MIN    more missing files than this -> one tarball instead of one request per file.   JOBS  parallel downloads.
#   LOCK_NAME   provenance file kept next to the prompts of each store (never inside the prompt files).
#   SHELL_PROMPT_SKILLS_LOCAL_DIR (not set here) switches to fixture mode: <dir>/<branch>/<PATH>/... replaces the network.
: "${SHELL_PROMPT_SKILLS_REPO:=pnguyen215/skills}"
: "${SHELL_PROMPT_SKILLS_BRANCH:=master}"
: "${SHELL_PROMPT_SKILLS_PATH:=prompts}"
: "${SHELL_PROMPT_SKILLS_CACHE_TTL:=300}"
: "${SHELL_PROMPT_SKILLS_BULK_MIN:=8}"
: "${SHELL_PROMPT_SKILLS_JOBS:=4}"
: "${SHELL_PROMPT_SKILLS_LOCK_NAME:=.skills.lock}"
