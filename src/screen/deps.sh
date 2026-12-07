#!/usr/bin/env bash
# @file screen/deps.sh
# @brief Report which screenshot capabilities are available and install the missing tools.
# @description
#   `shell::screen::doctor` shows, per capability, which backends can serve it here and what is missing;
#   `shell::screen::install` installs the missing tools with the library's package manager, after a
#   confirmation, honouring `-n` (dry run). Nothing is installed without asking.

# @internal
# @description Print the package that provides a tool on a package manager.
# @arg $1 string Tool (command) name.
# @arg $2 string Package manager: apt, dnf, yum, pacman, zypper, apk, brew.
# @stdout The package name.
# @exitcode 0 Always.
_shell::screen::package() {
	local tool="$1" manager="$2"
	case "$tool" in
	wl-copy) printf 'wl-clipboard\n' ;;
	xrandr)
		case "$manager" in
		apt) printf 'x11-xserver-utils\n' ;;
		pacman) printf 'xorg-xrandr\n' ;;
		*) printf 'xrandr\n' ;;
		esac
		;;
	xwininfo)
		case "$manager" in
		apt) printf 'x11-utils\n' ;;
		pacman) printf 'xorg-xwininfo\n' ;;
		dnf | yum | zypper) printf 'xorg-x11-utils\n' ;;
		*) printf 'xwininfo\n' ;;
		esac
		;;
	import | magick | convert) printf 'imagemagick\n' ;;
	cwebp) printf 'webp\n' ;;
	jpegoptim | pngquant | optipng | oxipng | chafa | viu | ffmpeg | jq | slop | maim | scrot | slurp | grim | xdotool | xclip | swappy | satty | flameshot | spectacle | gnome-screenshot | wlr-randr) printf '%s\n' "$tool" ;;
	*) printf '%s\n' "$tool" ;;
	esac
}

# @internal
# @description Report one capability: its state and the backends behind it.
#   Prints `name<TAB>state<TAB>detail` where state is ok, partial or missing.
# @arg $1 string Session.
# @arg $2 string Capability (full, region_select, window_select, monitor).
# @stdout One tab-separated record.
# @exitcode 0 Always.
_shell::screen::doctor::capability() {
	local session="$1" cap="$2" tool key found="" blocked="" need line alt ok1 miss
	while IFS= read -r tool; do
		[ -n "$tool" ] || continue
		key="$(_shell::screen::tool::key "$tool")"
		_shell::screen::backend::call "$key" supports "$cap" || continue
		command -v "$tool" >/dev/null 2>&1 || continue
		miss=""
		while IFS= read -r line; do
			[ -n "$line" ] || continue
			ok1=0
			while IFS= read -r alt; do
				command -v "$alt" >/dev/null 2>&1 && ok1=1
			done < <(printf '%s\n' "$line" | tr '|' '\n')
			[ "$ok1" -eq 1 ] || miss="${miss:+$miss, }$(printf '%s' "$line" | sed 's/|/ or /g')"
		done < <(_shell::screen::backend::call "$key" needs "$cap")
		if [ -z "$miss" ]; then
			found="${found:+$found, }$tool"
		else
			blocked="${blocked:+$blocked; }$tool needs $miss"
		fi
	done < <(_shell::screen::tools_for "$session")
	if [ -n "$found" ]; then
		printf '%s\tok\t%s\n' "$cap" "$found"
	elif [ -n "$blocked" ]; then
		printf '%s\tpartial\t%s\n' "$cap" "$blocked"
	else
		printf '%s\tmissing\tinstall one of: %s\n' "$cap" "$(_shell::screen::tools_for "$session" | while IFS= read -r tool; do
			key="$(_shell::screen::tool::key "$tool")"
			_shell::screen::backend::call "$key" supports "$cap" && printf '%s ' "$tool"
		done | sed 's/ $//; s/ /, /g')"
	fi
}

# @internal
# @description Print, comma-separated, the commands among the arguments that are installed.
# @arg $@ string Command names.
# @stdout The installed ones, or nothing.
# @exitcode 0 Always.
_shell::screen::doctor::first() {
	local t f=""
	for t in "$@"; do command -v "$t" >/dev/null 2>&1 && f="${f:+$f, }$t"; done
	printf '%s' "$f"
}

# @internal
# @description Report the post-processing capabilities: resize, compress, annotate (scripted and interactive), preview.
# @arg $1 string Session.
# @stdout Four `name<TAB>state<TAB>detail` records.
# @exitcode 0 Always.
_shell::screen::doctor::extras() {
	local session="$1" found
	found="$(_shell::screen::doctor::first magick convert sips ffmpeg)"
	if [ -n "$found" ]; then printf 'resize\tok\t%s\n' "$found"; else printf 'resize\tmissing\tmagick, convert, sips or ffmpeg\n'; fi
	found="$(_shell::screen::doctor::first pngquant oxipng optipng jpegoptim magick convert cwebp ffmpeg)"
	if [ -n "$found" ]; then printf 'compress\tok\t%s\n' "$found"; else printf 'compress\tmissing\tpngquant, oxipng, optipng, jpegoptim or imagemagick\n'; fi
	found="$(_shell::screen::doctor::first magick convert)"
	if [ -n "$found" ]; then printf 'annotate\tok\t%s (scripted)\n' "$found"; else printf 'annotate\tmissing\tmagick or convert (scripted annotation)\n'; fi
	found="$(_shell::screen::doctor::first swappy satty flameshot)"
	[ "$session" != "macos" ] || found="${found:+$found, }Preview"
	if [ -n "$found" ]; then printf 'annotate_ui\tok\t%s\n' "$found"; else printf 'annotate_ui\tmissing\tswappy or satty (for --interactive)\n'; fi
	found="$(_shell::screen::doctor::first kitten chafa viu imgcat)"
	if [ -n "$found" ]; then printf 'preview\tok\t%s\n' "$found"; else printf 'preview\tpartial\tno terminal image tool (chafa or viu); the system viewer is used instead\n'; fi
}

# @description Report, per capability, which backends are available here and what is missing.
#   Capabilities: capture modes (full, region, window, monitor), clipboard, format conversion, resize, compress,
#   annotate (scripted and interactive) and terminal preview.
# @option -h | --help Show help and return.
# @option --tsv Print `capability<TAB>state<TAB>detail` records without headings.
# @stdout The report.
# @exitcode 0 At least full-screen capture is available.
# @exitcode 3 Not even full-screen capture is available.
# @exitcode 4 No display (the report is still printed for the tools found).
# @example
#   shell::screen::doctor
#
shell::screen::doctor() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Report which screenshot capabilities are available here"
		shell::logger::usage "shell::screen::doctor [--tsv]"
		shell::logger::option "--tsv" "Machine-readable records"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::screen::doctor"
		return "$RETURN_SUCCESS"
	fi
	local tsv="false"
	[ "${1-}" = "--tsv" ] && tsv="true"
	local session rows="" row clip conv state_full=0 rc=0 monitor_row
	session="$(_shell::screen::session)"
	if [ "$session" = "none" ]; then
		_shell::screen::require_display none
		rc="$RETURN_NOT_SUPPORTED"
		# Show what is installed anyway, as for X11.
		session="x11"
		[ -n "${WAYLAND_DISPLAY-}" ] && session="wayland"
	fi
	local cap
	for cap in full region_select window_select monitor; do
		row="$(_shell::screen::doctor::capability "$session" "$cap")"
		rows="${rows:+$rows
}$row"
	done
	clip="$(_shell::screen::clip::tool "$session")" && clip="clipboard	ok	$clip" || clip="clipboard	missing	$(case "$session" in macos) printf 'osascript' ;; x11) printf 'xclip' ;; *) printf 'wl-copy' ;; esac)"
	conv="$(_shell::screen::converter jpg)" && conv="convert	ok	$conv" || conv="convert	missing	magick, convert, sips or ffmpeg (needed for jpg and webp)"
	local extra
	extra="$(_shell::screen::doctor::extras "$session")"
	rows="$rows
$clip
$conv
$extra"
	monitor_row="$(printf '%s\n' "$rows" | awk -F'\t' '$1 == "full" { print $2 }')"
	[ "$monitor_row" = "ok" ] || state_full=1
	if [ "$tsv" = "true" ]; then
		printf '%s\n' "$rows"
	else
		shell::logger::section "Screen capture ($session, $(shell::os::type))" >&2
		printf '%s\n' "$rows" | awk -F'\t' '{ printf "  %-14s %-8s %s\n", $1, $2, $3 }'
		[ "$session" = "macos" ] && _shell::screen::say "macOS: the terminal app needs Screen Recording permission (System Settings > Privacy & Security > Screen Recording)"
	fi
	[ "$rc" -ne 0 ] && return "$rc"
	[ "$state_full" -eq 0 ] || return "$RETURN_NOT_FOUND"
	return "$RETURN_SUCCESS"
}

# @description Install the tools a screenshot setup needs, after asking.
#   Without arguments it installs the recommended set for this session (X11: maim slop xdotool xrandr xclip
#   imagemagick; Wayland: grim slurp wl-clipboard jq imagemagick; macOS: imagemagick, optional). Give tool names
#   to install only those. The package manager comes from `shell::package::manager`.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print the install commands instead of running them.
# @option -y | --yes Do not ask for confirmation.
# @arg $@ string Optional tools (commands) to install.
# @exitcode 0 Installed, nothing to install, or dry run.
# @exitcode 1 An installation failed.
# @exitcode 9 Declined.
# @example
#   shell::screen::install -n
#   shell::screen::install grim slurp
#
shell::screen::install() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Install the tools a screenshot setup needs (asks first)"
		shell::logger::usage "shell::screen::install [-n] [-y] [tool ...]"
		shell::logger::option "-n, --dry-run" "Print the commands instead of running them"
		shell::logger::option "-y, --yes" "Do not ask for confirmation"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::screen::install -n"
		return "$RETURN_SUCCESS"
	fi
	local dry="false" yes="false"
	local -a want=()
	while [ "$#" -gt 0 ]; do
		case "$1" in
		-n | --dry-run) dry="true" ;;
		-y | --yes) yes="true" ;;
		-*)
			shell::logger::error "Unknown option: $1"
			return "$RETURN_INVALID"
			;;
		*) want+=("$1") ;;
		esac
		shift
	done
	local session manager tool pkg
	session="$(_shell::screen::session)"
	manager="$(shell::package::manager)"
	if [ "${#want[@]}" -eq 0 ]; then
		case "$session" in
		x11) want=(maim slop xdotool xrandr xclip import) ;;
		wayland) want=(grim slurp wl-copy jq import) ;;
		macos) want=(import) ;;
		*)
			shell::logger::error "No display session: say which tools to install, for example: shell::screen::install maim slop"
			return "$RETURN_INVALID"
			;;
		esac
	fi
	local -a pkgs=()
	for tool in "${want[@]}"; do
		case "$tool" in
		*[!A-Za-z0-9._+-]* | -*)
			shell::logger::error "Invalid tool name: $tool"
			return "$RETURN_INVALID"
			;;
		esac
		command -v "$tool" >/dev/null 2>&1 && continue
		pkg="$(_shell::screen::package "$tool" "$manager")"
		pkgs+=("$pkg")
	done
	if [ "${#pkgs[@]}" -eq 0 ]; then
		_shell::screen::ok "Everything is already installed"
		return "$RETURN_SUCCESS"
	fi
	_shell::screen::say "Missing: ${pkgs[*]} (package manager: $manager)"
	if [ "$dry" = "true" ]; then
		shell::package::install -n "${pkgs[@]}"
		return $?
	fi
	if [ "$yes" != "true" ] && ! shell::ask::accept "Install ${pkgs[*]}?"; then
		_shell::screen::say "Nothing was installed"
		return "$RETURN_CANCELLED"
	fi
	shell::package::install "${pkgs[@]}" || return "$RETURN_FAILURE"
}
