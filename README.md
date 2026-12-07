# shell

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Shell: bash >= 3.2, zsh](https://img.shields.io/badge/Shell-bash%20%3E%3D%203.2%20%7C%20zsh-blue.svg)](https://github.com/pnguyen215/shell)
[![Platform: Linux, macOS](https://img.shields.io/badge/Platform-Linux%20%7C%20macOS-green.svg)](https://github.com/pnguyen215/shell)

## Table of Contents

- [Overview](#overview)
- [Installation](#installation)
- [Quick Start](#quick-start)
- [Usage Examples](#usage-examples)
- [API / Configuration Reference](#reference)
- [Architecture Notes](#architecture)
- [Testing & Benchmarks](#testing)
- [Troubleshooting](#troubleshooting)
- [Contributing](#contributing)
- [License](#license)

<a id="overview"></a>

<details>
<summary><strong>Overview</strong></summary>

A lightweight shell library that streamlines your development environment on **Linux** (Ubuntu 22.04/24.04 and other mainstream distributions) and **macOS**. It provides ~330 documented functions for files, bookmarks, a key/value config store, INI files, SSH (connect, keys, agent, tunnels, scp, `~/.ssh/config`), rsync (sync, mirror, move, resume, diff), workspaces, Git/GitHub, Python/Go project helpers, AES encryption, and Telegram notifications — all with dry-run (`-n`) support.

This is not a framework or a replacement for your shell. It is a personal collection of **routines I use every day when interacting with the terminal as a software engineer** — the small, repeated tasks (jump to a project, cut a branch, connect to a server, sync a build, store a key) wrapped into named functions with help text and a dry-run mode, so they are safe to reach for and easy to remember.

Works when sourced from **bash ≥ 3.2** (including the macOS system bash) and **zsh**.

**Status:** actively developed; the function set grows between releases, and the security investigation tooling is still in progress (see Usage Examples).

**Use it when** you work in a Linux or macOS terminal and want the same small routines (files, SSH, rsync, Git, keys, notifications) under memorable, documented, dry-run-capable names. **Do not use it** as a framework or as a replacement for your shell.

</details>

<a id="installation"></a>

<details>
<summary><strong>Installation</strong></summary>

<details>
<summary>Prerequisites</summary>

- `curl` and `tar` (preinstalled on macOS and most Linux distributions)
- `bash ≥ 3.2` or `zsh`
- Optional: `git`, `fzf` (required for many interactive workflows). Others are installed on demand.

</details>

<details>
<summary>Install</summary>

Download and run the installer. This installs to `~/shell` by default and sources it from your shell profile.

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/pnguyen215/shell/master/install.sh)"
```

To install a specific release instead of the latest `master`, pass a git tag (semver, with or without the leading `v`) as the first argument. The tag is checked on the remote first; an unknown or malformed version exits non-zero and changes nothing:

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/pnguyen215/shell/master/install.sh)" bash v2.0.10
```

After installation, restart your terminal or source your profile:

```bash
# For zsh
source ~/.zshrc

# For bash (macOS login shell)
source ~/.bash_profile

# For bash (Linux)
source ~/.bashrc
```

Already installed and want it in zsh too? `shell::zsh::install` (from bash or zsh) adds the hook to `~/.zshrc` safely and idempotently; `shell::zsh::install -n` shows what it would do first ([docs/features/zsh.md](docs/features/zsh.md)).

</details>

<details>
<summary>Customization</summary>

| Environment Variable | Default                         | Description                               |
| -------------------- | ------------------------------- | ----------------------------------------- |
| `SHELL_INSTALL_DIR`  | `~/shell`                       | Override the install directory            |
| `SHELL_REPO_SLUG`    | `pnguyen215/shell`              | Override the GitHub repository            |
| `SHELL_REPO_BRANCH`  | `master`                        | Branch installed when no version is given |
| `SHELL_REPO_URL`     | `https://github.com/<slug>.git` | Git remote used to verify tags            |
| `SHELL_NO_PROFILE=1` | `0`                             | Skip modifying your shell profile         |

</details>

<details>
<summary>Upgrade</summary>

**Via curl script** (works even if shell is not currently sourced)

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/pnguyen215/shell/master/upgrade.sh)"
```

**From a sourced shell**

```bash
shell::upgrade            # latest master
shell::upgrade v2.0.10    # a specific tag (an older one downgrades)
shell::version --current  # what is installed: a tag, or master@<short-sha>
```

**To a specific version via curl:** `... upgrade.sh)" bash v2.0.10`

The upgrader checks the tag exists on the remote, stages the new version, verifies it, and only then swaps it in (keeping the previous version as `~/shell.bak`, and restoring it if anything fails). If the installed version already is the target it reports "already up to date" and exits 0. The installed version is recorded in `~/shell/.version`.

</details>

<details>
<summary>Uninstall</summary>

**Via curl script**

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/pnguyen215/shell/master/uninstall.sh)"
```

**From a sourced shell**

```bash
shell::uninstall
```

**Remove all data too**

By default, user data in `~/.shell-config/` (keys, bookmarks, workspaces) is preserved. To delete it:

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/pnguyen215/shell/master/uninstall.sh)" -- --purge
# or
shell::uninstall --purge
```

The uninstaller removes the installation directory, deletes `~/shell.bak` if present, and strips the `source` hook from `~/.zshrc`, `~/.bashrc`, and `~/.bash_profile` (backing up each profile as `*.shell-bak`).

</details>

<details>
<summary>Check dependencies</summary>

```bash
shell::dependency::doctor
```

To report only (without auto-installing):

```bash
SHELL_AUTO_INSTALL_DEPS=0 shell::dependency::doctor
```

</details>

</details>

<a id="quick-start"></a>

<details>
<summary><strong>Quick Start</strong></summary>

```bash
shell::bookmark::add webapp              # remember the current directory
shell::goto::run webapp                  # jump back to it later
shell::conf::key::add API_KEY "s3cr3t"   # store a key (Base64, written with mode 600)
shell::conf::key::get API_KEY
shell::help                              # explore every shell:: function: namespaces, search, documentation, run / copy (docs/features/function-discovery.md; alias sfn)
shell::function::list git                # the same catalog as plain text; shell::function::info fs::browse shows one function's usage
shell::git::manage::fzf                  # live Git hub: branch, commit, tag, stash, diff, config, patch (loops back to the list)
shell::git::isolate                      # persistent session: pick files / commits / lines of other branches into ONE isolated branch + worktree (docs/features/git-isolate.md)
shell::prompt::manage::fzf               # your AI prompt library: add, preview, edit, copy, history (docs/features/prompt.md)
shell::prompt::skills::browse::fzf       # browse / install / update shared prompts from github.com/pnguyen215/skills (docs/features/prompt.md#prompt-skills-sync)
shell::git::branch::create -n feature_x # -n = dry run: print commands without executing
shell::net::port::kill 3000              # SIGTERM whatever is listening on :3000
shell::fs::browse ~/docs                 # pick a file with fzf, then act on it
shell::zsh::install -n                   # wire the installed library into ~/.zshrc (dry run first); szm opens the zsh menu: history, kill, ssh host, bookmark, worktree (docs/features/zsh.md)
shell::git::history::fzf --function Login src/auth/login.go   # how one function evolved, commit by commit (docs/features/git-history.md)
shell::nvim::setup -n                    # install Neovim + a profile with a starter config, plugins and Mason tools; -n prints every step first (docs/features/nvim.md); then shell::nvim::lang::enable / search::apply / ai::enable, or the snvim menu
```

- Every function supports `-h` / `--help`.
- Most destructive or state-changing functions support `-n` / `--dry-run` (prints the command and copies it to the clipboard if available).
- Short aliases are defined in [`src/alias/alias.sh`](src/alias/alias.sh) (e.g., `sgbb` = backup branch).

</details>

<a id="usage-examples"></a>

<details>
<summary><strong>Usage Examples</strong></summary>

<details>
<summary>Agent skills for Claude Code / OpenCode</summary>

Install the [pnguyen215/skills](https://github.com/pnguyen215/skills) collection (`SKILL.md` files) into Claude Code and/or OpenCode:

```bash
shell::skill::list golang                          # browse upstream skills (filter by category / slug / tag)
shell::skill::install --tool claude --yes          # all skills, personal scope, symlinked
shell::skill::install -t all -s project -k golang,security-secure-coding
shell::skill::installed                            # what shell::skill::install placed
shell::skill::upgrade --yes                        # refresh, and add skills new upstream (--no-new to skip)
shell::skill::sync claude --yes                    # mirror the repo exactly, pruning deleted skills
shell::skill::uninstall --tool all --scope all --yes
```

Add `-n` to print the download command instead of running it, or `--preview` to let the installer show what it would change. Restart your Claude Code / OpenCode session afterwards. Use a fork with `SHELL_SKILL_REPO_SLUG` / `SHELL_SKILL_REPO_BRANCH`. Full reference: [`docs/api/skill-manage.md`](docs/api/skill-manage.md), [`skill-query.md`](docs/api/skill-query.md). Aliases: `ssk-in`, `ssk-up`, `ssk-rm`, `ssk-sync`, `ssk-ls`, `ssk-lsi`.

</details>

<details>
<summary>Cloudflare security-audit skill</summary>

[`cloudflare/security-audit-skill`](https://github.com/cloudflare/security-audit-skill) is **used in place, not copied**: it is cloned once into `~/.shell-config/skill/security-audit-skill` and its `skills/security-audit` folder is symlinked into Claude Code and OpenCode, so upgrading is a single fetch.

```bash
shell::skill::audit::install                       # Claude Code + OpenCode, personal scope
shell::skill::audit::install -t claude -s project  # only this project's .claude/skills
shell::skill::audit::status --check                # where it is installed, and is there a newer commit?
shell::skill::audit::upgrade                       # fetch the latest upstream (copies are refreshed too)
shell::skill::audit::upgrade --ref <40-char-sha>   # pin a reviewed commit; later upgrades keep it
shell::skill::audit::uninstall --scope all --purge
```

Then ask your agent to "security audit this codebase". A skill of the same name that you wrote is never overwritten (`--force` backs it up first). The skill is third-party instructions your agent follows, so pin a reviewed `--ref` if you do not want to track `main`. Details: [`docs/features/skill-audit.md`](docs/features/skill-audit.md). Aliases: `ssk-au-in`, `ssk-au-up`, `ssk-au-rm`, `ssk-au-st`.

</details>

<details>
<summary>Git toolkit (interactive, one function per file)</summary>

Thirty-three functions in eight groups: `branch`, `commit`, `stage`, `log`, `remote`, `stash`, `repo`, `flow`. Each works with explicit arguments and, in a terminal without arguments, picks with fzf. Destructive steps are confirmed, `-n` prints the exact command and runs nothing, and history rewrites and discards leave a `refs/shell-backup/...` recovery ref.

```bash
shell::git::branch::cleanup -n          # what would be deleted (merged branches only, git branch -d)
shell::git::stage::discard              # pick files, confirm, snapshot, discard
shell::git::commit::fixup               # fixup + autosquash with a backup ref
shell::git::log::pick                   # browse history: alt-d diff, alt-p cherry-pick, ? help
shell::git::repo::health --plain; echo $?   # 0 healthy, 1 warnings, 2 problems
```

Full reference, key bindings, exit codes, configuration and recovery: [docs/features/git-toolkit.md](docs/features/git-toolkit.md).

</details>

<details>
<summary>Security &amp; diagnostics (in progress)</summary>

Read-only host triage for machines you are authorised to investigate: `shell::security::capabilities`, `shell::security::host::{info,users}` and `shell::security::hunt::{processes,network,connections}`. Every detection is a **finding** (severity, confidence, evidence source, rationale, investigation and remediation steps) printed as text, JSON, Markdown or CSV; secrets are masked, nothing is changed, and an indicator is never presented as proof. Forensics, RCA, integrity monitoring, SSH audit and hardening are planned. Details and limits: [`docs/features/security.md`](docs/features/security.md).

```bash
shell::security::hunt::processes --min-severity MEDIUM
shell::security::hunt::network --format json
```

</details>

</details>

<a id="reference"></a>

<details>
<summary><strong>API / Configuration Reference</strong></summary>

<details>
<summary>Naming</summary>

Every function is named **`shell::<category>::<name>`**, with an optional `::fzf` suffix for the interactive variant:

```
shell::git::branch::checkout       shell::git::branch::checkout::fzf
shell::conf::key::get              shell::conf::key::get::fzf
shell::fs::copy                    shell::fs::copy::fzf
```

The only exceptions are the four lifecycle functions in [`src/shell.sh`](src/shell.sh) (`shell::version`, `shell::upgrade`, `shell::uninstall`, `shell::source_directory`).

</details>

<details>
<summary>Configuration</summary>

All constants are in [`src/constant/`](src/constant) and can be overridden from the environment **before** sourcing:

```bash
export SHELL_CONFIG_DIR="$HOME/.config/shell"   # default: ~/.shell-config
export SHELL_LOGGER_LEVEL=INFO                  # DEBUG | INFO | WARN | ERROR | FATAL
export SHELL_AUTO_INSTALL_DEPS=0                # only report missing tools, never install
export SHELL_GIT_COMMIT_EMOJI=true              # gitmoji in commit messages (default: false)
export SHELL_LAZY=0                             # load every module at start instead of lazily (default: lazy, ~10 ms start-up)
source "$HOME/shell/src/shell.sh"
```

User data (keys, bookmarks, workspaces, prompts) lives under `SHELL_CONFIG_DIR` with mode 700/600. Settings of a single feature are documented in [`docs/features/`](docs/features), for example [commit messages](docs/features/git-commit-messages.md), [Homebrew](docs/features/homebrew.md), [Markdown builder](docs/features/markdown.md), [prompt store](docs/features/prompt.md), [nvm](docs/features/nvm.md), [Neovim](docs/features/nvim.md), [screenshots](docs/features/screen.md), [system statistics](docs/features/system-stats.md), [SSH](docs/features/ssh.md), [rsync](docs/features/rsync.md) and [zsh](docs/features/zsh.md).

</details>

<details>
<summary>Dependencies</summary>

Required: `git`, `curl`, `fzf`. Optional (installed on demand): `jq`, `openssl`, `lsof`, `column`, `ssh` (with `scp`, `sftp`, `ssh-keygen`, `ssh-add`), `rsync`. Installation uses the native package manager (apt, dnf, yum, pacman, zypper, apk, Homebrew) — see [`src/dependency/`](src/dependency). Run `make doctor` for a report.

</details>

</details>

<a id="architecture"></a>

<details>
<summary><strong>Architecture Notes</strong></summary>

<details>
<summary>Repository layout</summary>

```
.
├── install.sh  upgrade.sh  uninstall.sh   # bootstrap scripts (curl-able)
├── Makefile                               # make test | lint | fmt | docs | doctor
├── docs/
│   ├── development/                       # architecture, conventions
│   ├── features/                          # git-commit-messages, git-history, git-isolate, homebrew, nvim, nvm, prompt, rsync, security, ssh, zsh
│   └── api/                               # generated reference (make docs)
├── scripts/                               # lint.sh, gen_docs.sh
├── test/                                  # run under bash and zsh
├── .github/workflows/                     # CI: lint, test (Linux+macOS), docs
└── src/
    ├── shell.sh        # loader / entry point (loader/lazy.sh: lazy-load cache, see docs/development/architecture.md)
    ├── constant/       # ALL configuration: paths, URLs, colours, defaults, return codes
    ├── core/           # console, logger, os, exec, clipboard, fzf, ask (prompts)
    ├── dependency/     # one installer per external tool (fzf, jq, curl, git, ...), package manager, Homebrew, nvm, Oh My Zsh
    ├── lib/            # fs, net, process, permission, strings, conf, ini, profile, bookmark, goto, ssh, workspace, prompt + prompt_skills (reusable AI prompts and their sync from the skills repo, docs/features/prompt.md), brew (Homebrew packages + fzf), system_stats (disk / memory / swap, docs/features/system-stats.md)
    ├── markdown/       # Markdown / Telegram MarkdownV2 builder (docs/features/markdown.md)
    ├── skill/          # agent skills for Claude Code / OpenCode: install, upgrade, uninstall, sync
    ├── screen/         # screenshots: capture, history, preview, resize/compress, annotate (docs/features/screen.md)
    ├── nvim/           # Neovim toolkit: install, profiles, scaffold, tools, plugins, health, backup, uninstall, setup (docs/features/nvim.md); templates in data/nvim/
    ├── lang/           # git, go, python, java, nodejs, nvm, angular; lang/git/ = the Git toolkit (docs/features/git-toolkit.md)
    ├── devops/         # GitHub Actions scaffolding
    ├── security/       # AES-256-CBC helpers, security investigation
    ├── bot/            # Telegram
    └── alias/          # short aliases
```

</details>

</details>

<a id="testing"></a>

<details>
<summary><strong>Testing &amp; Benchmarks</strong></summary>

```bash
make test                                   # run bash + zsh test suites
make test T=squash                          # only test files whose name contains "squash"
make test-fn F=shell::git::commit::squash   # only test files that mention this function
make test-list F=shell::git::commit::squash # just list which files would run
make lint    # naming, shdoc coverage, portability, shellcheck, shfmt
make docs    # regenerate docs/api (requires shdoc: https://github.com/reconquest/shdoc)
make doctor  # report installed dependencies
SHELLS=bash make test T=squash               # skip zsh for a faster loop
```

Read [docs/development/conventions.md](docs/development/conventions.md) before adding a function. For architecture details, see [docs/development/architecture.md](docs/development/architecture.md).

</details>

<a id="troubleshooting"></a>

<details>
<summary><strong>Troubleshooting</strong></summary>

- **"curl/tar not found"**: Install `curl` and `tar` via your package manager (e.g., `apt install curl tar` or `brew install curl`).
- **Profile not updated**: Set `SHELL_NO_PROFILE=1` and manually add `source "$HOME/shell/src/shell.sh"` to your shell profile.
- **Functions not available after upgrade**: Restart your terminal or run `source "$HOME/shell/src/shell.sh"`.
- **Missing dependencies**: Run `shell::dependency::doctor` to see what's missing. Many can be auto-installed if `SHELL_AUTO_INSTALL_DEPS=1` (default).
- **Permission issues**: Config files are written with restrictive modes (`~/.shell-config` 700, `key.conf` 600). Ensure your home directory permissions are correct.

</details>

<a id="contributing"></a>

<details>
<summary><strong>Contributing</strong></summary>

Read [docs/development/conventions.md](docs/development/conventions.md) before adding a function (naming, help text, dry-run, tests). Architecture details: [docs/development/architecture.md](docs/development/architecture.md). Run `make lint` and `make test` before opening a pull request.

</details>

<a id="license"></a>

<details>
<summary><strong>License</strong></summary>

This project is licensed under the [MIT License](LICENSE).

Copyright © 2026 [pnguyen215](https://github.com/pnguyen215).

</details>
