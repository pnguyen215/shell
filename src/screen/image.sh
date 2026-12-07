#!/usr/bin/env bash
# @file screen/image.sh
# @brief Resize, compress and convert screenshots (PNG, JPG, WebP) with whatever image tools are installed.
# @description
#   `shell::screen::image::resize`, `::compress` and `::convert` never modify the original unless `--in-place` is
#   given (then a backup `<file>.bak` is made first). By default they write a new file next to it with a suffix
#   (`-resized`, `-compressed`) or the new extension, and report the size before and after.
#
#   Tools (the first installed one that can do the job is used): ImageMagick (`magick`, `convert`), `sips` (macOS),
#   `ffmpeg`, `cwebp`, `pngquant`, `oxipng`, `optipng`, `jpegoptim`. `shell::screen::doctor` shows what is available.
#
#   Safety: the tools never see the file name you gave. The input is copied to a private temporary directory under a
#   fixed name (`in.png`, `in.jpg`, `in.webp`), processed there, and the result is moved into place atomically. A
#   name such as `msl:x`, `shot[0].png` or `a%d.png` therefore cannot be read by ImageMagick as a coder, a frame
#   selector or a pattern. The kind of image is decided from its first bytes, not from its extension.

# @internal
# @description Print the kind of an image file from its first bytes: png, jpg or webp.
# @arg $1 string File.
# @stdout png, jpg or webp.
# @exitcode 0 Recognised.
# @exitcode 2 Not a PNG, JPEG or WebP image.
_shell::screen::image::kind() {
	local hex
	hex="$(od -An -tx1 -N12 "${1-}" 2>/dev/null | tr -d ' \n')"
	case "$hex" in
	89504e47*) printf 'png\n' ;;
	ffd8ff*) printf 'jpg\n' ;;
	52494646????????57454250*) printf 'webp\n' ;;
	*) return "$RETURN_INVALID" ;;
	esac
}

# @internal
# @description Print the size of a file in bytes.
# @arg $1 string File.
# @stdout Bytes.
# @exitcode 0 Always.
_shell::screen::bytes() {
	wc -c <"${1-}" 2>/dev/null | tr -d ' '
}

# @internal
# @description Print a byte count in a short human form (B, KB, MB).
# @arg $1 string Bytes.
# @stdout For example `1.4 MB`.
# @exitcode 0 Always.
_shell::screen::human() {
	awk -v b="${1:-0}" 'BEGIN { if (b < 1024) printf "%d B\n", b; else if (b < 1048576) printf "%.1f KB\n", b / 1024; else printf "%.1f MB\n", b / 1048576 }'
}

# @internal
# @description Print the pixel size `WxH` of an image, or `?` when it cannot be told.
#   PNG is read from its header; JPEG and WebP from `file -b`.
# @arg $1 string File.
# @stdout WxH or ?.
# @exitcode 0 Always.
_shell::screen::image::dims() {
	local f="${1-}" kind out
	kind="$(_shell::screen::image::kind "$f")" || {
		printf '?\n'
		return "$RETURN_SUCCESS"
	}
	if [ "$kind" = "png" ]; then
		out="$(od -An -tu1 -j16 -N8 "$f" 2>/dev/null | awk '{ w = $1 * 16777216 + $2 * 65536 + $3 * 256 + $4; h = $5 * 16777216 + $6 * 65536 + $7 * 256 + $8; if (w > 0 && h > 0) printf "%dx%d", w, h }')"
	else
		out="$(file -b "$f" 2>/dev/null | awk '{ while (match($0, /[0-9]+ ?x ?[0-9]+/)) { last = substr($0, RSTART, RLENGTH); $0 = substr($0, RSTART + RLENGTH) } gsub(/ /, "", last); print last }')"
	fi
	printf '%s\n' "${out:-?}"
}

# @internal
# @description Check an image argument: a readable regular file that really is a PNG, JPG or WebP. Prints the absolute path.
# @arg $1 string File.
# @stdout The absolute path, then the kind, on two lines.
# @exitcode 0 Usable.
# @exitcode 2 Missing, unreadable or not an image.
_shell::screen::image::check() {
	local f="${1-}" abs kind
	if [ -z "$f" ] || [ ! -f "$f" ] || [ ! -r "$f" ]; then
		shell::logger::error "Not a readable file: ${f:-<none>}"
		return "$RETURN_INVALID"
	fi
	case "$f" in
	/*) abs="$f" ;;
	*) abs="$PWD/${f#./}" ;;
	esac
	_shell::screen::valid::path "$abs" || return $?
	kind="$(_shell::screen::image::kind "$abs")" || {
		shell::logger::error "Not a PNG, JPG or WebP image: $f"
		return "$RETURN_INVALID"
	}
	printf '%s\n%s\n' "$abs" "$kind"
}

# @internal
# @description Decide where a processed image goes.
#   `-o` as a directory (existing, or ending in `/`) keeps the file name with the suffix; `-o` as a file is used as given
#   (its extension must match the format); with in-place the target is the original and a backup path is also returned;
#   by default `<dir>/<stem><suffix>.<ext>` next to the original, made unique when it exists.
# @arg $1 string Original file (absolute).
# @arg $2 string Suffix, such as `-resized` (empty for none).
# @arg $3 string Output (file or directory), or empty.
# @arg $4 string "true" for in-place.
# @arg $5 string "true" to overwrite an explicit output.
# @arg $6 string Output extension: png, jpg or webp.
# @stdout The target path; for in-place a second line with the backup path.
# @exitcode 0 A target was chosen.
# @exitcode 2 Invalid output.
# @exitcode 6 The directory cannot be written.
# @exitcode 7 The explicit output exists.
_shell::screen::image::target() {
	local orig="$1" suffix="$2" out="$3" inplace="$4" force="$5" ext="$6" dir name stem target bak n=1 extfmt
	dir="${orig%/*}"
	name="${orig##*/}"
	stem="${name%.*}"
	[ "$stem" = "$name" ] && stem="$name"
	if [ "$inplace" = "true" ]; then
		bak="$orig.bak"
		while [ -e "$bak" ] && [ "$n" -le 9999 ]; do
			bak="$orig.bak-$n"
			n=$((n + 1))
		done
		[ -w "$dir" ] || {
			shell::logger::error "Cannot write in $dir (needed for the backup)"
			return "$RETURN_PERMISSION_DENIED"
		}
		printf '%s\n%s\n' "$orig" "$bak"
		return "$RETURN_SUCCESS"
	fi
	if [ -n "$out" ]; then
		_shell::screen::valid::path "$out" || return $?
		case "$out" in
		*/)
			dir="${out%/}"
			[ -n "$dir" ] || dir="/"
			;;
		*)
			if [ -d "$out" ]; then
				dir="$out"
			else
				extfmt="$(_shell::screen::ext_format "$out")"
				if [ -n "$extfmt" ] && [ "$extfmt" != "$ext" ]; then
					shell::logger::error "The output name says $extfmt but the result is $ext"
					return "$RETURN_INVALID"
				fi
				case "$out" in
				/*) target="$out" ;;
				*) target="$PWD/${out#./}" ;;
				esac
				[ -n "$extfmt" ] || target="$target.$ext"
				[ -d "${target%/*}" ] || (umask 077 && mkdir -p -- "${target%/*}") 2>/dev/null || {
					shell::logger::error "Cannot create the output directory: ${target%/*}"
					return "$RETURN_PERMISSION_DENIED"
				}
				if [ -e "$target" ] && [ "$force" != "true" ]; then
					shell::logger::error "$target already exists (use --force to overwrite it)"
					return "$RETURN_EXISTS"
				fi
				printf '%s\n' "$target"
				return "$RETURN_SUCCESS"
			fi
			;;
		esac
		case "$dir" in
		/*) ;;
		*) dir="$PWD/${dir#./}" ;;
		esac
		[ -d "$dir" ] || (umask 077 && mkdir -p -- "$dir") 2>/dev/null || {
			shell::logger::error "Cannot create the output directory: $dir"
			return "$RETURN_PERMISSION_DENIED"
		}
	fi
	[ -w "$dir" ] || {
		shell::logger::error "The output directory is not writable: $dir"
		return "$RETURN_PERMISSION_DENIED"
	}
	_shell::screen::unique "$dir" "$stem$suffix" "$ext" false
}

# @internal
# @description Move a processed file into place. In place: the original is first copied to its backup (never overwritten),
#   then replaced atomically. Otherwise it is installed without overwriting (unless force).
# @arg $1 string Processed file (in the temporary directory).
# @arg $2 string Target path.
# @arg $3 string Backup path for in-place, or empty.
# @arg $4 string "true" to overwrite.
# @arg $5 string Original (for the backup copy).
# @exitcode 0 Installed.
# @exitcode 1 Writing failed.
_shell::screen::image::finish() {
	local result="$1" target="$2" bak="$3" force="$4" orig="$5"
	if [ -n "$bak" ]; then
		_shell::screen::install_file "$orig" "$bak" false || return $?
		_shell::screen::install_file "$result" "$target" true || return $?
		return "$RETURN_SUCCESS"
	fi
	_shell::screen::install_file "$result" "$target" "$force"
}

# @internal
# @description Print one report line: sizes before and after, and the change in percent.
# @arg $1 string Bytes before.
# @arg $2 string Bytes after.
# @arg $3 string What was done.
# @exitcode 0 Always.
_shell::screen::image::report() {
	local before="$1" after="$2" what="$3" pct
	pct="$(awk -v b="$before" -v a="$after" 'BEGIN { if (b > 0) printf "%+.0f%%", (a - b) * 100 / b; else printf "n/a" }')"
	_shell::screen::say "$what: $(_shell::screen::human "$before") -> $(_shell::screen::human "$after") ($pct)"
}

# @internal
# @description Pick ImageMagick's command: magick (v7) or convert (v6).
# @stdout The command name.
# @exitcode 0 Found.
# @exitcode 3 Neither is installed.
_shell::screen::magick() {
	local t
	for t in magick convert; do
		if command -v "$t" >/dev/null 2>&1; then
			printf '%s\n' "$t"
			return "$RETURN_SUCCESS"
		fi
	done
	return "$RETURN_NOT_FOUND"
}

# @internal
# @description The ImageMagick coder name of a kind (jpg is `jpeg`).
# @arg $1 string png, jpg or webp.
# @stdout The coder.
# @exitcode 0 Always.
_shell::screen::coder() {
	case "${1-}" in
	jpg) printf 'jpeg\n' ;;
	*) printf '%s\n' "${1-}" ;;
	esac
}

# @internal
# @description Compute the target size of a resize from the source size and a specification.
#   Spec kinds: `pct P` (P percent), `wh W H` (either may be empty; aspect kept, fit inside W x H), `max N`
#   (shrink so the larger side is at most N; never enlarge). With stretch, W and H are used exactly.
# @arg $1 string Source WxH.
# @arg $2 string Spec kind: pct, wh, max.
# @arg $3 string First value (P, W or N).
# @arg $4 string Second value (H), or empty.
# @arg $5 string "true" to stretch.
# @stdout The target `WxH`.
# @exitcode 0 Computed.
# @exitcode 2 The source size is unknown or the result is zero.
_shell::screen::image::target_size() {
	printf '%s\n' "$1" | awk -F'x' -v kind="$2" -v a="$3" -v b="${4-}" -v stretch="$5" '
		function rnd(x) { x = int(x + 0.5); return x < 1 ? 1 : x }
		$1 ~ /^[0-9]+$/ && $2 ~ /^[0-9]+$/ {
			w = $1 + 0; h = $2 + 0
			if (kind == "pct") { nw = rnd(w * a / 100); nh = rnd(h * a / 100) }
			else if (kind == "max") { m = (w > h) ? w : h; if (a >= m) { nw = w; nh = h } else { nw = rnd(w * a / m); nh = rnd(h * a / m) } }
			else if (a != "" && b != "") {
				if (stretch == "true") { nw = a + 0; nh = b + 0 }
				else { s1 = a / w; s2 = b / h; s = (s1 < s2) ? s1 : s2; nw = rnd(w * s); nh = rnd(h * s) }
			}
			else if (a != "") { nw = a + 0; nh = rnd(h * a / w) }
			else { nh = b + 0; nw = rnd(w * b / h) }
			if (nw > 0 && nh > 0) { printf "%dx%d\n", nw, nh; ok = 1 }
		}
		END { exit ok ? 0 : 1 }'
}

# @internal
# @description Parse a resize specification given as one word: `50%`, `800x600`, `800x`, `x600` or `max:1600`.
# @arg $1 string The specification.
# @stdout Three words: kind, first value, second value (possibly empty), separated by a tab.
# @exitcode 0 Valid.
# @exitcode 2 Not a specification.
_shell::screen::image::parse_spec() {
	local spec="${1-}" w h n
	case "$spec" in
	*%)
		n="${spec%\%}"
		if _shell::screen::valid::uint "$n" && [ "$n" -ge 1 ] && [ "$n" -le 1000 ] && [ "${#n}" -le 4 ]; then
			printf 'pct\t%s\t\n' "$n"
			return "$RETURN_SUCCESS"
		fi
		;;
	max:*)
		n="${spec#max:}"
		if _shell::screen::valid::uint "$n" && [ "$n" -ge 1 ] && [ "$n" -le 20000 ] && [ "${#n}" -le 5 ]; then
			printf 'max\t%s\t\n' "$n"
			return "$RETURN_SUCCESS"
		fi
		;;
	*x*)
		w="${spec%%x*}"
		h="${spec#*x}"
		if { [ -z "$w" ] || { _shell::screen::valid::uint "$w" && [ "$w" -ge 1 ] && [ "${#w}" -le 5 ]; }; } &&
			{ [ -z "$h" ] || { _shell::screen::valid::uint "$h" && [ "$h" -ge 1 ] && [ "${#h}" -le 5 ]; }; } &&
			{ [ -n "$w" ] || [ -n "$h" ]; }; then
			printf 'wh\t%s\t%s\n' "$w" "$h"
			return "$RETURN_SUCCESS"
		fi
		;;
	esac
	shell::logger::error "Invalid size '$spec': use 50%, 800x600, 800x, x600 or max:1600"
	return "$RETURN_INVALID"
}

# @internal
# @description Resize a file that sits in a private directory, writing the result there. Runs the first usable tool.
# @arg $1 string Input file (safe name).
# @arg $2 string Output file (safe name).
# @arg $3 string Kind of the image: png, jpg or webp.
# @arg $4 string Spec kind: pct, wh or max.
# @arg $5 string First value.
# @arg $6 string Second value.
# @arg $7 string "true" to stretch.
# @arg $8 string "true" in dry-run mode (print the command instead).
# @exitcode 0 Resized (or printed).
# @exitcode 3 No tool can resize.
# @exitcode 1 The tool failed.
_shell::screen::image::resize_run() {
	local in="$1" out="$2" kind="$3" sk="$4" a="$5" b="$6" stretch="$7" dry="$8" tool geo coder size w h
	coder="$(_shell::screen::coder "$kind")"
	if tool="$(_shell::screen::magick)"; then
		case "$sk" in
		pct) geo="${a}%" ;;
		max) geo="${a}x${a}>" ;;
		*)
			if [ -n "$a" ] && [ -n "$b" ]; then
				geo="${a}x${b}"
				[ "$stretch" = "true" ] && geo="${geo}!"
			elif [ -n "$a" ]; then
				geo="${a}x"
			else
				geo="x${b}"
			fi
			;;
		esac
		if [ "$dry" = "true" ]; then
			shell::logger::command_clip "$(_shell::screen::quote "$tool" "$coder:$in" -resize "$geo" "$coder:$out")"
			return "$RETURN_SUCCESS"
		fi
		"$tool" "$coder:$in" -resize "$geo" "$coder:$out" >/dev/null 2>&1
		[ -s "$out" ] || return "$RETURN_FAILURE"
		return "$RETURN_SUCCESS"
	fi
	if command -v sips >/dev/null 2>&1 && [ "$kind" != "webp" ]; then
		size="$(_shell::screen::image::target_size "$(_shell::screen::image::dims "$in")" "$sk" "$a" "$b" "$stretch")" || {
			shell::logger::error "Cannot work out the new size (unknown image size)"
			return "$RETURN_FAILURE"
		}
		w="${size%x*}"
		h="${size#*x}"
		if [ "$dry" = "true" ]; then
			shell::logger::command_clip "$(_shell::screen::quote sips --resampleHeightWidth "$h" "$w" "$in" --out "$out")"
			return "$RETURN_SUCCESS"
		fi
		sips --resampleHeightWidth "$h" "$w" "$in" --out "$out" >/dev/null 2>&1
		[ -s "$out" ] || return "$RETURN_FAILURE"
		return "$RETURN_SUCCESS"
	fi
	if command -v ffmpeg >/dev/null 2>&1; then
		size="$(_shell::screen::image::target_size "$(_shell::screen::image::dims "$in")" "$sk" "$a" "$b" "$stretch")" || {
			shell::logger::error "Cannot work out the new size (unknown image size)"
			return "$RETURN_FAILURE"
		}
		if [ "$dry" = "true" ]; then
			shell::logger::command_clip "$(_shell::screen::quote ffmpeg -v error -y -i "$in" -vf "scale=${size%x*}:${size#*x}" "$out")"
			return "$RETURN_SUCCESS"
		fi
		ffmpeg -v error -y -i "$in" -vf "scale=${size%x*}:${size#*x}" "$out" >/dev/null 2>&1
		[ -s "$out" ] || return "$RETURN_FAILURE"
		return "$RETURN_SUCCESS"
	fi
	shell::logger::error "No tool can resize a $kind image (install ImageMagick: shell::screen::install import)"
	return "$RETURN_NOT_FOUND"
}

# @internal
# @description Run a job function in a private temporary directory, in a subshell with its own cleanup traps.
#   The directory is created with mode 700, passed to the job as its first argument, and removed afterwards, also on
#   Ctrl+C (exit 130) and on termination (143). The job reads its caller's variables (dynamic scope) and returns a status.
# @arg $1 string The job function.
# @arg $@ string Further arguments for the job.
# @exitcode 0 The job's own exit status.
# @exitcode 1 The directory could not be created.
# @example
#   _shell::screen::workdir_run _shell::screen::image::resize_job
#
_shell::screen::workdir_run() {
	local job="$1" work rc
	shift
	work="$(umask 077 && mktemp -d "$(shell::os::temp_dir)/shell-screen.XXXXXX")" || {
		shell::logger::error "Cannot create a temporary directory"
		return "$RETURN_FAILURE"
	}
	(
		trap 'rm -rf -- "$work"' EXIT
		trap 'exit 130' INT
		trap 'exit 143' TERM HUP
		umask 077
		"$job" "$work" "$@"
	)
	rc=$?
	rm -rf -- "$work"
	return "$rc"
}

# @internal
# @description The work of `shell::screen::image::resize` inside the temporary directory: copy in, resize, install, report.
#   Reads the caller's variables: abs, kind, sk, a, b, stretch, target, bak, force.
# @arg $1 string The temporary directory.
# @stdout The new path.
# @exitcode 0 Resized.
# @exitcode 1 The tool failed.
# @exitcode 3 No tool can resize.
_shell::screen::image::resize_job() {
	local work="$1" rc before after
	cp -- "$abs" "$work/in.$kind" || return "$RETURN_FAILURE"
	_shell::screen::image::resize_run "$work/in.$kind" "$work/out.$kind" "$kind" "$sk" "$a" "$b" "$stretch" false || {
		rc=$?
		[ "$rc" -eq "$RETURN_NOT_FOUND" ] || shell::logger::error "Resizing failed"
		return "$rc"
	}
	before="$(_shell::screen::bytes "$abs")"
	after="$(_shell::screen::bytes "$work/out.$kind")"
	_shell::screen::image::finish "$work/out.$kind" "$target" "$bak" "$force" "$abs" || return $?
	_shell::screen::image::report "$before" "$after" "Resized $(_shell::screen::image::dims "$abs") -> $(_shell::screen::image::dims "$target")"
	[ -z "$bak" ] || _shell::screen::say "Backup of the original: $bak"
	printf '%s\n' "$target"
}

# @description Resize an image by percentage, by width and height, or to a maximum dimension, keeping the aspect ratio.
#   Writes `<name>-resized.<ext>` next to the original (or `-o`), never over it. `--in-place` replaces the original after
#   saving `<name>.<ext>.bak`. Prints the new path on stdout and the size before and after on stderr.
# @option -h | --help Show help and return.
# @option --pct <n> Scale to n percent (1-1000).
# @option --width <w> New width in pixels (height follows).
# @option --height <h> New height in pixels (width follows). With both, the image fits inside w x h.
# @option --max <n> Shrink so the larger side is at most n pixels (never enlarges).
# @option --stretch Use width and height exactly, ignoring the aspect ratio.
# @option -o | --output <file|dir> Where to write the result.
# @option --in-place Replace the original (a backup `.bak` is made first).
# @option --force Overwrite an existing `-o` file.
# @option -n | --dry-run Print the command instead of running it.
# @arg $1 string The image (PNG, JPG or WebP).
# @stdout The path of the resized image.
# @exitcode 0 Resized.
# @exitcode 2 Invalid option or file.
# @exitcode 3 No tool can resize.
# @exitcode 7 The explicit output exists.
# @example
#   shell::screen::image::resize --max 1600 shot.png
#   shell::screen::image::resize --pct 50 --in-place shot.png
#
shell::screen::image::resize() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Resize an image, keeping the aspect ratio (a new file by default)"
		shell::logger::usage "shell::screen::image::resize (--pct n | --width w | --height h | --max n) [-o out] [--in-place] [-n] <image>"
		shell::logger::option "--pct <n>" "Scale to n percent"
		shell::logger::option "--width <w> / --height <h>" "New width and/or height (fit inside when both)"
		shell::logger::option "--max <n>" "Larger side at most n pixels; never enlarges"
		shell::logger::option "--stretch" "Use width and height exactly"
		shell::logger::option "-o, --output <file|dir>" "Where to write the result"
		shell::logger::option "--in-place" "Replace the original, after saving <file>.bak"
		shell::logger::option "--force" "Overwrite an existing -o file"
		shell::logger::option "-n, --dry-run" "Print the command instead of running it"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::screen::image::resize --max 1600 shot.png"
		return "$RETURN_SUCCESS"
	fi
	local pct="" width="" height="" max="" stretch="false" out="" inplace="false" force="false" dry="false" file=""
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--pct | --width | --height | --max | -o | --output)
			if [ "$#" -lt 2 ]; then
				shell::logger::error "Option $1 needs a value"
				return "$RETURN_INVALID"
			fi
			case "$1" in
			--pct) pct="$2" ;;
			--width) width="$2" ;;
			--height) height="$2" ;;
			--max) max="$2" ;;
			*) out="$2" ;;
			esac
			shift 2
			continue
			;;
		--stretch) stretch="true" ;;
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
	local spec sk a="" b=""
	if [ -n "$pct" ]; then spec="$pct%"; elif [ -n "$max" ]; then spec="max:$max"; elif [ -n "$width$height" ]; then spec="$width"x"$height"; else
		shell::logger::error "Say how to resize: --pct, --width/--height or --max"
		return "$RETURN_INVALID"
	fi
	spec="$(_shell::screen::image::parse_spec "$spec")" || return $?
	sk="$(printf '%s' "$spec" | cut -f1)"
	a="$(printf '%s' "$spec" | cut -f2)"
	b="$(printf '%s' "$spec" | cut -f3)"
	if [ "$inplace" = "true" ] && [ -n "$out" ]; then
		shell::logger::error "--in-place and --output cannot be combined"
		return "$RETURN_INVALID"
	fi
	local chk abs kind
	chk="$(_shell::screen::image::check "$file")" || return $?
	abs="$(printf '%s\n' "$chk" | sed -n '1p')"
	kind="$(printf '%s\n' "$chk" | sed -n '2p')"
	local tgt target bak
	tgt="$(_shell::screen::image::target "$abs" "-resized" "$out" "$inplace" "$force" "$kind")" || return $?
	target="$(printf '%s\n' "$tgt" | sed -n '1p')"
	bak="$(printf '%s\n' "$tgt" | sed -n '2p')"
	if [ "$dry" = "true" ]; then
		_shell::screen::image::resize_run "<tmp>/in.$kind" "<tmp>/out.$kind" "$kind" "$sk" "$a" "$b" "$stretch" true || return $?
		_shell::screen::say "The result would be written to $target${bak:+ (backup: $bak)}"
		return "$RETURN_SUCCESS"
	fi
	_shell::screen::workdir_run _shell::screen::image::resize_job
}

# @internal
# @description Compress one image inside the temporary directory with the first usable tool for its kind, and print the
#   tool's name. PNG: pngquant (lossy), oxipng, optipng, ImageMagick; JPG: jpegoptim, ImageMagick, ffmpeg; WebP: ImageMagick,
#   cwebp, ffmpeg. With lossless the lossy PNG tool is skipped.
# @arg $1 string Input (safe name).
# @arg $2 string Output (safe name).
# @arg $3 string Kind: png, jpg or webp.
# @arg $4 string Quality 1-100.
# @arg $5 string "true" to strip metadata (EXIF).
# @arg $6 string "true" for lossless only (PNG).
# @arg $7 string "true" in dry-run mode (print the command instead of running it).
# @stdout The tool's name (not in dry-run mode).
# @exitcode 0 Compressed (or printed).
# @exitcode 3 No tool can compress this kind.
# @exitcode 1 The tool failed.
_shell::screen::image::compress_run() {
	local in="$1" out="$2" kind="$3" q="$4" strip="$5" lossless="$6" dry="$7" tool="" im order t
	local -a cmd=()
	case "$kind" in
	png) if [ "$lossless" = "true" ]; then order="oxipng optipng magick convert"; else order="pngquant oxipng optipng magick convert"; fi ;;
	jpg) order="jpegoptim magick convert ffmpeg" ;;
	webp) order="magick convert cwebp ffmpeg" ;;
	esac
	while IFS= read -r t; do
		[ -n "$t" ] || continue
		if command -v "$t" >/dev/null 2>&1; then
			tool="$t"
			break
		fi
	done < <(printf '%s\n' "$order" | tr ' ' '\n')
	if [ -z "$tool" ]; then
		if [ "$dry" = "true" ]; then
			tool="$(printf '%s\n' "$order" | cut -d' ' -f1)"
		else
			shell::logger::error "No tool can compress a $kind image (needs one of: $order). Run: shell::screen::doctor"
			return "$RETURN_NOT_FOUND"
		fi
	fi
	im="$(_shell::screen::coder "$kind")"
	case "$tool" in
	pngquant)
		cmd=(pngquant "--quality=0-$q" --force --output "$out")
		[ "$strip" = "true" ] && cmd+=(--strip)
		cmd+=(-- "$in")
		;;
	oxipng)
		cmd=(oxipng -o 3 -q --strip "$([ "$strip" = "true" ] && printf all || printf safe)" --out "$out" "$in")
		;;
	optipng)
		cmd=(optipng -o2 -quiet)
		[ "$strip" = "true" ] && cmd+=(-strip all)
		cmd+=(-out "$out" "$in")
		;;
	magick | convert)
		cmd=("$tool" "$im:$in")
		[ "$strip" = "true" ] && cmd+=(-strip)
		[ "$kind" = "png" ] && cmd+=(-define png:compression-level=9) || cmd+=(-quality "$q")
		cmd+=("$im:$out")
		;;
	jpegoptim)
		cmd=(jpegoptim "--max=$q" --quiet --stdout)
		[ "$strip" = "true" ] && cmd+=(--strip-all)
		cmd+=("$in")
		;;
	cwebp)
		cmd=(cwebp -quiet -q "$q" -metadata "$([ "$strip" = "true" ] && printf none || printf all)" -- "$in" -o "$out")
		;;
	ffmpeg)
		if [ "$kind" = "webp" ]; then
			cmd=(ffmpeg -v error -y -i "$in" -quality "$q" -f webp "$out")
		else
			cmd=(ffmpeg -v error -y -i "$in" -q:v "$(((100 - q) * 29 / 100 + 2))" -f mjpeg "$out")
		fi
		;;
	esac
	if [ "$dry" = "true" ]; then
		if [ "$tool" = "jpegoptim" ]; then
			shell::logger::command_clip "$(_shell::screen::quote "${cmd[@]}") > $(_shell::screen::quote "$out")"
		else
			shell::logger::command_clip "$(_shell::screen::quote "${cmd[@]}")"
		fi
		return "$RETURN_SUCCESS"
	fi
	if [ "$tool" = "jpegoptim" ]; then
		"${cmd[@]}" >"$out" 2>/dev/null
	else
		"${cmd[@]}" >/dev/null 2>&1
	fi
	if [ ! -s "$out" ]; then
		shell::logger::error "Compression with $tool failed"
		return "$RETURN_FAILURE"
	fi
	printf '%s\n' "$tool"
}

# @internal
# @description The work of `shell::screen::image::compress` for one file: copy in, compress, install, report.
#   Reads the caller's variables: abs, kind, quality, strip, lossless, target, bak, force. A result that is not smaller than
#   the original is not written (the original path is printed instead).
# @arg $1 string The temporary directory.
# @stdout The resulting path.
# @exitcode 0 Done.
# @exitcode 1 The tool failed.
# @exitcode 3 No tool.
_shell::screen::image::compress_job() {
	local work="$1" tool before after rc
	cp -- "$abs" "$work/in.$kind" || return "$RETURN_FAILURE"
	tool="$(_shell::screen::image::compress_run "$work/in.$kind" "$work/out.$kind" "$kind" "$quality" "$strip" "$lossless" false)"
	rc=$?
	[ "$rc" -eq 0 ] || return "$rc"
	before="$(_shell::screen::bytes "$abs")"
	after="$(_shell::screen::bytes "$work/out.$kind")"
	if [ "$after" -ge "$before" ] && [ "$strip" != "true" ]; then
		_shell::screen::say "$abs: $tool could not make it smaller ($(_shell::screen::human "$before")); nothing written"
		printf '%s\n' "$abs"
		return "$RETURN_SUCCESS"
	fi
	_shell::screen::image::finish "$work/out.$kind" "$target" "$bak" "$force" "$abs" || return $?
	_shell::screen::image::report "$before" "$after" "Compressed with $tool"
	[ -z "$bak" ] || _shell::screen::say "Backup of the original: $bak"
	printf '%s\n' "$target"
}

# @description Compress images: lossless or quality-based, optionally stripping metadata (EXIF).
#   Writes `<name>-compressed.<ext>` next to each original (or into `-o <dir>`), never over it; `--in-place` replaces it after
#   saving `<name>.<ext>.bak`. A result that is not smaller is not written. Several files may be given (a shell glob works:
#   `shell::screen::image::compress *.png`). Prints each resulting path on stdout; sizes before and after go to stderr.
# @option -h | --help Show help and return.
# @option -q | --quality <1-100> Quality for lossy compression (default: the configured quality).
# @option --lossless PNG: only lossless tools (oxipng, optipng).
# @option --strip Remove metadata (EXIF, comments).
# @option -o | --output <file|dir> Where to write (a file only with a single input).
# @option --in-place Replace the originals (backups are made first).
# @option --force Overwrite an existing `-o` file.
# @option -n | --dry-run Print the command instead of running it.
# @arg $@ string One or more images.
# @stdout The resulting paths.
# @exitcode 0 All files were processed.
# @exitcode 1 At least one file failed.
# @exitcode 2 Invalid option or file.
# @exitcode 3 No tool can compress this kind of image.
# @example
#   shell::screen::image::compress --strip ~/Pictures/Screenshots/*.png
#   shell::screen::image::compress -q 70 --in-place shot.jpg
#
shell::screen::image::compress() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Compress images (a new file by default), optionally stripping metadata"
		shell::logger::usage "shell::screen::image::compress [-q n] [--lossless] [--strip] [-o out] [--in-place] [-n] <image> [image ...]"
		shell::logger::option "-q, --quality <1-100>" "Quality for lossy compression"
		shell::logger::option "--lossless" "PNG: lossless tools only"
		shell::logger::option "--strip" "Remove EXIF and other metadata"
		shell::logger::option "-o, --output <file|dir>" "Where to write the result"
		shell::logger::option "--in-place" "Replace the originals, after saving <file>.bak"
		shell::logger::option "-n, --dry-run" "Print the command instead of running it"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::screen::image::compress --strip ~/Pictures/Screenshots/*.png"
		return "$RETURN_SUCCESS"
	fi
	local quality="" strip="false" lossless="false" out="" inplace="false" force="false" dry="false"
	local -a files=()
	while [ "$#" -gt 0 ]; do
		case "$1" in
		-q | --quality | -o | --output)
			if [ "$#" -lt 2 ]; then
				shell::logger::error "Option $1 needs a value"
				return "$RETURN_INVALID"
			fi
			case "$1" in
			-q | --quality) quality="$2" ;;
			*) out="$2" ;;
			esac
			shift 2
			continue
			;;
		--strip) strip="true" ;;
		--lossless) lossless="true" ;;
		--in-place) inplace="true" ;;
		--force) force="true" ;;
		-n | --dry-run) dry="true" ;;
		--)
			shift
			while [ "$#" -gt 0 ]; do
				files+=("$1")
				shift
			done
			break
			;;
		-*)
			shell::logger::error "Unknown option: $1"
			return "$RETURN_INVALID"
			;;
		*) files+=("$1") ;;
		esac
		shift
	done
	if [ "${#files[@]}" -eq 0 ]; then
		shell::logger::error "Give at least one image"
		return "$RETURN_INVALID"
	fi
	[ -n "$quality" ] || quality="$(_shell::screen::config::get quality)"
	_shell::screen::valid::quality "$quality" || return $?
	if [ "$inplace" = "true" ] && [ -n "$out" ]; then
		shell::logger::error "--in-place and --output cannot be combined"
		return "$RETURN_INVALID"
	fi
	if [ "${#files[@]}" -gt 1 ] && [ -n "$out" ]; then
		case "$out" in
		*/) ;;
		*)
			[ -d "$out" ] || {
				shell::logger::error "With several images --output must be a directory (end it with /)"
				return "$RETURN_INVALID"
			}
			;;
		esac
	fi
	local f chk abs kind tgt target bak rc=0 one
	for f in "${files[@]}"; do
		chk="$(_shell::screen::image::check "$f")" || {
			rc=$?
			continue
		}
		abs="$(printf '%s\n' "$chk" | sed -n '1p')"
		kind="$(printf '%s\n' "$chk" | sed -n '2p')"
		tgt="$(_shell::screen::image::target "$abs" "-compressed" "$out" "$inplace" "$force" "$kind")" || {
			rc=$?
			continue
		}
		target="$(printf '%s\n' "$tgt" | sed -n '1p')"
		bak="$(printf '%s\n' "$tgt" | sed -n '2p')"
		if [ "$dry" = "true" ]; then
			_shell::screen::image::compress_run "<tmp>/in.$kind" "<tmp>/out.$kind" "$kind" "$quality" "$strip" "$lossless" true || rc=$?
			_shell::screen::say "The result would be written to $target${bak:+ (backup: $bak)}"
			continue
		fi
		_shell::screen::workdir_run _shell::screen::image::compress_job
		one=$?
		[ "$one" -eq 0 ] || rc=$one
	done
	return "$rc"
}

# @internal
# @description The work of `shell::screen::image::convert`: copy in, convert, install, report.
#   Reads the caller's variables: abs, kind, fmt, quality, target, force.
# @arg $1 string The temporary directory.
# @stdout The new path.
# @exitcode 0 Converted.
# @exitcode 1 The tool failed.
# @exitcode 3 No converter.
_shell::screen::image::convert_job() {
	local work="$1"
	cp -- "$abs" "$work/in.$kind" || return "$RETURN_FAILURE"
	_shell::screen::convert "$work/in.$kind" "$work/out.$fmt" "$fmt" "$quality" "$kind" || return $?
	_shell::screen::install_file "$work/out.$fmt" "$target" "$force" || return $?
	_shell::screen::image::report "$(_shell::screen::bytes "$abs")" "$(_shell::screen::bytes "$target")" "Converted $kind -> $fmt"
	printf '%s\n' "$target"
}

# @description Convert an image between PNG, JPG and WebP (a new file; the original is kept).
#   The result is `<name>.<format>` next to the original, made unique when it exists. Prints the new path.
# @option -h | --help Show help and return.
# @option -q | --quality <1-100> Quality for jpg and webp (default: the configured quality).
# @option -o | --output <file|dir> Where to write the result.
# @option --force Overwrite an existing `-o` file.
# @option -n | --dry-run Print the command instead of running it.
# @arg $1 string The image.
# @arg $2 string Target format: png, jpg or webp.
# @stdout The new path.
# @exitcode 0 Converted.
# @exitcode 2 Invalid option, file or format.
# @exitcode 3 No converter is installed.
# @example
#   shell::screen::image::convert shot.png webp -q 80
#
shell::screen::image::convert() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Convert an image between png, jpg and webp (the original is kept)"
		shell::logger::usage "shell::screen::image::convert [-q n] [-o out] [-n] <image> <png|jpg|webp>"
		shell::logger::option "-q, --quality <1-100>" "Quality for jpg and webp"
		shell::logger::option "-o, --output <file|dir>" "Where to write the result"
		shell::logger::option "--force" "Overwrite an existing -o file"
		shell::logger::option "-n, --dry-run" "Print the command instead of running it"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::screen::image::convert shot.png webp -q 80"
		return "$RETURN_SUCCESS"
	fi
	local quality="" out="" force="false" dry="false" file="" fmt=""
	while [ "$#" -gt 0 ]; do
		case "$1" in
		-q | --quality | -o | --output)
			if [ "$#" -lt 2 ]; then
				shell::logger::error "Option $1 needs a value"
				return "$RETURN_INVALID"
			fi
			case "$1" in
			-q | --quality) quality="$2" ;;
			*) out="$2" ;;
			esac
			shift 2
			continue
			;;
		--force) force="true" ;;
		-n | --dry-run) dry="true" ;;
		-*)
			shell::logger::error "Unknown option: $1"
			return "$RETURN_INVALID"
			;;
		*)
			if [ -z "$file" ]; then
				file="$1"
			elif [ -z "$fmt" ]; then
				fmt="$1"
			else
				shell::logger::error "Unexpected argument: $1"
				return "$RETURN_INVALID"
			fi
			;;
		esac
		shift
	done
	fmt="$(_shell::screen::valid::format "$fmt")" || return $?
	[ -n "$quality" ] || quality="$(_shell::screen::config::get quality)"
	_shell::screen::valid::quality "$quality" || return $?
	local chk abs kind tgt target
	chk="$(_shell::screen::image::check "$file")" || return $?
	abs="$(printf '%s\n' "$chk" | sed -n '1p')"
	kind="$(printf '%s\n' "$chk" | sed -n '2p')"
	if [ "$kind" = "$fmt" ]; then
		shell::logger::error "The image already is $fmt (to shrink it use shell::screen::image::compress)"
		return "$RETURN_INVALID"
	fi
	tgt="$(_shell::screen::image::target "$abs" "" "$out" "false" "$force" "$fmt")" || return $?
	target="$(printf '%s\n' "$tgt" | sed -n '1p')"
	if [ "$dry" = "true" ]; then
		local tool
		tool="$(_shell::screen::converter "$fmt" "$kind")" || {
			shell::logger::error "No converter for $kind -> $fmt. Run: shell::screen::doctor"
			return "$RETURN_NOT_FOUND"
		}
		shell::logger::command_clip "$(_shell::screen::quote "$tool" "$(_shell::screen::coder "$kind"):<tmp>/in.$kind" -quality "$quality" "$(_shell::screen::coder "$fmt"):<tmp>/out.$fmt")"
		_shell::screen::say "The result would be written to $target"
		return "$RETURN_SUCCESS"
	fi
	_shell::screen::workdir_run _shell::screen::image::convert_job
}
