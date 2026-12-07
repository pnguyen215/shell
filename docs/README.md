# Documentation

| Folder                        | What it holds                                         | Audience     |
| ----------------------------- | ----------------------------------------------------- | ------------ |
| [`features/`](features)       | One guide per user-facing feature                     | Users        |
| [`development/`](development) | How the library works and the rules for changing it   | Contributors |
| [`api/`](api)                 | Function reference generated from shdoc (`make docs`) | Everyone     |

## features/

- [function-discovery.md](features/function-discovery.md) — `shell::help`, `shell::function::{list,info,explore}`: find, read and run any `shell::` function
- [git-commit-messages.md](features/git-commit-messages.md) — Conventional Commits, `create` and `predict`
- [git-history.md](features/git-history.md) — history explorer for files, functions and line ranges
- [git-pick.md](features/git-pick.md) — `shell::git::commit::pick::fzf`: pick the source branch, then commits or only some of their files, with state kept between screens
- [git-isolate.md](features/git-isolate.md) — take a commit, files or lines of another branch into a new branch in an isolated worktree
- [homebrew.md](features/homebrew.md) — `shell::brew::*`
- [markdown.md](features/markdown.md) — `shell::markdown::*`: Markdown, Telegram MarkdownV2 and plain-text builder
- [nvim.md](features/nvim.md) — `shell::nvim::*`: install and manage Neovim: versions with rollback, profiles (`NVIM_APPNAME`), starter Lua config, feature toggles, themes, language presets (Python, Go, Java, CSS, HTML, JavaScript, React, Bash, C/C++), search and replace presets, AI integration (Claude, OpenCode), an fzf control panel, Mason tools, plugins, health checks, backups with migration to a new laptop, uninstall and a one-command `setup`
- [nvm.md](features/nvm.md) — `shell::nvm::*`
- [screen.md](features/screen.md) — `shell::screen::*`: screenshots (full, region, window, monitor) on macOS, X11 and Wayland, a history index, terminal preview, resize, compress and annotation
- [security.md](features/security.md) — `shell::security::*`: host inventory, threat hunting (processes, network, connections); evidence-based findings in text, JSON, Markdown and CSV
- [skill-audit.md](features/skill-audit.md) — `shell::skill::audit::*`: Cloudflare's security-audit skill for Claude Code and OpenCode
- [zsh.md](features/zsh.md) — `shell::zsh::*`: `shell::zsh::install` (wire the library into `~/.zshrc`), fzf pickers for history, processes, ssh hosts, bookmarks and worktrees, optional ZLE widgets
- [system-stats.md](features/system-stats.md) — `shell::system::stats::*`: disk, memory and swap usage on macOS and Linux
- [ssh.md](features/ssh.md) — `shell::ssh::*` (see also [rsync.md](features/rsync.md))
- [rsync.md](features/rsync.md) — `shell::rsync::*`

## development/

Recommended reading order for contributors:

1. [architecture.md](development/architecture.md) — load sequence, layers, data layout
2. [conventions.md](development/conventions.md) — coding rules checklist (`make lint` enforces them)

New feature guides go in `features/` as `lower-kebab-case.md`; contributor docs go in `development/`. `api/` is generated: do not edit it by hand.
