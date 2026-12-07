#!/usr/bin/env bash
# @file screen/capture.sh
# @brief Take screenshots: full screen, a region, a window, a monitor.
# @description
#   `shell::screen::capture` picks the mode (a menu when none is given); `::full`, `::region`, `::window`
#   and `::monitor` do one each. All of them take the same options (output, format, quality, delay, cursor,
#   clipboard, backend, dry run) and share one pipeline:
#
#     1. validate the options and the session, choose the backend tool, check its helper programs;
#     2. count down the delay, run the interactive selector (slop, slurp, xdotool) when one is needed;
#     3. capture a PNG into a private temporary directory;
#     4. convert to JPG or WebP when asked, move the file into place without overwriting anything;
#     5. optionally copy the PNG to the clipboard; print the final path on stdout.
#
#   stdout carries the path and nothing else; every message goes to stderr, so `path="$(shell::screen::capture::full)"`
#   works. A cancelled selection (Esc) is not an error: nothing is written and the exit status is 0. The pipeline
#   runs in a subshell with its own traps, so Ctrl+C removes the temporary files and never touches the traps of
#   your shell.

# @internal
# @description Print the help of one capture mode.
# @arg $1 string Mode: full, region, window, monitor.
# @exitcode 0 Always.
_shell::screen::capture::help() {
	local mode="$1"
	shell::logger::reset_options
	case "$mode" in
	full) shell::logger::info "Capture the whole screen (all monitors), or one monitor with --monitor" ;;
	region) shell::logger::info "Capture a rectangle: drag it with the mouse, or give x,y,width,height" ;;
	window) shell::logger::info "Capture a window: click it, or give its id, title or application" ;;
	monitor) shell::logger::info "Capture one monitor, by index or name (a picker when none is given)" ;;
	esac
	shell::logger::usage "shell::screen::capture::$mode [options]$([ "$mode" = "monitor" ] && printf ' [index|name]')"
	case "$mode" in
	full) shell::logger::option "-m, --monitor <index|name>" "Capture only that monitor" ;;
	region) shell::logger::option "-g, --geometry <x,y,w,h>" "Capture this region instead of selecting one" ;;
	window)
		shell::logger::option "--id <id>" "Window id (decimal or 0x<hex>)"
		shell::logger::option "--title <text>" "First visible window whose title contains the text (X11, sway, Hyprland)"
		shell::logger::option "--app <text>" "First visible window of this application (X11, sway, Hyprland)"
		;;
	monitor)
		shell::logger::option "--index <n>" "Monitor number, from 1"
		shell::logger::option "--name <name>" "Monitor name, as in shell::screen::monitor::list"
		;;
	esac
	shell::logger::option "-o, --output <file|dir>" "File, or directory (created if missing). Default: the configured directory"
	shell::logger::option "-f, --format <png|jpg|webp>" "Image format (default: the extension of --output, else the configured one)"
	shell::logger::option "-q, --quality <1-100>" "Quality for jpg and webp"
	shell::logger::option "-d, --delay <seconds>" "Wait, with a countdown on stderr, before capturing"
	shell::logger::option "--cursor | --no-cursor" "Include or hide the mouse cursor (where the tool can)"
	shell::logger::option "-c, --clipboard" "Also copy the image to the clipboard"
	shell::logger::option "--copy-only" "Copy to the clipboard only; no file is kept"
	shell::logger::option "--force" "Overwrite an existing output file"
	shell::logger::option "--resize <50%|WxH|max:N>" "Resize the saved image (the capture is kept at its size in the clipboard)"
	shell::logger::option "--compress" "Compress the saved image (lossless for PNG when possible, else --quality)"
	shell::logger::option "--preview | --no-preview" "Show the image in the terminal afterwards (default: the 'preview' setting)"
	shell::logger::option "--annotate" "Open an annotation tool on the saved image afterwards (a new -annotated file)"
	shell::logger::option "--open" "Open the saved image in the system viewer afterwards"
	shell::logger::option "-b, --backend <tool>" "Use this tool (see shell::screen::doctor)"
	shell::logger::option "-n, --dry-run" "Print the exact commands instead of capturing"
	shell::logger::option "-h, --help" "Display this help message"
	shell::logger::example "shell::screen::capture::$mode"
	shell::logger::example "shell::screen::capture::$mode -d 3 -o ~/Pictures/shots/"
}

# @internal
# @description Check that the nearest existing parent of an output path can be written, without creating anything.
# @arg $1 string Output given by the user (file or directory), or empty for the default directory.
# @exitcode 0 Writable.
# @exitcode 6 Not writable.
_shell::screen::capture::precheck_dir() {
	local out="$1" dir
	if [ -z "$out" ]; then
		dir="$(_shell::screen::default_dir)"
	else
		case "$out" in
		*/) dir="${out%/}" ;;
		*)
			if [ -d "$out" ]; then
				dir="$out"
			else
				case "$out" in
				*/*) dir="${out%/*}" ;;
				*) dir="." ;;
				esac
			fi
			;;
		esac
		[ -n "$dir" ] || dir="/"
	fi
	case "$dir" in
	/*) ;;
	.) dir="$PWD" ;;
	*) dir="$PWD/${dir#./}" ;;
	esac
	while [ ! -d "$dir" ] && [ "$dir" != "/" ]; do
		dir="${dir%/*}"
		[ -n "$dir" ] || dir="/"
	done
	if [ ! -w "$dir" ]; then
		shell::logger::error "The output directory is not writable: $dir"
		return "$RETURN_PERMISSION_DENIED"
	fi
}

# @internal
# @description The part of the capture that runs inside the subshell of `_shell::screen::capture::run`: countdown,
#   selection, the capture command, the check of its result, conversion, installation, clipboard and the final path.
#   It reads the variables of its caller (dynamic scope: mode, kind, target, key, tool, session, out, fmt, ...), which
#   keeps the argument list of the pipeline short; it only ever runs in that subshell, so its changes never leak.
# @stdout The final file path.
# @exitcode 0 Captured, copied, or cancelled by the user.
# @exitcode 1 The capture failed or produced no image.
# @exitcode 2 The selection is not usable.
# @exitcode 3 A converter is missing.
# @exitcode 4 The tool cannot do this capture.
_shell::screen::capture::pipeline() {
	[ "$delay" -gt 0 ] && _shell::screen::countdown "$delay"

	local raw="$work/capture.png" cline sel_out src_rc=0 errfile="$work/err" final fpath ffmt cfile
	local -a cmd=()
	if [ "$selector_external" = "true" ]; then
		sel_out="$(_shell::screen::backend::call "$key" select "$sel_what" "$title" "$app")"
		src_rc=$?
		if [ "$src_rc" -eq "$RETURN_CANCELLED" ] || { [ "$src_rc" -eq 0 ] && [ -z "$sel_out" ]; }; then
			_shell::screen::say "Selection cancelled; nothing captured"
			return "$RETURN_SUCCESS"
		fi
		[ "$src_rc" -eq 0 ] || return "$src_rc"
		if [ "$sel_what" = "region" ] || [ "$session" = "wayland" ]; then
			_shell::screen::valid::geometry "$sel_out" || return "$RETURN_INVALID"
			kind="region"
		else
			_shell::screen::valid::window_id "$sel_out" || return "$RETURN_INVALID"
			kind="window"
		fi
		target="$sel_out"
	fi

	while IFS= read -r cline; do
		cmd+=("$cline")
	done < <(_shell::screen::backend::call "$key" argv "$kind" "$raw" "$cursor" "$target" "$mname" "$midx")
	if [ "${#cmd[@]}" -eq 0 ]; then
		shell::logger::error "$tool cannot do '$cap'"
		return "$RETURN_NOT_SUPPORTED"
	fi
	shell::logger::debug "capture: $(_shell::screen::quote "${cmd[@]}")" >&2
	"${cmd[@]}" >/dev/null 2>"$errfile"
	src_rc=$?
	if [ "$src_rc" -ne 0 ] || [ ! -s "$raw" ]; then
		# A tool that does its own selection writes no image when the user cancels, with no error text.
		if [ ! -s "$raw" ] && [ -n "$sel_what" ] && [ "$selector_external" != "true" ] &&
			! grep -qiE 'could not|cannot|permission|denied|error|fail' "$errfile" 2>/dev/null; then
			_shell::screen::say "Selection cancelled; nothing captured"
			return "$RETURN_SUCCESS"
		fi
		[ -s "$errfile" ] && shell::logger::debug "$tool said: $(head -c 400 "$errfile")" >&2
		if [ "$session" = "macos" ]; then
			shell::logger::error "The capture failed or is empty. macOS needs the Screen Recording permission for your terminal app: System Settings > Privacy & Security > Screen Recording, enable it, then restart the terminal."
		elif [ "$src_rc" -ne 0 ]; then
			shell::logger::error "$tool failed (exit $src_rc)"
		else
			shell::logger::error "$tool exited normally but wrote no image"
		fi
		return "$RETURN_FAILURE"
	fi
	if [ "$session" = "macos" ] && [ "$(wc -c <"$raw" | tr -d ' ')" -lt "$SHELL_SCREEN_MIN_BYTES" ]; then
		shell::logger::warn "The image is tiny: if it is blank, give your terminal app the Screen Recording permission (System Settings > Privacy & Security > Screen Recording)." >&2
	fi

	if [ "$clip" = "only" ]; then
		_shell::screen::clip::copy "$raw" "$session" false || {
			shell::logger::error "Could not copy the image to the clipboard"
			return "$RETURN_FAILURE"
		}
		_shell::screen::ok "Copied to the clipboard (no file kept)"
		return "$RETURN_SUCCESS"
	fi

	final="$(_shell::screen::dest "$out" "$fmt" "$mode" "$label" "$force" create)" || return $?
	fpath="$(printf '%s\n' "$final" | sed -n '1p')"
	ffmt="$(printf '%s\n' "$final" | sed -n '2p')"
	cfile="$raw"
	if [ "$ffmt" != "png" ]; then
		cfile="$work/converted.$ffmt"
		_shell::screen::convert_png "$raw" "$cfile" "$ffmt" "$quality" || return $?
	fi
	local ctool csize osize
	if [ -n "$resize_sk" ]; then
		if _shell::screen::image::resize_run "$cfile" "$work/resized.$ffmt" "$ffmt" "$resize_sk" "$resize_a" "$resize_b" false false; then
			cfile="$work/resized.$ffmt"
		else
			shell::logger::warn "Could not resize the image; it is saved at its original size" >&2
		fi
	fi
	if [ "$do_compress" = "true" ]; then
		if ctool="$(_shell::screen::image::compress_run "$cfile" "$work/compressed.$ffmt" "$ffmt" "$quality" false false false)"; then
			csize="$(_shell::screen::bytes "$work/compressed.$ffmt")"
			osize="$(_shell::screen::bytes "$cfile")"
			if [ "${csize:-0}" -gt 0 ] && [ "${csize:-0}" -lt "${osize:-0}" ]; then
				_shell::screen::image::report "$osize" "$csize" "Compressed with $ctool" >&2
				cfile="$work/compressed.$ffmt"
			else
				_shell::screen::say "$ctool could not make the image smaller; it is saved as is"
			fi
		else
			shell::logger::warn "Could not compress the image; it is saved as is" >&2
		fi
	fi
	_shell::screen::install_file "$cfile" "$fpath" "$force" || return $?
	_shell::screen::history::add "$fpath" "$mode" "$key" "$ffmt" || shell::logger::warn "The screenshot was saved but could not be added to the history" >&2
	if [ "$clip" = "also" ]; then
		_shell::screen::clip::copy "$raw" "$session" false || shell::logger::warn "The file was saved, but copying it to the clipboard failed" >&2
	fi
	_shell::screen::ok "Saved $fpath" >&2
	if [ "$do_preview" = "on" ]; then
		shell::screen::preview "$fpath" >&2 || shell::logger::warn "No preview is possible here (see: shell::screen::preview --help)" >&2
	fi
	if [ "$do_open" = "true" ]; then
		_shell::screen::open_file "$fpath" false >&2 || true
	fi
	if [ "$do_annotate" = "true" ]; then
		shell::screen::annotate --interactive "$fpath" >&2 || shell::logger::warn "The annotation tool could not be used; the screenshot is saved as is" >&2
	fi
	printf '%s\n' "$fpath"
	return "$RETURN_SUCCESS"
}

# @internal
# @description The capture pipeline shared by the four modes (see the file header). Parses the options, validates
#   them, chooses the backend and runs the capture in a subshell with its own cleanup traps.
# @arg $1 string Mode: full, region, window or monitor.
# @arg $@ string Options (see `shell::screen::capture::<mode> --help`).
# @stdout The final file path (not with --copy-only or --dry-run).
# @exitcode 0 Captured, copied, dry run, or the selection was cancelled.
# @exitcode 1 The capture failed or produced no image.
# @exitcode 2 Invalid option or value.
# @exitcode 3 A backend or helper program is missing.
# @exitcode 4 No display, or the platform cannot do this.
# @exitcode 6 The output location is not writable.
# @exitcode 7 The explicit output file exists (use --force).
# @example
#   _shell::screen::capture::run full -d 3
#
_shell::screen::capture::run() {
	local mode="$1"
	shift
	local out="" fmt="" quality="" delay="" cursor="" clip="" force="false" backend="" dry="false"
	local geometry="" wid="" title="" app="" msel=""
	local resize="" do_compress="false" do_annotate="false" do_preview="" do_open="false"
	while [ "$#" -gt 0 ]; do
		case "$1" in
		-h | --help)
			_shell::screen::capture::help "$mode"
			return "$RETURN_SUCCESS"
			;;
		-o | --output | -f | --format | -q | --quality | -d | --delay | -b | --backend | -g | --geometry | --id | --title | --app | -m | --monitor | --index | --name | --resize)
			if [ "$#" -lt 2 ]; then
				shell::logger::error "Option $1 needs a value"
				return "$RETURN_INVALID"
			fi
			case "$1" in
			-o | --output) out="$2" ;;
			-f | --format) fmt="$2" ;;
			-q | --quality) quality="$2" ;;
			-d | --delay) delay="$2" ;;
			-b | --backend) backend="$2" ;;
			-g | --geometry) geometry="$2" ;;
			--id) wid="$2" ;;
			--title) title="$2" ;;
			--app) app="$2" ;;
			-m | --monitor | --index | --name) msel="$2" ;;
			--resize) resize="$2" ;;
			esac
			shift 2
			continue
			;;
		--cursor) cursor="on" ;;
		--no-cursor) cursor="off" ;;
		-c | --clipboard) clip="also" ;;
		--copy-only) clip="only" ;;
		--no-clipboard) clip="off" ;;
		--force) force="true" ;;
		--compress) do_compress="true" ;;
		--annotate) do_annotate="true" ;;
		--preview) do_preview="on" ;;
		--no-preview) do_preview="off" ;;
		--open) do_open="true" ;;
		-n | --dry-run) dry="true" ;;
		--)
			shift
			break
			;;
		-*)
			shell::logger::error "Unknown option: $1 (see shell::screen::capture::$mode --help)"
			return "$RETURN_INVALID"
			;;
		*)
			if [ "$mode" = "monitor" ] && [ -z "$msel" ]; then
				msel="$1"
			else
				shell::logger::error "Unexpected argument: $1"
				return "$RETURN_INVALID"
			fi
			;;
		esac
		shift
	done

	# --- defaults from the saved settings, then validation -------------------
	[ -n "$quality" ] || quality="$(_shell::screen::config::get quality)"
	[ -n "$delay" ] || delay="$(_shell::screen::config::get delay)"
	[ -n "$cursor" ] || cursor="$(_shell::screen::config::get cursor)"
	[ -n "$clip" ] || clip="$(_shell::screen::config::get clipboard)"
	if [ -z "$backend" ]; then
		backend="$(_shell::screen::config::get backend)"
		[ "$backend" = "auto" ] && backend=""
	fi
	[ -z "$fmt" ] || fmt="$(_shell::screen::valid::format "$fmt")" || return $?
	local resize_sk="" resize_a="" resize_b="" spec
	if [ -n "$resize" ]; then
		spec="$(_shell::screen::image::parse_spec "$resize")" || return $?
		resize_sk="$(printf '%s' "$spec" | cut -f1)"
		resize_a="$(printf '%s' "$spec" | cut -f2)"
		resize_b="$(printf '%s' "$spec" | cut -f3)"
	fi
	[ -n "$do_preview" ] || do_preview="$(_shell::screen::config::get preview)"
	if [ "$clip" = "only" ] && { [ -n "$resize" ] || [ "$do_compress" = "true" ] || [ "$do_annotate" = "true" ] || [ "$do_open" = "true" ]; }; then
		_shell::screen::say "--resize, --compress, --annotate and --open need a file and are ignored with --copy-only"
		resize="" resize_sk="" do_compress="false" do_annotate="false" do_open="false"
	fi
	_shell::screen::valid::quality "$quality" || return $?
	_shell::screen::valid::delay "$delay" || return $?
	if [ -n "$out" ]; then
		_shell::screen::valid::path "$out" || return $?
	fi
	[ "$mode" = "region" ] && [ -n "$geometry" ] && { _shell::screen::valid::geometry "$geometry" || return $?; }
	[ -n "$wid" ] && { _shell::screen::valid::window_id "$wid" || return $?; }
	if [ "$mode" = "full" ] && [ -n "$msel" ]; then
		mode="monitor"
	fi

	local session
	session="$(_shell::screen::session)"
	_shell::screen::require_display "$session" || return $?

	# --- what to capture, and with which tool --------------------------------
	local kind cap tool key mrec="" mname="" midx="" mgeom="" target="" label="all"
	case "$mode" in
	full)
		kind="full"
		cap="full"
		;;
	region)
		if [ -n "$geometry" ]; then
			kind="region"
			cap="region"
			target="$geometry"
		else
			kind="region_select"
			cap="region_select"
		fi
		;;
	window)
		if [ -n "$wid" ]; then
			kind="window"
			cap="window"
			target="$wid"
		else
			kind="window_select"
			cap="window_select"
		fi
		;;
	monitor)
		kind="monitor"
		cap="monitor"
		if [ -z "$msel" ]; then
			if [ -t 0 ] && [ -t 2 ]; then
				mrec="$(_shell::screen::monitor::pick "$session")" || {
					local prc=$?
					[ "$prc" -eq "$RETURN_CANCELLED" ] && {
						_shell::screen::say "No monitor chosen; nothing captured"
						return "$RETURN_SUCCESS"
					}
					return "$prc"
				}
			else
				shell::logger::error "Name the monitor (index or name); see shell::screen::monitor::list"
				return "$RETURN_INVALID"
			fi
		else
			mrec="$(_shell::screen::monitor::resolve "$session" "$msel")" || return $?
		fi
		midx="$(printf '%s\n' "$mrec" | cut -f1)"
		mname="$(printf '%s\n' "$mrec" | cut -f2)"
		mgeom="$(_shell::screen::monitor::geometry "$mrec")"
		label="$midx"
		target="$mgeom"
		;;
	esac

	tool="$(_shell::screen::pick "$session" "$cap" "$backend" "$dry")" || return $?
	key="$(_shell::screen::tool::key "$tool")"
	_shell::screen::helpers_ok "$tool" "$cap" "$dry" || return $?
	if [ "$mode" = "monitor" ] && [ "$tool" = "maim" ] && [ -z "$mgeom" ]; then
		shell::logger::error "The position of monitor '$mname' is unknown, so maim cannot capture it. Try --backend scrot or import with a region."
		return "$RETURN_NOT_SUPPORTED"
	fi
	# A window chosen by title or application on X11 becomes an id now, before the delay.
	local find_by=""
	if [ "$mode" = "window" ] && [ -n "$title$app" ] && [ "$session" = "x11" ]; then
		if [ -n "$title" ]; then find_by="title"; else find_by="app"; fi
		if [ "$dry" != "true" ]; then
			target="$(_shell::screen::x11::find_window "$find_by" "${title:-$app}")" || return $?
			kind="window"
			cap="window"
			tool="$(_shell::screen::pick "$session" window "$backend" "$dry")" || return $?
			key="$(_shell::screen::tool::key "$tool")"
		fi
	elif [ "$mode" = "window" ] && [ -n "$title$app" ] && [ "$session" = "macos" ]; then
		shell::logger::error "macOS cannot select a window by title or application from the shell: click it (no option) or pass --id <window id>"
		return "$RETURN_NOT_SUPPORTED"
	fi

	# The selector runs for a tool that selects through another program (maim+slop, grim+slurp).
	local sel_what="" selector_external="false"
	case "$kind" in
	region_select) sel_what="region" ;;
	window_select) sel_what="window" ;;
	esac
	if [ -n "$sel_what" ] && _shell::screen::backend::call "$key" selects "$sel_what"; then
		selector_external="true"
	fi

	# Where it will go: checked now (so a bad path fails before any waiting), created after the capture.
	local pre dest_path="" dest_fmt=""
	if [ "$clip" != "only" ]; then
		_shell::screen::capture::precheck_dir "$out" || return $?
		pre="$(_shell::screen::dest_check "$out" "$fmt" "$mode" "$label" "$force")" || return $?
		dest_fmt="$(printf '%s\n' "$pre" | sed -n '2p')"
	fi

	# --- dry run: show the exact commands ------------------------------------
	if [ "$dry" = "true" ]; then
		local -a dcmd=()
		local dline sample_target="$target"
		if [ "$selector_external" = "true" ]; then
			shell::logger::command_clip "$(_shell::screen::backend::call "$key" select_show "$sel_what")"
			if [ "$sel_what" = "region" ]; then
				sample_target="100,100,400,300"
				kind="region"
			elif [ "$session" = "x11" ]; then
				sample_target="0x1234567"
				kind="window"
			else
				sample_target="100,100,400,300"
				kind="region"
			fi
			_shell::screen::say "The selection above replaces the sample target $sample_target in the next command"
		fi
		while IFS= read -r dline; do
			dcmd+=("$dline")
		done < <(_shell::screen::backend::call "$key" argv "$kind" "<tmp>/capture.png" "$cursor" "$sample_target" "$mname" "$midx")
		if [ "${#dcmd[@]}" -eq 0 ]; then
			shell::logger::error "$tool cannot do '$cap'"
			return "$RETURN_NOT_SUPPORTED"
		fi
		shell::logger::command_clip "$(_shell::screen::quote "${dcmd[@]}")"
		[ "${delay:-0}" -gt 0 ] && _shell::screen::say "A ${delay}s countdown would run first"
		[ -n "$dest_fmt" ] && [ "$dest_fmt" != "png" ] && _shell::screen::say "The PNG would then be converted to $dest_fmt (quality $quality)"
		[ -z "$resize_sk" ] || _shell::screen::say "The saved image would then be resized ($resize)"
		[ "$do_compress" != "true" ] || _shell::screen::say "The saved image would then be compressed"
		[ "$clip" != "off" ] && _shell::screen::say "The PNG would be copied to the clipboard ($clip)"
		[ "$do_preview" != "on" ] || _shell::screen::say "The image would then be previewed in the terminal"
		[ "$do_annotate" != "true" ] || _shell::screen::say "An annotation tool would then open on the saved image"
		[ "$do_open" != "true" ] || _shell::screen::say "The saved image would then open in the system viewer"
		return "$RETURN_SUCCESS"
	fi

	# --- the capture itself, in a subshell with its own traps ----------------
	local work rc
	work="$(umask 077 && mktemp -d "$(shell::os::temp_dir)/shell-screen.XXXXXX")" || {
		shell::logger::error "Cannot create a temporary directory"
		return "$RETURN_FAILURE"
	}
	(
		trap 'rm -rf -- "$work"; exit 130' INT
		trap 'rm -rf -- "$work"; exit 143' TERM HUP
		trap 'rm -rf -- "$work"' EXIT
		umask 077
		_shell::screen::capture::pipeline
	)
	rc=$?
	rm -rf -- "$work"
	return "$rc"
}

# @description Take a screenshot; with no mode it asks which kind.
#   Modes: `full`, `region`, `window`, `monitor` (the same as the `::full`, `::region`, `::window` and `::monitor`
#   functions). With no mode on a terminal an fzf menu asks; in a script (no terminal) it captures the full screen.
#   The final path is printed on stdout; messages go to stderr.
# @option -h | --help Show help and return.
# @arg $1 string Optional mode: full, region, window or monitor.
# @arg $@ string Options of the mode (see `shell::screen::capture::full --help`).
# @stdout The file path.
# @exitcode 0 Captured, or cancelled by the user.
# @exitcode 2 Invalid option or value.
# @exitcode 3 A backend or helper program is missing.
# @exitcode 4 No display.
# @example
#   shell::screen::capture
#   shell::screen::capture region -d 3
#   path="$(shell::screen::capture full -o ~/Pictures/shots/)"
#
shell::screen::capture() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Take a screenshot: full screen, region, window or monitor"
		shell::logger::usage "shell::screen::capture [full|region|window|monitor] [options]"
		shell::logger::item "full" "the whole screen (all monitors)"
		shell::logger::item "region" "drag a rectangle (or --geometry x,y,w,h)"
		shell::logger::item "window" "click a window (or --id, --title, --app)"
		shell::logger::item "monitor" "one monitor by index or name"
		shell::logger::option "-h, --help" "Display this help message (use '<mode> --help' for the options)"
		shell::logger::example "shell::screen::capture region -d 3"
		return "$RETURN_SUCCESS"
	fi
	local mode="${1-}" choice
	case "$mode" in
	full | region | window | monitor)
		shift
		_shell::screen::capture::run "$mode" "$@"
		return $?
		;;
	esac
	if [ -t 0 ] && [ -t 2 ] && [ "$#" -eq 0 ]; then
		choice="$(printf '%s\n' full region window monitor | shell::fzf::select --prompt="Capture: ")" || {
			_shell::screen::say "Nothing chosen; nothing captured"
			return "$RETURN_SUCCESS"
		}
		_shell::screen::capture::run "$choice"
		return $?
	fi
	_shell::screen::capture::run full "$@"
}

# @description Capture the whole screen (all monitors), or one monitor with `--monitor`.
# @option -h | --help Show help and return.
# @option -m | --monitor <index|name> Capture only that monitor.
# @option -o | --output <file|dir> Where to save (file or directory).
# @option -f | --format <png|jpg|webp> Image format.
# @option -q | --quality <1-100> Quality for jpg and webp.
# @option -d | --delay <seconds> Wait, with a countdown on stderr.
# @option --cursor | --no-cursor Include or hide the cursor.
# @option -c | --clipboard Also copy to the clipboard.
# @option --copy-only Copy to the clipboard only.
# @option --force Overwrite an existing output file.
# @option -b | --backend <tool> Use this capture tool.
# @option -n | --dry-run Print the commands instead of capturing.
# @stdout The file path.
# @exitcode 0 Captured.
# @exitcode 2 Invalid option or value.
# @exitcode 3 A backend is missing.
# @exitcode 4 No display.
# @example
#   shell::screen::capture::full
#   shell::screen::capture::full --copy-only
#
shell::screen::capture::full() {
	_shell::screen::capture::run full "$@"
}

# @description Capture a rectangle: drag it with the mouse, or give `x,y,width,height`.
#   Esc cancels cleanly: nothing is written and the exit status is 0.
# @option -h | --help Show help and return.
# @option -g | --geometry <x,y,w,h> Capture this region without selecting.
# @option -o | --output <file|dir> Where to save.
# @option -f | --format <png|jpg|webp> Image format.
# @option -q | --quality <1-100> Quality for jpg and webp.
# @option -d | --delay <seconds> Wait before the selection starts.
# @option -c | --clipboard Also copy to the clipboard.
# @option --copy-only Copy to the clipboard only.
# @option --force Overwrite an existing output file.
# @option -b | --backend <tool> Use this capture tool.
# @option -n | --dry-run Print the commands instead of capturing.
# @stdout The file path.
# @exitcode 0 Captured, or the selection was cancelled.
# @exitcode 2 Invalid option, or a zero-sized or malformed region.
# @exitcode 3 A backend or helper (slop, slurp) is missing.
# @exitcode 4 No display.
# @example
#   shell::screen::capture::region
#   shell::screen::capture::region -g 0,0,800,600 -o /tmp/corner.png
#
shell::screen::capture::region() {
	_shell::screen::capture::run region "$@"
}

# @description Capture a window: click it, or give its id, title or application.
#   Selecting by title or application works on X11 (xdotool), sway and Hyprland (jq); macOS accepts a click or
#   `--id` (a CGWindowID). GNOME and KDE on Wayland capture through their own tools (spectacle: the active window).
# @option -h | --help Show help and return.
# @option --id <id> Window id.
# @option --title <text> Window whose title contains the text.
# @option --app <text> Window of this application.
# @option -o | --output <file|dir> Where to save.
# @option -f | --format <png|jpg|webp> Image format.
# @option -q | --quality <1-100> Quality for jpg and webp.
# @option -d | --delay <seconds> Wait before the selection starts.
# @option -c | --clipboard Also copy to the clipboard.
# @option --copy-only Copy to the clipboard only.
# @option --force Overwrite an existing output file.
# @option -b | --backend <tool> Use this capture tool.
# @option -n | --dry-run Print the commands instead of capturing.
# @stdout The file path.
# @exitcode 0 Captured, or the selection was cancelled.
# @exitcode 2 Invalid option or value.
# @exitcode 3 A backend, helper or matching window is missing.
# @exitcode 4 No display, or the platform cannot do this.
# @example
#   shell::screen::capture::window
#   shell::screen::capture::window --title "Firefox" -d 2
#
shell::screen::capture::window() {
	_shell::screen::capture::run window "$@"
}

# @description Capture one monitor, by index or name; without one a picker (fzf) asks.
# @option -h | --help Show help and return.
# @option --index <n> Monitor number, from 1.
# @option --name <name> Monitor name.
# @option -o | --output <file|dir> Where to save.
# @option -f | --format <png|jpg|webp> Image format.
# @option -q | --quality <1-100> Quality for jpg and webp.
# @option -d | --delay <seconds> Wait before capturing.
# @option --cursor | --no-cursor Include or hide the cursor.
# @option -c | --clipboard Also copy to the clipboard.
# @option --copy-only Copy to the clipboard only.
# @option --force Overwrite an existing output file.
# @option -b | --backend <tool> Use this capture tool.
# @option -n | --dry-run Print the commands instead of capturing.
# @arg $1 string Optional monitor index or name.
# @stdout The file path.
# @exitcode 0 Captured, or the picker was cancelled.
# @exitcode 2 Invalid option, or the index or name does not exist.
# @exitcode 3 Monitors cannot be listed, or a backend is missing.
# @exitcode 4 No display.
# @example
#   shell::screen::capture::monitor 2
#   shell::screen::capture::monitor HDMI-1 -o ~/Pictures/
#
shell::screen::capture::monitor() {
	_shell::screen::capture::run monitor "$@"
}
