#!/usr/bin/env bash
# @file screen/preview.sh
# @brief Show a screenshot in the terminal (kitty, iTerm2, sixel, chafa, viu, imgcat) or in the system viewer.
# @description
#   The work is done by a small standalone script (`src/data/screen/preview.sh`) because fzf runs its preview command in a
#   separate process where this library does not exist. The same script serves `--fzf` panes and the terminal.

# @description Show an image in the terminal. The method follows what the terminal supports: kitty graphics, iTerm2
#   inline images, sixel, or character art (chafa, viu, imgcat); with none of those, the system viewer opens it
#   (Quick Look on macOS, xdg-open on Linux). Raw escape sequences are never written to a terminal that is not known to
#   understand them. Output goes to stderr, so a pipeline's stdout stays clean.
#   `--fzf` prints a pane-sized, text-safe rendering to stdout: use it as an fzf preview command
#   (`fzf --preview 'shell::screen::preview --fzf {}'` does not work, the library is not loaded in fzf; use the script path
#   printed by `--script` instead).
# @option -h | --help Show help and return.
# @option --fzf Pane mode for fzf: no escape protocols, sized by FZF_PREVIEW_COLUMNS/LINES.
# @option --protocol <auto|iterm2|kitty|sixel|symbols|system|none> Force a method (default: detect).
# @option --script Print the path of the standalone script, for fzf: `fzf --preview "$(shell::screen::preview --script) --fzf {}"`.
# @arg $1 string The image (PNG, JPG, WebP or GIF).
# @exitcode 0 Shown.
# @exitcode 2 Not a readable image, or bad usage.
# @exitcode 3 Nothing can show an image here.
# @example
#   shell::screen::preview ~/Pictures/Screenshots/shot.png
#   ls *.png | fzf --preview "sh $(shell::screen::preview --script) --fzf {}"
#
shell::screen::preview() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Show an image in the terminal, or in the system viewer"
		shell::logger::usage "shell::screen::preview [--fzf] [--protocol <name>] <image>"
		shell::logger::option "--fzf" "Pane mode for an fzf preview (text-safe, sized to the pane)"
		shell::logger::option "--protocol <name>" "auto, iterm2, kitty, sixel, symbols, system or none"
		shell::logger::option "--script" "Print the path of the standalone preview script"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::screen::preview shot.png"
		shell::logger::example "ls *.png | fzf --preview \"sh \$(shell::screen::preview --script) --fzf {}\""
		return "$RETURN_SUCCESS"
	fi
	local script
	script="$(_shell::data::resolve "$SHELL_SCREEN_PREVIEW_SH")"
	if [ "${1-}" = "--script" ]; then
		printf '%s\n' "$script"
		return "$RETURN_SUCCESS"
	fi
	if [ ! -r "$script" ]; then
		shell::logger::error "Preview script not found: $script"
		return "$RETURN_FAILURE"
	fi
	SHELL_OS_TYPE="${SHELL_OS_TYPE-}" sh "$script" "$@"
}
