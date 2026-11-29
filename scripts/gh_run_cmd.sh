#!/usr/bin/env bash

[ -z "${DEBUG:-}" ] || set -x

set -euo pipefail

_gh_run_cmd_source_dir=$(dirname "${BASH_SOURCE[0]}")
# shellcheck source=gh_core.sh
source "$_gh_run_cmd_source_dir/gh_core.sh"

# gh_run_cmd.sh - GitHub Workflow Run commands for gh-fzf
#
# This file is sourced by the main gh-fzf script and provides
# workflow run listing functionality.
#
# Dependencies from main gh-fzf:
#   - _gh_parse_list_args() (argument parsing function)

# _gh_run_list_cmd()
#
# List GitHub workflow runs
#
# DESCRIPTION:
#   Fetches a list of GitHub workflow runs with detailed information.
#
# PARAMETERS:
#   $@ - Optional flags to pass to gh run list
#
# RETURNS:
#   A formatted string of workflow runs, one per line.
#
_gh_run_list_cmd() {
	local -a _gh_fzf_filtered_args=()
	_gh_parse_list_args _gh_fzf_filtered_args "$@"

	# Set up columns and template
	local run_columns="updatedAt,event,displayTitle,headBranch,databaseId,conclusion,status,name"
	local run_template

	run_template=$(cat "$_gh_run_cmd_source_dir/../templates/gh_run_list.tmpl")

	# Query GitHub for workflow runs (inline indicator handled by fzf)
	_gh_fzf_exec_list \
		gh run list "${_gh_fzf_filtered_args[@]}" --json "$run_columns" --template "$run_template"
}

# _gh_run_view_log_cmd()
#
# Fetch workflow run logs with a spinner before opening gum pager
#
_gh_run_view_log_cmd() {
	local run_id="$1"
	local log_output
	if ! log_output=$(gum spin --title "Loading Run Logs..." -- gh run view "$run_id" --log); then
		return 1
	fi
	printf '%s\n' "$log_output" | gum pager
}

# _gh_run_preview_help()
#
# Display keyboard shortcuts for workflow run list
#
# DESCRIPTION:
#   Outputs formatted help text showing available keyboard shortcuts
#   for the workflow run list. Designed to be displayed in fzf preview window.
#
# RETURNS:
#   Formatted help text with shortcuts and tips
#
_gh_run_preview_help() {
	gum format <<'EOF'
| Key | Action |
|-----|--------|
| **`ctrl-o`** | Open in web browser |
| **`ctrl-r`** | Reload list |
| **`alt-x`** | Cancel run |
| **`alt-r`** | Rerun workflow |
| **`alt-l`** | View logs in pager |
| **`alt-d`** | Download artifacts |
| **`alt-v`** | View details |
| **`alt-w`** | Watch progress |
| **`alt-h`** | Toggle help |
| **`ESC`** | Exit |
EOF
}

# ------------------------------------------------------------------------------
# Direct Execution Support
# ------------------------------------------------------------------------------
# When run directly (not sourced), dispatch to the appropriate function.
# ------------------------------------------------------------------------------
main() {
	local subcommand="${1:-}"

	case "$subcommand" in
	preview-help)
		_gh_run_preview_help
		;;
	view-log)
		shift
		_gh_run_view_log_cmd "$@"
		;;
	*)
		_gh_run_list_cmd "$@"
		;;
	esac
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
	main "$@"
fi
