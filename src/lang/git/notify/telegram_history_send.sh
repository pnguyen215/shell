#!/usr/bin/env bash
# @file lang/git/notify/telegram_history_send.sh
# @brief shell::git::telegram::history::send

# @description Sends a historical GitHub-related message via Telegram using stored configuration keys.
#
#   The function first checks if the dry-run flag is provided. It then verifies the existence of the
#   configuration keys "SHELL_HISTORICAL_GH_TELEGRAM_BOT_TOKEN" and "SHELL_HISTORICAL_GH_TELEGRAM_CHAT_ID".
#   If either key is missing, a warning is printed and the corresponding key is copied to the clipboard
#   to prompt the user to add it using shell::conf::key::add. If both keys exist, it retrieves their values and
#   calls shell::telegram::send (with the dry-run flag, if enabled) to send the message.
# @option -n Optional dry-run flag. If provided, the command will be printed using shell::logger::command_clip instead of executed.
# @option -m | --parse-mode Optional. `markdown` (default) or `markdownv2` (for text built with shell::markdown::*).
# @arg $1 string message: The message text to send.
# @exitcode 0 Success.
# @exitcode 2 Invalid or missing arguments.
# @example
#   shell::git::telegram::history::send "Historical message text"
#   shell::git::telegram::history::send -n "Dry-run historical message text"
#   shell::git::telegram::history::send -m markdownv2 "*Bold* text"
#
shell::git::telegram::history::send() {
	if [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Send historical GitHub message via Telegram"
		shell::logger::usage "shell::git::telegram::history::send [-n] [-m <markdown|markdownv2>] [-h] <message>"
		shell::logger::item "message" "The message text to send"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::option "-n, --dry-run" "Print the command instead of executing it"
		shell::logger::option "-m, --parse-mode" "markdown (default) or markdownv2"
		shell::logger::example "shell::git::telegram::history::send \"Hello, World!\""
		shell::logger::example "shell::git::telegram::history::send -n \"Hello, World!\""
		return $RETURN_SUCCESS
	fi

	local dry_run="false" parse_mode="markdown"
	while [ "$#" -gt 0 ]; do
		case "$1" in
		-n | --dry-run)
			dry_run="true"
			shift
			;;
		-m | --parse-mode)
			parse_mode="${2-}"
			shift 2 2>/dev/null || shift "$#"
			;;
		*) break ;;
		esac
	done

	local message="${1-}"

	if [ -z "$message" ]; then
		shell::logger::error "Message is required"
		return $RETURN_INVALID
	fi

	# Verify that the Telegram Bot token configuration exists.
	local hasToken
	hasToken=$(shell::conf::key::exists "SHELL_HISTORICAL_GH_TELEGRAM_BOT_TOKEN")
	if [ "$hasToken" = "false" ]; then
		shell::logger::warn "The key 'SHELL_HISTORICAL_GH_TELEGRAM_BOT_TOKEN' does not exist. Please consider adding it by using shell::conf::key::add"
		shell::clipboard::copy --best-effort "SHELL_HISTORICAL_GH_TELEGRAM_BOT_TOKEN"
		return $RETURN_INVALID
	fi

	# Verify that the Telegram Chat ID configuration exists.
	local hasChatID
	hasChatID=$(shell::conf::key::exists "SHELL_HISTORICAL_GH_TELEGRAM_CHAT_ID")
	if [ "$hasChatID" = "false" ]; then
		shell::logger::warn "The key 'SHELL_HISTORICAL_GH_TELEGRAM_CHAT_ID' does not exist. Please consider adding it by using shell::conf::key::add"
		shell::clipboard::copy --best-effort "SHELL_HISTORICAL_GH_TELEGRAM_CHAT_ID"
		return $RETURN_INVALID
	fi

	# Retrieve the configuration values.
	local token
	token=$(shell::conf::key::get "SHELL_HISTORICAL_GH_TELEGRAM_BOT_TOKEN")
	local chatID
	chatID=$(shell::conf::key::get "SHELL_HISTORICAL_GH_TELEGRAM_CHAT_ID")

	if [ "$dry_run" = "true" ]; then
		shell::telegram::send -n -m "$parse_mode" "$token" "$chatID" "$message"
	else
		shell::telegram::send -m "$parse_mode" "$token" "$chatID" "$message"
	fi
}
