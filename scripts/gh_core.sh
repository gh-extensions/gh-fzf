#!/usr/bin/env bash

[ -z "${DEBUG:-}" ] || set -x

set -euo pipefail

# Icon used in tmux popup titles
_fzf_icon=" "
# Separator used in fzf display templates
_fzf_split="·"

# ANSI colors for inline footer status
_fzf_color_warn=$'\033[33m'
_fzf_color_ok=$'\033[32m'
_fzf_color_err=$'\033[31m'
_fzf_color_reset=$'\033[0m'

# _gh_fzf_options()
#
# Build fzf options array with user-provided flags
#
# DESCRIPTION:
#   Constructs the fzf options array by combining default options with
#   user-provided flags from GH_FZF_FLAGS environment variable and per-command
#   GH_FZF_<COMMAND>_OPTS environment variables. This function must be called
#   at runtime (not at source time) to pick up flags set by main().
#
#   Precedence order (last wins):
#   1. Default options (defined in code)
#   2. GH_FZF_FLAGS (global, set via CLI)
#   3. GH_FZF_<COMMAND>_OPTS (per-command, highest priority)
#
# PARAMETERS:
#   $1 - Optional command identifier
#        Used to lookup per-command environment variable GH_FZF_${command_id}_OPTS
#
# RETURNS:
#   Sets _fzf_options array with merged options
#
# ENVIRONMENT:
#   GH_FZF_FLAGS - Shell-quoted space-separated tokens (set by main entry point via printf '%q')
#   GH_FZF_<COMMAND>_OPTS - Per-command fzf options (e.g., GH_FZF_PR_OPTS)
#
# EXAMPLE:
#   # Call this before using fzf in any service function
#   _gh_fzf_options "PR"
#   echo "$data" | fzf "${_fzf_options[@]}" ...
#
_gh_fzf_options() {
	local cmd_id="${1:-}"

	# Default fzf options for gh-fzf
	_fzf_options=(
		--ansi
		--header-lines='1'
		--header-border='sharp'
		--footer-border='sharp'
		--input-border='sharp'
		--color='header:blue'
		--color='footer:blue'
		--color='spinner:yellow'
		--layout='reverse-list'
		--preview-window='right:40:wrap:hidden:border-top'
	)

	# Add user-provided fzf flags (global)
	if [[ -n "${GH_FZF_FLAGS:-}" ]]; then
		local user_flags=()
		eval "user_flags=($GH_FZF_FLAGS)"
		_fzf_options+=("${user_flags[@]}")
	fi

	# Add per-command fzf options (highest precedence)
	if [[ -n "$cmd_id" ]]; then
		local var_name="GH_FZF_${cmd_id}_OPTS"
		local cmd_flags="${!var_name:-}"
		if [[ -n "$cmd_flags" ]]; then
			local cmd_flags_array=()
			eval "cmd_flags_array=($cmd_flags)"
			_fzf_options+=("${cmd_flags_array[@]}")
		fi
	fi
}

# _gh_get_repo: Get the current repository in owner/repo format locally.
#
# Resolves the repository without making network calls, checking:
#   1. -R / --repo / --repo= flags in the passed arguments
#   2. GH_REPO environment variable
#   3. Local git origin remote URL
#
# Returns:
#   The repository name in owner/repo format, or empty string if unavailable.
_gh_get_repo() {
	local args=("$@")
	local i=0
	while [[ $i -lt ${#args[@]} ]]; do
		case "${args[$i]}" in
		-R | --repo)
			if [[ $((i + 1)) -lt ${#args[@]} ]]; then
				printf '%s' "${args[$((i + 1))]}"
				return 0
			fi
			;;
		--repo=*)
			printf '%s' "${args[$i]#--repo=}"
			return 0
			;;
		esac
		((++i))
	done

	if [[ -n "${GH_REPO:-}" ]]; then
		printf '%s' "$GH_REPO"
		return 0
	fi

	local remote_url=""
	remote_url=$(git remote get-url origin 2>/dev/null || true)
	if [[ -n "$remote_url" ]]; then
		remote_url="${remote_url%.git}"
		if [[ "$remote_url" =~ [:\/]([^/:]+\/[^/]+)$ ]]; then
			printf '%s' "${BASH_REMATCH[1]}"
			return 0
		fi
	fi

	echo ""
}

# _gh_parse_list_args()
#
# Parse arguments, accumulating passthrough flags into a named array
#
# DESCRIPTION:
#   Single-pass parser that strips flags gh-fzf controls internally
#   (--json, --jq, --template and their short forms) and accumulates
#   everything else directly into a caller-supplied array via nameref.
#   Handles both --flag value and --flag=value forms.
#
# PARAMETERS:
#   $1 - Name of caller's array variable to populate (nameref)
#   $@ - Arguments to parse
#
# STRIPPED FLAGS:
#   --json, --jq, -q    - gh-fzf controls JSON output format
#   --template, -t      - gh-fzf controls output template
#
# EXAMPLE:
#   local -a passthrough=()
#   _gh_parse_list_args passthrough --state closed --json custom
#   # passthrough=("--state" "closed")
#
_gh_parse_list_args() {
	local -n _gh_parse_out_ref="$1"
	shift

	local args=("$@")
	local i=0

	while [[ $i -lt ${#args[@]} ]]; do
		case "${args[$i]}" in
		--json | --jq | --template | -q | -t)
			((i += 2))
			continue
			;;
		--json=* | --jq=* | --template=*) ;;
		*)
			_gh_parse_out_ref+=("${args[$i]}")
			;;
		esac
		((++i))
	done
}

# _gh_fzf_base_footer()
#
# Build a footer label with optional repository/owner context.
_gh_fzf_base_footer() {
	local title="$1"
	local context="${2:-}"
	if [[ -n "$context" ]]; then
		printf '%s %s %s %s' "$_fzf_icon" "$title" "$_fzf_split" "$context"
	else
		printf '%s %s' "$_fzf_icon" "$title"
	fi
}

# _gh_fzf_sanitize_msg()
#
# Normalize a message (typically stderr from gh) to a single truncated line
# safe for use inside fzf's ~...~ action delimiters.
_gh_fzf_sanitize_msg() {
	local raw="$1"
	local max_len="${2:-80}"
	local line=""

	while IFS= read -r l; do
		# Trim leading/trailing whitespace
		l="${l#"${l%%[![:space:]]*}"}"
		l="${l%"${l##*[![:space:]]}"}"
		if [[ -n "$l" ]]; then
			line="$l"
			break
		fi
	done <<<"$raw"

	# Replace ~ with - so it cannot close change-footer~...~
	line="${line//\~/-}"

	if [[ ${#line} -gt $max_len ]]; then
		line="${line:0:$((max_len - 3))}..."
	fi

	printf '%s' "${line:-Command failed}"
}

# _gh_fzf_format_footer()
#
# Format the footer string with an optional semantic status suffix.
#
# PARAMETERS:
#   $1 - Base footer text
#   $2 - Status kind: "" | "warn" | "ok" | "err"
#   $3 - Status message
_gh_fzf_format_footer() {
	local base="$1"
	local kind="${2:-}"
	local msg="${3:-}"

	case "$kind" in
	warn)
		printf '%s %s %s%s%s' "$base" "$_fzf_split" "$_fzf_color_warn" "$msg" "$_fzf_color_reset"
		;;
	ok)
		printf '%s %s %s✓ %s%s' "$base" "$_fzf_split" "$_fzf_color_ok" "$msg" "$_fzf_color_reset"
		;;
	err)
		printf '%s %s %s✗ %s%s' "$base" "$_fzf_split" "$_fzf_color_err" "$msg" "$_fzf_color_reset"
		;;
	*)
		printf '%s' "$base"
		;;
	esac
}

# _gh_fzf_exec_list()
#
# Execute a gh list/search command with inline fzf error reporting when
# GH_FZF_STATE_DIR is active. Outside fzf, runs the command directly.
_gh_fzf_exec_list() {
	if [[ -z "${GH_FZF_STATE_DIR:-}" ]]; then
		"$@"
		return $?
	fi

	local err_file="$GH_FZF_STATE_DIR/cmd.err"
	if GH_FORCE_TTY="${GH_FORCE_TTY:-100%}" "$@" 2>"$err_file"; then
		rm -f "$GH_FZF_STATE_DIR/error" "$err_file"
		return 0
	fi

	local err_msg=""
	if [[ -s "$err_file" ]]; then
		err_msg=$(_gh_fzf_sanitize_msg "$(cat "$err_file")")
	else
		err_msg="Command failed"
	fi
	rm -f "$err_file"
	printf '%s' "$err_msg" >"$GH_FZF_STATE_DIR/error"
	return 0
}

# _gh_fzf_footer_action()
#
# Emit change-footer~...~ based on current state in GH_FZF_STATE_DIR.
_gh_fzf_footer_action() {
	local base="$1"
	local state_dir="${GH_FZF_STATE_DIR:-}"

	if [[ -n "$state_dir" && -s "$state_dir/error" ]]; then
		local err_msg
		err_msg=$(cat "$state_dir/error")
		printf 'change-footer~%s~' "$(_gh_fzf_format_footer "$base" "err" "$err_msg")"
		return 0
	fi

	if [[ -n "$state_dir" && -s "$state_dir/status" ]]; then
		local status_raw kind msg
		status_raw=$(cat "$state_dir/status")
		kind="${status_raw%%:*}"
		msg="${status_raw#*:}"
		printf 'change-footer~%s~' "$(_gh_fzf_format_footer "$base" "$kind" "$msg")"
		return 0
	fi

	printf 'change-footer~%s~' "$base"
}

# _gh_fzf_clear_status()
#
# Clear persisted footer status and error files.
_gh_fzf_clear_status() {
	local state_dir="${GH_FZF_STATE_DIR:-}"
	if [[ -n "$state_dir" ]]; then
		rm -f "$state_dir/status" "$state_dir/error"
	fi
}

# _gh_fzf_run_action()
#
# Run a non-interactive command inside fzf bg-transform, persist its result in
# GH_FZF_STATE_DIR/status, and emit change-footer (plus reload-sync on success
# when reload_cmd is provided).
#
# USAGE:
#   _gh_fzf_run_action <base_footer> <success_msg> <reload_cmd> -- <cmd...>
_gh_fzf_run_action() {
	local base="$1"
	local success_msg="$2"
	local reload_cmd="$3"
	shift 3
	[[ "${1:-}" == "--" ]] && shift

	local state_dir="${GH_FZF_STATE_DIR:-}"
	local err_output=""
	local rc=0

	err_output=$("$@" 2>&1 >/dev/null) || rc=$?

	if [[ $rc -eq 0 ]]; then
		local clean_ok
		clean_ok=$(_gh_fzf_sanitize_msg "$success_msg")
		if [[ -n "$state_dir" ]]; then
			printf 'ok:%s' "$clean_ok" >"$state_dir/status"
			rm -f "$state_dir/error"
		fi
		printf 'change-footer~%s~' "$(_gh_fzf_format_footer "$base" "ok" "$clean_ok")"
		if [[ -n "$reload_cmd" ]]; then
			printf '+reload-sync~%s~' "$reload_cmd"
		fi
	else
		local clean_err
		clean_err=$(_gh_fzf_sanitize_msg "$err_output")
		if [[ -n "$state_dir" ]]; then
			printf 'err:%s' "$clean_err" >"$state_dir/status"
		fi
		printf 'change-footer~%s~' "$(_gh_fzf_format_footer "$base" "err" "$clean_err")"
	fi
}

main() {
	local subcommand="${1:-}"
	shift || true

	case "$subcommand" in
	footer)
		_gh_fzf_footer_action "$@"
		;;
	format-footer)
		_gh_fzf_format_footer "$@"
		;;
	clear-status)
		_gh_fzf_clear_status
		;;
	run)
		_gh_fzf_run_action "$@"
		;;
	*)
		echo "Usage: $0 {footer|format-footer|clear-status|run} ..." >&2
		exit 1
		;;
	esac
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
	main "$@"
fi

