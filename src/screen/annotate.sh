#!/usr/bin/env bash
# @file screen/annotate.sh
# @brief Annotate screenshots: rectangle, arrow, highlight, text, blur and pixelate; or open an annotation tool.
# @description
#   Scripted mode needs no GUI: the operations are given on the command line, applied in the order written, and drawn with
#   ImageMagick (`magick` or `convert`). Style options (`--color`, `--thickness`, `--opacity`, `--font-size`) apply to the
#   operations that FOLLOW them, so one call can mix styles. The result is a new file (`<name>-annotated.<ext>`); the
#   original is kept unless `--in-place` is given (then `<name>.<ext>.bak` is made first).
#
#   Interactive mode (`--interactive`) is honest about what a terminal can do: it launches an installed annotation tool
#   (swappy or satty on Linux, Preview on macOS) on a copy of the image, and says so when none is installed.
#
#   Security: the text and the file names you give are untrusted. The image is copied to a private temporary directory
#   under a fixed name and addressed with an explicit format prefix (`png:`), so `msl:`, `ephemeral:`, `label:`, `[0]` and
#   `%d` in a name are never interpreted. Text goes to `-annotate` as one argument with a leading `@` neutralised (a leading
#   `@` would make ImageMagick read a file), `%` doubled (no `%[...]` escapes), backslashes doubled and control characters
#   removed. Numbers and colours are validated; colour names come from a fixed list.

# @internal
# @description Normalise a colour to `#RRGGBB`: a name (red, green, blue, yellow, orange, magenta, cyan, black, white, gray)
#   or `#RGB` / `#RRGGBB`.
# @arg $1 string Colour.
# @stdout `#rrggbb`.
# @exitcode 0 Valid.
# @exitcode 2 Not a colour.
_shell::screen::annotate::color() {
	local c
	c="$(printf '%s' "${1-}" | tr '[:upper:]' '[:lower:]')"
	case "$c" in
	red) printf '#ff0000\n' ;;
	green) printf '#00c800\n' ;;
	blue) printf '#0050ff\n' ;;
	yellow) printf '#ffeb00\n' ;;
	orange) printf '#ff8c00\n' ;;
	magenta) printf '#ff00ff\n' ;;
	cyan) printf '#00e5ff\n' ;;
	black) printf '#000000\n' ;;
	white) printf '#ffffff\n' ;;
	gray | grey) printf '#808080\n' ;;
	\#[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]) printf '%s\n' "$c" ;;
	\#[0-9a-f][0-9a-f][0-9a-f]) printf '#%s%s%s%s%s%s\n' "${c:1:1}" "${c:1:1}" "${c:2:1}" "${c:2:1}" "${c:3:1}" "${c:3:1}" ;;
	*)
		shell::logger::error "Invalid colour '${1-}': use red, green, blue, yellow, orange, magenta, cyan, black, white, gray, #RGB or #RRGGBB"
		return "$RETURN_INVALID"
		;;
	esac
}

# @internal
# @description Print a colour with an opacity as ImageMagick's `#RRGGBBAA`.
# @arg $1 string `#rrggbb`.
# @arg $2 string Opacity 0-100.
# @stdout `#rrggbbaa`.
# @exitcode 0 Always.
_shell::screen::annotate::rgba() {
	printf '%s%02x\n' "$1" "$(($2 * 255 / 100))"
}

# @internal
# @description Make user text safe for `-annotate`: control characters removed, backslash and `%` doubled, a leading `@`
#   neutralised with a space, length limited to 300 characters.
# @arg $1 string The text.
# @stdout The safe text.
# @exitcode 0 Usable.
# @exitcode 2 Empty or too long.
_shell::screen::annotate::text_safe() {
	local t
	t="$(printf '%s' "${1-}" | tr -d '\000-\037\177' | sed 's/\\/\\\\/g; s/%/%%/g')"
	if [ -z "$t" ] || [ "${#t}" -gt 300 ]; then
		shell::logger::error "The text must have 1 to 300 printable characters"
		return "$RETURN_INVALID"
	fi
	case "$t" in
	@*) t=" $t" ;;
	esac
	printf '%s\n' "$t"
}

# @internal
# @description Compute an arrow: the point where the line ends (just behind the head) and the three points of the head.
#   awk does the trigonometry (bash 3.2 has no floating point).
# @arg $1 string x1.
# @arg $2 string y1.
# @arg $3 string x2 (the tip).
# @arg $4 string y2 (the tip).
# @arg $5 string Line thickness.
# @stdout `bx,by tipx,tipy h1x,h1y h2x,h2y`.
# @exitcode 0 Computed.
# @exitcode 2 The start and the tip are the same point.
_shell::screen::annotate::arrow() {
	awk -v x1="$1" -v y1="$2" -v x2="$3" -v y2="$4" -v t="$5" '
		function rnd(v) { return int(v < 0 ? v - 0.5 : v + 0.5) }
		BEGIN {
			dx = x2 - x1; dy = y2 - y1; len = sqrt(dx * dx + dy * dy)
			if (len < 1) exit 1
			head = t * 4; if (head < 12) head = 12; if (head > len) head = len
			a = atan2(dy, dx); spread = 0.45
			bx = x2 - head * 0.85 * cos(a); by = y2 - head * 0.85 * sin(a)
			printf "%d,%d %d,%d %d,%d %d,%d\n", rnd(bx), rnd(by), x2, y2, rnd(x2 - head * cos(a - spread)), rnd(y2 - head * sin(a - spread)), rnd(x2 - head * cos(a + spread)), rnd(y2 - head * sin(a + spread))
		}'
}

# @internal
# @description Turn the parsed operations into ImageMagick arguments, one per line. Each operation record is
#   `kind<TAB>color<TAB>thickness<TAB>opacity<TAB>fontsize<TAB>numbers[<TAB>text]`.
# @arg $1 string One operation record.
# @stdout The arguments, one per line.
# @exitcode 0 Built.
# @exitcode 2 The operation is invalid.
_shell::screen::annotate::op_args() {
	local rec="$1" kind color thick opacity fsize nums text rest x y w h x1 y1 x2 y2 pts rgba
	local tab=$'\t'
	kind="${rec%%"$tab"*}"
	rest="${rec#*"$tab"}"
	color="${rest%%"$tab"*}"
	rest="${rest#*"$tab"}"
	thick="${rest%%"$tab"*}"
	rest="${rest#*"$tab"}"
	opacity="${rest%%"$tab"*}"
	rest="${rest#*"$tab"}"
	fsize="${rest%%"$tab"*}"
	rest="${rest#*"$tab"}"
	nums="${rest%%"$tab"*}"
	text=""
	case "$rest" in
	*"$tab"*) text="${rest#*"$tab"}" ;;
	esac
	rgba="$(_shell::screen::annotate::rgba "$color" "$opacity")"
	case "$kind" in
	rect | highlight | blur | pixelate)
		IFS=, read -r x y w h <<EOF_N
$nums
EOF_N
		x2=$((x + w - 1))
		y2=$((y + h - 1))
		;;
	arrow | text)
		IFS=, read -r x y x2 y2 <<EOF_N
$nums
EOF_N
		;;
	esac
	case "$kind" in
	rect) printf '%s\n' -fill none -stroke "$rgba" -strokewidth "$thick" -draw "rectangle $x,$y $x2,$y2" ;;
	highlight) printf '%s\n' -fill "$rgba" -stroke none -draw "rectangle $x,$y $x2,$y2" ;;
	arrow)
		pts="$(_shell::screen::annotate::arrow "$x" "$y" "$x2" "$y2" "$thick")" || {
			shell::logger::error "The arrow needs two different points"
			return "$RETURN_INVALID"
		}
		x1="${pts%% *}"
		pts="${pts#* }"
		printf '%s\n' -stroke "$rgba" -strokewidth "$thick" -fill "$rgba" -draw "line $x,$y $x1" -draw "polygon $pts"
		;;
	text)
		printf '%s\n' -stroke none -fill "$rgba" -pointsize "$fsize" -gravity NorthWest -annotate "+$x+$y" "$text" +gravity
		;;
	blur)
		printf '%s\n' '(' +clone -crop "${w}x${h}+${x}+${y}" +repage -blur 0x12 ')' -geometry "+${x}+${y}" -composite
		;;
	pixelate)
		printf '%s\n' '(' +clone -crop "${w}x${h}+${x}+${y}" +repage -scale 8% -scale "${w}x${h}!" ')' -geometry "+${x}+${y}" -composite
		;;
	esac
}

# @internal
# @description Check that a string holds N comma-separated non-negative integers.
# @arg $1 string The value.
# @arg $2 string N.
# @exitcode 0 Valid.
# @exitcode 2 Not valid.
_shell::screen::annotate::ints() {
	printf '%s\n' "${1-}" | awk -F, -v n="$2" 'NF == n { ok = 1; for (i = 1; i <= NF; i++) if ($i !~ /^[0-9]+$/ || length($i) > 6) ok = 0 } END { exit ok ? 0 : 1 }'
}

# @internal
# @description Launch an installed annotation tool on a copy of the image: swappy or satty (Linux), Preview (macOS).
# @arg $1 string The image to edit (a copy the tool may change or read).
# @arg $2 string Where the tool should write the annotated image.
# @arg $3 string "true" in dry-run mode.
# @exitcode 0 The tool ran (or the command was printed).
# @exitcode 3 No annotation tool is installed.
_shell::screen::annotate::interactive() {
	local in="$1" out="$2" dry="$3" session
	session="$(_shell::screen::session)"
	_shell::screen::require_display "$session" || return $?
	local -a cmd=()
	if command -v swappy >/dev/null 2>&1; then
		cmd=(swappy -f "$in" -o "$out")
	elif command -v satty >/dev/null 2>&1; then
		cmd=(satty --filename "$in" --output-filename "$out")
	elif [ "$session" = "macos" ] && command -v open >/dev/null 2>&1; then
		cmd=(open -W -a Preview "$out")
	elif [ "$dry" = "true" ]; then
		cmd=(swappy -f "$in" -o "$out")
	else
		shell::logger::error "No annotation tool found. Install one: swappy or satty (Linux: shell::screen::install swappy), or use Preview on macOS. Scripted annotation (--rect, --arrow, --text, ...) needs only ImageMagick."
		return "$RETURN_NOT_FOUND"
	fi
	if [ "$dry" = "true" ]; then
		shell::logger::command_clip "$(_shell::screen::quote "${cmd[@]}")"
		return "$RETURN_SUCCESS"
	fi
	if [ "${cmd[0]}" = "open" ]; then
		# Preview edits the file it opens: give it a copy, so the original stays untouched.
		cp -- "$in" "$out" || return "$RETURN_FAILURE"
		_shell::screen::say "Preview opens a copy. Use Tools > Annotate, then save and close the window."
	fi
	"${cmd[@]}"
}

# @internal
# @description The work of the scripted `shell::screen::annotate`: copy in, run ImageMagick with the operations, install.
#   Reads the caller's variables: abs, kind, magick, oplist, target, bak, force.
# @arg $1 string The temporary directory.
# @stdout The annotated file's path.
# @exitcode 0 Done.
# @exitcode 1 ImageMagick failed.
_shell::screen::annotate::job() {
	local work="$1" coder op line
	local -a cmd=()
	coder="$(_shell::screen::coder "$kind")"
	cp -- "$abs" "$work/in.$kind" || return "$RETURN_FAILURE"
	cmd=("$magick" "$coder:$work/in.$kind")
	while IFS= read -r op; do
		[ -n "$op" ] || continue
		while IFS= read -r line; do
			cmd+=("$line")
		done < <(_shell::screen::annotate::op_args "$op")
	done < <(printf '%s\n' "$oplist")
	cmd+=("$coder:$work/out.$kind")
	"${cmd[@]}" >/dev/null 2>&1
	if [ ! -s "$work/out.$kind" ]; then
		shell::logger::error "ImageMagick failed to annotate the image"
		return "$RETURN_FAILURE"
	fi
	_shell::screen::image::finish "$work/out.$kind" "$target" "$bak" "$force" "$abs" || return $?
	[ -z "$bak" ] || _shell::screen::say "Backup of the original: $bak"
	_shell::screen::ok "Annotated $(_shell::screen::image::dims "$target"): $target"
	printf '%s\n' "$target"
}

# @description Annotate an image: rectangle, arrow, highlight, text, blur or pixelate (scripted), or open an annotation tool.
#   Operations are applied in the order written; style options apply to the operations after them. Coordinates are pixels
#   from the top-left corner. The result is a new file (`-annotated`); the original is kept unless `--in-place`.
#   Turn the feature off with `shell::screen::config::set annotate off`.
# @option -h | --help Show help and return.
# @option --rect <x,y,w,h> Draw an outlined rectangle.
# @option --highlight <x,y,w,h> Fill a rectangle with a translucent colour (default opacity 40).
# @option --arrow <x1,y1,x2,y2> Draw an arrow from (x1,y1) to the tip at (x2,y2).
# @option --text <x,y,string> Write text with its top-left corner at (x,y); the string is everything after the second comma.
# @option --blur <x,y,w,h> Blur a region (hide secrets).
# @option --pixelate <x,y,w,h> Pixelate a region.
# @option --color <name|#hex> Colour of the following operations (default red).
# @option --thickness <1-50> Line width (default 3).
# @option --opacity <0-100> Opacity (default 100; 40 for --highlight).
# @option --font-size <6-400> Text size in points (default 24).
# @option --interactive Open an installed annotation tool (swappy, satty, or Preview on macOS) instead.
# @option -o | --output <file|dir> Where to write the result.
# @option --in-place Replace the original (a backup `.bak` is made first).
# @option --force Overwrite an existing `-o` file.
# @option -n | --dry-run Print the command instead of running it.
# @arg $1 string The image (PNG, JPG or WebP).
# @stdout The path of the annotated image.
# @exitcode 0 Annotated.
# @exitcode 2 Invalid option, coordinates, colour or file.
# @exitcode 3 ImageMagick (or an annotation tool, with --interactive) is missing.
# @exitcode 7 The explicit output exists.
# @example
#   shell::screen::annotate --rect 100,80,300,120 --color blue --text 110,60,Look here shot.png
#   shell::screen::annotate --blur 40,200,260,30 --arrow 500,300,380,230 shot.png
#
shell::screen::annotate() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Annotate an image: rectangle, arrow, highlight, text, blur, pixelate (a new file by default)"
		shell::logger::usage "shell::screen::annotate [style options] [operations] [-o out] [--in-place] [-n] <image>"
		shell::logger::option "--rect / --highlight / --blur / --pixelate <x,y,w,h>" "Region operations"
		shell::logger::option "--arrow <x1,y1,x2,y2>" "Arrow from the first point to the tip"
		shell::logger::option "--text <x,y,string>" "Text at x,y"
		shell::logger::option "--color <name|#hex>" "red green blue yellow orange magenta cyan black white gray or #RRGGBB"
		shell::logger::option "--thickness <n> / --opacity <0-100> / --font-size <n>" "Style of the operations after it"
		shell::logger::option "--interactive" "Open swappy, satty or (macOS) Preview instead"
		shell::logger::option "-o, --output <file|dir>" "Where to write the result"
		shell::logger::option "--in-place" "Replace the original, after saving <file>.bak"
		shell::logger::option "-n, --dry-run" "Print the command instead of running it"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::screen::annotate --rect 100,80,300,120 --text 110,60,Look here shot.png"
		return "$RETURN_SUCCESS"
	fi
	if [ "$(_shell::screen::config::get annotate)" != "on" ]; then
		shell::logger::error "Annotation is turned off. Turn it on with: shell::screen::config::set annotate on"
		return "$RETURN_NOT_SUPPORTED"
	fi
	local color="#ff0000" thick=3 opacity="" fsize=24 out="" inplace="false" force="false" dry="false" interactive="false" file=""
	local tab=$'\t' val
	local oplist=""
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--rect | --highlight | --arrow | --blur | --pixelate | --text | --color | --thickness | --opacity | --font-size | -o | --output)
			if [ "$#" -lt 2 ]; then
				shell::logger::error "Option $1 needs a value"
				return "$RETURN_INVALID"
			fi
			val="$2"
			case "$1" in
			--color) color="$(_shell::screen::annotate::color "$val")" || return $? ;;
			--thickness)
				if ! _shell::screen::valid::uint "$val" || [ "${#val}" -gt 2 ] || [ "$val" -lt 1 ] || [ "$val" -gt 50 ]; then
					shell::logger::error "Invalid thickness '$val': use 1 to 50"
					return "$RETURN_INVALID"
				fi
				thick="$val"
				;;
			--opacity)
				if ! _shell::screen::valid::uint "$val" || [ "${#val}" -gt 3 ] || [ "$val" -gt 100 ]; then
					shell::logger::error "Invalid opacity '$val': use 0 to 100"
					return "$RETURN_INVALID"
				fi
				opacity="$val"
				;;
			--font-size)
				if ! _shell::screen::valid::uint "$val" || [ "${#val}" -gt 3 ] || [ "$val" -lt 6 ] || [ "$val" -gt 400 ]; then
					shell::logger::error "Invalid font size '$val': use 6 to 400"
					return "$RETURN_INVALID"
				fi
				fsize="$val"
				;;
			-o | --output) out="$val" ;;
			--rect | --highlight | --blur | --pixelate)
				_shell::screen::annotate::ints "$val" 4 || {
					shell::logger::error "Invalid region '$val' for $1: use x,y,width,height (whole numbers)"
					return "$RETURN_INVALID"
				}
				if [ "$(printf '%s\n' "$val" | cut -d, -f3)" = "0" ] || [ "$(printf '%s\n' "$val" | cut -d, -f4)" = "0" ]; then
					shell::logger::error "The region '$val' has no area"
					return "$RETURN_INVALID"
				fi
				oplist="${oplist}${1#--}${tab}${color}${tab}${thick}${tab}${opacity:-$([ "$1" = "--highlight" ] && printf 40 || printf 100)}${tab}${fsize}${tab}${val}
"
				;;
			--arrow)
				_shell::screen::annotate::ints "$val" 4 || {
					shell::logger::error "Invalid arrow '$val': use x1,y1,x2,y2 (whole numbers)"
					return "$RETURN_INVALID"
				}
				if [ "$(printf '%s\n' "$val" | cut -d, -f1,2)" = "$(printf '%s\n' "$val" | cut -d, -f3,4)" ]; then
					shell::logger::error "The arrow needs two different points"
					return "$RETURN_INVALID"
				fi
				oplist="${oplist}arrow${tab}${color}${tab}${thick}${tab}${opacity:-100}${tab}${fsize}${tab}${val}
"
				;;
			--text)
				# x,y, then the string (which may itself contain commas)
				local tx ty tstr
				tx="$(printf '%s' "$val" | cut -d, -f1)"
				ty="$(printf '%s' "$val" | cut -d, -f2)"
				tstr="${val#*,*,}"
				if [ "$tstr" = "$val" ] || ! _shell::screen::annotate::ints "$tx,$ty" 2; then
					shell::logger::error "Invalid text '$val': use x,y,string"
					return "$RETURN_INVALID"
				fi
				tstr="$(_shell::screen::annotate::text_safe "$tstr")" || return $?
				oplist="${oplist}text${tab}${color}${tab}${thick}${tab}${opacity:-100}${tab}${fsize}${tab}${tx},${ty},0,0${tab}${tstr}
"
				;;
			esac
			shift 2
			continue
			;;
		--interactive) interactive="true" ;;
		--in-place) inplace="true" ;;
		--force) force="true" ;;
		-n | --dry-run) dry="true" ;;
		--)
			shift
			file="${1-}"
			break
			;;
		-*)
			shell::logger::error "Unknown option: $1"
			return "$RETURN_INVALID"
			;;
		*)
			if [ -n "$file" ]; then
				shell::logger::error "Unexpected argument: $1"
				return "$RETURN_INVALID"
			fi
			file="$1"
			;;
		esac
		shift
	done
	if [ "$inplace" = "true" ] && [ -n "$out" ]; then
		shell::logger::error "--in-place and --output cannot be combined"
		return "$RETURN_INVALID"
	fi
	if [ "$interactive" != "true" ] && [ -z "$oplist" ]; then
		shell::logger::error "Nothing to draw: give --rect, --arrow, --highlight, --text, --blur or --pixelate (or --interactive)"
		return "$RETURN_INVALID"
	fi
	local chk abs kind tgt target bak magick
	chk="$(_shell::screen::image::check "$file")" || return $?
	abs="$(printf '%s\n' "$chk" | sed -n '1p')"
	kind="$(printf '%s\n' "$chk" | sed -n '2p')"
	tgt="$(_shell::screen::image::target "$abs" "-annotated" "$out" "$inplace" "$force" "$kind")" || return $?
	target="$(printf '%s\n' "$tgt" | sed -n '1p')"
	bak="$(printf '%s\n' "$tgt" | sed -n '2p')"

	if [ "$interactive" = "true" ]; then
		if [ "$inplace" = "true" ]; then
			shell::logger::error "--interactive writes a new file; --in-place is not supported with it"
			return "$RETURN_INVALID"
		fi
		_shell::screen::annotate::interactive "$abs" "$target" "$dry" || return $?
		if [ "$dry" != "true" ]; then
			if [ -s "$target" ]; then
				_shell::screen::ok "Saved $target"
				printf '%s\n' "$target"
			else
				_shell::screen::say "No annotated image was saved"
			fi
		fi
		return "$RETURN_SUCCESS"
	fi

	magick="$(_shell::screen::magick)" || {
		if [ "$dry" = "true" ]; then
			magick="magick"
		else
			shell::logger::error "Scripted annotation needs ImageMagick (magick or convert). Run: shell::screen::install import"
			return "$RETURN_NOT_FOUND"
		fi
	}
	if [ "$dry" = "true" ]; then
		local op line coder
		local -a dcmd=()
		coder="$(_shell::screen::coder "$kind")"
		dcmd=("$magick" "$coder:<tmp>/in.$kind")
		while IFS= read -r op; do
			[ -n "$op" ] || continue
			while IFS= read -r line; do
				dcmd+=("$line")
			done < <(_shell::screen::annotate::op_args "$op")
		done < <(printf '%s\n' "$oplist")
		dcmd+=("$coder:<tmp>/out.$kind")
		shell::logger::command_clip "$(_shell::screen::quote "${dcmd[@]}")"
		_shell::screen::say "The result would be written to $target${bak:+ (backup: $bak)}"
		return "$RETURN_SUCCESS"
	fi
	_shell::screen::workdir_run _shell::screen::annotate::job
}
