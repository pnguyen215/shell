#!/usr/bin/env bash
# @file nvim/ai.sh
# @brief AI integration for the Neovim config: Claude Code and OpenCode in a terminal split, with a master switch.
# @description
#   Design: each provider is a command line program run in a terminal split (`claude`, `opencode`), driven by Vim-style
#   keymaps that paste a prompt (ask, explain, refactor, edit, with the visual selection as context) into it. There
#   is no AI Neovim plugin: the programs change faster than any plugin, a split works with every version, nothing
#   extra is installed or synced, and no third-party Lua ever sees a credential.
#
#   Features: `ai.enabled` is the master switch; `ai.claude` and `ai.opencode` require it. While the master is off,
#   nothing AI is generated (the provider flags keep their state, so switching back on restores them).
#
#   Secrets: no API key is ever written to a generated Lua file, to `ai.conf`, to the flag file or to a backup. When
#   Neovim starts a provider it reads the key from the environment (ANTHROPIC_API_KEY, OPENAI_API_KEY, ...) and, when
#   the variable is not set, from the library's key store `key.conf` (`shell::conf::key::*`, the same place the other
#   functions use; its values are base64-encoded, not encrypted). `shell::nvim::ai::key` stores a key there. Sign-in
#   files the tools keep themselves (`~/.claude`, OpenCode's auth.json) are detected by name and never read.
#   Settings that are not secret (model, provider) live in `~/.shell-config/nvim/profiles/<profile>/ai.conf`.

# @internal
# @description Print the path of a profile's AI settings file.
# @arg $1 string Profile name.
# @stdout The path.
# @exitcode 0 Success.
# @exitcode 2 Invalid profile name.
# @example
#   file="$(_shell::nvim::ai_file work)"
#
_shell::nvim::ai_file() {
	_shell::nvim::appname "${1-}" >/dev/null || return "$RETURN_INVALID"
	printf '%s/%s/ai.conf\n' "$SHELL_NVIM_PROFILES_DIR" "$(_shell::nvim::profile_name "$1")"
}

# @internal
# @description Read one setting of a profile's ai.conf (empty when unset).
# @arg $1 string Profile name.
# @arg $2 string Setting (`claude_model`, `opencode_provider`, `opencode_model`, `opencode_env`).
# @stdout The value.
# @exitcode 0 Always.
# @example
#   model="$(_shell::nvim::ai_get work claude_model)"
#
_shell::nvim::ai_get() {
	local file
	file="$(_shell::nvim::ai_file "$1")" || return 0
	[ -f "$file" ] || return 0
	awk -v k="$2" '/^[ \t]*#/ { next } { i = index($0, "="); if (i && substr($0, 1, i - 1) == k) v = substr($0, i + 1) } END { print v }' "$file"
}

# @internal
# @description Set (or, with an empty value, remove) one setting of ai.conf: atomic write, mode 600. Uses the caller's dry_run.
# @arg $1 string Profile name.
# @arg $2 string Setting.
# @arg $3 string Value (empty removes it).
# @exitcode 0 Written, or dry-run.
# @exitcode 1 The write failed.
# @example
#   _shell::nvim::ai_put work claude_model sonnet
#
_shell::nvim::ai_put() {
	local file dir tmp
	file="$(_shell::nvim::ai_file "$1")" || return "$RETURN_INVALID"
	if [ "${dry_run-}" = "true" ]; then
		_shell::nvim::info "[dry-run] would set $2=${3:-<unset>} in $file"
		return 0
	fi
	dir="${file%/*}"
	(umask 077 && mkdir -p "$dir") || return "$RETURN_FAILURE"
	tmp="$(mktemp "$dir/.ai.XXXXXX")" || return "$RETURN_FAILURE"
	{
		printf '# Neovim AI settings (shell::nvim::ai::set). Not secret: model and provider names only, never a key.\n'
		if [ -f "$file" ]; then
			SHELL_NVIM_K="$2" awk '/^[ \t]*#/ { next } { i = index($0, "="); if (i && substr($0, 1, i - 1) == ENVIRON["SHELL_NVIM_K"]) next; print }' "$file"
		fi
		[ -z "$3" ] || printf '%s=%s\n' "$2" "$3"
	} >"$tmp" && chmod 600 "$tmp" && mv -f "$tmp" "$file" || {
		rm -f "$tmp"
		return "$RETURN_FAILURE"
	}
}

# @internal
# @description Print the environment variable that holds the API key of an OpenCode provider.
# @arg $1 string Provider id (`anthropic`, `openai`, `openrouter`, `google`).
# @stdout The variable name, or nothing for an unknown provider.
# @exitcode 0 Always.
# @example
#   _shell::nvim::ai_provider_env openai   # OPENAI_API_KEY
#
_shell::nvim::ai_provider_env() {
	case "${1-}" in
	anthropic) echo ANTHROPIC_API_KEY ;;
	openai) echo OPENAI_API_KEY ;;
	openrouter) echo OPENROUTER_API_KEY ;;
	google) echo GOOGLE_GENERATIVE_AI_API_KEY ;;
	esac
}

# @internal
# @description Print the key variables a provider tool uses, one per line: the configured one, else the provider's.
# @arg $1 string Profile name.
# @arg $2 string Tool (`claude` or `opencode`).
# @stdout Variable names.
# @exitcode 0 Always.
# @example
#   _shell::nvim::ai_env_names work opencode
#
_shell::nvim::ai_env_names() {
	local v prov
	if [ "$2" = "claude" ]; then
		echo ANTHROPIC_API_KEY
		return 0
	fi
	v="$(_shell::nvim::ai_get "$1" opencode_env)"
	if [ -n "$v" ]; then
		echo "$v"
		return 0
	fi
	prov="$(_shell::nvim::ai_get "$1" opencode_provider)"
	v="$(_shell::nvim::ai_provider_env "$prov")"
	if [ -n "$v" ]; then
		echo "$v"
		return 0
	fi
	printf '%s\n' ANTHROPIC_API_KEY OPENAI_API_KEY OPENROUTER_API_KEY GOOGLE_GENERATIVE_AI_API_KEY
}

# @internal
# @description Tell where a provider's credential comes from, without reading or printing a value: the environment, the
#   library's key store, or the sign-in file the tool keeps itself.
# @arg $1 string Profile name.
# @arg $2 string Tool (`claude` or `opencode`).
# @stdout `env (NAME)`, `key store (NAME)` or `login file`; nothing when missing.
# @exitcode 0 A credential exists.
# @exitcode 1 Missing.
# @example
#   src="$(_shell::nvim::ai_cred work claude)" || echo missing
#
_shell::nvim::ai_cred() {
	local n login
	for n in $(_shell::nvim::ai_env_names "$1" "$2"); do
		if [ -n "$(printenv "$n" 2>/dev/null)" ]; then
			printf 'env (%s)\n' "$n"
			return 0
		fi
	done
	for n in $(_shell::nvim::ai_env_names "$1" "$2"); do
		if _shell::conf::entry "${SHELL_KEY_FILE:-}" "$n" >/dev/null 2>&1; then
			printf 'key store (%s)\n' "$n"
			return 0
		fi
	done
	if [ "$2" = "claude" ]; then login="$HOME/.claude/.credentials.json"; else login="${XDG_DATA_HOME:-$HOME/.local/share}/opencode/auth.json"; fi
	if [ -f "$login" ]; then
		printf 'login file\n'
		return 0
	fi
	return 1
}

# @internal
# @description Generate `lua/shell_managed/ai.lua`: the non-secret AI settings (model, provider) and the path of the key
#   store, which Lua reads at run time. Never contains a key. Called by the managed-layer generator. Uses the caller's dry_run.
# @arg $1 string Profile name.
# @exitcode 0 Written, unchanged, skipped, or dry-run.
# @exitcode 1 The write failed.
# @example
#   _shell::nvim::ai_lua_write work
#
_shell::nvim::ai_lua_write() {
	local profile="$1" cfg cm op om oe kf content rc=0
	cfg="$(_shell::nvim::profile_dir "$profile" config)" || return "$RETURN_INVALID"
	[ -f "$cfg/init.lua" ] || [ -f "$cfg/init.vim" ] || return 0
	cm="$(_shell::nvim::ai_get "$profile" claude_model)"
	op="$(_shell::nvim::ai_get "$profile" opencode_provider)"
	om="$(_shell::nvim::ai_get "$profile" opencode_model)"
	oe="$(_shell::nvim::ai_get "$profile" opencode_env)"
	kf="${SHELL_KEY_FILE:-}"
	case "$kf" in *[\"\\]* | *"
"*) kf="" ;; esac
	content="-- GENERATED by shell::nvim (shell::nvim::ai::set). Settings only: an API key is never written here; it is read from the environment or the key store when a provider starts.
return {"
	[ -z "$kf" ] || content="$content
  key_file = \"$kf\","
	content="$content
  claude = { model = \"$cm\" },
  opencode = { provider = \"$op\", model = \"$om\", env = \"$oe\" },
}"
	_shell::nvim::write_managed "$cfg/lua/shell_managed/ai.lua" "$content" || rc=$?
	[ "$rc" -eq 0 ] || [ "$rc" -eq "$RETURN_EXISTS" ] || return "$rc"
	return 0
}

# @internal
# @description Turn provider names (`claude`, `opencode`, `all`) into feature keys, one per line.
# @arg $1 string Names.
# @stdout Feature keys.
# @exitcode 0 Resolved.
# @exitcode 3 Unknown provider.
# @example
#   _shell::nvim::ai_keys "claude opencode"
#
_shell::nvim::ai_keys() {
	local n
	for n in $(_shell::nvim::words "$1"); do
		case "$n" in
		claude | opencode) printf 'ai.%s\n' "$n" ;;
		ai.claude | ai.opencode) printf '%s\n' "$n" ;;
		all) printf '%s\n' ai.claude ai.opencode ;;
		*)
			shell::logger::error "Unknown provider '$n': choose claude, opencode or all."
			return "$RETURN_NOT_FOUND"
			;;
		esac
	done
}

# @description List the AI features: the master switch and the providers, with state and missing programs.
# @option -h | --help Show help and return.
# @option --profile Profile (default: the active one).
# @exitcode 0 Printed.
# @exitcode 2 Invalid option.
# @example
#   shell::nvim::ai::list
#
shell::nvim::ai::list() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "List the AI features"
		shell::logger::usage "shell::nvim::ai::list [--profile P]"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::ai::list"
		return "$RETURN_SUCCESS"
	fi
	local profile=""
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--profile)
			[ "$#" -ge 2 ] || {
				shell::logger::error "--profile needs a value"
				return "$RETURN_INVALID"
			}
			profile="$2"
			shift
			;;
		*)
			shell::logger::error "Unknown option: $1"
			return "$RETURN_INVALID"
			;;
		esac
		shift
	done
	profile="$(_shell::nvim::preset_profile "$profile")" || return $?
	_shell::nvim::preset_table "$profile" ai all
}

# @description Enable AI providers (`claude`, `opencode` or `all`). The master switch `ai.enabled` is turned on too
#   (with confirmation). Missing programs, a missing credential and keymap conflicts are reported afterwards.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print what would change and write nothing.
# @option -y | --yes Do not ask for confirmation.
# @option -q | --quiet Print only warnings and errors.
# @option --profile Profile (default: the active one).
# @option --sync Also run the headless plugin sync.
# @arg $@ string Providers.
# @exitcode 0 Enabled.
# @exitcode 2 Invalid option, or no provider given.
# @exitcode 3 Unknown provider.
# @exitcode 9 Declined.
# @example
#   shell::nvim::ai::enable claude
#   shell::nvim::ai::enable all -y
#
shell::nvim::ai::enable() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Enable AI providers in Neovim"
		shell::logger::usage "shell::nvim::ai::enable [-n] [-y] [--profile P] [--sync] <claude|opencode|all>..."
		shell::logger::option "-n, --dry-run" "Print what would change and write nothing"
		shell::logger::option "-y, --yes" "Do not ask for confirmation"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--sync" "Also run the headless plugin sync"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::note "API keys are never written to Lua files: see shell::nvim::ai::key and shell::nvim::ai::status."
		shell::logger::example "shell::nvim::ai::enable claude"
		return "$RETURN_SUCCESS"
	fi
	_shell::nvim::ai_change enable "$@"
}

# @description Disable AI providers. The master switch stays as it is.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print what would change and write nothing.
# @option -y | --yes Do not ask for confirmation.
# @option -q | --quiet Print only warnings and errors.
# @option --profile Profile (default: the active one).
# @option --sync Also run the headless plugin sync.
# @arg $@ string Providers.
# @exitcode 0 Disabled.
# @exitcode 2 Invalid option, or no provider given.
# @exitcode 3 Unknown provider.
# @example
#   shell::nvim::ai::disable opencode
#
shell::nvim::ai::disable() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Disable AI providers in Neovim"
		shell::logger::usage "shell::nvim::ai::disable [-n] [-y] [--profile P] [--sync] <claude|opencode|all>..."
		shell::logger::option "-n, --dry-run" "Print what would change and write nothing"
		shell::logger::option "-y, --yes" "Do not ask for confirmation"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--sync" "Also run the headless plugin sync"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::ai::disable all"
		return "$RETURN_SUCCESS"
	fi
	_shell::nvim::ai_change disable "$@"
}

# @internal
# @description Shared body of `ai::enable` and `ai::disable`.
# @arg $1 string `enable` or `disable`.
# @arg $@ string Options and providers.
# @exitcode 0 Done.
# @exitcode 2 Invalid option.
# @exitcode 3 Unknown provider.
# @example
#   _shell::nvim::ai_change enable claude
#
_shell::nvim::ai_change() {
	local action="$1"
	shift
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" names="" sync="false"
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--profile)
			[ "$#" -ge 2 ] || {
				shell::logger::error "--profile needs a value"
				return "$RETURN_INVALID"
			}
			profile="$2"
			shift
			;;
		--sync) sync="true" ;;
		-*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		*) names="$names $1" ;;
		esac
		shift
	done
	[ -n "$(printf '%s' "$names" | tr -d ' ')" ] || {
		shell::logger::error "Name a provider: claude, opencode or all."
		return "$RETURN_INVALID"
	}
	profile="$(_shell::nvim::preset_profile "$profile")" || return $?
	local keys line k tool
	keys="$(_shell::nvim::ai_keys "$names")" || return $?
	local -a flags=(--profile "$profile") karr=()
	[ "$dry_run" = "true" ] && flags+=(-n)
	[ "$yes" = "true" ] && flags+=(-y)
	[ "$quiet" = "true" ] && flags+=(-q)
	[ "$sync" = "true" ] && flags+=(--sync)
	while IFS= read -r line; do [ -n "$line" ] && karr+=("$line"); done <<EOF
$keys
EOF
	if [ "$action" = "disable" ]; then
		shell::nvim::feature::disable "${flags[@]}" "${karr[@]}"
		return $?
	fi
	shell::nvim::feature::enable "${flags[@]}" "${karr[@]}" || return $?
	_shell::nvim::preset_report "$profile" ai "${karr[@]}" || shell::logger::warn "Enabled, but a program is missing: install it, then check with shell::nvim::ai::test."
	for k in "${karr[@]}"; do
		tool="${k#ai.}"
		_shell::nvim::ai_cred "$profile" "$tool" >/dev/null || shell::logger::warn "$tool: no credential found. Set the environment variable, store a key with shell::nvim::ai::key $tool, or sign in with the tool."
	done
	_shell::nvim::preset_conflict_note "$profile"
	return "$RETURN_SUCCESS"
}

# @description Turn the AI master switch on or off. Off removes every AI keymap from the managed layer at once; the
#   provider flags are kept, so `on` brings back exactly what was enabled.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print what would change and write nothing.
# @option -q | --quiet Print only warnings and errors.
# @option --profile Profile (default: the active one).
# @option --sync Also run the headless plugin sync.
# @arg $1 string `on` or `off`.
# @exitcode 0 Switched (or already in that state).
# @exitcode 2 Invalid option or argument.
# @example
#   shell::nvim::ai::switch off
#   shell::nvim::ai::switch on --profile work
#
shell::nvim::ai::switch() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Turn the Neovim AI master switch on or off"
		shell::logger::usage "shell::nvim::ai::switch [-n] [--profile P] [--sync] <on|off>"
		shell::logger::option "-n, --dry-run" "Print what would change and write nothing"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--sync" "Also run the headless plugin sync"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::ai::switch off"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" want="" sync="false"
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--profile)
			[ "$#" -ge 2 ] || {
				shell::logger::error "--profile needs a value"
				return "$RETURN_INVALID"
			}
			profile="$2"
			shift
			;;
		--sync) sync="true" ;;
		on | off) want="$1" ;;
		-*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		*)
			shell::logger::error "Say on or off, not '$1'."
			return "$RETURN_INVALID"
			;;
		esac
		shift
	done
	[ -n "$want" ] || {
		shell::logger::error "Say on or off."
		return "$RETURN_INVALID"
	}
	profile="$(_shell::nvim::preset_profile "$profile")" || return $?
	if [ "$(_shell::nvim::flag_state "$profile" ai.enabled)" = "$want" ]; then
		_shell::nvim::info "The AI master switch is already $want."
		return "$RETURN_SUCCESS"
	fi
	if [ "$dry_run" = "true" ]; then
		_shell::nvim::info "[dry-run] would turn the AI master switch $want for profile '$profile'"
	else
		_shell::nvim::flag_set "$profile" ai.enabled "$want" || {
			shell::logger::error "Could not write the flag file for profile '$profile'."
			return "$RETURN_FAILURE"
		}
		_shell::nvim::ok "The AI master switch is now $want."
	fi
	_shell::nvim::managed_write "$profile" || return $?
	if [ "$sync" = "true" ]; then
		if [ "$dry_run" = "true" ]; then shell::nvim::plugin::sync -n --profile "$profile"; else shell::nvim::plugin::sync --profile "$profile" || return $?; fi
	fi
	[ "$dry_run" = "true" ] || _shell::nvim::info "Takes effect at the next Neovim start."
	return "$RETURN_SUCCESS"
}

# @description Set a provider's model (and, for OpenCode, the provider id and the API-key variable). Stored in the
#   profile's ai.conf (no secrets) and passed to the program as `--model` when it starts. `default` removes a setting.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print what would change and write nothing.
# @option -q | --quiet Print only warnings and errors.
# @option --profile Profile (default: the active one).
# @option --model Model name (`sonnet`, `opus`, `claude-sonnet-4-5`, ...).
# @option --provider OpenCode provider id (`anthropic`, `openai`, `openrouter`, `google`, ...).
# @option --env OpenCode only: variable that holds the provider's API key (default: derived from the provider).
# @arg $1 string `claude` or `opencode`.
# @exitcode 0 Saved.
# @exitcode 2 Invalid option or value.
# @example
#   shell::nvim::ai::set claude --model sonnet
#   shell::nvim::ai::set opencode --provider anthropic --model claude-sonnet-4-5
#
shell::nvim::ai::set() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Set the AI provider and model used by the Neovim keymaps"
		shell::logger::usage "shell::nvim::ai::set [-n] [--profile P] <claude|opencode> [--model M] [--provider P] [--env VAR]"
		shell::logger::option "-n, --dry-run" "Print what would change and write nothing"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--model" "Model name (default removes the setting)"
		shell::logger::option "--provider" "OpenCode provider id"
		shell::logger::option "--env" "OpenCode: variable holding the provider's API key"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::note "Only names are stored. Keys are read from the environment or the key store (shell::nvim::ai::key)."
		shell::logger::example "shell::nvim::ai::set claude --model sonnet"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" tool="" model="" provider="" envname="" have_model="false" have_provider="false" have_env="false"
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--profile | --model | --provider | --env)
			[ "$#" -ge 2 ] || {
				shell::logger::error "$1 needs a value"
				return "$RETURN_INVALID"
			}
			case "$1" in
			--profile) profile="$2" ;;
			--model)
				model="$2"
				have_model="true"
				;;
			--provider)
				provider="$2"
				have_provider="true"
				;;
			--env)
				envname="$2"
				have_env="true"
				;;
			esac
			shift
			;;
		claude | opencode) tool="$1" ;;
		-*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		*)
			shell::logger::error "Unknown provider '$1': choose claude or opencode."
			return "$RETURN_INVALID"
			;;
		esac
		shift
	done
	[ -n "$tool" ] || {
		shell::logger::error "Name a provider: claude or opencode."
		return "$RETURN_INVALID"
	}
	[ "$have_model" = "true" ] || [ "$have_provider" = "true" ] || [ "$have_env" = "true" ] || {
		shell::logger::error "Nothing to set: give --model, --provider or --env."
		return "$RETURN_INVALID"
	}
	if [ "$tool" = "claude" ] && { [ "$have_provider" = "true" ] || [ "$have_env" = "true" ]; }; then
		shell::logger::error "--provider and --env apply to opencode only (Claude Code uses ANTHROPIC_API_KEY)."
		return "$RETURN_INVALID"
	fi
	[ "$model" = "default" ] && model=""
	[ "$provider" = "default" ] && provider=""
	[ "$envname" = "default" ] && envname=""
	case "$model" in *[!A-Za-z0-9._:/@+-]*)
		shell::logger::error "Invalid model name '$model': letters, digits and . _ : / @ + - only."
		return "$RETURN_INVALID"
		;;
	esac
	case "$provider" in *[!A-Za-z0-9._-]*)
		shell::logger::error "Invalid provider '$provider': letters, digits and . _ - only."
		return "$RETURN_INVALID"
		;;
	esac
	case "$envname" in "" | [[:upper:]]*) ;; *)
		shell::logger::error "Invalid variable name '$envname': upper case letters, digits and _ only."
		return "$RETURN_INVALID"
		;;
	esac
	case "$envname" in *[![:upper:][:digit:]_]*)
		shell::logger::error "Invalid variable name '$envname': upper case letters, digits and _ only."
		return "$RETURN_INVALID"
		;;
	esac
	profile="$(_shell::nvim::preset_profile "$profile")" || return $?
	[ "$have_model" = "true" ] && { _shell::nvim::ai_put "$profile" "${tool}_model" "$model" || return $?; }
	[ "$have_provider" = "true" ] && { _shell::nvim::ai_put "$profile" opencode_provider "$provider" || return $?; }
	[ "$have_env" = "true" ] && { _shell::nvim::ai_put "$profile" opencode_env "$envname" || return $?; }
	_shell::nvim::managed_write "$profile" || return $?
	_shell::nvim::ok "Saved the $tool settings for profile '$profile'."
	return "$RETURN_SUCCESS"
}

# @description Show the AI setup of a profile: the master switch, each provider's state, whether its program is installed,
#   where its credential comes from (never the value) and the model it will start with.
# @option -h | --help Show help and return.
# @option --profile Profile (default: the active one).
# @exitcode 0 Printed.
# @exitcode 2 Invalid option.
# @example
#   shell::nvim::ai::status
#
shell::nvim::ai::status() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Show the AI setup of a Neovim profile"
		shell::logger::usage "shell::nvim::ai::status [--profile P]"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::note "Credentials are reported as present or missing, never printed."
		shell::logger::example "shell::nvim::ai::status"
		return "$RETURN_SUCCESS"
	fi
	local profile=""
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--profile)
			[ "$#" -ge 2 ] || {
				shell::logger::error "--profile needs a value"
				return "$RETURN_INVALID"
			}
			profile="$2"
			shift
			;;
		*)
			shell::logger::error "Unknown option: $1"
			return "$RETURN_INVALID"
			;;
		esac
		shift
	done
	profile="$(_shell::nvim::preset_profile "$profile")" || return $?
	local master tool st bin cred model prov
	master="$(_shell::nvim::flag_state "$profile" ai.enabled)"
	printf 'Master switch: %s (profile %s)\n' "$master" "$profile"
	printf '%-9s %-14s %-24s %-30s %s\n' "PROVIDER" "FEATURE" "PROGRAM" "CREDENTIAL" "MODEL"
	for tool in claude opencode; do
		st="$(_shell::nvim::flag_state "$profile" "ai.$tool")"
		[ "$st" = "on" ] && [ "$master" != "on" ] && st="on (master off)"
		bin="$(command -v "$tool" 2>/dev/null)" || bin=""
		cred="$(_shell::nvim::ai_cred "$profile" "$tool")" || cred=""
		model="$(_shell::nvim::ai_get "$profile" "${tool}_model")"
		if [ "$tool" = "opencode" ]; then
			prov="$(_shell::nvim::ai_get "$profile" opencode_provider)"
			[ -z "$prov" ] || model="$prov/${model:-default}"
		fi
		printf '%-9s %-14s %-24s %-30s %s\n' "$tool" "$st" "${bin:-missing}" "${cred:-missing}" "${model:-default}"
	done
	[ "$master" = "on" ] || shell::logger::info "The master switch is off: no AI keymap is active (shell::nvim::ai::switch on)."
	return "$RETURN_SUCCESS"
}

# @description Check each enabled provider end to end: the master switch and feature are in effect, the program is found
#   and answers `--version`, a credential exists, and the managed layer contains its keymaps. Reports every check.
# @option -h | --help Show help and return.
# @option --profile Profile (default: the active one).
# @arg $@ string Optional providers (default: the enabled ones).
# @exitcode 0 Every check passed.
# @exitcode 1 A check failed (master off, no credential, the program failed, keymaps not generated).
# @exitcode 2 Invalid option.
# @exitcode 3 A program is not installed.
# @example
#   shell::nvim::ai::test
#   shell::nvim::ai::test claude --profile work
#
shell::nvim::ai::test() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Test the AI setup of a Neovim profile"
		shell::logger::usage "shell::nvim::ai::test [--profile P] [claude|opencode]..."
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::ai::test claude"
		return "$RETURN_SUCCESS"
	fi
	local profile="" names=""
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--profile)
			[ "$#" -ge 2 ] || {
				shell::logger::error "--profile needs a value"
				return "$RETURN_INVALID"
			}
			profile="$2"
			shift
			;;
		-*)
			shell::logger::error "Unknown option: $1"
			return "$RETURN_INVALID"
			;;
		*) names="$names $1" ;;
		esac
		shift
	done
	profile="$(_shell::nvim::preset_profile "$profile")" || return $?
	local tool tools="" rc=0 bin ver cred cfg
	if [ -n "$(printf '%s' "$names" | tr -d ' ')" ]; then
		for tool in $(_shell::nvim::ai_keys "$names" | sed 's/^ai\.//'); do tools="$tools $tool"; done
		[ -n "$tools" ] || return "$RETURN_NOT_FOUND"
	else
		for tool in claude opencode; do
			[ "$(_shell::nvim::flag_state "$profile" "ai.$tool")" = "on" ] && tools="$tools $tool"
		done
	fi
	if [ -z "$(printf '%s' "$tools" | tr -d ' ')" ]; then
		shell::logger::warn "No AI provider is enabled for profile '$profile' (shell::nvim::ai::enable claude)."
		return "$RETURN_FAILURE"
	fi
	cfg="$(_shell::nvim::profile_dir "$profile" config)"
	for tool in $(_shell::nvim::words "$tools"); do
		printf '%s\n' "$tool:"
		if _shell::nvim::feature_effective "$profile" "ai.$tool"; then
			shell::logger::success "  feature in effect (master switch on, ai.$tool on)"
		else
			shell::logger::warn "  not in effect: turn on the master switch (shell::nvim::ai::switch on) and ai.$tool"
			[ "$rc" -eq 0 ] && rc="$RETURN_FAILURE"
		fi
		bin="$(command -v "$tool" 2>/dev/null)" || bin=""
		if [ -z "$bin" ]; then
			shell::logger::warn "  program '$tool' not found on PATH"
			rc="$RETURN_NOT_FOUND"
			continue
		fi
		if ver="$("$bin" --version 2>&1 | sed -n '1p')" && [ -n "$ver" ]; then
			shell::logger::success "  $bin answers --version: $ver"
		else
			shell::logger::warn "  $bin did not answer --version"
			[ "$rc" -eq 0 ] && rc="$RETURN_FAILURE"
		fi
		if cred="$(_shell::nvim::ai_cred "$profile" "$tool")"; then
			shell::logger::success "  credential present: $cred"
		else
			shell::logger::warn "  no credential: set the variable, run shell::nvim::ai::key $tool, or sign in with the tool"
			[ "$rc" -eq 0 ] && rc="$RETURN_FAILURE"
		fi
		if [ -f "$cfg/lua/plugins/zz_managed.lua" ] && grep -q "shell-ai-$tool" "$cfg/lua/plugins/zz_managed.lua"; then
			shell::logger::success "  keymaps are in the managed layer"
		else
			shell::logger::warn "  keymaps are not generated yet (shell::nvim::feature::sync)"
			[ "$rc" -eq 0 ] && rc="$RETURN_FAILURE"
		fi
	done
	return "$rc"
}

# @description Store an API key in the library's key store (`key.conf`), the place Neovim reads it from when it
#   starts a provider and the environment variable is not set. The key is typed without echo (or piped with `--stdin`),
#   never printed, never put in a Lua file. The key store holds base64, not encryption: keep its mode private.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print what would be stored (the name only) and store nothing.
# @option --profile Profile (default: the active one), used to find the OpenCode provider's variable.
# @option --stdin Read the key from standard input instead of asking.
# @arg $1 string `claude` or `opencode`.
# @exitcode 0 Stored.
# @exitcode 2 Invalid option, an empty key, or no terminal and no `--stdin`.
# @exitcode 8 The key was empty.
# @example
#   shell::nvim::ai::key claude
#   printf '%s' "$ANTHROPIC_API_KEY" | shell::nvim::ai::key claude --stdin
#
shell::nvim::ai::key() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Store an AI provider's API key in the library's key store"
		shell::logger::usage "shell::nvim::ai::key [-n] [--profile P] [--stdin] <claude|opencode>"
		shell::logger::option "-n, --dry-run" "Show the variable name that would be stored, store nothing"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--stdin" "Read the key from standard input"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::note "The key is never printed or written to a Lua file. Prefer the environment variable if you can."
		shell::logger::example "shell::nvim::ai::key claude"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" tool="" use_stdin="false"
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--profile)
			[ "$#" -ge 2 ] || {
				shell::logger::error "--profile needs a value"
				return "$RETURN_INVALID"
			}
			profile="$2"
			shift
			;;
		--stdin) use_stdin="true" ;;
		claude | opencode) tool="$1" ;;
		-*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		*)
			shell::logger::error "Unknown provider '$1': choose claude or opencode."
			return "$RETURN_INVALID"
			;;
		esac
		shift
	done
	[ -n "$tool" ] || {
		shell::logger::error "Name a provider: claude or opencode."
		return "$RETURN_INVALID"
	}
	profile="$(_shell::nvim::preset_profile "$profile")" || return $?
	local name value=""
	name="$(_shell::nvim::ai_env_names "$profile" "$tool" | sed -n '1p')"
	if [ "$tool" = "opencode" ] && [ -z "$(_shell::nvim::ai_get "$profile" opencode_env)" ] && [ -z "$(_shell::nvim::ai_provider_env "$(_shell::nvim::ai_get "$profile" opencode_provider)")" ]; then
		shell::logger::error "Set the OpenCode provider first (shell::nvim::ai::set opencode --provider anthropic) or name the variable with --env."
		return "$RETURN_INVALID"
	fi
	if [ "$dry_run" = "true" ]; then
		_shell::nvim::info "[dry-run] would store the key as $name in $SHELL_KEY_FILE"
		return "$RETURN_SUCCESS"
	fi
	if [ "$use_stdin" = "true" ]; then
		IFS= read -r value || true
	else
		[ -t 0 ] || {
			shell::logger::error "No terminal to type the key in: pipe it with --stdin, or set $name in the environment."
			return "$RETURN_INVALID"
		}
		printf 'API key for %s (%s), input is hidden: ' "$tool" "$name" >&2
		read -rs value
		printf '\n' >&2
	fi
	[ -n "$value" ] || {
		shell::logger::error "The key is empty: nothing stored."
		return "$RETURN_EMPTY"
	}
	shell::conf::key::add "$name" "$value" >/dev/null || {
		value=""
		shell::logger::error "Could not store $name in the key store."
		return "$RETURN_FAILURE"
	}
	value=""
	[ ! -f "$SHELL_KEY_FILE" ] || chmod 600 "$SHELL_KEY_FILE" 2>/dev/null
	_shell::nvim::ok "Stored $name in the key store. It is read when Neovim starts $tool; it is not written to any Lua file."
	return "$RETURN_SUCCESS"
}

# @description Pick the AI features with fzf (master switch and providers). A thin wrapper over
#   `shell::nvim::feature::fzf --group ai`.
# @option -h | --help Show help and return.
# @option -n | --dry-run Choose, but only print what would change.
# @option -y | --yes Do not ask for confirmation.
# @option --profile Profile (default: the active one).
# @option --sync Run the headless plugin sync after each change.
# @exitcode 0 Left the picker.
# @exitcode 2 Invalid option.
# @exitcode 3 fzf is missing and could not be installed.
# @example
#   shell::nvim::ai::fzf
#
shell::nvim::ai::fzf() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Pick the Neovim AI features and turn them on or off"
		shell::logger::usage "shell::nvim::ai::fzf [-n] [-y] [--profile P] [--sync]"
		shell::logger::option "-n, --dry-run" "Choose, but only print what would change"
		shell::logger::option "-y, --yes" "Do not ask for confirmation"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--sync" "Run the headless plugin sync after each change"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::ai::fzf"
		return "$RETURN_SUCCESS"
	fi
	shell::nvim::feature::fzf --group ai "$@"
}

# @description Install the security-audit agent skill into Claude Code and OpenCode: a thin wrapper over the library's
#   existing installer `shell::skill::audit::install`, so the skill logic lives in one place.
# @arg $@ string Options of `shell::skill::audit::install` (for example `--tool claude`, `-n`).
# @exitcode 0 Installed.
# @exitcode N Exit status of `shell::skill::audit::install`.
# @example
#   shell::nvim::ai::skills --tool claude
#
shell::nvim::ai::skills() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Install the security-audit skill into Claude Code and OpenCode"
		shell::logger::usage "shell::nvim::ai::skills [shell::skill::audit::install options]"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::note "Wraps shell::skill::audit::install; run it with -h to see its options."
		shell::logger::example "shell::nvim::ai::skills --tool claude"
		return "$RETURN_SUCCESS"
	fi
	shell::skill::audit::install "$@"
}
