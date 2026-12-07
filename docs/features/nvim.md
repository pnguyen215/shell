# Neovim toolkit

`shell::nvim::*` installs and manages a Neovim environment: the editor itself, isolated profiles, a starter Lua config, themes, language presets, search and replace presets, AI integration (Claude, OpenCode), an IDE mode (file tree, terminal, buffer tabs, sessions, project opening), Mason tools, plugins, health checks, backups and clean removal. Every piece is a separate function; `shell::nvim::setup` strings them together.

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

## Quick start

The exact order on a fresh machine. Every step is safe to repeat, and every command takes `-n` to show what it would do first.

```bash
# 1. Dependencies: git, curl, a C compiler, make, ripgrep, fd, node, python3 ...
shell::nvim::env::check                       # exit 3 lists what is missing
shell::nvim::env::install                     # installs the missing ones with your package manager

# 2. Neovim itself (checksum verified, under ~/.local)
shell::nvim::install

# 3. A profile (its own config, data, state and cache), made active in this shell
shell::nvim::profile::create work --preset standard
shell::nvim::profile::switch work

# 4. The starter config (create already wrote it; this fills in anything missing and never overwrites your edits)
shell::nvim::scaffold --profile work --preset standard

# 5. A theme
shell::nvim::theme::fzf                       # or: shell::nvim::theme::apply tokyonight

# 6. Languages (picker, or name them; --install-tools also installs servers, formatters and linters)
shell::nvim::lang::fzf
shell::nvim::lang::enable python go javascript react --install-tools

# 7. Search and replace
shell::nvim::search::apply telescope grugfar flash quickfix

# 8. AI (optional; the master switch is off until you enable a provider)
shell::nvim::ai::enable claude
shell::nvim::ai::set claude --model sonnet
export ANTHROPIC_API_KEY=...                  # or: shell::nvim::ai::key claude, or just sign in with `claude`
shell::nvim::ai::test

# 9. IDE mode (tree, terminal, buffer tabs, sessions ...) and your projects
shell::nvim::ide::apply standard              # minimal | standard | full
shell::nvim::project::register ~/code         # a folder of projects, or one project
shell::nvim::project::fzf                     # pick a project and open it in the IDE layout

# 10. Navigation and a keymap profile (go to definition, hover docs, call hierarchy; default | vscode | intellij)
shell::nvim::feature::enable nav.goto nav.hover nav.calls
shell::nvim::ide::keymap use intellij         # `ide::keymap cheat` prints the keys; `ide::keymap conflicts` checks them

# 11. Git history from inside Neovim (history, blame, graph, diff)
shell::nvim::feature::enable gitview.history gitview.blame gitview.graph gitview.diff

# 12. Keep it fast: measure against the budget, then cap what a session may hold
shell::nvim::feature::enable perf.bigfile perf.memory
shell::nvim::ide::perf                        # startup against the budget; `ide::status` and `ide::clean` for a running session
shell::nvim::ide::limits list                 # every cap, editable with `ide::limits set <key> <value>`

# 13. Short aliases (snepo, snepf, sneil ...), only the names that are free
shell::nvim::ide::alias enable

# 14. Health check, and the keys of everything you enabled
shell::nvim::health::check
shell::nvim::keymap::conflicts

# 15. A first backup
shell::nvim::backup::create --keep 5
```

`shell::nvim::setup` runs steps 1–4 in one go; `shell::nvim::manage` (alias `snvim`) is the menu for all of it, so you can do steps 5–15 from there too. Start Neovim with `NVIM_APPNAME=nvim-work nvim` (or `nvim-work` after `shell::nvim::profile::alias`).

## New laptop from a backup

On the old machine, make one portable archive (no secrets in it):

```bash
shell::nvim::backup::export work work-setup.tar.gz
```

On the new machine, in this order:

```bash
# 1. the library (see the README), then the dependencies and Neovim
shell::nvim::env::check && shell::nvim::env::install
shell::nvim::install

# 2. recreate the profile: config, lockfile, feature flags (languages, search, AI master switch, IDE components), IDE preset, registered
#    project roots, recent projects, sessions, theme, AI settings
shell::nvim::backup::import work-setup.tar.gz
shell::nvim::profile::switch work

# 3. secrets are never in a backup: set them again (environment variable, key store, or sign in with the tool)
shell::nvim::ai::key claude                   # or export ANTHROPIC_API_KEY, or run `claude` and sign in

# 4. install the language servers and tools of the enabled languages
shell::nvim::lang::install_tools

# 5. check everything
shell::nvim::health::check
shell::nvim::ai::test
shell::nvim::keymap::conflicts
```

`import` reinstalls the plugins from the lockfile and regenerates the managed Lua layer, so languages, search presets and AI keymaps come back exactly as they were. An existing profile needs `--force` (its current state is archived first). Restoring a `backup::create` archive instead of an export is `shell::nvim::backup::restore --pick`.

## The control panel

`shell::nvim::manage` opens an fzf menu: first the groups (Install and Upgrade, Profiles, Themes, Languages, Search and Replace, IDE Mode, Navigation and Keymaps, Git History, Performance and Memory, Feature Toggles, AI, Backup and Restore, Health and Diagnostics, Uninstall and Cleanup), then the entries of the group you pick. Every row has a one-sentence description, the preview pane explains what Enter will run, and the header shows the profile, the active theme, how many features are on and when the last backup was made. Esc steps back, then leaves. The menu only calls the functions documented below.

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

## Languages

```bash
shell::nvim::lang::list                        # state, missing executables, description
shell::nvim::lang::enable python go --install-tools
shell::nvim::lang::enable --recommended -y     # every language
shell::nvim::lang::status                      # which enabled language lacks an executable (exit 3)
shell::nvim::lang::install_tools               # headless Mason install for the enabled languages
shell::nvim::lang::disable java
shell::nvim::lang::fzf                         # Tab marks several; the preview shows the toolchain
```

Each language is a feature (`lang.python`, `lang.go`, `lang.java`, `lang.css`, `lang.html`, `lang.javascript`, `lang.react`, `lang.bash`, `lang.c`) with its own flag. `lang.recommended` bundles all of them. Turning a language on adds, through the managed layer: its tree-sitter parsers, a formatter (conform), a linter (nvim-lint), a debug adapter where one applies (needs `debug.dap`), filetype options (indent width, tabs for Go, colour column) and a buffer-local run key. The language server and tools are Mason packages (`lang::install_tools`).

| Language   | Server and tools                                 | Needs on the machine | Debug                         |
| ---------- | ------------------------------------------------ | -------------------- | ----------------------------- |
| Python     | pyright, ruff (format, lint), debugpy            | `python3`, `node`    | debugpy                       |
| Go         | gopls, goimports, gofumpt, golangci-lint, delve  | `go`, `cc`           | delve                         |
| Java       | jdtls, google-java-format                        | `java`, `javac`      | not preset (needs nvim-jdtls) |
| CSS        | css-lsp, prettier                                | `node`, `npm`        | none                          |
| HTML       | html-lsp, prettier                               | `node`, `npm`        | none                          |
| JavaScript | typescript-language-server, prettier, eslint_d   | `node`, `npm`        | js-debug                      |
| React      | the JavaScript set, plus tsx parsing and imports | `node`, `npm`        | js-debug                      |
| Bash       | bash-language-server, shfmt, shellcheck          | `node`, `npm`        | none                          |
| C and C++  | clangd, clang-format, codelldb                   | `cc`, `make`         | codelldb                      |

A missing executable never fails silently: `enable` and `status` print `lang.go needs go cc on this machine (install Go ...)` with an install hint, and `status` exits 3. The language is still enabled (it is a choice about your config), so you can install the runtime afterwards. React needs JavaScript (`enable` turns it on after asking; `disable javascript --cascade` removes both). Add a language of your own with a `[feature lang.<name>]` section in a registry drop-in (see [Extending](#extending-the-toolkit)).

## Search and replace

```bash
shell::nvim::search::list
shell::nvim::search::apply telescope grugfar flash quickfix
shell::nvim::search::apply fzflua              # replaces telescope: the pair is exclusive
shell::nvim::search::deps                      # is ripgrep (rg) installed? fd?
shell::nvim::search::remove flash
shell::nvim::search::fzf
shell::nvim::keymap::conflicts                 # keys claimed twice (exit 7)
```

| Preset             | What it adds                                                      | Needs             |
| ------------------ | ----------------------------------------------------------------- | ----------------- |
| `search.telescope` | fuzzy file and text search with Telescope (`<leader>s*`)          | `rg`, `fd`        |
| `search.fzflua`    | the same with fzf-lua (exclusive with telescope)                  | `rg`, `fd`, `fzf` |
| `search.grugfar`   | project-wide search and replace in an editable buffer             | `rg`              |
| `search.spectre`   | project-wide replace with a result list (exclusive with grug-far) | `rg`, `sed`       |
| `search.flash`     | jump anywhere with `s`, select tree-sitter nodes with `S`         |                   |
| `search.quickfix`  | quickfix and location-list toggles, stepping and a better preview |                   |

The starter picker keeps `<leader>f*`; these presets add `<leader>s*`, `<leader>sR`/`sW` (replace), `s`/`S`, `<leader>x*`, `]q` and `[q`. Features declare the keys they map (`key = n <leader>sg ...` in the registry), and `keymap::conflicts` compares them with each other, with your `lua/core/keymaps.lua`, with the language keys (`<leader>l*`) and the AI keys (`<leader>a*`). `search::apply`, `lang::enable` and `ai::enable` run the check afterwards and report; nothing is changed for you: turn one feature off or remap the key in `lua/user/init.lua`.

## AI: Claude and OpenCode

```bash
shell::nvim::ai::enable claude opencode        # also turns the master switch on (asks)
shell::nvim::ai::set claude --model sonnet
shell::nvim::ai::set opencode --provider anthropic --model claude-sonnet-4-5
shell::nvim::ai::status                        # master switch, program, credential source, model
shell::nvim::ai::test                          # --version, credential, keymaps; exit 0 when all pass
shell::nvim::ai::switch off                    # every AI keymap off at once; provider choices are kept
shell::nvim::ai::switch on
```

**Approach.** Each provider is its own command line program run in a terminal split (`claude`, `opencode`), driven by Vim-style keys that paste a prompt into it. There is no AI Neovim plugin. The reasons: both tools change quickly and a split works with any version; nothing extra is installed, synced or trusted; Neovim starts as fast as before; and no third-party Lua ever sees a credential. If you prefer a plugin (for example `coder/claudecode.nvim` for editor diffs), add it in your own `lua/plugins/` file; the keys here do not depend on it.

**Switches.** `ai.enabled` is the master switch (off by default). `ai.claude` and `ai.opencode` require it. While it is off nothing AI is generated: no keymap, no helper call. The provider flags keep their state, so `switch on` restores exactly what was enabled.

**Keys.** Claude uses `<leader>ac`, OpenCode `<leader>ao`, followed by `c` toggle the split, `a` ask, `e` explain, `r` refactor, `d` edit. In visual mode the selection (with its file and line numbers) is sent; in normal mode the current file. `ask` and `edit` prompt for the question or the change first.

**Credentials: never in a file.** No API key is written to generated Lua, `ai.conf`, `features.conf`, the registry or a backup. When Neovim starts a provider it looks for the key in this order and hands it only to that process:

1. the environment variable (`ANTHROPIC_API_KEY` for Claude; for OpenCode the one of its provider: `ANTHROPIC_API_KEY`, `OPENAI_API_KEY`, `OPENROUTER_API_KEY` or `GOOGLE_GENERATIVE_AI_API_KEY`, or the one named with `ai::set --env`);
2. the library's key store `~/.shell-config/nvim/../key.conf` (`SHELL_KEY_FILE`, the file `shell::conf::key::*` uses). `shell::nvim::ai::key claude` stores a key there; it is typed without echo (or piped with `--stdin`) and never printed. The store holds base64, which is encoding, not encryption: it is excluded from backups and kept at mode 600.

A sign-in the tool keeps itself (`~/.claude/.credentials.json`, OpenCode's `auth.json`) also counts; its content is never read. `status` and `test` report only where a credential comes from (`env (NAME)`, `key store (NAME)`, `login file`) or that it is missing. Settings that are not secret (model, provider) live in `~/.shell-config/nvim/profiles/<profile>/ai.conf` and are mirrored to `lua/shell_managed/ai.lua`.

The library's agent-skills installer stays where it was: `shell::nvim::ai::skills` calls `shell::skill::audit::install`.

## IDE mode

IDE mode turns Neovim into a workspace without leaving the modal workflow: a file tree, a terminal panel, buffer tabs, the statusline, a diagnostics panel, git signs, session restore and project root detection. Everything is keyboard driven (Vim-style keys, no mouse needed) and lazy loaded, so startup stays fast. Each part is a feature with its own flag, and a preset switches a set of them at once.

```bash
shell::nvim::ide::list                         # components, state, which preset adds them
shell::nvim::ide::apply standard               # minimal | standard | full
shell::nvim::ide::apply full -n                # print what would change
shell::nvim::ide::preset_fzf                   # pick the preset with fzf
shell::nvim::ide::fzf                          # flip single components with fzf
shell::nvim::ide::conflicts                    # IDE keys that another feature also claims (exit 7)
shell::nvim::feature::toggle ide.terminal      # any component, like every other feature
```

| Component         | Feature           | Plugin                    | Keys                                                                               | Preset   |
| ----------------- | ----------------- | ------------------------- | ---------------------------------------------------------------------------------- | -------- |
| File tree         | `ide.tree`        | nvim-tree                 | `<leader>E` toggle, `<leader>o` reveal current file                                | minimal  |
| Statusline        | `ui.statusline`   | lualine (starter config)  |                                                                                    | minimal  |
| Terminal panel    | `ide.terminal`    | toggleterm                | `<C-\>` or `<leader>tt` toggle (`<C-\><C-\>` in terminal mode), `<leader>tf` float | standard |
| Buffer tabs       | `ide.buffers`     | bufferline                | `<leader>bp` pin, `bo` close others, `bb` pick                                     | standard |
| Session restore   | `ide.sessions`    | persistence.nvim          | `<leader>Ss` this folder, `Sl` last, `Sd` stop                                     | standard |
| Diagnostics panel | `ide.diagnostics` | trouble                   | `<leader>xx` workspace, `<leader>xX` this buffer                                   | full     |
| Root detection    | `ide.root`        | none (a few lines of Lua) | `<leader>pr` go to the project root                                                | full     |
| Git               | `tools.git`       | gitsigns, lazygit         | `]h` `[h` `<leader>gs` `gr` `gp` `gb` `gg`                                         | full     |

The statusline and git are the starter config's own features, reused rather than duplicated. A preset is exact for the `ide.*` components: `apply minimal` after `apply full` switches the terminal, buffers, sessions, diagnostics and root off. `ui.statusline` and `tools.git` are shared with the rest of the config, so a preset only ever switches them on. When a `theme.*` feature is on, `apply` also turns on `theme.statusline_follow` so the statusline follows the theme. The chosen preset is saved per profile in `~/.shell-config/nvim/profiles/<profile>/ide.conf` (a generated file; one without the `GENERATED` header is yours and is left alone, exit 7). Components apply at the next Neovim start; `--sync` installs the plugins now.

In terminal mode `<C-\><C-\>` toggles the panel; Vim's own `<C-\><C-n>` (also used in the AI split) still goes back to Normal mode. The generated `lua/shell_managed/ide.lua` holds the session folder (inside `~/.shell-config`, so sessions are part of a backup) and the root markers (`SHELL_NVIM_IDE_ROOT_MARKERS`).

### Order of use

1. `shell::nvim::ide::list`: see the components and what each preset adds.
2. `shell::nvim::ide::apply standard` (or `minimal`, `full`; `-n` first to preview, `ide::preset_fzf` to pick). It saves the preset and lists keymap conflicts.
3. `shell::nvim::ide::conflicts`: confirm no IDE key is claimed by a language, search, AI or core keymap (remap or turn one off if it is).
4. `shell::nvim::project::register ~/code`: tell the toolkit where your projects live.
5. `shell::nvim::project::fzf` (or `project::open <folder>`): open a project; the tree, terminal and session follow the options below.
6. Adjust at any time without editing Lua: `shell::nvim::feature::toggle ide.terminal`, or `ide::fzf` for a picker. Restart Neovim to apply.
7. `shell::nvim::backup::create`: the preset, roots, recent list and sessions are part of the archive.

The same steps are in the control panel (`shell::nvim::manage`, group IDE Mode).

### Opening projects

```bash
shell::nvim::project::register ~/code                    # a folder of projects, or a project itself
shell::nvim::project::fzf                                # recent first, then the registered roots
shell::nvim::project::open ~/code/app                    # tree open, terminal closed, session restored when ide.sessions is on
shell::nvim::project::open ~/code/app --profile work --preset full --clean --terminal open
shell::nvim::project::open ~/code/app -n                 # print the command, run nothing
shell::nvim::project::recent
shell::nvim::project::list --roots
shell::nvim::project::unregister ~/code
```

`open` runs `nvim` inside the folder, so the working directory, the tree and the session all belong to the project, and it sets `NVIM_APPNAME` for the profile (`work` is `nvim-work`; the default profile is plain `nvim`). The command that `-n` prints is exactly what runs: `cd '<folder>' && env NVIM_APPNAME=nvim-work SHELL_NVIM_IDE_TREE=open SHELL_NVIM_IDE_TERMINAL=closed SHELL_NVIM_IDE_SESSION=restore nvim`.

| Option                             | Meaning                                                                                                   |
| ---------------------------------- | --------------------------------------------------------------------------------------------------------- |
| `--profile P`                      | Which profile's config to start (default: the active one). It must exist.                                 |
| `--preset minimal\|standard\|full` | Apply that IDE preset to the profile first. This changes the profile's flags for good, so try `-n` first. |
| `--restore` / `--last`             | Restore this folder's session, or the most recent session of any folder.                                  |
| `--clean`                          | Start without restoring a session (the default while `ide.sessions` is off).                              |
| `--tree open\|closed`              | Start with the file tree open (default) or closed.                                                        |
| `--terminal open\|closed`          | Start with the terminal panel open or closed (default).                                                   |

Where projects come from: the recent list (`~/.shell-config/nvim/ide/recent`, newest first, `SHELL_NVIM_IDE_RECENT_MAX` entries), and the registered roots (`projects.conf`, plus any in `SHELL_NVIM_PROJECT_ROOTS`, colon separated and read only). A root that has a marker (`.git`, `go.mod`, `package.json` ... see `SHELL_NVIM_IDE_ROOT_MARKERS`) is offered itself; its sub-folders that have one are offered too. Both files are generated and start with a `GENERATED` header; one without it is yours, it is read but never rewritten (exit 7). They live under `~/.shell-config/nvim/ide/` together with the sessions, so a backup carries all of it.

If fzf is missing, `project::fzf` and `ide::preset_fzf` offer to install it and otherwise print the projects, or the presets, and the direct commands.

### Registering and unregistering

```bash
shell::nvim::project::register ~/code ../code/        # one root: both spellings are the same canonical path
shell::nvim::project::unregister ~/code               # any spelling, also a folder that was deleted since
shell::nvim::project::unregister --pick               # fzf multi-select of the registered roots (Tab marks several)
shell::nvim::project::unregister --pick -y            # no confirmation
shell::nvim::project::unregister ~/code -n            # show what would go, change nothing
```

What changed and why:

- Paths are stored once, in their canonical form (symlinks resolved, trailing `/`, `.` and `..` removed), so `register ~/code` and `register ~/code/` can no longer create two roots and `unregister` finds a root whatever way you spell it.
- `unregister` removes the root and every project under it from the recent list. It also removes the saved sessions of those projects, after a confirmation (without a terminal the sessions are kept and the message says to add `--yes`).
- `unregister --pick` lists the registered roots in fzf (`--multi`); Esc cancels with exit 9, and it exits 8 when nothing is registered. It cannot be combined with a folder argument (exit 2).
- Two shells writing at once no longer lose a root: every write takes a lock (`~/.shell-config/nvim/ide/.lock`). A lock left by a crashed shell is taken over once its process is gone or it is older than a minute. `SHELL_NVIM_LOCK_WAIT` is how many seconds to wait for a lock held by a live shell (default 5).
- A registry file or folder that cannot be written is reported by name instead of failing silently.
- Re-registering a root that is already there moves nothing and rewrites nothing (idempotent), and the lock is never part of a backup.

## Navigation, hover and keymap profiles

IntelliJ-style code navigation and hover documentation, and switchable VS Code / IntelliJ keymaps. Everything is a registry feature (off by default), so nothing is hand-edited in Lua: `shell::nvim::feature::enable nav.goto nav.calls nav.hover` and `shell::nvim::ide::keymap use vscode`. All of it needs a language server (`lsp.core`); without one a clear message says so (nothing breaks).

| Feature                             | What it adds                                                                                                                                                                       | Default key                                                               |
| ----------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------- |
| `nav.goto`                          | Type definition, implementation and signature help with a message instead of an error when no server is attached                                                                   | `gy` type, `gK` signature (`gd` `gi` `gr` stay as they were)              |
| `nav.calls`                         | Incoming calls (who calls this), outgoing calls (what it calls) and references, in a list with preview (trouble, telescope, fzf-lua, else quickfix); capped (`nav.max_items`)      | `<leader>ci` `<leader>co` `<leader>cR`                                    |
| `nav.hover`                         | Documentation of the symbol under the cursor (GoDoc, JavaDoc, docstrings, JSDoc, whatever the server returns) in a floating window; man page or `:help` when no server is attached | `K`: press again to enter, `<C-d>` `<C-u>` scroll, `q` or `<Esc>` dismiss |
| `nav.mouse`                         | Optional mouse support: hover after a pause (`nav.hover_delay`), Ctrl+Click or Alt+Click goes to the definition. Needs `nav.hover`                                                 | mouse                                                                     |
| `keymap.vscode` / `keymap.intellij` | The VS Code or IntelliJ profile (they switch each other off); neither on means `default`                                                                                           | see the tables below                                                      |

Requests are asynchronous, a newer hover cancels the older one, mouse hover is debounced, and result lists are capped, so typing and scrolling are never blocked. Inside Neovim: `:ShellKeys` opens the cheat sheet of the profile in effect, `:ShellKeymap <profile>` switches live (the old profile's keys are removed first).

### Clicking: what terminals deliver

Terminals report mouse clicks to Neovim with the Shift, Alt and Ctrl modifiers only. **Cmd+Click is never delivered** (the terminal keeps it for opening links), so there is no Cmd+Click mapping; use `gd`, `<C-]>` or `<C-b>`. **Ctrl+Click** is delivered by most terminals on Linux and Windows (WSL), but on macOS Terminal and iTerm2 a Ctrl+Click is a right click, so use **Alt+Click** there (iTerm2: Profiles, Keys, Left Option key = Esc+; kitty and WezTerm deliver both). The mouse is optional and off until `nav.mouse` is on.

### Keymap profiles

`shell::nvim::ide::keymap list|use|cheat|conflicts|pick`. `default` is today's layout: only the new keys of the features above and of the git views. `vscode` and `intellij` cover go to file, go to symbol, find in files, find and replace, definition, references, rename, code action, format, comment toggle, move and duplicate line, multi-cursor-like editing (`cgn`: select the next occurrence, change it, `.` repeats), tree, terminal, buffer switching, close buffer, open recent project, and git. Window focus keeps `<C-h>` `<C-j>` `<C-k>` `<C-l>`.

Switching writes the flags and regenerates `lua/shell_managed/ide_keymaps_data.lua`, so the previous profile's keys are gone at the next start; `:ShellKeymap` does it live, removing every key it mapped first. Conflicts with the language, search, AI and IDE keymaps are reported by `shell::nvim::ide::keymap conflicts [profile]` and by `shell::nvim::keymap::conflicts`.

**Terminal limits.** Many terminals cannot send some keys: `shift` = Ctrl+Shift combinations, `cmd` = Cmd/Super keys, `tab` = Ctrl+Tab and Ctrl+PageUp/Down, `alt` = Alt/Option keys (macOS Terminal and iTerm2 need Option sent as Meta), `ctrl` = keys that collide with a terminal control code (Ctrl+/ arrives as Ctrl+\_, Ctrl+Q is flow control, Ctrl+. and Ctrl+backtick are not sent). Each limited key has a fallback that always works and is mapped too; a fallback written as "exists already" is a key that the starter config already has.

#### `default` profile

| Action              | Mode | Key          | Fallback (always works) | Terminal limit | What it does                                    |
| ------------------- | ---- | ------------ | ----------------------- | -------------- | ----------------------------------------------- |
| `type_definition`   | n    | `gy`         | -                       | -              | Go to the type definition                       |
| `signature_help`    | n    | `gK`         | -                       | -              | Show the signature of the call under the cursor |
| `references_list`   | n    | `<leader>cR` | -                       | -              | References in a list with preview               |
| `incoming_calls`    | n    | `<leader>ci` | -                       | -              | Incoming calls: who calls this function         |
| `outgoing_calls`    | n    | `<leader>co` | -                       | -              | Outgoing calls: what this function calls        |
| `git_history_repo`  | n    | `<leader>gl` | -                       | -              | Git: history of the repository (fzf)            |
| `git_history_file`  | n    | `<leader>gf` | -                       | -              | Git: history of this file (fzf)                 |
| `git_history_lines` | v    | `<leader>gl` | -                       | -              | Git: history of the selected lines (fzf)        |
| `git_blame_line`    | n    | `<leader>gm` | -                       | -              | Git: who changed this line (popup)              |
| `git_blame_toggle`  | n    | `<leader>gB` | -                       | -              | Git: blame the whole file (toggle)              |
| `git_blame_browse`  | n    | `<leader>go` | -                       | -              | Git: open the commit of this line               |
| `git_graph`         | n    | `<leader>gG` | -                       | -              | Git: commit graph                               |
| `git_diff_head`     | n    | `<leader>gd` | -                       | -              | Git: diff of this file against HEAD             |
| `git_diff_rev`      | n    | `<leader>gD` | -                       | -              | Git: diff of this file against a revision       |
| `git_commit_detail` | n    | `<leader>gc` | -                       | -              | Git: details of a commit (files and diffs)      |

#### `vscode` profile

| Action              | Mode | Key            | Fallback (always works)       | Terminal limit | What it does                                                                       |
| ------------------- | ---- | -------------- | ----------------------------- | -------------- | ---------------------------------------------------------------------------------- |
| `goto_file`         | n    | `<C-p>`        | `<leader>ff` (exists already) | -              | Go to file                                                                         |
| `goto_symbol`       | n    | `<C-S-o>`      | `<leader>so`                  | shift          | Go to symbol in this file                                                          |
| `find_in_files`     | n    | `<C-S-f>`      | `<leader>sf`                  | shift          | Find in files                                                                      |
| `find_replace`      | n    | `<C-S-h>`      | `<leader>sr`                  | shift          | Find and replace                                                                   |
| `goto_definition`   | n    | `<C-]>`        | `gd` (exists already)         | -              | Go to definition                                                                   |
| `type_definition`   | n    | -              | `gy`                          | -              | Go to the type definition                                                          |
| `implementation`    | n    | `<C-F12>`      | `gi` (exists already)         | shift          | Go to implementations                                                              |
| `find_references`   | n    | `<S-F12>`      | `gr` (exists already)         | shift          | Find references                                                                    |
| `signature_help`    | n    | `<C-S-Space>`  | `gK`                          | shift          | Parameter hints                                                                    |
| `rename`            | n    | `<F2>`         | `<leader>rn` (exists already) | -              | Rename symbol                                                                      |
| `code_action`       | n    | `<C-.>`        | `<leader>ca` (exists already) | ctrl           | Code action / quick fix                                                            |
| `format`            | n    | `<S-A-f>`      | `<leader>cf` (exists already) | alt            | Format the document                                                                |
| `hover`             | n    | -              | `K` (exists already)          | -              | Show hover documentation                                                           |
| `comment_toggle`    | nv   | `<C-/>`        | `<leader>/`                   | ctrl           | Toggle line comment (Ctrl+/ arrives as Ctrl+\_ in most terminals; both are mapped) |
| `move_line_up`      | nv   | `<A-k>`        | `<leader>mk`                  | alt            | Move line up                                                                       |
| `move_line_down`    | nv   | `<A-j>`        | `<leader>mj`                  | alt            | Move line down                                                                     |
| `duplicate_line`    | nv   | `<A-S-j>`      | `<leader>dl`                  | alt            | Duplicate line                                                                     |
| `multicursor`       | nv   | `<A-d>`        | `<leader>mc`                  | alt            | Select the next occurrence and edit it (cgn, then . repeats)                       |
| `toggle_tree`       | n    | `<C-b>`        | `<leader>E` (exists already)  | -              | Toggle the file tree                                                               |
| `toggle_terminal`   | n    | `<C-`>`        | `<C-\>` (exists already)      | ctrl           | Toggle the terminal panel                                                          |
| `next_buffer`       | n    | `<C-PageDown>` | `<A-l>`                       | tab            | Next buffer (tab)                                                                  |
| `prev_buffer`       | n    | `<C-PageUp>`   | `<A-h>`                       | tab            | Previous buffer (tab)                                                              |
| `close_buffer`      | n    | `<A-w>`        | `<leader>bd` (exists already) | alt            | Close the buffer                                                                   |
| `recent_project`    | n    | `<C-A-r>`      | `<leader>pp`                  | alt            | Open a recent project (changes the directory)                                      |
| `incoming_calls`    | n    | -              | `<leader>ci`                  | -              | Incoming calls                                                                     |
| `outgoing_calls`    | n    | -              | `<leader>co`                  | -              | Outgoing calls                                                                     |
| `references_list`   | n    | -              | `<leader>cR`                  | -              | References in a list                                                               |
| `focus_left`        | n    | -              | `<C-h>` (exists already)      | -              | Focus the window on the left                                                       |
| `focus_down`        | n    | -              | `<C-j>` (exists already)      | -              | Focus the window below                                                             |
| `focus_up`          | n    | -              | `<C-k>` (exists already)      | -              | Focus the window above                                                             |
| `focus_right`       | n    | -              | `<C-l>` (exists already)      | -              | Focus the window on the right                                                      |
| `git_history_repo`  | n    | `<leader>gl`   | -                             | -              | Git: history of the repository (fzf)                                               |
| `git_history_file`  | n    | `<leader>gf`   | -                             | -              | Git: history of this file (fzf)                                                    |
| `git_history_lines` | v    | `<leader>gl`   | -                             | -              | Git: history of the selected lines (fzf)                                           |
| `git_blame_line`    | n    | `<leader>gm`   | -                             | -              | Git: who changed this line (popup)                                                 |
| `git_blame_toggle`  | n    | `<leader>gB`   | -                             | -              | Git: blame the whole file (toggle)                                                 |
| `git_blame_browse`  | n    | `<leader>go`   | -                             | -              | Git: open the commit of this line                                                  |
| `git_graph`         | n    | `<leader>gG`   | -                             | -              | Git: commit graph                                                                  |
| `git_diff_head`     | n    | `<leader>gd`   | -                             | -              | Git: diff of this file against HEAD                                                |
| `git_diff_rev`      | n    | `<leader>gD`   | -                             | -              | Git: diff of this file against a revision                                          |
| `git_commit_detail` | n    | `<leader>gc`   | -                             | -              | Git: details of a commit (files and diffs)                                         |

#### `intellij` profile

| Action              | Mode | Key          | Fallback (always works)       | Terminal limit | What it does                                                                       |
| ------------------- | ---- | ------------ | ----------------------------- | -------------- | ---------------------------------------------------------------------------------- |
| `goto_file`         | n    | `<C-S-n>`    | `<leader>ff` (exists already) | shift          | Go to file (Search Everywhere)                                                     |
| `goto_symbol`       | n    | `<C-A-o>`    | `<leader>so`                  | alt            | Go to symbol                                                                       |
| `find_in_files`     | n    | `<C-S-f>`    | `<leader>sf`                  | shift          | Find in files                                                                      |
| `find_replace`      | n    | `<C-S-r>`    | `<leader>sr`                  | shift          | Replace in files                                                                   |
| `goto_definition`   | n    | `<C-b>`      | `gd` (exists already)         | -              | Go to definition (Ctrl+B)                                                          |
| `type_definition`   | n    | `<C-S-b>`    | `gy`                          | shift          | Go to type declaration                                                             |
| `implementation`    | n    | `<C-A-b>`    | `gi` (exists already)         | alt            | Go to implementation                                                               |
| `find_references`   | n    | `<A-F7>`     | `gr` (exists already)         | alt            | Find usages                                                                        |
| `signature_help`    | n    | `<C-p>`      | `gK`                          | -              | Parameter info                                                                     |
| `rename`            | n    | `<S-F6>`     | `<leader>rn` (exists already) | shift          | Rename                                                                             |
| `code_action`       | n    | `<A-CR>`     | `<leader>ca` (exists already) | alt            | Show context actions                                                               |
| `format`            | n    | `<C-A-l>`    | `<leader>cf` (exists already) | alt            | Reformat code                                                                      |
| `hover`             | n    | `<C-q>`      | `K` (exists already)          | ctrl           | Quick documentation (Ctrl+Q is flow control in many terminals: K works everywhere) |
| `comment_toggle`    | nv   | `<C-/>`      | `<leader>/`                   | ctrl           | Comment with line comment                                                          |
| `move_line_up`      | nv   | `<A-S-Up>`   | `<leader>mk`                  | shift          | Move line up                                                                       |
| `move_line_down`    | nv   | `<A-S-Down>` | `<leader>mj`                  | shift          | Move line down                                                                     |
| `duplicate_line`    | nv   | `<A-d>`      | `<leader>dl`                  | alt            | Duplicate line                                                                     |
| `multicursor`       | nv   | `<A-n>`      | `<leader>mc`                  | alt            | Select the next occurrence and edit it (cgn, then . repeats)                       |
| `toggle_tree`       | n    | `<A-1>`      | `<leader>E` (exists already)  | alt            | Project tool window                                                                |
| `toggle_terminal`   | n    | `<A-F12>`    | `<C-\>` (exists already)      | alt            | Terminal tool window                                                               |
| `next_buffer`       | n    | `<A-Right>`  | `<A-l>`                       | alt            | Next tab                                                                           |
| `prev_buffer`       | n    | `<A-Left>`   | `<A-h>`                       | alt            | Previous tab                                                                       |
| `close_buffer`      | n    | `<C-F4>`     | `<leader>bd` (exists already) | ctrl           | Close the tab                                                                      |
| `recent_project`    | n    | `<C-A-r>`    | `<leader>pp`                  | alt            | Open a recent project (changes the directory)                                      |
| `incoming_calls`    | n    | `<C-A-h>`    | `<leader>ci`                  | alt            | Call hierarchy: callers                                                            |
| `outgoing_calls`    | n    | -            | `<leader>co`                  | -              | Call hierarchy: callees                                                            |
| `references_list`   | n    | -            | `<leader>cR`                  | -              | Usages in a list                                                                   |
| `focus_left`        | n    | -            | `<C-h>` (exists already)      | -              | Focus the window on the left                                                       |
| `focus_down`        | n    | -            | `<C-j>` (exists already)      | -              | Focus the window below                                                             |
| `focus_up`          | n    | -            | `<C-k>` (exists already)      | -              | Focus the window above                                                             |
| `focus_right`       | n    | -            | `<C-l>` (exists already)      | -              | Focus the window on the right                                                      |
| `git_history_repo`  | n    | `<leader>gl` | -                             | -              | Git: history of the repository (fzf)                                               |
| `git_history_file`  | n    | `<leader>gf` | -                             | -              | Git: history of this file (fzf)                                                    |
| `git_history_lines` | v    | `<leader>gl` | -                             | -              | Git: history of the selected lines (fzf)                                           |
| `git_blame_line`    | n    | `<leader>gm` | -                             | -              | Git: who changed this line (popup)                                                 |
| `git_blame_toggle`  | n    | `<leader>gB` | -                             | -              | Git: blame the whole file (toggle)                                                 |
| `git_blame_browse`  | n    | `<leader>go` | -                             | -              | Git: open the commit of this line                                                  |
| `git_graph`         | n    | `<leader>gG` | -                             | -              | Git: commit graph                                                                  |
| `git_diff_head`     | n    | `<leader>gd` | -                             | -              | Git: diff of this file against HEAD                                                |
| `git_diff_rev`      | n    | `<leader>gD` | -                             | -              | Git: diff of this file against a revision                                          |
| `git_commit_detail` | n    | `<leader>gc` | -                             | -              | Git: details of a commit (files and diffs)                                         |

## Git history in Neovim

Four features, all off by default, give a professional history experience without reimplementing what the library already has. The library's own viewers do the commit browsing; Neovim passes the right context (the current file, the line range, the repository root) and runs them in a floating terminal. Plugins handle the views that belong inside the buffer.

| Feature           | View                                                                                                      | Key (default profile)                                           | Handled by                                                                                                   |
| ----------------- | --------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------- |
| `gitview.history` | History of the repository, of the current file, of the selected lines                                     | `<leader>gl` repo (selection in Visual mode), `<leader>gf` file | `shell::git::history::fzf` (fzf timeline, dashboard, commit inspector)                                       |
| `gitview.blame`   | Who changed this line (popup), blame of the whole file (toggle), open the commit of a line                | `<leader>gm`, `<leader>gB`, `<leader>go`                        | gitsigns (instant, in the buffer); `shell::git::log::blame` when gitsigns is absent                          |
| `gitview.graph`   | Commit graph of all branches                                                                              | `<leader>gG`                                                    | `shell::git::log::graph --all`                                                                               |
| `gitview.diff`    | Diff of this file against HEAD (`<leader>gd`) or a revision (`<leader>gD`), commit details (`<leader>gc`) | see the keymap profiles                                         | diffview.nvim for the diff; `shell::git::diff::fzf` for the commit details (changed files with diff preview) |
| `perf.bigfile`    | perf                                                                                                      | off                                                             |                                                                                                              | large files open with syntax, treesitter, LSP, hover and git signs off                                              |
| `perf.memory`     | perf                                                                                                      | off                                                             |                                                                                                              | caps on terminals and hidden buffers, idle buffers and servers released, bounded undo and sessions, search excludes |

Why this split: gitsigns already tracks every line, so a blame popup costs nothing; diffview.nvim is a maintained two-pane diff; fzf browsing of commits is exactly what the library functions do, so they are reused as they are. The keys follow the keymap profile in effect (`shell::nvim::ide::keymap`). Large repositories: a history or graph view loads at most `git.max_commits` commits (default 300) and runs as a terminal job, so the editor never waits. Without a repository, or in a buffer that is not a file, a message says so.

## IDE limits

`shell::nvim::ide::limits list|get|set|reset` shows and changes every limit of IDE mode: navigation caps (`nav.*`), the size of git views (`git.max_commits`), the large-file thresholds and the memory limits (`perf.*`). They live in `~/.shell-config/nvim/ide/limits.conf` (`key=value` lines, yours to edit), `SHELL_NVIM_LIMIT_<KEY>` overrides one for a single run, an invalid value falls back to the default with a warning, and a change is synced into `lua/shell_managed/ide.lua`.

## Aliases

`shell::nvim::ide::alias enable` writes a short alias for each project and IDE function, so you type `snepo` instead of `shell::nvim::project::open`. It follows the library's convention (the `sn` prefix, a `-n` dry-run twin such as `snepo-n`) but is generated, so it can be switched on and off and never takes a name that is in use. `snvim` (already in `alias/alias.sh`) opens the control panel (`shell::nvim::manage`).

```bash
shell::nvim::ide::alias list           # alias, target, state (free / taken / as <new name>), description
shell::nvim::ide::alias enable         # write ~/.shell-config/nvim/ide/aliases.sh
shell::nvim::ide::alias enable --rename   # a taken name gets a trailing underscore instead of being skipped
shell::nvim::ide::alias disable        # remove the file
```

Before writing, every name is checked with `command -v` (commands, functions and aliases of the current shell) and against the library's `alias/alias.sh`. A name that is taken is skipped and reported; it is never overridden. The file is loaded by `alias/nvim.sh` with the library's other aliases, only when it carries the generated header; a hand-written file in that place is left alone (exit 7). `-n` prints what would change.

| Alias   | Function              | Alias   | Function                  |
| ------- | --------------------- | ------- | ------------------------- |
| `snepo` | `project::open`       | `sneia` | `ide::apply`              |
| `snepf` | `project::fzf`        | `sneil` | `ide::list`               |
| `snepr` | `project::register`   | `sneip` | `ide::preset_fzf`         |
| `snepu` | `project::unregister` | `sneif` | `ide::fzf`                |
| `snepl` | `project::list`       | `sneic` | `ide::conflicts`          |
| `snepc` | `project::recent`     | `sneik` | `ide::keymap`             |
| `sneim` | `ide::limits`         | `sneit` | `ide::perf`               |
| `sneis` | `ide::status`         | `sneix` | `ide::clean`              |
| `sneie` | `ide::alias`          | `snvim` | `manage` (existing alias) |

## Terminal in IDE mode

`<C-\>` (Normal mode) and `<leader>tt` toggle the terminal panel, `<leader>tf` opens it floating, and `<C-\><C-\>` toggles it from inside. Inside a terminal, keys go to the shell, so **leave Terminal mode with `<C-\><C-n>`** (Vim's own key, never remapped by any keymap profile) **or `<Esc><Esc>`** (two Escapes within `timeoutlen`; a lone `<Esc>` still reaches the shell, so vi-mode and readline keep it). Then `<C-w>` + `h/j/k/l`, or the core `<C-h/j/k/l>`, move to another window, and `i` goes back to typing.

- No keymap profile maps anything in Terminal mode: Ctrl+C, Ctrl+D, Ctrl+R, Ctrl+L, Ctrl+Z, arrows and Tab all reach the shell. `shell::nvim::ide::termkeys` shows what is mapped, and marks `[!]` any key the shell needs.
- If the toggle plugin is missing or fails (offline first start, a broken spec), the keys open the built-in `:terminal` and say why, instead of failing.
- `perf.memory` and `ide::clean` never close a terminal that is running something: only a terminal whose job has ended, or whose shell sits at its prompt with no child process, is released. The toggle plugin's own terminals are left alone.
- `<C-\>` is hard to type on some keyboard layouts and input methods (it may be consumed by the input method): use `<leader>tt` and `<Esc><Esc>`.

## macOS notes

- **Shells.** The library works from bash 3.2 (the macOS system bash) and zsh. Homebrew's bash 5 is not needed.
- **No `timeout`.** macOS has none; the headless runs (`health`, `tools`, `doctor`) use `timeout` or `gtimeout` when installed and otherwise a built-in watchdog, so a stuck Neovim is still stopped.
- **Case-insensitive volumes.** The default APFS volume ignores case: `~/Code` and `~/code` are the same folder and register as one root.
- **Keys.** Terminals never deliver `Cmd`. Option sends Meta only when set: Terminal.app: Settings, Profiles, Keyboard, "Use Option as Meta key"; iTerm2: Profiles, Keys, Left Option key = Esc+; Ghostty: `macos-option-as-alt = true`; WezTerm: `send_composed_key_when_left_alt_is_pressed = false`; Kitty: `macos_option_as_alt yes`. Without that, `<A-...>` keys type special characters, so use the fallback key of the keymap profile (`ide::keymap cheat`).
- **Ctrl+Click.** Terminal.app and some others turn Ctrl+Click into a right click (context menu) and never send it; iTerm2, Kitty, WezTerm and Ghostty can send it. Use `gd` or `<C-]>`, or `<M-LeftMouse>` (Option+Click, needs the Option setting above). Hover with the mouse needs `nav.mouse`, which needs a terminal that reports mouse movement.
- **PATH.** A Neovim started from the Dock, Spotlight or a GUI app has a short PATH (no Homebrew), so language servers and `rg`/`fd` are not found. `ide::doctor` prints both PATHs; start Neovim from a shell, or set the PATH in the launcher.

## Diagnostics and safe mode

```bash
shell::nvim::ide::doctor > doctor.txt          # one report to attach to a bug; read only, no secrets
shell::nvim::ide::bisect --safe                # every IDE feature off for this run; saved flags untouched
shell::nvim::ide::bisect --off ide.terminal,perf   # find which feature breaks something, by key or group
shell::nvim::ide::termkeys                     # Terminal-mode keymaps and terminal autocmds
```

`bisect` copies the profile's config to a temporary folder, regenerates the managed files there with the features off (a feature that requires an off one goes off with it), and starts Neovim from the copy with the same data directory, so installed plugins are found. When Neovim exits the copy is deleted; your config and `features.conf` were never touched. If the problem is gone in safe mode, switch features back with `--off` on fewer groups until it returns. The same three are in the control panel (group IDE Mode).

## Performance and memory

IDE mode has measurable targets, lazy loading, large-file protection and memory limits. Every limit is a setting (`shell::nvim::ide::limits`), never a hand edit of Lua.

**Startup.** `shell::nvim::ide::perf` runs `nvim --startuptime` several times and reports the median total startup (budget `perf.startup_budget_ms`, default 150 ms), the time to the first usable editor (the VimEnter step; budget `perf.first_editor_budget_ms`, default 120 ms) and the slowest plugins by self time, flagging those above `perf.plugin_budget_ms` (default 30 ms). It exits 1 when a budget is exceeded. Everything that can be lazy is: the IDE plugins load by command, key or event (`VeryLazy`, `BufReadPre`), the navigation, keymap and git features are a few lines of Lua started from `init`, and the memory limits start after the first frame.

**Large files** (`perf.bigfile`). A file above `perf.bigfile_mb` (default 2 MB), or with a line longer than `perf.bigfile_line_len` (default 3000 characters), opens with syntax, treesitter, the language server, hover and git signs off, swap and undo off, and a message says why and which limit to change. Navigation keys answer "large file" instead of failing.

**Memory** (`perf.memory`):

| Limit                                           | Default                                                                     | What it does                                                                                              |
| ----------------------------------------------- | --------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------- |
| `perf.max_terminals`                            | 3                                                                           | Opening one more closes the oldest hidden terminal                                                        |
| `perf.max_hidden_buffers`                       | 15                                                                          | The oldest hidden, unmodified buffers beyond the cap are closed                                           |
| `perf.idle_buffer_minutes`                      | 30                                                                          | Hidden unmodified buffers idle this long are closed (0: never)                                            |
| `perf.lsp_idle_minutes`                         | 20                                                                          | A language server with no visible buffer is stopped; it restarts when you return to the buffer (0: never) |
| `perf.undo_levels`                              | 1000                                                                        | Undo history per buffer                                                                                   |
| `perf.session_max_files`, `perf.session_max_kb` | 30, 512                                                                     | Saved sessions kept; a bigger session file is removed                                                     |
| `perf.watcher_max_files`                        | 20000                                                                       | Above this many files in a project, language servers get no file watchers                                 |
| `perf.excludes`                                 | node_modules, .git, vendor, dist, build, target, .cache, .next, **pycache** | Left out of wildignore, grep and telescope                                                                |

Modified buffers and buffers marked `vim.b.shell_keep = true` are never closed. `shell::nvim::ide::status` shows the buffers, language servers and terminals of a running Neovim (`--server`, the `$NVIM` of a terminal inside Neovim, or a socket found on the machine; start Neovim with `--listen <address>` to be sure) next to the limits, and `shell::nvim::ide::clean` releases what is idle. Inside Neovim: `:ShellStatus` and `:ShellClean`.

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

An archive is a `.tar.gz` with a `manifest` and one inner tar per part: `config` (the Neovim config with its `lazy-lock.json`), `managed` (the files the toolkit keeps under `~/.shell-config`: feature flags, theme choice, profile definition, the IDE state (preset, registered project roots, recent projects, sessions), your registry drop-ins and lockfile snapshots) and, on request, `data` (installed plugins and Mason packages), `state` and `cache`. Plugins are left out by default because the lockfile reinstalls them. Files that look like secrets (`.env`, `*.pem`, `*.key`, names containing `secret`, `token` or `credential`, `auth.json`, `.netrc`, ssh keys) are left out unless you pass `--include-secrets`, which prints a warning.

Archives live in `~/.shell-config/backup/nvim` (directory mode 700, files 600). Restore and import treat the archive as untrusted: absolute paths, `..`, links pointing outside the tree and special files are refused. Each part is unpacked next to its destination and swapped in with a rename; if any part fails, everything is put back. Replacing an existing profile needs `--force` (or a yes in `--pick`) and archives its current state first. An archive made on another OS or architecture asks before restoring, and config files that mention the old home directory are reported.

The set of managed files is not hard-coded: it is the registry's `[backup ...]` entries (see [Extending](#extending-the-toolkit)).

## Function reference

### Function index

Every public function, with its main flags, an example and the feature key that switches the part of the config it affects (`-` means it has no toggle). All of them accept `-h | --help`; mutating ones also `-n | --dry-run` and `--profile P` where a profile is involved. Names are written without the `shell::nvim::` prefix.

| Function                                                                 | Purpose                                                                                                                                                                                                                                                                                                                                                                             | Main flags                                                         | Example                                  | Toggle key                            |
| ------------------------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------ | ---------------------------------------- | ------------------------------------- |
| `setup`                                                                  | Run env, install, profile, plugins, tools and health in order                                                                                                                                                                                                                                                                                                                       | `--profile --preset --lang --skip --activate`                      | `setup -n`                               | -                                     |
| `manage`                                                                 | fzf control panel for everything below                                                                                                                                                                                                                                                                                                                                              | `--list --run <id> -n`                                             | `manage --list`                          | -                                     |
| `env::check`                                                             | Report required and optional tools                                                                                                                                                                                                                                                                                                                                                  | `--missing --optional`                                             | `env::check`                             | -                                     |
| `env::install`                                                           | Install missing dependencies                                                                                                                                                                                                                                                                                                                                                        | `--optional -n -y`                                                 | `env::install -n`                        | -                                     |
| `env::font`                                                              | Warn when no Nerd Font is installed                                                                                                                                                                                                                                                                                                                                                 |                                                                    | `env::font`                              | -                                     |
| `install`                                                                | Install a Neovim release (checksum verified)                                                                                                                                                                                                                                                                                                                                        | `--channel --version --method --prefix --force`                    | `install stable`                         | -                                     |
| `upgrade`                                                                | Install only when something newer exists                                                                                                                                                                                                                                                                                                                                            | `[version]`                                                        | `upgrade`                                | -                                     |
| `rollback`                                                               | Return to the previous version                                                                                                                                                                                                                                                                                                                                                      |                                                                    | `rollback`                               | -                                     |
| `versions`                                                               | List unpacked versions                                                                                                                                                                                                                                                                                                                                                              | `--remote`                                                         | `versions`                               | -                                     |
| `profile::create`                                                        | Create a profile, optionally with a starter config                                                                                                                                                                                                                                                                                                                                  | `--preset --force`                                                 | `profile::create work --preset standard` | -                                     |
| `profile::list`                                                          | List profiles                                                                                                                                                                                                                                                                                                                                                                       | `--names`                                                          | `profile::list`                          | -                                     |
| `profile::current`                                                       | Show the active profile                                                                                                                                                                                                                                                                                                                                                             | `--appname`                                                        | `profile::current`                       | -                                     |
| `profile::switch`                                                        | Make a profile active                                                                                                                                                                                                                                                                                                                                                               |                                                                    | `profile::switch work`                   | -                                     |
| `profile::clone`                                                         | Clone a config repository as a profile                                                                                                                                                                                                                                                                                                                                              | `--branch --full --force`                                          | `profile::clone <url> lazy`              | -                                     |
| `profile::rename`                                                        | Rename a profile (all four directories)                                                                                                                                                                                                                                                                                                                                             | `--force`                                                          | `profile::rename a b`                    | -                                     |
| `profile::delete`                                                        | Delete a profile after archiving its config                                                                                                                                                                                                                                                                                                                                         | `--no-backup -y`                                                   | `profile::delete old`                    | -                                     |
| `profile::alias`                                                         | Generate an aliases file                                                                                                                                                                                                                                                                                                                                                            | `--print`                                                          | `profile::alias`                         | -                                     |
| `scaffold`                                                               | Write the starter Lua config (missing files only)                                                                                                                                                                                                                                                                                                                                   | `--preset --picker --with --without --status`                      | `scaffold --profile work`                | -                                     |
| `tools::list`                                                            | Show the Mason packages that would be installed                                                                                                                                                                                                                                                                                                                                     | `--lang --langs --no-file`                                         | `tools::list --lang go`                  | `lang.*`                              |
| `tools::add`                                                             | Add packages to `mason-tools.txt`                                                                                                                                                                                                                                                                                                                                                   |                                                                    | `tools::add taplo`                       | -                                     |
| `tools::sync`                                                            | Install them in a headless Neovim                                                                                                                                                                                                                                                                                                                                                   | `--lang --only --timeout`                                          | `tools::sync --lang python`              | `lang.*`                              |
| `plugin::sync`                                                           | Install and clean plugins                                                                                                                                                                                                                                                                                                                                                           | `--no-snapshot`                                                    | `plugin::sync`                           | any                                   |
| `plugin::update`                                                         | Update plugins to the latest                                                                                                                                                                                                                                                                                                                                                        |                                                                    | `plugin::update`                         | -                                     |
| `plugin::restore`                                                        | Install exactly what the lockfile pins                                                                                                                                                                                                                                                                                                                                              |                                                                    | `plugin::restore`                        | -                                     |
| `plugin::clean`                                                          | Remove unused plugins                                                                                                                                                                                                                                                                                                                                                               |                                                                    | `plugin::clean`                          | -                                     |
| `plugin::list`                                                           | List installed plugins with commits                                                                                                                                                                                                                                                                                                                                                 |                                                                    | `plugin::list`                           | -                                     |
| `plugin::snapshot`                                                       | Save the lockfile                                                                                                                                                                                                                                                                                                                                                                   | `--label`                                                          | `plugin::snapshot --label before`        | -                                     |
| `plugin::snapshot::list`                                                 | List lockfile snapshots                                                                                                                                                                                                                                                                                                                                                             |                                                                    | `plugin::snapshot::list`                 | -                                     |
| `plugin::snapshot::restore`                                              | Put back a snapshot                                                                                                                                                                                                                                                                                                                                                                 | `[id\|latest] --apply`                                             | `plugin::snapshot::restore latest`       | -                                     |
| `health::check`                                                          | Summarise `:checkhealth`                                                                                                                                                                                                                                                                                                                                                            | `--strict --out`                                                   | `health::check`                          | -                                     |
| `health::startup`                                                        | Measure startup time against a baseline                                                                                                                                                                                                                                                                                                                                             | `--runs --threshold --save-baseline`                               | `health::startup`                        | -                                     |
| `info`                                                                   | Versions, paths, profiles, counts                                                                                                                                                                                                                                                                                                                                                   | `--short`                                                          | `info`                                   | -                                     |
| `feature::enable`                                                        | Turn features on                                                                                                                                                                                                                                                                                                                                                                    | `-y --sync`                                                        | `feature::enable tools.git`              | any                                   |
| `feature::disable`                                                       | Turn features off                                                                                                                                                                                                                                                                                                                                                                   | `--cascade`                                                        | `feature::disable tools.lint`            | any                                   |
| `feature::toggle`                                                        | Flip features                                                                                                                                                                                                                                                                                                                                                                       | `-y --sync`                                                        | `feature::toggle debug.dap`              | any                                   |
| `feature::status`                                                        | Table of features and states                                                                                                                                                                                                                                                                                                                                                        | `--group --format`                                                 | `feature::status --group lang`           | -                                     |
| `feature::list`                                                          | Registered features with defaults                                                                                                                                                                                                                                                                                                                                                   | `--group --keys`                                                   | `feature::list`                          | -                                     |
| `feature::sync`                                                          | Regenerate the managed Lua layer                                                                                                                                                                                                                                                                                                                                                    | `--plugins`                                                        | `feature::sync`                          | -                                     |
| `feature::fzf`                                                           | Multi-select picker                                                                                                                                                                                                                                                                                                                                                                 | `--group --sync`                                                   | `feature::fzf --group lsp`               | any                                   |
| `theme::list`                                                            | List themes                                                                                                                                                                                                                                                                                                                                                                         | `--names`                                                          | `theme::list`                            | `theme.*`                             |
| `theme::apply`                                                           | Turn a theme on and install it                                                                                                                                                                                                                                                                                                                                                      | `--no-sync`                                                        | `theme::apply nord`                      | `theme.*`                             |
| `theme::current`                                                         | Name of the active theme                                                                                                                                                                                                                                                                                                                                                            |                                                                    | `theme::current`                         | `theme.*`                             |
| `theme::reset`                                                           | Back to your own colorscheme                                                                                                                                                                                                                                                                                                                                                        |                                                                    | `theme::reset`                           | `theme.*`                             |
| `theme::fzf`                                                             | Pick a theme with a preview                                                                                                                                                                                                                                                                                                                                                         | `--no-sync`                                                        | `theme::fzf`                             | `theme.*`                             |
| `lang::list`                                                             | Language presets with state and missing executables                                                                                                                                                                                                                                                                                                                                 | `--enabled`                                                        | `lang::list`                             | `lang.*`                              |
| `lang::enable`                                                           | Enable languages or the recommended bundle                                                                                                                                                                                                                                                                                                                                          | `--recommended --install-tools --sync -y`                          | `lang::enable python go`                 | `lang.<name>`, `lang.recommended`     |
| `lang::disable`                                                          | Disable languages                                                                                                                                                                                                                                                                                                                                                                   | `--all --cascade`                                                  | `lang::disable java`                     | `lang.<name>`                         |
| `lang::status`                                                           | Enabled languages and missing runtimes (exit 3)                                                                                                                                                                                                                                                                                                                                     |                                                                    | `lang::status`                           | `lang.*`                              |
| `lang::install_tools`                                                    | Headless Mason install for the enabled languages                                                                                                                                                                                                                                                                                                                                    | `--timeout [languages]`                                            | `lang::install_tools go`                 | `lang.*`                              |
| `lang::fzf`                                                              | Language picker with toolchain preview                                                                                                                                                                                                                                                                                                                                              | `--sync`                                                           | `lang::fzf`                              | `lang.*`                              |
| `search::list`                                                           | Search and replace presets                                                                                                                                                                                                                                                                                                                                                          | `--enabled`                                                        | `search::list`                           | `search.*`                            |
| `search::apply`                                                          | Enable presets (exclusive pairs replace each other)                                                                                                                                                                                                                                                                                                                                 | `--sync -y`                                                        | `search::apply telescope flash`          | `search.<name>`                       |
| `search::remove`                                                         | Disable presets                                                                                                                                                                                                                                                                                                                                                                     | `all`                                                              | `search::remove flash`                   | `search.<name>`                       |
| `search::deps`                                                           | Check ripgrep and fd (exit 3)                                                                                                                                                                                                                                                                                                                                                       |                                                                    | `search::deps`                           | `search.*`                            |
| `search::fzf`                                                            | Search preset picker                                                                                                                                                                                                                                                                                                                                                                | `--sync`                                                           | `search::fzf`                            | `search.*`                            |
| `keymap::list`                                                           | Keys of the enabled features and their owners                                                                                                                                                                                                                                                                                                                                       | `--feature PREFIX`                                                 | `keymap::list --feature ai`              | any                                   |
| `keymap::conflicts`                                                      | Report keys claimed twice (exit 7)                                                                                                                                                                                                                                                                                                                                                  | `-q`                                                               | `keymap::conflicts`                      | any                                   |
| `ide::list`                                                              | IDE components with state and the preset that adds them                                                                                                                                                                                                                                                                                                                             | `--enabled`                                                        | `ide::list`                              | `ide.*`, `ui.statusline`, `tools.git` |
| `ide::apply`                                                             | Apply a preset: enable its components, switch other `ide.*` off                                                                                                                                                                                                                                                                                                                     | `-n -y --sync`                                                     | `ide::apply standard`                    | `ide.*`                               |
| `ide::preset_fzf`                                                        | Pick a preset with fzf (fallback: prints the commands)                                                                                                                                                                                                                                                                                                                              | `-n -y --sync`                                                     | `ide::preset_fzf`                        | `ide.*`                               |
| `ide::fzf`                                                               | Pick single IDE components with fzf                                                                                                                                                                                                                                                                                                                                                 | `-n -y --sync`                                                     | `ide::fzf`                               | `ide.*`                               |
| `ide::conflicts`                                                         | IDE keys another feature also claims (exit 7)                                                                                                                                                                                                                                                                                                                                       | `--profile`                                                        | `ide::conflicts`                         | `ide.*`                               |
| `ide::keys`                                                              | Keys of the enabled IDE components                                                                                                                                                                                                                                                                                                                                                  | `--profile`                                                        | `ide::keys`                              | `ide.*`                               |
| `ide::keymap [list\|use <p>\|cheat [p]\|conflicts [p]\|pick]`            | Show, switch and check the keymap profiles `default`, `vscode`, `intellij`. `use` flips `keymap.vscode` or `keymap.intellij` (exclusive; `default` turns both off); `cheat` prints keys, fallbacks and terminal limits; `conflicts` compares the profile with every enabled feature (exit 7); `pick` chooses in fzf with the cheat sheet as preview. Exit 3 for an unknown profile. | `--profile -n -y -q`                                               |
| `ide::limits [list\|get\|set\|reset]`                                    | Every limit of IDE mode with value, default and meaning (`list`), one value (`get`), change one (`set <key> <value>`, validated) or reset one or all (`reset [key]`). Stored in `limits.conf`, synced into the managed Lua. Exit 3 for an unknown limit, 2 for an invalid value.                                                                                                    | `--profile -n -y -q`                                               |
| `ide::alias [list\|enable\|disable]`                                     | `list` shows every alias with target, state and description; `enable` writes the generated alias file after checking each name against `command -v` and `alias/alias.sh` (a taken name is skipped and reported, or renamed with `--rename`); `disable` removes it. Exit 7 when the file is not generated.                                                                           | `--rename -n -q`                                                   |
| `ide::perf`                                                              | Median of `--runs` startup runs (default 5): total and first-usable-editor time against `perf.startup_budget_ms` and `perf.first_editor_budget_ms`, plus the `--top` slowest plugins by self time (flagged above `perf.plugin_budget_ms`). `--budget` overrides the total budget for one run. Exit 1 when over budget, 2 for a bad number, 3 for a missing profile or nvim.         | `--profile --runs --top --budget -n -q`                            |
| `ide::status`                                                            | Counts of buffers, hidden buffers, modified buffers, language servers and terminals in a running Neovim (needs the runtime: any `nav.*`, `gitview.*` or `perf.*` feature), then the memory limits.                                                                                                                                                                                  | `--server -n`                                                      |
| `ide::clean`                                                             | Closes hidden unmodified buffers, stops language servers without a visible buffer, closes hidden terminals, in a running Neovim; asks first (`-y`).                                                                                                                                                                                                                                 | `--server -n -y`                                                   |
| `ide::doctor [--profile P] [--no-nvim] [-n]`                             | Read-only report: OS and version, architecture, shell versions, terminal, `$TERM`, Neovim path and version, profile, keymap profile, enabled and disabled features, the PATH of this shell and the one Neovim sees, tools, startup messages, `health::check` summary. Only an allow-list of variables is printed, never keys.                                                       |
| `ide::bisect [--off keys\|groups] [--safe] [--profile P] [-n] [-- args]` | Starts Neovim from a throw-away copy of the config with those features (or groups) off, so the saved flags and your files stay as they are. `--safe` = `ide nav keymap gitview perf`. Exit 2 for an unknown feature.                                                                                                                                                                |
| `ide::termkeys [--profile P] [-n]`                                       | Lists Terminal-mode keymaps (global and those of a fresh terminal) and terminal autocmds; `[!]` marks a key the shell needs that something maps.                                                                                                                                                                                                                                    |
| `project::open`                                                          | Open a project in the IDE workspace (profile, preset, layout)                                                                                                                                                                                                                                                                                                                       | `--profile --preset --restore --last --clean --tree --terminal -n` | `project::open ~/code/app --clean`       | `ide.*`                               |
| `project::fzf`                                                           | Pick a project from recent and registered roots, then open it                                                                                                                                                                                                                                                                                                                       | the `project::open` options                                        | `project::fzf`                           | `ide.*`                               |
| `project::register`                                                      | Add a project root to the picker                                                                                                                                                                                                                                                                                                                                                    | `-n`                                                               | `project::register ~/code`               | -                                     |
| `project::unregister`                                                    | Remove project roots (any spelling; `--pick` for fzf)                                                                                                                                                                                                                                                                                                                               | `-p --pick -y -n`                                                  | `project::unregister ~/code`             | -                                     |
| `project::list`                                                          | Registered roots and the projects found in them                                                                                                                                                                                                                                                                                                                                     | `--roots --plain`                                                  | `project::list --roots`                  | -                                     |
| `project::recent`                                                        | Recently opened projects, newest first                                                                                                                                                                                                                                                                                                                                              | `--plain --clear -y`                                               | `project::recent`                        | -                                     |
| `ide::keymap`                                                            | Keymap profiles: list, use, cheat, conflicts, pick                                                                                                                                                                                                                                                                                                                                  | `--profile -n -y -q`                                               | `ide::keymap use vscode`                 | `ide::keymap`                         |
| `ide::limits`                                                            | Show and change the IDE limits (navigation, git views, memory)                                                                                                                                                                                                                                                                                                                      | `--profile -n -y -q`                                               | `ide::limits set perf.max_terminals 5`   | `ide::limits`                         |
| `ide::alias`                                                             | Short aliases for the project and IDE functions, with collision checks                                                                                                                                                                                                                                                                                                              | `--rename -n -q`                                                   | `ide::alias enable`                      | `ide::alias`                          |
| `ide::perf`                                                              | IDE startup, first usable editor and slowest plugins against the budget                                                                                                                                                                                                                                                                                                             | `--profile --runs --top --budget -n -q`                            | `ide::perf --runs 10`                    | `ide::perf`                           |
| `ide::status`                                                            | Buffers, language servers, terminals of a running Neovim, and the limits                                                                                                                                                                                                                                                                                                            | `--server -n`                                                      | `ide::status`                            | `ide::status`                         |
| `ide::clean`                                                             | Release idle buffers, language servers and hidden terminals                                                                                                                                                                                                                                                                                                                         | `--server -n -y`                                                   | `ide::clean -y`                          | `ide::clean`                          |
| `ide::doctor`                                                            | One report for bug reports: system, shell, terminal, Neovim, features, PATH, tools, startup, health (no secrets)                                                                                                                                                                                                                                                                    | `--profile --no-nvim -n`                                           | `ide::doctor > doctor.txt`               | -                                     |
| `ide::bisect`                                                            | Start Neovim with chosen features (or `--safe`: all IDE features) off for one run; saved flags untouched                                                                                                                                                                                                                                                                            | `--off --safe --profile -n -- args`                                | `ide::bisect --safe`                     | -                                     |
| `ide::termkeys`                                                          | Keymaps active in Terminal mode and autocmds on terminal events; keys the shell needs are marked                                                                                                                                                                                                                                                                                    | `--profile -n`                                                     | `ide::termkeys`                          | -                                     |
| `ai::list`                                                               | AI features with state                                                                                                                                                                                                                                                                                                                                                              |                                                                    | `ai::list`                               | `ai.*`                                |
| `ai::enable`                                                             | Enable Claude and/or OpenCode (turns the master on)                                                                                                                                                                                                                                                                                                                                 | `claude opencode all --sync -y`                                    | `ai::enable claude`                      | `ai.claude`, `ai.opencode`            |
| `ai::disable`                                                            | Disable providers (master untouched)                                                                                                                                                                                                                                                                                                                                                | `all`                                                              | `ai::disable opencode`                   | `ai.claude`, `ai.opencode`            |
| `ai::switch`                                                             | Master switch                                                                                                                                                                                                                                                                                                                                                                       | `on\|off`                                                          | `ai::switch off`                         | `ai.enabled`                          |
| `ai::set`                                                                | Provider, model, key variable name                                                                                                                                                                                                                                                                                                                                                  | `--model --provider --env`                                         | `ai::set claude --model sonnet`          | `ai.*`                                |
| `ai::status`                                                             | Master, programs, credential source, model                                                                                                                                                                                                                                                                                                                                          |                                                                    | `ai::status`                             | `ai.*`                                |
| `ai::test`                                                               | `--version`, credential, keymaps (exit 0, 1 or 3)                                                                                                                                                                                                                                                                                                                                   | `[claude\|opencode]`                                               | `ai::test claude`                        | `ai.*`                                |
| `ai::key`                                                                | Store an API key in the key store (never printed)                                                                                                                                                                                                                                                                                                                                   | `--stdin`                                                          | `ai::key claude`                         | `ai.*`                                |
| `ai::fzf`                                                                | AI feature picker                                                                                                                                                                                                                                                                                                                                                                   | `--sync`                                                           | `ai::fzf`                                | `ai.*`                                |
| `ai::skills`                                                             | Install the security-audit skill (wraps `skill::audit::install`)                                                                                                                                                                                                                                                                                                                    | `--tool`                                                           | `ai::skills --tool claude`               | -                                     |
| `backup::create`                                                         | Timestamped archive                                                                                                                                                                                                                                                                                                                                                                 | `--what --keep --include-secrets --all`                            | `backup::create --keep 5`                | -                                     |
| `backup::list`                                                           | List archives                                                                                                                                                                                                                                                                                                                                                                       | `--fzf`                                                            | `backup::list --fzf`                     | -                                     |
| `backup::restore`                                                        | Restore after a safety backup                                                                                                                                                                                                                                                                                                                                                       | `--pick --force --what --sync`                                     | `backup::restore --pick`                 | -                                     |
| `backup::export`                                                         | Portable archive for another machine                                                                                                                                                                                                                                                                                                                                                | `--simple --no-git --include-secrets`                              | `backup::export work w.tar.gz`           | -                                     |
| `backup::import`                                                         | Recreate a profile from an archive                                                                                                                                                                                                                                                                                                                                                  | `--profile --force --no-sync`                                      | `backup::import w.tar.gz`                | -                                     |
| `backup::prune`                                                          | Delete the oldest archives                                                                                                                                                                                                                                                                                                                                                          | `--keep --all`                                                     | `backup::prune --keep 5`                 | -                                     |
| `uninstall::binary`                                                      | Remove the toolkit's `nvim` link                                                                                                                                                                                                                                                                                                                                                    | `--purge`                                                          | `uninstall::binary -y`                   | -                                     |
| `uninstall::profile`                                                     | Delete a profile                                                                                                                                                                                                                                                                                                                                                                    | `--no-backup`                                                      | `uninstall::profile old`                 | -                                     |
| `uninstall::clean`                                                       | Remove cache and state                                                                                                                                                                                                                                                                                                                                                              | `--what --all`                                                     | `uninstall::clean --all`                 | -                                     |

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

| Function                                                                                                                    | What it does                                                                                         |
| --------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------- |
| `backup::create [--profile P \| --all] [--what config,managed,data,state,cache] [--keep N] [--include-secrets] [--out DIR]` | Timestamped archive per profile; `--keep` prunes the older ones afterwards.                          |
| `backup::list [--profile P] [--fzf]`                                                                                        | List archives; `--fzf` picks one (preview: manifest and contents) and prints its path.               |
| `backup::restore [--pick] [--profile NAME] [--what PARTS] [--force] [--sync] [archive]`                                     | Restore after a safety backup of the current state; rolls back on failure.                           |
| `backup::export [profile] [file] [--simple] [--no-git] [--include-secrets] [--force]`                                       | Portable archive of config + managed files (`--simple`: config only).                                |
| `backup::import [--profile NAME] [--force] [--no-sync] <archive>`                                                           | Restore config and managed files, then `plugin::restore` from the lockfile when Neovim is installed. |
| `backup::prune --keep N [--profile P \| --all]`                                                                             | Delete the oldest archives.                                                                          |

### Features

| Function                    | What it does                                                             | Flags                                    |
| --------------------------- | ------------------------------------------------------------------------ | ---------------------------------------- |
| `feature::enable <key>...`  | Turn features on; offers to enable what they need.                       | `--profile -n -y --sync`                 |
| `feature::disable <key>...` | Turn features off; warns about dependents.                               | `--cascade` plus the above               |
| `feature::toggle <key>...`  | Flip features.                                                           | same                                     |
| `feature::status`           | Table of feature, group, state and description.                          | `--profile --group --format table\|keys` |
| `feature::list`             | The registered features with default, requirements and plugins.          | `--group --keys`                         |
| `feature::sync`             | Regenerate the managed Lua layer from the flags.                         | `--profile -n --plugins`                 |
| `feature::fzf`              | Multi-select picker (Tab marks, Enter flips) with a description preview. | `--profile --group -n -y --sync`         |

### IDE mode

| Function                               | What it does                                                                                                                                                 | Flags                       |
| -------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------ | --------------------------- |
| `ide::list`                            | Components with state, the smallest preset that includes each, and a description; the saved preset is shown on top.                                          | `--profile --enabled`       |
| `ide::apply <minimal\|standard\|full>` | Enable the preset's components, switch the other `ide.*` off, follow the theme, save the preset, then report keymap conflicts. Exit 3 for an unknown preset. | `--profile -n -y -q --sync` |
| `ide::preset_fzf`                      | Pick a preset with fzf and apply it. Without fzf it prints the three `ide::apply` commands (exit 3).                                                         | `--profile -n -y --sync`    |
| `ide::fzf`                             | `feature::fzf --group ide`: Tab marks components, Enter flips them.                                                                                          | `--profile -n -y --sync`    |
| `ide::conflicts`                       | `keymap::conflicts` limited to conflicts that involve an `ide.*` key (core, language, search, AI and drop-in features are all compared). Exit 7.             | `--profile`                 |
| `ide::keys`                            | `keymap::list --feature ide`.                                                                                                                                | `--profile`                 |

### Projects

| Function                                        | What it does                                                                                                                                                                                                                                                          | Flags                                                                    |
| ----------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------ |
| `project::open <folder>`                        | Run `nvim` in the folder with the profile's `NVIM_APPNAME`, record it as recent, and pass the layout to the IDE components. `--preset` applies a preset to the profile first. `-n` prints the command and changes nothing. Exit 3: folder, profile or Neovim missing. | `--profile --preset --restore --last --clean --tree --terminal -n -y -q` |
| `project::fzf`                                  | Pick from the recent list and the registered roots (preview: the folder listing), then `open`. Without fzf it prints the `project::open` commands (exit 3); exit 8 when there is nothing to pick.                                                                     | the `project::open` options                                              |
| `project::register <folder>`                    | Add a root to `~/.shell-config/nvim/ide/projects.conf`. Registering twice changes nothing. Exit 3: not a directory.                                                                                                                                                   | `-n -q`                                                                  |
| `project::unregister [folder...] [--pick] [-y]` | Remove roots and the recent entries and sessions under them (the folder on disk is untouched; a folder that no longer exists can still be removed). `--pick` chooses in fzf.                                                                                          | `-n -q`                                                                  |
| `project::list`                                 | The registered roots, and the projects found in them (and in the recent list).                                                                                                                                                                                        | `--roots --plain`                                                        |
| `project::recent`                               | The recent list, newest first; deleted folders are marked `(missing)`.                                                                                                                                                                                                | `--plain --clear -n -y`                                                  |

### Themes

| Function              | What it does                                                                  | Flags                    |
| --------------------- | ----------------------------------------------------------------------------- | ------------------------ |
| `theme::list`         | Themes with a description; the active one is marked.                          | `--profile --names`      |
| `theme::apply <name>` | Turn the theme on (others off), write the managed config, install the plugin. | `--profile -n --no-sync` |
| `theme::current`      | Name of the active theme, or `none`.                                          | `--profile`              |
| `theme::reset`        | Turn the managed theme off.                                                   | `--profile -n`           |
| `theme::fzf`          | Pick with a preview and apply.                                                | `--profile -n --no-sync` |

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

| Key                                                                                                                | Group   | Default | Needs             | Controls                                                                                                                       |
| ------------------------------------------------------------------------------------------------------------------ | ------- | ------- | ----------------- | ------------------------------------------------------------------------------------------------------------------------------ |
| `editor.treesitter`                                                                                                | editor  | on\*    |                   | nvim-treesitter                                                                                                                |
| `editor.picker`                                                                                                    | editor  | on      |                   | telescope (and its fzf extension) or fzf-lua                                                                                   |
| `editor.whichkey`                                                                                                  | editor  | on\*    |                   | which-key                                                                                                                      |
| `ui.statusline`                                                                                                    | ui      | on\*    |                   | lualine                                                                                                                        |
| `lsp.core`                                                                                                         | lsp     | on\*    |                   | nvim-lspconfig, mason-lspconfig                                                                                                |
| `lsp.completion`                                                                                                   | lsp     | on\*    | `lsp.core`        | blink.cmp and friendly-snippets                                                                                                |
| `tools.git`                                                                                                        | tools   | on\*    |                   | gitsigns, lazygit                                                                                                              |
| `tools.format`                                                                                                     | tools   | on\*    |                   | conform.nvim                                                                                                                   |
| `tools.lint`                                                                                                       | tools   | on\*    |                   | nvim-lint                                                                                                                      |
| `debug.dap`                                                                                                        | debug   | off\*   |                   | nvim-dap, dap-ui, nvim-nio, mason-nvim-dap                                                                                     |
| `theme.dracula` `theme.monokai` `theme.tokyonight` `theme.catppuccin` `theme.gruvbox` `theme.onedark` `theme.nord` | theme   | off     |                   | the theme's plugin and colorscheme (one at a time)                                                                             |
| `theme.statusline_follow`                                                                                          | theme   | off     | `ui.statusline`   | lualine `theme = "auto"`                                                                                                       |
| `ide.tree`                                                                                                         | ide     | off     |                   | nvim-tree and nvim-web-devicons (`<leader>E`, `<leader>o`)                                                                     |
| `ide.terminal`                                                                                                     | ide     | off     |                   | toggleterm (`<C-\>`, `<leader>tt`, `<leader>tf`)                                                                               |
| `ide.buffers`                                                                                                      | ide     | off     |                   | bufferline (`<leader>bp`, `bo`, `bb`)                                                                                          |
| `ide.diagnostics`                                                                                                  | ide     | off     |                   | trouble (`<leader>xx`, `<leader>xX`)                                                                                           |
| `ide.sessions`                                                                                                     | ide     | off     |                   | persistence.nvim (`<leader>Ss`, `Sl`, `Sd`)                                                                                    |
| `ide.root`                                                                                                         | ide     | off     |                   | project root detection, no plugin (`<leader>pr`)                                                                               |
| `nav.goto`                                                                                                         | nav     | off     | `lsp.core`        | type definition `gy`, implementation, signature help `gK`, IDE keys of the keymap profile                                      |
| `nav.calls`                                                                                                        | nav     | off     | `lsp.core`        | incoming calls `<leader>ci`, outgoing calls `<leader>co`, references list `<leader>cR`                                         |
| `nav.hover`                                                                                                        | nav     | off     | `lsp.core`        | hover documentation on `K` in a floating window                                                                                |
| `nav.mouse`                                                                                                        | nav     | off     | `nav.hover`       | mouse hover after a pause, Ctrl+Click / Alt+Click to the definition                                                            |
| `keymap.vscode`                                                                                                    | keymap  | off     |                   | the VS Code keymap profile (switches `keymap.intellij` off)                                                                    |
| `keymap.intellij`                                                                                                  | keymap  | off     |                   | the IntelliJ keymap profile (switches `keymap.vscode` off)                                                                     |
| `gitview.history`                                                                                                  | gitview | off     |                   | history of the repository, a file or selected lines (library fzf viewer)                                                       |
| `gitview.blame`                                                                                                    | gitview | off     |                   | line blame popup, whole-file blame, open the commit of a line (gitsigns)                                                       |
| `gitview.graph`                                                                                                    | gitview | off     |                   | commit graph (library graph view)                                                                                              |
| `gitview.diff`                                                                                                     | gitview | off     |                   | diff against HEAD or a revision (diffview.nvim), commit details (library)                                                      |
| `lang.python` `lang.go` `lang.java` `lang.css` `lang.html` `lang.javascript` `lang.bash` `lang.c`                  | lang    | off     | `lsp.core`        | the language's parsers, formatter, linter, debug adapter, filetype options and run key (Mason tools via `lang::install_tools`) |
| `lang.react`                                                                                                       | lang    | off     | `lang.javascript` | JSX/TSX parsing, formatter, linter, organize imports                                                                           |
| `lang.recommended`                                                                                                 | lang    | off     | every language    | the bundle: enabling it enables all of them                                                                                    |
| `search.telescope` `search.fzflua`                                                                                 | search  | off     | `editor.picker`   | extra `<leader>s*` search keys on Telescope or fzf-lua (one at a time)                                                         |
| `search.grugfar` `search.spectre`                                                                                  | search  | off     |                   | project-wide search and replace (one at a time)                                                                                |
| `search.flash`                                                                                                     | search  | off     |                   | flash.nvim: `s`, `S`                                                                                                           |
| `search.quickfix`                                                                                                  | search  | off     |                   | nvim-bqf and quickfix/location-list keys                                                                                       |
| `ai.enabled`                                                                                                       | ai      | off     |                   | the AI master switch: no AI keymap or helper exists while it is off                                                            |
| `ai.claude`                                                                                                        | ai      | off     | `ai.enabled`      | Claude Code terminal split and `<leader>ac*` keys                                                                              |
| `ai.opencode`                                                                                                      | ai      | off     | `ai.enabled`      | OpenCode terminal split and `<leader>ao*` keys                                                                                 |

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
need      = rg                       # optional, repeatable: executables it needs; `fd|fdfind` accepts either (reported, never fatal)
hint      = install ripgrep          # optional: how to get a missing one
key       = n <leader>sR Replace in project   # optional, repeatable: <modes> <lhs> <description>, used by keymap::conflicts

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

A feature is in effect only while everything it `requires` is on (this is how the AI master switch works). A registered feature shows up in `feature::status`, the feature picker, the generated Lua and (through `[backup ...]`) in backups, with no change to the core.

## Keymap cheat sheet

`<leader>` is Space. `shell::nvim::keymap::list` prints the keys of the features you have on, and which feature owns each.

| Keys                                                      | Action                                                           | Owner                                |
| --------------------------------------------------------- | ---------------------------------------------------------------- | ------------------------------------ |
| `<Esc>`                                                   | clear search highlight                                           | core                                 |
| `<leader>w` `<leader>q`                                   | save, quit window                                                | core                                 |
| `<C-h/j/k/l>`                                             | move between windows                                             | core                                 |
| `<S-h>` `<S-l>` `<leader>bd`                              | previous and next buffer, delete buffer                          | core                                 |
| `J` `K` `<` `>` (visual)                                  | move selection, keep it when indenting                           | core                                 |
| `[d` `]d` `<leader>e`                                     | previous and next diagnostic, line diagnostics                   | core                                 |
| `gd` `gD` `gr` `gi` `K`                                   | definition, declaration, references, implementation, hover       | `lsp.core`                           |
| `<leader>rn` `<leader>ca` `<leader>ih`                    | rename, code action, inlay hints                                 | `lsp.core`                           |
| `<leader>cf`                                              | format buffer                                                    | `tools.format`                       |
| `<leader>ff` `fg` `fb` `fh` `fr` `fd`                     | files, grep, buffers, help, recent, diagnostics                  | `editor.picker`                      |
| `]h` `[h` `<leader>gs` `gr` `gp` `gb` `gg`                | git hunks, stage, reset, preview, blame, lazygit                 | `tools.git`                          |
| `<F5>` `<F10>` `<F11>` `<F12>` `<leader>db` `<leader>du`  | debug: continue, over, into, out, breakpoint, UI                 | `debug.dap`                          |
| `<leader>sg` `sf` `s/` `sk` `s.`                          | search: word, files, in buffer, keymaps, resume                  | `search.telescope` / `search.fzflua` |
| `<leader>sR` `<leader>sW`                                 | replace in project, replace word                                 | `search.grugfar` / `search.spectre`  |
| `s` `S` `<C-s>` (search)                                  | flash jump, tree-sitter select, toggle in `/`                    | `search.flash`                       |
| `<leader>xq` `xl` `xd` `]q` `[q`                          | quickfix, location list, diagnostics to quickfix, next, previous | `search.quickfix`                    |
| `<leader>E` `<leader>o`                                   | tree: toggle, reveal the current file                            | `ide.tree`                           |
| `<C-\>` `<leader>tt` `<leader>tf` `<C-\><C-\>` (terminal) | terminal panel: toggle, toggle, floating, toggle from the panel  | `ide.terminal`                       |
| `<leader>bp` `bo` `bb`                                    | buffer tabs: pin, close the others, pick by letter               | `ide.buffers`                        |
| `<leader>xx` `<leader>xX`                                 | diagnostics panel: workspace, this buffer                        | `ide.diagnostics`                    |
| `<leader>Ss` `Sl` `Sd`                                    | session: restore this folder, restore the last, do not save      | `ide.sessions`                       |
| `<leader>pr`                                              | go to the project root                                           | `ide.root`                           |
| `<leader>lp` `lg` `lj` `lb`                               | run the file: Python, Go (tests), Node, Bash                     | `lang.*`                             |
| `<leader>lv` `lo` `lc`                                    | organize imports (Java, React), switch source/header (C)         | `lang.*`                             |
| `<leader>acc` `aca` `ace` `acr` `acd`                     | Claude: toggle, ask, explain, refactor, edit                     | `ai.claude`                          |
| `<leader>aoc` `aoa` `aoe` `aor` `aod`                     | OpenCode: toggle, ask, explain, refactor, edit                   | `ai.opencode`                        |

Completion (blink.cmp, default preset): `<C-space>` open, `<C-n>`/`<C-p>` move, `<C-y>` accept, `<C-e>` close. In the AI terminal split, `<C-\><C-n>` returns to Normal mode.

## Troubleshooting

| Symptom                                       | Cause and fix                                                                                                                                                                                                                                                                                                                                                                       |
| --------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `lang.go needs go cc on this machine`         | The runtime is not installed. Install it (the message has a hint), then `shell::nvim::lang::install_tools`. `lang::status` re-checks.                                                                                                                                                                                                                                               |
| A language has no completion or diagnostics   | The server is a Mason package: run `shell::nvim::lang::install_tools`, then restart Neovim. Check `lsp.core` is on (`feature::status`).                                                                                                                                                                                                                                             |
| Formatting does nothing                       | The formatter is not installed yet (`lang::install_tools`), or `tools.format` is off.                                                                                                                                                                                                                                                                                               |
| `Keymap conflicts (mode, key, owners)`        | Two enabled features map the same key. Turn one off (`feature::disable`) or remap one in `lua/user/init.lua`.                                                                                                                                                                                                                                                                       |
| `search.grugfar needs rg`                     | Install ripgrep (`shell::nvim::search::deps` shows the command). fd is optional but faster.                                                                                                                                                                                                                                                                                         |
| Choosing a search preset switched another off | Pickers (telescope, fzflua) and replace tools (grugfar, spectre) are exclusive pairs by design.                                                                                                                                                                                                                                                                                     |
| AI keys do nothing                            | The master switch is off (`ai::status`: "on (master off)"), the provider is not enabled, or Neovim was not restarted. `ai::test` says which.                                                                                                                                                                                                                                        |
| `program 'claude' not found on PATH`          | Install the tool, or run Neovim from a shell whose PATH has it.                                                                                                                                                                                                                                                                                                                     |
| `no credential`                               | Export the variable, run `shell::nvim::ai::key <provider>`, or sign in with the tool. Check `ai::status` for the source.                                                                                                                                                                                                                                                            |
| `<file> is not a generated file: left alone`  | A file named like a generated one has no `GENERATED` header, so it is yours. Move it, then `feature::sync`.                                                                                                                                                                                                                                                                         |
| `Profile 'x' does not exist` (project open)   | `project::open` needs the profile's config: `shell::nvim::profile::create x`.                                                                                                                                                                                                                                                                                                       |
| `No project to pick`                          | Register a folder first: `shell::nvim::project::register ~/code`.                                                                                                                                                                                                                                                                                                                   |
| IDE keys do nothing                           | The component is off (`ide::list`), or Neovim was not restarted. `ide::conflicts` shows keys another feature also claims.                                                                                                                                                                                                                                                           |
| Changes do not show                           | Features apply at the next Neovim start; `--sync` also installs the plugins now.                                                                                                                                                                                                                                                                                                    |
| Restore says the profile exists               | Add `--force`; the current state is archived first.                                                                                                                                                                                                                                                                                                                                 |
| Secrets missing after a restore               | By design: backups exclude them. Set the variables again, or `shell::nvim::ai::key`.                                                                                                                                                                                                                                                                                                |
| fzf menu does not open                        | fzf is missing: `manage` offers to install it and otherwise prints the entries and how to run them.                                                                                                                                                                                                                                                                                 |
| Terminal not responding                       | Leave Terminal mode with `<C-\\><C-n>` or `<Esc><Esc>`; `<C-\\>` may not be typeable on your layout, use `<leader>tt`. `ide::termkeys` shows keys something maps; `ide::bisect --off ide.terminal` and `--safe` tell whether a feature is the cause; `ide::doctor` shows the shell, PATH and terminal. A terminal that ends at once usually has the wrong shell (`$SHELL`) or PATH. |

## Where files live

All state of the toolkit is under `~/.shell-config` (`SHELL_NVIM_STATE_DIR`), never inside the library or your project folders:

```text
~/.shell-config/
└── nvim/
    ├── active                    active profile
    ├── profiles/<profile>/features.conf   feature flags of a profile (key=on|off)
    ├── ide/
    │   ├── projects.conf         registered project roots
    │   ├── recent                recently opened projects, newest first
    │   ├── sessions/             one saved session per project
    │   ├── limits.conf           IDE limits (yours to edit; ide::limits)
    │   ├── aliases.sh            generated aliases (ide::alias enable|disable)
    │   └── .lock                 transient registry lock (never backed up)
    └── baselines, snapshots      startup measurements and rollbacks
~/.shell-config/backup/nvim/      archives (secrets are never included)
<profile config>/lua/shell_managed/
    init.lua  ide.lua             generated: feature map, settings and limits
    ide_util.lua ide_nav.lua ide_keymaps.lua ide_git.lua ide_perf.lua
                                  generated runtime of navigation, keymaps, git views and performance
```

Every generated file starts with a `GENERATED by shell::nvim` line; a file without it is yours and is left alone (exit 7). `backup::create` covers the registry, limits, aliases, keymap data, runtime and sessions, and leaves the lock and secrets out.

## Windows (WSL only)

Windows is supported through WSL and nothing else. Inside WSL the toolkit behaves as on Linux, with these caveats:

- Keep projects on the Linux filesystem (`~/code`). Paths under `/mnt/c` work, but file watching and `git` are much slower there, so `perf` and the git views will look worse.
- The clipboard needs a provider that reaches Windows (`wl-clipboard` with WSLg, or `win32yank` on the PATH); without it, `"+y` stays inside Neovim.
- Which keys reach Neovim depends on the terminal you run WSL in. Windows Terminal passes `Ctrl` and `Alt` combinations, but not `Cmd` or `Win`; `Ctrl+Click` works when the terminal reports mouse modifiers. See the click and terminal notes in [Navigation, hover and keymap profiles](#navigation-hover-and-keymap-profiles) and use the fallback keys of your profile.
- Paths are stored as Linux paths. Register `/home/you/code`, not `C:\Users\you\code`.

## Settings

Set before sourcing the library, or in your environment. All have defaults.

| Variable                                                   | Default                                | Meaning                                                                          |
| ---------------------------------------------------------- | -------------------------------------- | -------------------------------------------------------------------------------- |
| `SHELL_NVIM_PREFIX`                                        | `~/.local`                             | Install prefix; `bin/` and `share/shell-nvim/` live under it.                    |
| `SHELL_NVIM_HOME` / `SHELL_NVIM_BIN_DIR`                   | under the prefix                       | Override the two locations separately.                                           |
| `SHELL_NVIM_CHANNEL`                                       | `stable`                               | Default channel for `install` and `upgrade`.                                     |
| `SHELL_NVIM_MIN_VERSION`                                   | `0.11.0`                               | Oldest version the starter config supports.                                      |
| `SHELL_NVIM_STATE_DIR`                                     | `~/.shell-config/nvim`                 | Active profile, aliases file, startup baselines, snapshots.                      |
| `SHELL_NVIM_BACKUP_DIR`                                    | `~/.shell-config/backup/nvim`          | Where archives go.                                                               |
| `SHELL_NVIM_DEFAULT_PROFILE` / `SHELL_NVIM_APPNAME_PREFIX` | `default` / `nvim-`                    | Profile naming.                                                                  |
| `SHELL_NVIM_PRESET` / `SHELL_NVIM_PICKER`                  | `standard` / `telescope`               | Scaffold defaults.                                                               |
| `SHELL_NVIM_IDE_DIR`                                       | `~/.shell-config/nvim/ide`             | Registered roots, recent projects and sessions.                                  |
| `SHELL_NVIM_IDE_PRESET`                                    | `standard`                             | IDE preset of a profile that has not chosen one.                                 |
| `SHELL_NVIM_PROJECT_ROOTS`                                 | unset                                  | Extra project roots, separated by colons (read only).                            |
| `SHELL_NVIM_IDE_RECENT_MAX`                                | `20`                                   | Recent projects kept.                                                            |
| `SHELL_NVIM_LOCK_WAIT`                                     | `5`                                    | Seconds to wait for the project registry lock.                                   |
| `SHELL_NVIM_IDE_LIMITS_FILE`                               | `~/.shell-config/nvim/ide/limits.conf` | IDE limits (`key=value`, yours to edit; `ide::limits`).                          |
| `SHELL_NVIM_LIMIT_<KEY>`                                   | unset                                  | Overrides one limit for this shell, e.g. `SHELL_NVIM_LIMIT_GIT_MAX_COMMITS=100`. |
| `SHELL_NVIM_IDE_ALIASES_FILE`                              | `~/.shell-config/nvim/ide/aliases.sh`  | Generated alias file (`ide::alias enable`).                                      |
| `SHELL_NVIM_IDE_ROOT_MARKERS`                              | `.git .hg package.json ...`            | Files that mark a project root (picker and `ide.root`).                          |
| `SHELL_NVIM_TOOLS_LANGS`                                   | `lua shell`                            | Default Mason language presets.                                                  |
| `SHELL_NVIM_STARTUP_RUNS` / `SHELL_NVIM_STARTUP_TOLERANCE` | `5` / `20`                             | Startup measurement defaults.                                                    |
| `SHELL_NVIM_HEADLESS_TIMEOUT` / `SHELL_NVIM_TOOLS_TIMEOUT` | `600` / `900`                          | Seconds a headless Neovim may run.                                               |
| `SHELL_NVIM_ASSUME_YES=1`                                  | unset                                  | Treat every confirmation as yes (for scripts).                                   |
| `SHELL_NVIM_QUIET=1`                                       | unset                                  | Same as `-q` everywhere.                                                         |

XDG variables (`XDG_CONFIG_HOME`, `XDG_DATA_HOME`, `XDG_STATE_HOME`, `XDG_CACHE_HOME`) are honoured when Neovim's directories are located.

## Notes and limits

- Checksums come from the GitHub release's published `digest` (the old `shasum.txt` asset is gone); a release without one is refused unless you pass `--no-verify`.
- The `current` symlink is switched with `ln -sfn`, which is not perfectly atomic; the post-switch `--version` check and rollback cover the gap.
- The starter config pins nvim-treesitter to its `master` branch, which matches the lockfile it ships with.
- The function reference under `docs/api/` is generated with `make docs` (needs `shdoc`).
