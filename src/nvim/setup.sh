#!/usr/bin/env bash
# @file nvim/setup.sh
# @brief One command that composes the toolkit: dependencies, Neovim, a profile, plugins, tools and a health check.

# @internal
# @description Run one orchestrator step and record its outcome in the caller's `results` and `failed`.
# @arg $1 string Step id.
# @arg $@ string The command to run.
# @exitcode 0 The step succeeded (or was skipped).
# @exitcode 1 The step failed.
# @example
#   _shell::nvim::setup_step install shell::nvim::install -y || return 1
#
_shell::nvim::setup_step() {
	local id="$1" rc=0
	shift
	case " $skip " in
	*" $id "*)
		results="$results
$id|skipped"
		return 0
		;;
	esac
	_shell::nvim::info "Step: $id"
	"$@"
	rc=$?
	# Steps that need a Neovim or a profile that a dry run never created are only reported.
	if [ "$rc" -eq "$RETURN_NOT_FOUND" ] && [ "$dry_run" = "true" ] && [ "$id" != "env" ]; then
		results="$results
$id|planned"
		return 0
	fi
	if [ "$rc" -ne 0 ]; then
		results="$results
$id|failed ($rc)"
		failed="$id"
		return 1
	fi
	results="$results
$id|ok"
	return 0
}

# @description Set up a professional Neovim environment in one go: check or install the dependencies, install
#   Neovim, create a profile with a starter config, sync the plugins, install the language tools and run a
#   health check. Each step is idempotent, so running it again only fills in what is missing. It stops at the
#   first failing step and prints a summary of what ran.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print every step's actions and change nothing.
# @option -y | --yes Do not ask for confirmation (installing dependencies needs it without a terminal).
# @option -q | --quiet Print only warnings, errors and the summary.
# @option -v | --verbose Show the output of each step.
# @option --channel stable (default) or nightly.
# @option --version A release tag, for example v0.11.4 (instead of the channel).
# @option --profile Profile to create or complete (default: the active one).
# @option --preset minimal, standard (default) or full starter config.
# @option --lang Language presets for the Mason tools (comma or space separated, or `all`).
# @option --activate Make the profile the active one afterwards.
# @option --skip Steps to skip, comma or space separated: env install profile plugins tools health.
# @exitcode 0 Every step succeeded or was skipped.
# @exitcode 1 A step failed (the summary names it).
# @exitcode 2 Invalid option, preset or step.
# @exitcode 9 Declined.
# @example
#   shell::nvim::setup
#   shell::nvim::setup --profile work --preset full --lang "lua go" -y
#   shell::nvim::setup -n --skip env
#
shell::nvim::setup() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Set up Neovim: dependencies, install, profile, plugins, tools, health check"
		shell::logger::usage "shell::nvim::setup [-n] [-y] [--channel C | --version V] [--profile P] [--preset minimal|standard|full] [--lang L] [--activate] [--skip STEPS]"
		shell::logger::option "-n, --dry-run" "Print every step's actions and change nothing"
		shell::logger::option "-y, --yes" "Do not ask for confirmation"
		shell::logger::option "--channel" "stable (default) or nightly"
		shell::logger::option "--version" "A release tag, for example v0.11.4"
		shell::logger::option "--profile" "Profile to create or complete"
		shell::logger::option "--preset" "Starter config: minimal, standard (default) or full"
		shell::logger::option "--lang" "Language presets for the Mason tools"
		shell::logger::option "--activate" "Make the profile the active one afterwards"
		shell::logger::option "--skip" "Steps to skip: env install profile plugins tools health"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::setup --profile work --preset full --lang \"lua go\" -y"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false"
	local channel="" version="" profile="" preset="standard" lang="" activate="false" skip=""
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--channel | --version | --profile | --preset | --lang | --skip)
			[ "$#" -ge 2 ] || {
				shell::logger::error "$1 needs a value"
				return "$RETURN_INVALID"
			}
			case "$1" in
			--channel) channel="$2" ;;
			--version) version="$2" ;;
			--profile) profile="$2" ;;
			--preset) preset="$2" ;;
			--lang) lang="$2" ;;
			--skip) skip="$skip $2" ;;
			esac
			shift
			;;
		--activate) activate="true" ;;
		*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		esac
		shift
	done
	local step
	skip="$(_shell::nvim::words "$skip" | tr '\n' ' ')"
	for step in $(_shell::nvim::words "$skip"); do
		case "$step" in
		env | install | profile | plugins | tools | health) ;;
		*)
			shell::logger::error "Unknown step '$step': choose from env install profile plugins tools health"
			return "$RETURN_INVALID"
			;;
		esac
	done
	case "$preset" in
	minimal | standard | full) ;;
	*)
		shell::logger::error "Unknown preset '$preset': choose minimal, standard or full"
		return "$RETURN_INVALID"
		;;
	esac
	[ -z "$channel" ] || [ -z "$version" ] || {
		shell::logger::error "Use --channel or --version, not both."
		return "$RETURN_INVALID"
	}
	profile="$(_shell::nvim::resolve_profile "$profile")"
	_shell::nvim::appname "$profile" >/dev/null || return "$RETURN_INVALID"
	profile="$(_shell::nvim::profile_name "$profile")"

	# Flags every step understands.
	local -a common=()
	[ "$dry_run" = "true" ] && common=(${common[@]+"${common[@]}"} -n)
	[ "$quiet" = "true" ] && common=(${common[@]+"${common[@]}"} -q)
	[ "$verbose" = "true" ] && common=(${common[@]+"${common[@]}"} -v)
	local -a yesflag=()
	[ "$yes" = "true" ] && yesflag=(-y)
	local -a verflag=()
	[ -n "$channel" ] && verflag=(--channel "$channel")
	[ -n "$version" ] && verflag=(--version "$version")

	local results="" failed="" rc=0
	_shell::nvim::setup_step env _shell::nvim::setup_env ${common[@]+"${common[@]}"} ${yesflag[@]+"${yesflag[@]}"} || rc=1
	[ "$rc" -eq 0 ] && { _shell::nvim::setup_step install shell::nvim::install ${common[@]+"${common[@]}"} ${yesflag[@]+"${yesflag[@]}"} ${verflag[@]+"${verflag[@]}"} || rc=1; }
	[ "$rc" -eq 0 ] && { _shell::nvim::setup_step profile _shell::nvim::setup_profile "$profile" "$preset" ${common[@]+"${common[@]}"} ${yesflag[@]+"${yesflag[@]}"} || rc=1; }
	[ "$rc" -eq 0 ] && { _shell::nvim::setup_step plugins shell::nvim::plugin::sync ${common[@]+"${common[@]}"} --profile "$profile" || rc=1; }
	local -a langflag=()
	[ -n "$lang" ] && langflag=(--lang "$lang")
	[ "$rc" -eq 0 ] && { _shell::nvim::setup_step tools shell::nvim::tools::sync ${common[@]+"${common[@]}"} --profile "$profile" ${langflag[@]+"${langflag[@]}"} || rc=1; }
	[ "$rc" -eq 0 ] && { _shell::nvim::setup_step health shell::nvim::health::check ${common[@]+"${common[@]}"} --profile "$profile" || rc=1; }
	if [ "$rc" -eq 0 ] && [ "$activate" = "true" ]; then
		shell::nvim::profile::switch ${common[@]+"${common[@]}"} "$profile" || rc=1
	fi

	local line id outcome
	shell::logger::info "Setup summary for profile '$profile':"
	while IFS= read -r line; do
		[ -n "$line" ] || continue
		id="${line%%|*}"
		outcome="${line#*|}"
		printf '  %-9s %s\n' "$id" "$outcome"
	done <<EOR
$results
EOR
	if [ "$rc" -ne 0 ]; then
		shell::logger::error "Setup stopped at the '${failed:-activate}' step. Fix it and run the command again: finished steps are skipped quickly."
		return "$RETURN_FAILURE"
	fi
	_shell::nvim::ok "Neovim is ready (profile '$profile'). Start it with: NVIM_APPNAME=$(_shell::nvim::appname "$profile") nvim"
	return "$RETURN_SUCCESS"
}

# @internal
# @description Step `env`: install the missing required tools (the report itself is quiet unless something is missing).
# @arg $@ string Flags: -n -q -v -y.
# @exitcode 0 Everything required is present afterwards.
# @exitcode N The exit code of `shell::nvim::env::install`.
# @example
#   _shell::nvim::setup_env -y
#
_shell::nvim::setup_env() {
	shell::nvim::env::check -q >/dev/null 2>&1 && return 0
	shell::nvim::env::install "$@"
}

# @internal
# @description Step `profile`: create the profile with a preset, or fill in the missing files of an existing one.
# @arg $1 string Profile name.
# @arg $2 string Preset.
# @arg $@ string Flags: -n -q -v -y.
# @exitcode 0 The profile has its starter config.
# @exitcode N The exit code of the underlying function.
# @example
#   _shell::nvim::setup_profile work standard -y
#
_shell::nvim::setup_profile() {
	local profile="$1" preset="$2"
	shift 2
	if _shell::nvim::profile_exists "$profile"; then
		shell::nvim::scaffold --profile "$profile" --preset "$preset" "$@"
	else
		shell::nvim::profile::create "$profile" --preset "$preset" "$@"
	fi
}
