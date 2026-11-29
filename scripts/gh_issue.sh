#!/usr/bin/env bash

[ -z "${DEBUG:-}" ] || set -x

set -euo pipefail

_gh_issue_source_dir=$(dirname "${BASH_SOURCE[0]}")
# shellcheck source=gh_core.sh
source "$_gh_issue_source_dir/gh_core.sh"

# gh_issue.sh - GitHub Issue commands for gh-fzf
#
# This file is sourced by the main gh-fzf script and provides
# issue listing and interactive functionality.
#

# _gh_issue_list()
#
# Interactive fuzzy finder for GitHub issues
#
# DESCRIPTION:
#   Displays a list of GitHub issues in an interactive fuzzy finder (fzf)
#   with various keyboard shortcuts for common issue operations. Shows up to 30
#   most recent issues with detailed information including issue number, title,
#   author, assignees, state, milestone, labels, and last update time.
#
# PARAMETERS:
#   $@ - Optional flags to pass to gh issue list (e.g., --state closed, --author @me,
#        --assignee @me, --label bug, --search "query", --limit 50)
#        Flags controlled by gh-fzf (--json, --jq, --template) are filtered out
#
# RETURNS:
#   0 - Success (user performed an action or exited normally)
#   1 - Failure (no issues found or not in a GitHub repository)
#
# KEYBOARD SHORTCUTS:
#   ctrl-o    - Open issue in web browser
#   ctrl-r    - Reload issue list with current filters
#   alt-c     - Comment on issue using editor
#   alt-e     - Edit issue details
#   alt-x     - Close issue
#   alt-r     - Reopen issue
#   alt-a     - Assign issue to self (@me)
#   alt-l     - Add label to issue
#   alt-p     - Pin issue
#   alt-u     - Unpin issue
#   alt-v - View issue details in terminal
#
# DEPENDENCIES:
#   - gh (GitHub CLI)
#   - fzf (fuzzy finder)
#   - gum (for spinner and logging)
#
# NOTES:
#   - Issue number is extracted from the first column in fzf selections
#   - Issues are sorted by update time (most recent first)
#
# EXAMPLE:
#   gh-fzf issue
#
_gh_issue_list() {
	# Show help if requested
	if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
		gh issue list --help
		return $?
	fi

	local gh_issue_repo
	gh_issue_repo=$(_gh_get_repo "$@")

	local gh_issue_list_cmd
	gh_issue_list_cmd="$_gh_issue_source_dir/gh_issue_cmd.sh"
	[ $# -gt 0 ] && gh_issue_list_cmd+="$(printf ' %q' "$@")"

	local gh_issue_footer
	gh_issue_footer=$(_gh_fzf_base_footer "GitHub Issues" "$gh_issue_repo")

	local gh_core_cmd q_core q_footer q_list_cmd
	gh_core_cmd="$_gh_issue_source_dir/gh_core.sh"
	q_core=$(printf '%q' "$gh_core_cmd")
	q_footer=$(printf '%q' "$gh_issue_footer")
	q_list_cmd=$(printf '%q' "$gh_issue_list_cmd")

	local state_dir
	state_dir=$(mktemp -d "${TMPDIR:-/tmp}/gh-fzf.XXXXXX")
	export GH_FZF_STATE_DIR="$state_dir"

	# Build fzf options with user-provided flags
	_gh_fzf_options "ISSUE"

	# Register tmux bindings only when running inside a tmux session
	if [[ -n "${TMUX:-}" ]]; then
		local gh_tmux_cmd
		gh_tmux_cmd="$_gh_issue_source_dir/gh_tmux_cmd.sh"

		local gh_tmux_title
		gh_tmux_title="$_fzf_icon GitHub Issue {1}"

		_fzf_options+=(--bind "alt-v:execute-silent($gh_tmux_cmd display-view '$gh_tmux_title' gh issue view {1})")
	else
		_fzf_options+=(--bind "alt-v:execute(gh issue view {1})")
	fi

	# Transform and present in fzf
	local rc=0
	fzf "${_fzf_options[@]}" \
		--accept-nth 1 --with-nth 1.. \
		--footer "$(_gh_fzf_format_footer "$gh_issue_footer" warn "Loading...")" \
		--preview-label " Keyboard Shortcuts " \
		--preview "$_gh_issue_source_dir/gh_issue_cmd.sh preview-help" \
		--bind "start:reload-sync($gh_issue_list_cmd)" \
		--bind "load:transform:$q_core footer $q_footer" \
		--bind "ctrl-o:change-footer~$(_gh_fzf_format_footer "$gh_issue_footer" warn "Opening issue {1} in browser...")~+bg-transform:$q_core run $q_footer 'Opened issue {1} in browser' '' -- gh issue view {1} --web" \
		--bind "ctrl-r:execute-silent($q_core clear-status)+change-footer~$(_gh_fzf_format_footer "$gh_issue_footer" warn "Reloading...")~+reload-sync($gh_issue_list_cmd)" \
		--bind "alt-c:execute(gh issue comment {1} --editor)" \
		--bind "alt-e:execute(gh issue edit {1})+reload-sync($gh_issue_list_cmd)" \
		--bind "alt-x:change-footer~$(_gh_fzf_format_footer "$gh_issue_footer" warn "Closing issue {1}...")~+bg-transform:$q_core run $q_footer 'Closed issue {1}' $q_list_cmd -- gh issue close {1}" \
		--bind "alt-r:change-footer~$(_gh_fzf_format_footer "$gh_issue_footer" warn "Reopening issue {1}...")~+bg-transform:$q_core run $q_footer 'Reopened issue {1}' $q_list_cmd -- gh issue reopen {1}" \
		--bind "alt-a:change-footer~$(_gh_fzf_format_footer "$gh_issue_footer" warn "Assigning issue {1} to @me...")~+bg-transform:$q_core run $q_footer 'Assigned issue {1} to @me' $q_list_cmd -- gh issue edit {1} --add-assignee @me" \
		--bind "alt-l:execute($_gh_issue_source_dir/gh_issue_cmd.sh add-label {1})+reload-sync($gh_issue_list_cmd)" \
		--bind "alt-p:change-footer~$(_gh_fzf_format_footer "$gh_issue_footer" warn "Pinning issue {1}...")~+bg-transform:$q_core run $q_footer 'Pinned issue {1}' $q_list_cmd -- gh issue pin {1}" \
		--bind "alt-u:change-footer~$(_gh_fzf_format_footer "$gh_issue_footer" warn "Unpinning issue {1}...")~+bg-transform:$q_core run $q_footer 'Unpinned issue {1}' $q_list_cmd -- gh issue unpin {1}" \
		--bind "alt-h:toggle-preview" \
		</dev/null || rc=$?

	rm -rf "$state_dir"
	unset GH_FZF_STATE_DIR
	return $rc
}
