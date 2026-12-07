# Screenshots: `shell::screen::*`

Capture the screen, a region, a window or one monitor from the terminal; keep a searchable history; preview, resize, compress and annotate the result. The module is **lazy**: nothing is loaded until you call a `shell::screen::*` function or an alias, so opening a shell is no slower. Screen **recording** and **OCR** are out of scope.

- [Quick start](#quick-start) · [Order of use](#order-of-use) · [Functions](#function-reference) · [Backends](#backend-matrix) · [Configuration](#configuration) · [History](#history) · [Platform notes](#platform-notes) · [Privacy](#privacy-and-safety) · [Troubleshooting](#troubleshooting) · [Examples](#examples)

## Quick start

```bash
shell::screen::doctor                     # what works on this machine, and what is missing
shell::screen::install                    # install the missing tools (asks first; -n prints the commands)
shell::screen::capture::full              # whole screen -> prints the file path
shell::screen::capture::region -d 3       # drag a rectangle after a 3 s countdown
shell::screen::history::browse            # fzf browser with an image preview
```

The path of the saved file is the **only** thing printed on stdout, so it composes: `open "$(scapf)"`. Messages, the countdown and warnings go to stderr. Short aliases (`scap`, `scapf`, `scapr`, `scapw`, `scapm`, `scapfc`, `scaprc`, and `-n` dry-run variants) are defined only when the name is free; `shell::screen::alias::check` lists any that were skipped.

## Order of use

1. `shell::screen::doctor` — see which capabilities are available. On macOS grant the Screen Recording permission first ([below](#macos)).
2. `shell::screen::install` — only if something is missing. Nothing is ever installed without confirmation.
3. `shell::screen::config::set …` — optional: directory, format, template, clipboard, history, preview.
4. `shell::screen::capture[::full|::region|::window|::monitor]` — take the shot. Add `-n` first to see the exact backend command.
5. `shell::screen::preview`, `::image::resize|compress|convert`, `::annotate` — work on the result (each also works on any existing image).
6. `shell::screen::history::*` — find it again, copy it, prune old ones.

## Function reference

Every function has `-h`. Exit codes: `0` ok · `1` failed · `2` invalid usage · `3` tool or entry not found · `4` not supported here (no display, unsupported capability) · `6` not writable · `7` output exists · `9` cancelled. A cancelled selection (Esc) is not an error: it returns `0` and captures nothing.

| Function                       | Purpose                                                                  | Main flags                                                                  | Example                                                |
| ------------------------------ | ------------------------------------------------------------------------ | --------------------------------------------------------------------------- | ------------------------------------------------------ |
| `capture [mode]`               | take a shot; with no mode an fzf menu asks (no terminal: full screen)    | all capture flags below                                                     | `shell::screen::capture`                               |
| `capture::full`                | all monitors, or one with `-m`                                           | `-m`                                                                        | `shell::screen::capture::full -c`                      |
| `capture::region`              | drag with the mouse, or `-g x,y,w,h`                                     | `-g`                                                                        | `shell::screen::capture::region -g 0,0,800,600`        |
| `capture::window`              | click, or by `--id`, `--title`, `--app`                                  | `--id --title --app`                                                        | `shell::screen::capture::window --title Firefox`       |
| `capture::monitor`             | one monitor by index or name (fzf picker if omitted)                     | `--index --name`                                                            | `shell::screen::capture::monitor 2`                    |
| `monitor::list`                | monitors with size and position                                          | `--tsv`                                                                     | `shell::screen::monitor::list`                         |
| `doctor`                       | capability report                                                        | `--tsv`                                                                     | `shell::screen::doctor`                                |
| `install`                      | install missing tools after asking                                       | `-n -y [tools]`                                                             | `shell::screen::install -n grim slurp`                 |
| `config::get/set/list/reset`   | saved settings with validation                                           | `key [value]`                                                               | `shell::screen::config::set format webp`               |
| `preview`                      | image in the terminal or system viewer                                   | `--fzf --protocol --script`                                                 | `shell::screen::preview shot.png`                      |
| `image::resize`                | resize, keep aspect ratio                                                | `--pct --width --height --max --stretch -o --in-place`                      | `shell::screen::image::resize --max 1600 shot.png`     |
| `image::compress`              | smaller file, optional metadata strip                                    | `-q --lossless --strip -o --in-place`                                       | `shell::screen::image::compress --strip *.png`         |
| `image::convert`               | png ↔ jpg ↔ webp                                                         | `-q -o`                                                                     | `shell::screen::image::convert shot.png webp`          |
| `annotate`                     | rectangle, arrow, highlight, text, blur, pixelate; or an annotation tool | `--rect --arrow --highlight --text --blur --pixelate --color --interactive` | `shell::screen::annotate --rect 10,10,200,80 shot.png` |
| `clipboard::copy`              | copy an image file to the clipboard                                      | `-n`                                                                        | `shell::screen::clipboard::copy shot.png`              |
| `history::list/show/open/copy` | find a recorded shot                                                     | `-n --all --tsv --path`                                                     | `shell::screen::history::copy last`                    |
| `history::delete/prune/clear`  | remove entries (files only after confirmation)                           | `--keep-files --yes -n`                                                     | `shell::screen::history::prune --days 30 -n`           |
| `history::browse`              | fzf browser with preview                                                 | keys below                                                                  | `shell::screen::history::browse`                       |
| `alias::check`                 | report skipped aliases                                                   |                                                                             | `shell::screen::alias::check`                          |

### Capture flags

| Flag                              | Meaning                                                                                                                              |
| --------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------ |
| `-o, --output <file\|dir>`        | A file, or a directory (created when missing; a path ending in `/` is a directory). Default: the configured directory                |
| `-f, --format <png\|jpg\|webp>`   | Format; default: the extension of `-o`, else the configured one. Capture is always PNG first, then converted                         |
| `-q, --quality <1-100>`           | jpg and webp quality (default 90)                                                                                                    |
| `-d, --delay <seconds>`           | Countdown on stderr before capturing; Ctrl+C aborts cleanly. 0–3600                                                                  |
| `--cursor \| --no-cursor`         | Include or hide the mouse cursor, where the tool can                                                                                 |
| `-c, --clipboard` / `--copy-only` | Also copy to the clipboard / clipboard only, no file kept                                                                            |
| `--force`                         | Overwrite an existing `-o` file. Without it a name that exists gets a unique suffix (`-1`, `-2`, …); nothing is overwritten silently |
| `-b, --backend <tool>`            | Use this tool instead of the first available one                                                                                     |
| `--resize <50%\|WxH\|max:N>`      | Resize the saved image                                                                                                               |
| `--compress`                      | Compress the saved image (kept as is if it would not get smaller)                                                                    |
| `--preview \| --no-preview`       | Show the image in the terminal afterwards                                                                                            |
| `--annotate`                      | Open an annotation tool on the saved image (a new `-annotated` file; stdout stays the original path)                                 |
| `--open`                          | Open in the system viewer afterwards                                                                                                 |
| `-n, --dry-run`                   | Print the exact backend command(s); capture nothing, record nothing                                                                  |

The post-capture flags are **off by default**. If one fails (no tool, a tool error) the screenshot is still saved and a warning explains. File name template tokens: `strftime` (`%Y %m %d %H %M %S`) plus `{mode}`, `{monitor}`, `{n}`.

### Resize, compress, convert

New file by default: `<name>-resized.<ext>`, `<name>-compressed.<ext>`, `<name>.<newext>`; a name that exists gets a suffix. `--in-place` replaces the original **after** saving `<name>.<ext>.bak`. Before/after sizes are printed on stderr. `compress` skips a result that is not smaller. Tool order — PNG: pngquant (lossy; skipped with `--lossless`), oxipng, optipng, ImageMagick; JPG: jpegoptim, ImageMagick, ffmpeg; WebP: ImageMagick, cwebp, ffmpeg. Resize: ImageMagick, `sips` (macOS), ffmpeg. Inputs are recognised by their bytes, not their extension.

### Annotate

Scripted operations are applied left to right; style options (`--color`, `--thickness`, `--opacity`, `--font-size`) apply to the operations after them. Coordinates are pixels from the top-left corner. Colours: `red green blue yellow orange magenta cyan black white gray`, `#RGB`, `#RRGGBB`.

```bash
shell::screen::annotate --color blue --rect 100,80,300,120 --color red --arrow 520,300,400,200 \
  --text 110,60,"Look here" --blur 40,300,260,30 shot.png      # -> shot-annotated.png
```

`--interactive` opens swappy, satty (Linux) or Preview (macOS) on a copy and says so when none is installed. Text and file names are untrusted: images are addressed through a private copy and an explicit `png:`/`jpeg:`/`webp:` prefix, so `msl:`, `label:`, `@file`, `[0]` and `%d` in a name or in the text are never interpreted. Turn the feature off with `shell::screen::config::set annotate off`.

### Preview

`shell::screen::preview <image>` picks what the terminal understands: kitty graphics (`kitten icat`), iTerm2/WezTerm inline images, sixel (`chafa -f sixel`), or character art (chafa, viu, imgcat); with none of those it opens the system viewer (Quick Look / `xdg-open`). Raw escape sequences are never written to a terminal that is not known to support them, and inside tmux only character art is used. It writes to stderr, keeping stdout free. For your own fzf: `fzf --preview "sh $(shell::screen::preview --script) --fzf {}"`. Force a method with `--protocol` or `SHELL_SCREEN_PREVIEW_PROTOCOL` (`auto iterm2 kitty sixel symbols system none`).

## Backend matrix

The first installed tool that can do the job is used; `--backend` forces one. ✅ supported · — not possible with that tool (use another backend).

| Session | Tool                   | full | region                 | window                                                                 | monitor           | Extra programs                                                        |
| ------- | ---------------------- | ---- | ---------------------- | ---------------------------------------------------------------------- | ----------------- | --------------------------------------------------------------------- |
| macOS   | `screencapture`        | ✅   | ✅ interactive or `-g` | ✅ click or `--id`                                                     | ✅                | none; clipboard via `osascript`; ImageMagick or `sips` for conversion |
| X11     | `maim`                 | ✅   | ✅ (`slop` to select)  | ✅ click needs `xdotool` or `xwininfo`; `--title/--app` need `xdotool` | ✅ needs `xrandr` | `xclip` for the clipboard                                             |
| X11     | `scrot`                | ✅   | ✅                     | click only                                                             | —                 |                                                                       |
| X11     | `import` (ImageMagick) | ✅   | ✅                     | ✅                                                                     | —                 | cannot draw the cursor                                                |
| Wayland | `grim`                 | ✅   | ✅ (`slurp` to select) | click needs `slurp`, `jq` and `swaymsg` or `hyprctl`                   | ✅                | `wl-copy` for the clipboard                                           |
| Wayland | `gnome-screenshot`     | ✅   | ✅ interactive         | ✅ interactive                                                         | —                 |                                                                       |
| Wayland | `spectacle`            | ✅   | ✅ interactive         | ✅ interactive                                                         | —                 |                                                                       |

Unavailable on purpose, with the reason printed: window by title/app on macOS (the OS offers no such query from the shell) and on Wayland outside sway and Hyprland (no portable window list); a capability a chosen backend lacks is reported with a hint to pick another (`--backend`).

## Configuration

Stored in `~/.shell-config/screen/screen.conf` (mode 600, one `key=value` per line, written atomically). Command-line flags always override. `shell::screen::config::list` shows effective values; `reset [key]` restores defaults. Values are validated; an empty value means "default".

| Key              | Default                                                                                          | Values                                                |
| ---------------- | ------------------------------------------------------------------------------------------------ | ----------------------------------------------------- |
| `dir`            | _(empty)_ → `~/Pictures/Screenshots` if it exists, else `~/Pictures`, else the current directory | a directory                                           |
| `format`         | `png`                                                                                            | `png jpg webp` (`jpeg` is stored as `jpg`)            |
| `quality`        | `90`                                                                                             | 1–100                                                 |
| `delay`          | `0`                                                                                              | seconds, 0–3600                                       |
| `backend`        | `auto`                                                                                           | `auto` or a tool valid for the session                |
| `clipboard`      | `off`                                                                                            | `off`, `also`, `only`                                 |
| `template`       | `screenshot-%Y%m%d-%H%M%S`                                                                       | no `/`, no leading `-`; tokens `{mode} {monitor} {n}` |
| `cursor`         | `off`                                                                                            | `on`, `off`                                           |
| `history`        | `on`                                                                                             | `on`, `off`                                           |
| `history.keep`   | `200`                                                                                            | max index entries, 0 = no limit                       |
| `history.days`   | `0`                                                                                              | used by `prune`, 0 = no limit                         |
| `history.max_mb` | `0`                                                                                              | used by `prune`, 0 = no limit                         |
| `preview`        | `off`                                                                                            | show every capture in the terminal                    |
| `annotate`       | `on`                                                                                             | `off` refuses `shell::screen::annotate`               |

`preview` and `annotate` are the feature switches (there is no separate menu).

## History

`~/.shell-config/screen/history.tsv`, one record per saved capture, plain text (no `jq`). Fields, tab-separated:

```
v1  epoch  iso-time  mode  backend  format  WxH  bytes  absolute-path
```

The index holds **pointers**, never image data. A record whose file is gone shows as `MISSING`; a line that is not a valid record is skipped and counted (`prune --invalid` removes it). Writes go to a temporary file and are moved into place under a lock directory `history.lock.d` (`mkdir`; a lock older than 30 s or whose process is gone is taken over), so concurrent captures lose nothing.

Selectors: `last`, a position from `list` (1 = newest), or a path. Recording a capture trims the **index** to `history.keep` entries and never deletes a file. `delete`, `prune` and `clear` delete image files **only after a confirmation or `--yes`**; `--keep-files` changes the index only; with no terminal to ask on, the answer is no. `prune` rules: `--keep N`, `--days N`, `--max-mb N` (newest files kept within the budget), `--missing`, `--invalid`; with none of them the configured retention applies; `-n` shows the plan.

`history::browse` keys: Enter view · Ctrl-O open · Ctrl-Y copy image · Ctrl-P copy path · Ctrl-D forget entry (file kept) · Esc leave.

## Platform notes

### macOS

`screencapture` needs the **Screen Recording** permission for the terminal app (System Settings → Privacy & Security → Screen Recording; restart the terminal after granting). Without it macOS returns a blank or desktop-only image: the module warns when the file is suspiciously small. Window capture by click works; by title or app it does not (use `--id`). Monitors are numbered as `system_profiler` lists them; confirm with `shell::screen::monitor::list`.

### X11

Install `maim slop xdotool xrandr xclip imagemagick` for everything (`shell::screen::install`). `scrot` and `import` are fallbacks with fewer modes.

### Wayland

Screen capture on Wayland is intentionally restricted. `grim` + `slurp` work on wlroots compositors (sway, Hyprland); on GNOME and KDE use `gnome-screenshot` or `spectacle`, which show their own selector (and may flash or ask via the portal). Listing windows needs `swaymsg` or `hyprctl` plus `jq`. HiDPI: coordinates are in the compositor's logical pixels, so a region may be scaled in the saved file on scaled outputs. Clipboard: `wl-clipboard`.

### Headless and SSH

Without a display the commands fail early with a clear message (exit 4) instead of hanging.

## Privacy and safety

Screenshots can contain secrets. Files and the history are created with mode 600 (directories 700, `umask 077`); working files live in a private temporary directory that is removed on exit, Ctrl+C and termination. Image contents are never logged and **nothing uses the network**. No command is built with `eval`; file names and text are always passed as single arguments after `--` or an explicit format prefix. Nothing is installed without asking, and `-n` prints every command first. Deleting a file always needs a confirmation or `--yes`.

## Troubleshooting

| Symptom                            | Cause and fix                                                                                 |
| ---------------------------------- | --------------------------------------------------------------------------------------------- |
| Blank/desktop-only image on macOS  | Screen Recording permission missing, see [macOS](#macos)                                      |
| "No display"                       | SSH or a console; run in a graphical session                                                  |
| "needs slop" / "needs slurp"       | `shell::screen::install slop` / `slurp`                                                       |
| Selection cancelled, nothing saved | Esc is a clean cancel (exit 0)                                                                |
| Backend exited 0 but no file       | The tool was cancelled or blocked; the module reports it as a failure and saves nothing       |
| Preview prints nothing             | no terminal image tool; install `chafa`, or use `history::open`                               |
| "history is locked"                | another screen command is running; if none is, remove `~/.shell-config/screen/history.lock.d` |
| An alias is missing                | the name was already taken; `shell::screen::alias::check`                                     |

## Examples

```bash
shell::screen::capture::full -c                        # full screen to the clipboard and a file
shell::screen::capture::full --copy-only               # clipboard only, no file
shell::screen::capture::region -d 5                    # region after a 5 s countdown
shell::screen::capture::window --title "Terminal"      # one window (X11, sway, Hyprland)
shell::screen::capture::monitor 2 -o ~/shots/          # the second monitor
shell::screen::image::compress --strip ~/Pictures/Screenshots/*.png   # compress a folder, new files
shell::screen::capture::full -o /tmp/s.png && \
  shell::screen::annotate --rect 100,80,300,120 --text 110,60,"bug here" /tmp/s.png
shell::screen::capture::region -n                      # print the exact command, run nothing
```
