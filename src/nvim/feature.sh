#!/usr/bin/env bash
# @file nvim/feature.sh
# @brief Feature registry and runtime toggles for the Neovim config (enable, disable, toggle, status, list).
# @description
#   A feature is a named switch (`lsp.completion`, `tools.git`, `theme.dracula`, ...) declared in a registry file.
#   Registry files are INI-like data, read and never sourced: the shipped ones in `src/data/nvim/registry/` and
#   your own in `~/.shell-config/nvim/registry.d/*.conf` (a later file wins for a key). See core.conf for the syntax.
#   The same files declare menu entries (`[menu ...]`) and backup extras (`[backup ...]`).
#
#   State is one declarative file per profile, `~/.shell-config/nvim/profiles/<profile>/features.conf`
#   (`key=on|off`, one line per feature; unknown keys are kept). From it the toolkit generates a managed Lua layer in
#   the profile's config (`lua/shell_managed/init.lua` and `lua/plugins/zz_managed.lua`) that switches plugins off with
#   lazy.nvim's `enabled = false` and injects the specs of enabled features. Your own files are never edited.
#   Generated files start with a `GENERATED` header; a file without it is yours and is left alone.
#   Changes apply at the next Neovim start (`--sync` also runs the headless plugin sync).

# @internal
# @description Parse one registry file into tab separated records (see the layout below). Invalid ids are skipped.
#   feature: kind id group desc default requires exclusive plugins spec detect colorscheme dir keys needs hint
#            (keys: `mode lhs description` entries joined by `;`; needs: executables joined by `,`)
#   menu:    kind id group label desc run args ask pick dir
#   backup:  kind id path secret dir
# @arg $1 string The file.
# @arg $2 string Directory of the file (for `spec` paths).
# @stdout Records.
# @exitcode 0 Always.
# @example
#   _shell::nvim::registry_file core.conf "$dir"
#
_shell::nvim::registry_file() {
	awk -v dir="$2" '
	function emit(   out) {
		if (kind == "") return
		if (kind == "feature") out = "feature\t" id "\t" f["group"] "\t" f["desc"] "\t" f["default"] "\t" f["requires"] "\t" f["exclusive"] "\t" f["plugin"] "\t" f["spec"] "\t" f["detect"] "\t" f["colorscheme"] "\t" dir "\t" f["key"] "\t" f["need"] "\t" f["hint"]
		else if (kind == "menu") out = "menu\t" id "\t" f["group"] "\t" f["label"] "\t" f["desc"] "\t" f["run"] "\t" f["args"] "\t" f["ask"] "\t" f["pick"] "\t" dir
		else if (kind == "backup") out = "backup\t" id "\t" f["path"] "\t" f["secret"] "\t" dir
		else return
		print out
	}
	/^[ \t]*(#|$)/ { next }
	/^\[/ {
		emit()
		split("", f)
		line = $0
		sub(/^\[/, "", line)
		sub(/\][ \t]*(#.*)?$/, "", line)
		n = split(line, a, /[ \t]+/)
		kind = a[1]
		id = a[2]
		if (n != 2 || id !~ /^[a-z0-9][a-z0-9._\/-]*$/) {
			print "registry: skipped invalid section [" line "]" > "/dev/stderr"
			kind = ""
		}
		next
	}
	kind == "" { next }
	{
		k = $0
		sub(/[ \t]*=.*/, "", k)
		v = $0
		sub(/^[^=]*=[ \t]*/, "", v)
		sub(/[ \t]+#.*$/, "", v)
		sub(/[ \t]+$/, "", v)
		gsub(/\t/, " ", v)
		if (k == "requires" || k == "exclusive") gsub(/[ \t]/, "", v)
		if (k == "plugin" || k == "need") { f[k] = (f[k] == "" ? v : f[k] "," v) }
		else if (k == "key") { f[k] = (f[k] == "" ? v : f[k] ";" v) }
		else f[k] = v
	}
	END { emit() }
	' "$1"
}

# @internal
# @description Print the registry records of one kind, shipped files first, then the user's drop-ins; the last
#   record for an id wins and the first appearance fixes the order.
# @arg $1 string Kind: feature, menu or backup.
# @stdout Records.
# @exitcode 0 Always.
# @example
#   _shell::nvim::registry feature
#
_shell::nvim::registry() {
	local dir f
	for dir in "$SHELL_NVIM_REGISTRY_DIR" "$SHELL_NVIM_REGISTRY_USER_DIR"; do
		[ -d "$dir" ] || continue
		while IFS= read -r f; do
			[ -n "$f" ] || continue
			_shell::nvim::registry_file "$f" "$dir" 2>"${reg_err:-/dev/null}"
		done <<EOF
$(find "$dir" -maxdepth 1 -name '*.conf' 2>/dev/null | sort)
EOF
	done | awk -F'\t' -v kind="$1" '
		$1 != kind { next }
		!(($2) in rec) { order[++n] = $2 }
		{ rec[$2] = $0 }
		END { for (i = 1; i <= n; i++) print rec[order[i]] }'
}

# @internal
# @description Print one field of a registry record.
# @arg $1 string The record.
# @arg $2 number The field number.
# @stdout The field.
# @exitcode 0 Always.
# @example
#   desc="$(_shell::nvim::rec_field "$rec" 4)"
#
_shell::nvim::rec_field() {
	printf '%s\n' "$1" | cut -f "$2"
}

# @internal
# @description Print the record of a feature.
# @arg $1 string Feature key.
# @stdout The record.
# @exitcode 0 Found.
# @exitcode 3 Unknown feature.
# @example
#   rec="$(_shell::nvim::feature_record lsp.core)" || return $?
#
_shell::nvim::feature_record() {
	local rec
	rec="$(_shell::nvim::registry feature | awk -F'\t' -v k="${1-}" '$2 == k { print; exit }')"
	[ -n "$rec" ] || return "$RETURN_NOT_FOUND"
	printf '%s\n' "$rec"
}

# @internal
# @description Print the path of a profile's feature-flag file.
# @arg $1 string Profile name.
# @stdout The path.
# @exitcode 0 Success.
# @exitcode 2 Invalid profile name.
# @example
#   file="$(_shell::nvim::flags_file work)"
#
_shell::nvim::flags_file() {
	_shell::nvim::appname "${1-}" >/dev/null || return "$RETURN_INVALID"
	printf '%s/%s/features.conf\n' "$SHELL_NVIM_PROFILES_DIR" "$(_shell::nvim::profile_name "$1")"
}

# @internal
# @description Print the state of a feature for a profile: the explicit line of features.conf, else the `detect` file
#   of the starter config, else the registry default.
# @arg $1 string Profile name.
# @arg $2 string Feature key.
# @arg $3 string Optional registry record (saves a lookup).
# @stdout `on` or `off`.
# @exitcode 0 Success.
# @exitcode 3 Unknown feature.
# @example
#   [ "$(_shell::nvim::flag_state work lsp.core)" = on ]
#
_shell::nvim::flag_state() {
	local file rec="${3-}" st detect def
	file="$(_shell::nvim::flags_file "$1")" || return "$RETURN_INVALID"
	# shell::nvim::ide::bisect: features (or groups) switched off for one run, without touching the saved flags
	if [ -n "${SHELL_NVIM_FLAGS_OFF-}" ]; then
		[ -n "$rec" ] || rec="$(_shell::nvim::feature_record "$2")" || rec=""
		case ",$SHELL_NVIM_FLAGS_OFF," in
		*",$2,"* | *",$(_shell::nvim::rec_field "$rec" 3),"*)
			printf 'off\n'
			return 0
			;;
		esac
	fi
	if [ -f "$file" ]; then
		st="$(awk -F= -v k="$2" '$1 == k && ($2 == "on" || $2 == "off") { v = $2 } END { print v }' "$file")"
		if [ -n "$st" ]; then
			printf '%s\n' "$st"
			return 0
		fi
	fi
	[ -n "$rec" ] || rec="$(_shell::nvim::feature_record "$2")" || return "$RETURN_NOT_FOUND"
	detect="$(_shell::nvim::rec_field "$rec" 10)"
	def="$(_shell::nvim::rec_field "$rec" 5)"
	if [ -n "$detect" ]; then
		if [ -e "$(_shell::nvim::profile_dir "$1" config)/$detect" ]; then st="on"; else st="off"; fi
		printf '%s\n' "$st"
		return 0
	fi
	[ "$def" = "on" ] && printf 'on\n' || printf 'off\n'
}

# @internal
# @description Set one feature in the profile's features.conf: atomic write, mode 600, previous file kept as `.bak`.
#   Other lines (comments, keys of features registered elsewhere) are kept as they are.
# @arg $1 string Profile name.
# @arg $2 string Feature key.
# @arg $3 string `on` or `off`.
# @exitcode 0 Written.
# @exitcode 1 The write failed.
# @example
#   _shell::nvim::flag_set work lsp.core off || return $?
#
_shell::nvim::flag_set() {
	local file dir tmp
	file="$(_shell::nvim::flags_file "$1")" || return "$RETURN_INVALID"
	dir="${file%/*}"
	(umask 077 && mkdir -p "$dir") || return "$RETURN_FAILURE"
	tmp="$(mktemp "$dir/.features.XXXXXX")" || return "$RETURN_FAILURE"
	if [ -f "$file" ]; then
		cp -p "$file" "$file.bak" 2>/dev/null
		SHELL_NVIM_K="$2" SHELL_NVIM_V="$3" awk -F= '
			BEGIN { k = ENVIRON["SHELL_NVIM_K"]; v = ENVIRON["SHELL_NVIM_V"] }
			$1 == k { if (!done) print k "=" v; done = 1; next }
			{ print }
			END { if (!done) print k "=" v }' "$file" >"$tmp" || {
			rm -f "$tmp"
			return "$RETURN_FAILURE"
		}
	else
		printf '# Neovim feature flags (shell::nvim::feature::*). One key per line: <feature>=on|off.\n# Edit by hand if you like; run shell::nvim::feature::sync afterwards.\n%s=%s\n' "$2" "$3" >"$tmp" || {
			rm -f "$tmp"
			return "$RETURN_FAILURE"
		}
	fi
	chmod 600 "$tmp" && mv -f "$tmp" "$file" || {
		rm -f "$tmp"
		return "$RETURN_FAILURE"
	}
}

# @internal
# @description Write a generated file atomically. A file that exists without the `GENERATED` header is yours and is
#   left alone. Uses the caller's dry_run.
# @arg $1 string Destination path.
# @arg $2 string Content (the first line must be the header).
# @exitcode 0 Written (or unchanged, or dry-run).
# @exitcode 1 The write failed.
# @exitcode 7 The file exists and is not generated.
# @example
#   _shell::nvim::write_managed "$cfg/lua/plugins/zz_managed.lua" "$content" || return $?
#
_shell::nvim::write_managed() {
	local dest="$1" content="$2" tmp
	if [ -e "$dest" ] && ! sed -n '1p' "$dest" | grep -q 'GENERATED by shell::nvim'; then
		shell::logger::warn "$dest is not a generated file: left alone."
		return "$RETURN_EXISTS"
	fi
	if [ -f "$dest" ] && [ "$(cat "$dest")" = "$content" ]; then
		_shell::nvim::debug "unchanged: $dest"
		return 0
	fi
	if [ "$dry_run" = "true" ]; then
		_shell::nvim::info "[dry-run] would write $dest"
		return 0
	fi
	mkdir -p "${dest%/*}" || return "$RETURN_FAILURE"
	tmp="$(mktemp "${dest%/*}/.managed.XXXXXX")" || return "$RETURN_FAILURE"
	printf '%s\n' "$content" >"$tmp" && mv -f "$tmp" "$dest" || {
		rm -f "$tmp"
		return "$RETURN_FAILURE"
	}
}

# @internal
# @description Generate the managed Lua layer of a profile from its flags: `lua/shell_managed/init.lua` (the flag
#   table and `on(key)`) and `lua/plugins/zz_managed.lua` (plugins switched off, specs of enabled features added).
#   A profile without a config is skipped. Uses the caller's dry_run.
# @arg $1 string Profile name.
# @exitcode 0 Generated, unchanged or skipped.
# @exitcode 1 A write failed.
# @example
#   _shell::nvim::managed_write work || return $?
#
_shell::nvim::managed_write() {
	local profile="$1" cfg rec key st plugins on_plugins="" off_plugins="" table="" specs="" p spec specfile sdir rc=0 cs theme=""
	cfg="$(_shell::nvim::profile_dir "$profile" config)" || return "$RETURN_INVALID"
	if [ ! -f "$cfg/init.lua" ] && [ ! -f "$cfg/init.vim" ]; then
		_shell::nvim::info "No config in $cfg yet: the managed layer is generated once it exists (shell::nvim::feature::sync)."
		return 0
	fi
	while IFS= read -r rec; do
		[ -n "$rec" ] || continue
		key="$(_shell::nvim::rec_field "$rec" 2)"
		st="$(_shell::nvim::flag_state "$profile" "$key" "$rec")"
		plugins="$(_shell::nvim::rec_field "$rec" 8)"
		# A feature is in effect only while everything it requires is on (the AI master switch relies on this).
		if [ "$st" = "on" ]; then
			for p in $(printf '%s' "$(_shell::nvim::rec_field "$rec" 6)" | tr ',' ' '); do
				[ "$(_shell::nvim::flag_state "$profile" "$p")" = "on" ] || st="off"
			done
		fi
		if [ "$st" = "on" ]; then
			table="$table
  [\"$key\"] = true,"
			for p in $(printf '%s' "$plugins" | tr ',' ' '); do on_plugins="$on_plugins
$p"; done
			cs="$(_shell::nvim::rec_field "$rec" 11)"
			if [ -n "$cs" ] && [ -z "$theme" ]; then
				case "$cs" in
				*[!A-Za-z0-9_.-]*) shell::logger::warn "Feature $key: ignoring the colorscheme name '$cs'." ;;
				*) theme="$cs" ;;
				esac
			fi
			spec="$(_shell::nvim::rec_field "$rec" 9)"
			if [ -n "$spec" ]; then
				sdir="$(_shell::nvim::rec_field "$rec" 12)"
				case "$spec" in
				*..* | /* | *[!A-Za-z0-9._/-]*)
					shell::logger::warn "Feature $key: ignoring the spec path '$spec'."
					;;
				*)
					specfile="$sdir/$spec"
					if [ -f "$specfile" ]; then
						specs="$specs
  -- $key
$(sed '1s/^[[:space:]]*return[[:space:]]*//; $s/,[[:space:]]*$//; $s/$/,/; s/^/  /' "$specfile")"
					else
						shell::logger::warn "Feature $key: spec file not found: $specfile"
					fi
					;;
				esac
			fi
		else
			table="$table
  [\"$key\"] = false,"
			for p in $(printf '%s' "$plugins" | tr ',' ' '); do off_plugins="$off_plugins
$p"; done
		fi
	done <<EOF
$(_shell::nvim::registry feature)
EOF
	local disabled=""
	while IFS= read -r p; do
		[ -n "$p" ] || continue
		printf '%s\n' "$on_plugins" | grep -qxF "$p" && continue
		printf '%s\n' "$disabled" | grep -qxF "$p" && continue
		disabled="$disabled
$p"
	done <<EOF
$off_plugins
EOF
	local themelua="" themeval="nil"
	[ -z "$theme" ] || themeval="\"$theme\""
	if [ -n "$theme" ]; then
		themelua="-- Apply the theme once every plugin is loaded, so it wins over a colorscheme set elsewhere.
vim.api.nvim_create_autocmd(\"User\", {
  pattern = \"LazyDone\",
  once = true,
  callback = function()
    if not pcall(vim.cmd.colorscheme, \"$theme\") then
      vim.notify(\"colorscheme $theme is not installed yet: run :Lazy sync\", vim.log.levels.WARN)
    end
  end,
})
"
	fi
	local lines="" hdr="-- GENERATED by shell::nvim (shell::nvim::feature::sync). Do not edit: change a flag with shell::nvim::feature::enable|disable, or put your own specs in other files."
	while IFS= read -r p; do
		[ -n "$p" ] || continue
		lines="$lines
  { \"$p\", enabled = false },"
	done <<EOF
$disabled
EOF
	_shell::nvim::write_managed "$cfg/lua/shell_managed/init.lua" "$hdr
-- Use in your own specs:  enabled = require(\"shell_managed\").on(\"lsp.core\")
local M = {}

M.features = {$table
}

-- Colorscheme of the active theme feature (nil: the config chooses its own).
M.theme = $themeval

function M.on(key)
  return M.features[key] == true
end

$(cat "$SHELL_NVIM_TEMPLATE_DIR/managed_helpers.lua")

return M" || rc=$?
	[ "$rc" -eq 0 ] || [ "$rc" -eq "$RETURN_EXISTS" ] || return "$rc"
	rc=0
	_shell::nvim::write_managed "$cfg/lua/plugins/zz_managed.lua" "$hdr
-- Plugins of switched-off features are disabled here; specs of enabled features (themes) are added.
$themelua
return {$lines$specs
}" || rc=$?
	[ "$rc" -eq 0 ] || [ "$rc" -eq "$RETURN_EXISTS" ] || return "$rc"
	_shell::nvim::ai_lua_write "$profile" || return $?
	_shell::nvim::ide_lua_write "$profile" || return $?
	_shell::nvim::ide_runtime_write "$profile" || return $?
	return 0
}

# @internal
# @description Collect the features that `$1` needs and that are off, dependencies first. Appends to the caller's
#   `needs`; the caller's `seen` guards against cycles. Uses the caller's `profile`.
# @arg $1 string Feature key.
# @exitcode 0 Done.
# @exitcode 3 A required feature is not registered.
# @example
#   local needs="" seen=""; _shell::nvim::feature_needs lsp.completion
#
_shell::nvim::feature_needs() {
	local rec req d
	rec="$(_shell::nvim::feature_record "$1")" || return "$RETURN_NOT_FOUND"
	req="$(_shell::nvim::rec_field "$rec" 6)"
	for d in $(printf '%s' "$req" | tr ',' ' '); do
		case " $seen " in *" $d "*) continue ;; esac
		seen="$seen $d"
		_shell::nvim::feature_record "$d" >/dev/null || {
			shell::logger::error "Feature $1 requires '$d', which is not registered."
			return "$RETURN_NOT_FOUND"
		}
		_shell::nvim::feature_needs "$d" || return $?
		if [ "$(_shell::nvim::flag_state "$profile" "$d")" = "off" ]; then needs="$needs $d"; fi
	done
	return 0
}

# @internal
# @description Collect the enabled features that depend (directly or not) on `$1`. Appends to the caller's `dependents`;
#   the caller's `seen` guards against cycles. Uses the caller's `profile`.
# @arg $1 string Feature key.
# @exitcode 0 Always.
# @example
#   local dependents="" seen=""; _shell::nvim::feature_dependents lsp.core
#
_shell::nvim::feature_dependents() {
	local rec key req
	while IFS= read -r rec; do
		[ -n "$rec" ] || continue
		key="$(_shell::nvim::rec_field "$rec" 2)"
		req="$(_shell::nvim::rec_field "$rec" 6)"
		case ",$req," in *",$1,"*) ;; *) continue ;; esac
		case " $seen " in *" $key "*) continue ;; esac
		seen="$seen $key"
		_shell::nvim::feature_dependents "$key"
		if [ "$(_shell::nvim::flag_state "$profile" "$key" "$rec")" = "on" ]; then dependents="$dependents $key"; fi
	done <<EOF
$(_shell::nvim::registry feature)
EOF
	return 0
}

# @internal
# @description Common engine of enable, disable and toggle.
# @arg $1 string enable, disable or toggle.
# @arg $@ string Options and feature keys.
# @exitcode 0 Done.
# @exitcode 2 Invalid option, no key, or confirmation needed without a terminal.
# @exitcode 3 Unknown feature.
# @exitcode 9 Declined.
# @example
#   _shell::nvim::feature_change enable "$@"
#
_shell::nvim::feature_change() {
	local action="$1"
	shift
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" sync="false" cascade="false" keys=""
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
		--cascade) cascade="true" ;;
		-*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		*) keys="$keys $1" ;;
		esac
		shift
	done
	[ -n "$(printf '%s' "$keys" | tr -d ' ')" ] || {
		shell::logger::error "A feature key is required (list them with: shell::nvim::feature::list)."
		return "$RETURN_INVALID"
	}
	profile="$(_shell::nvim::resolve_profile "$profile")"
	_shell::nvim::appname "$profile" >/dev/null || return "$RETURN_INVALID"
	profile="$(_shell::nvim::profile_name "$profile")"

	local key rec cur want plan="" extra_on="" extra_off="" needs seen dependents excl k2 r2 g
	for key in $(_shell::nvim::words "$keys"); do
		rec="$(_shell::nvim::feature_record "$key")" || {
			shell::logger::error "Unknown feature '$key'. Registered: $(_shell::nvim::registry feature | cut -f2 | tr '\n' ' ')"
			return "$RETURN_NOT_FOUND"
		}
		cur="$(_shell::nvim::flag_state "$profile" "$key" "$rec")"
		case "$action" in
		enable) want="on" ;;
		disable) want="off" ;;
		*) if [ "$cur" = "on" ]; then want="off"; else want="on"; fi ;;
		esac
		if [ "$cur" = "$want" ]; then
			_shell::nvim::info "$key is already $want."
			continue
		fi
		if [ "$want" = "on" ]; then
			needs=""
			seen=""
			_shell::nvim::feature_needs "$key" || return $?
			for k2 in $(_shell::nvim::words "$needs"); do
				case " $plan " in *" $k2=on "*) continue ;; esac
				extra_on="$extra_on $k2"
				plan="$plan $k2=on"
			done
			excl="$(_shell::nvim::rec_field "$rec" 7)"
			if [ -n "$excl" ]; then
				while IFS= read -r r2; do
					[ -n "$r2" ] || continue
					k2="$(_shell::nvim::rec_field "$r2" 2)"
					[ "$k2" = "$key" ] && continue
					[ "$(_shell::nvim::rec_field "$r2" 7)" = "$excl" ] || continue
					if [ "$(_shell::nvim::flag_state "$profile" "$k2" "$r2")" = "on" ]; then
						extra_off="$extra_off $k2"
						plan="$plan $k2=off"
					fi
				done <<EOF
$(_shell::nvim::registry feature)
EOF
			fi
		else
			dependents=""
			seen=""
			_shell::nvim::feature_dependents "$key"
			if [ -n "$(printf '%s' "$dependents" | tr -d ' ')" ]; then
				shell::logger::warn "These enabled features depend on $key:$dependents"
				if [ "$cascade" = "true" ]; then
					for k2 in $(_shell::nvim::words "$dependents"); do
						case " $plan " in *" $k2=off "*) continue ;; esac
						extra_off="$extra_off $k2"
						plan="$plan $k2=off"
					done
				else
					_shell::nvim::confirm "Disable $key anyway? They will not work until it is back on (--cascade disables them too)." || return $?
				fi
			fi
		fi
		plan="$plan $key=$want"
	done
	if [ -n "$(printf '%s' "$extra_on" | tr -d ' ')" ]; then
		_shell::nvim::confirm "Also enable:$extra_on (required)?" || return $?
	fi
	if [ -z "$(printf '%s' "$plan" | tr -d ' ')" ]; then
		return "$RETURN_SUCCESS"
	fi
	for g in $(_shell::nvim::words "$plan"); do
		key="${g%%=*}"
		want="${g#*=}"
		if [ "$dry_run" = "true" ]; then
			_shell::nvim::info "[dry-run] would set $key=$want for profile '$profile'"
		else
			_shell::nvim::flag_set "$profile" "$key" "$want" || {
				shell::logger::error "Could not write the flag file for profile '$profile'."
				return "$RETURN_FAILURE"
			}
			_shell::nvim::ok "$key is now $want."
		fi
	done
	_shell::nvim::managed_write "$profile" || return $?
	if [ "$sync" = "true" ]; then
		if [ "$dry_run" = "true" ]; then
			shell::nvim::plugin::sync -n --profile "$profile"
		else
			shell::nvim::plugin::sync --profile "$profile" || return $?
		fi
	elif [ "$dry_run" != "true" ]; then
		_shell::nvim::info "Takes effect at the next Neovim start (add --sync to install or clean plugins now)."
	fi
	return "$RETURN_SUCCESS"
}

# @internal
# @description Print the help of enable, disable and toggle.
# @arg $1 string The action.
# @exitcode 0 Always.
# @example
#   _shell::nvim::feature_help enable
#
_shell::nvim::feature_help() {
	shell::logger::reset_options
	local title
	case "$1" in
	enable) title="Enable" ;;
	disable) title="Disable" ;;
	*) title="Toggle" ;;
	esac
	shell::logger::info "$title Neovim features (takes effect at the next start)"
	shell::logger::usage "shell::nvim::feature::$1 [-n] [-y] [--profile P] [--sync] [--cascade] <key>..."
	shell::logger::option "-n, --dry-run" "Print what would change and write nothing"
	shell::logger::option "-y, --yes" "Do not ask for confirmation"
	shell::logger::option "--profile" "Profile (default: the active one)"
	shell::logger::option "--sync" "Also run the headless plugin sync"
	shell::logger::option "--cascade" "When disabling, also disable the features that depend on it"
	shell::logger::option "-h, --help" "Display this help message"
	shell::logger::example "shell::nvim::feature::$1 tools.git --profile work"
}

# @description Enable features. A feature that needs others reports them and offers to enable them too; features that
#   exclude each other (themes) switch the other one off. The flag file is written atomically (the old one is kept as
#   `.bak`) and the managed Lua layer is regenerated. Takes effect at the next Neovim start.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print what would change and write nothing.
# @option -y | --yes Do not ask for confirmation (needed without a terminal).
# @option -q | --quiet Print only warnings and errors.
# @option --profile Profile (default: the active one).
# @option --sync Also run the headless `shell::nvim::plugin::sync`.
# @arg $@ string Feature keys.
# @exitcode 0 Done (or already on).
# @exitcode 1 The flag file could not be written.
# @exitcode 2 Invalid option, no key, or confirmation needed without a terminal.
# @exitcode 3 Unknown feature.
# @exitcode 9 Declined.
# @example
#   shell::nvim::feature::enable lsp.completion
#   shell::nvim::feature::enable -y debug.dap --sync
#
shell::nvim::feature::enable() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		_shell::nvim::feature_help enable
		return "$RETURN_SUCCESS"
	fi
	_shell::nvim::feature_change enable "$@"
}

# @description Disable features. Disabling a feature that enabled features depend on warns and asks first; `--cascade`
#   disables those too. The managed layer switches the feature's plugins off; plugins stay installed until
#   `--sync` (or `shell::nvim::plugin::clean`) removes them.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print what would change and write nothing.
# @option -y | --yes Do not ask for confirmation (needed without a terminal).
# @option -q | --quiet Print only warnings and errors.
# @option --profile Profile (default: the active one).
# @option --sync Also run the headless `shell::nvim::plugin::sync`.
# @option --cascade Also disable the enabled features that depend on it.
# @arg $@ string Feature keys.
# @exitcode 0 Done (or already off).
# @exitcode 1 The flag file could not be written.
# @exitcode 2 Invalid option, no key, or confirmation needed without a terminal.
# @exitcode 3 Unknown feature.
# @exitcode 9 Declined.
# @example
#   shell::nvim::feature::disable tools.lint
#   shell::nvim::feature::disable lsp.core --cascade -y
#
shell::nvim::feature::disable() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		_shell::nvim::feature_help disable
		return "$RETURN_SUCCESS"
	fi
	_shell::nvim::feature_change disable "$@"
}

# @description Flip features: on becomes off and off becomes on, with the same dependency handling as enable and disable.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print what would change and write nothing.
# @option -y | --yes Do not ask for confirmation (needed without a terminal).
# @option -q | --quiet Print only warnings and errors.
# @option --profile Profile (default: the active one).
# @option --sync Also run the headless `shell::nvim::plugin::sync`.
# @option --cascade When turning a feature off, also disable the features that depend on it.
# @arg $@ string Feature keys.
# @exitcode 0 Done.
# @exitcode 1 The flag file could not be written.
# @exitcode 2 Invalid option, no key, or confirmation needed without a terminal.
# @exitcode 3 Unknown feature.
# @exitcode 9 Declined.
# @example
#   shell::nvim::feature::toggle ui.statusline
#
shell::nvim::feature::toggle() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		_shell::nvim::feature_help toggle
		return "$RETURN_SUCCESS"
	fi
	_shell::nvim::feature_change toggle "$@"
}

# @description Show the state of every feature: key, group, state and description.
# @option -h | --help Show help and return.
# @option --profile Profile (default: the active one).
# @option --group Only this group.
# @option --format table (default), or keys (one `key=on|off` per line, for scripts).
# @stdout The table.
# @exitcode 0 Success.
# @exitcode 2 Invalid option or format.
# @example
#   shell::nvim::feature::status
#   shell::nvim::feature::status --group lsp --format keys
#
shell::nvim::feature::status() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Show which Neovim features are on or off"
		shell::logger::usage "shell::nvim::feature::status [--profile P] [--group G] [--format table|keys]"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--group" "Only this group"
		shell::logger::option "--format" "table (default) or keys (key=on|off per line)"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::feature::status --group lsp"
		return "$RETURN_SUCCESS"
	fi
	local profile="" group="" format="table"
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--profile | --group | --format)
			[ "$#" -ge 2 ] || {
				shell::logger::error "$1 needs a value"
				return "$RETURN_INVALID"
			}
			case "$1" in
			--profile) profile="$2" ;;
			--group) group="$2" ;;
			--format) format="$2" ;;
			esac
			shift
			;;
		*)
			shell::logger::error "Unknown option: $1"
			return "$RETURN_INVALID"
			;;
		esac
		shift
	done
	case "$format" in
	table | keys) ;;
	*)
		shell::logger::error "Unknown format '$format': choose table or keys"
		return "$RETURN_INVALID"
		;;
	esac
	profile="$(_shell::nvim::resolve_profile "$profile")"
	_shell::nvim::appname "$profile" >/dev/null || return "$RETURN_INVALID"
	profile="$(_shell::nvim::profile_name "$profile")"
	local rec key g st desc on=0 total=0
	[ "$format" = "table" ] && printf '%-24s %-9s %-5s %s\n' "FEATURE" "GROUP" "STATE" "DESCRIPTION"
	while IFS= read -r rec; do
		[ -n "$rec" ] || continue
		key="$(_shell::nvim::rec_field "$rec" 2)"
		g="$(_shell::nvim::rec_field "$rec" 3)"
		[ -z "$group" ] || [ "$g" = "$group" ] || continue
		st="$(_shell::nvim::flag_state "$profile" "$key" "$rec")"
		desc="$(_shell::nvim::rec_field "$rec" 4)"
		total=$((total + 1))
		[ "$st" = "on" ] && on=$((on + 1))
		if [ "$format" = "keys" ]; then
			printf '%s=%s\n' "$key" "$st"
		else
			printf '%-24s %-9s %-5s %s\n' "$key" "$g" "$st" "$desc"
		fi
	done <<EOF
$(_shell::nvim::registry feature)
EOF
	[ "$format" = "table" ] && printf '%s of %s enabled (profile %s)\n' "$on" "$total" "$profile"
	return "$RETURN_SUCCESS"
}

# @description List the registered features: key, group, default, requirements and plugins. Registry files are the
#   shipped ones and your drop-ins in `~/.shell-config/nvim/registry.d/*.conf`.
# @option -h | --help Show help and return.
# @option --group Only this group.
# @option --keys Print only the keys.
# @stdout One feature per line.
# @exitcode 0 Success.
# @exitcode 2 Invalid option.
# @example
#   shell::nvim::feature::list --group theme
#
shell::nvim::feature::list() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "List the registered Neovim features"
		shell::logger::usage "shell::nvim::feature::list [--group G] [--keys]"
		shell::logger::option "--group" "Only this group"
		shell::logger::option "--keys" "Print only the keys"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::feature::list --group lsp"
		return "$RETURN_SUCCESS"
	fi
	local group="" keys="false" rec g reg_err="/dev/stderr"
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--group)
			[ "$#" -ge 2 ] || {
				shell::logger::error "--group needs a value"
				return "$RETURN_INVALID"
			}
			group="$2"
			shift
			;;
		--keys) keys="true" ;;
		*)
			shell::logger::error "Unknown option: $1"
			return "$RETURN_INVALID"
			;;
		esac
		shift
	done
	[ "$keys" = "true" ] || printf '%-24s %-9s %-7s %-18s %s\n' "FEATURE" "GROUP" "DEFAULT" "REQUIRES" "PLUGINS"
	while IFS= read -r rec; do
		[ -n "$rec" ] || continue
		g="$(_shell::nvim::rec_field "$rec" 3)"
		[ -z "$group" ] || [ "$g" = "$group" ] || continue
		if [ "$keys" = "true" ]; then
			_shell::nvim::rec_field "$rec" 2
		else
			printf '%-24s %-9s %-7s %-18s %s\n' "$(_shell::nvim::rec_field "$rec" 2)" "$g" "$(_shell::nvim::rec_field "$rec" 5)" "$(_shell::nvim::rec_field "$rec" 6)" "$(_shell::nvim::rec_field "$rec" 8)"
		fi
	done <<EOF
$(_shell::nvim::registry feature)
EOF
	return "$RETURN_SUCCESS"
}

# @description Regenerate the managed Lua layer of a profile from its feature flags (after editing features.conf by hand,
#   adding a registry drop-in, or restoring a backup). `--plugins` also runs the headless plugin sync.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print what would be written.
# @option -q | --quiet Print only warnings and errors.
# @option --profile Profile (default: the active one).
# @option --plugins Also run `shell::nvim::plugin::sync`.
# @exitcode 0 Generated.
# @exitcode 1 A write failed.
# @exitcode 2 Invalid option.
# @example
#   shell::nvim::feature::sync --profile work --plugins
#
shell::nvim::feature::sync() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Regenerate the managed Lua layer from the feature flags"
		shell::logger::usage "shell::nvim::feature::sync [-n] [--profile P] [--plugins]"
		shell::logger::option "-n, --dry-run" "Print what would be written"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--plugins" "Also run the headless plugin sync"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::feature::sync --plugins"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" plugins="false"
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
		--plugins) plugins="true" ;;
		*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		esac
		shift
	done
	profile="$(_shell::nvim::resolve_profile "$profile")"
	_shell::nvim::appname "$profile" >/dev/null || return "$RETURN_INVALID"
	profile="$(_shell::nvim::profile_name "$profile")"
	_shell::nvim::managed_write "$profile" || return $?
	if [ "$plugins" = "true" ]; then
		if [ "$dry_run" = "true" ]; then shell::nvim::plugin::sync -n --profile "$profile"; else shell::nvim::plugin::sync --profile "$profile"; fi
		return $?
	fi
	_shell::nvim::ok "Managed layer is up to date for profile '$profile'."
}
