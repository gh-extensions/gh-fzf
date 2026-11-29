#!/usr/bin/env bash

[ -z "${DEBUG:-}" ] || set -x

set -euo pipefail

_gh_pr_source_dir=$(dirname "${BASH_SOURCE[0]}")
# shellcheck source=gh_core.sh
source "$_gh_pr_source_dir/gh_core.sh"

# gh_pr.sh - GitHub Pull Request commands for gh-fzf
#
# This file is sourced by the main gh-fzf script and provides
# pull request listing and interactive functionality.
#

# _gh_pr_list()
#
# Interactive fuzzy finder for GitHub pull requests
#
# DESCRIPTION:
#   Displays a list of GitHub pull requests in an interactive fuzzy finder (fzf)
#   with various keyboard shortcuts for common PR operations. Shows up to 30
#   most recent pull requests with detailed information including PR number,
#   title, state, branch, milestone, labels, and change statistics.
#
# PARAMETERS:
#   $@ - Optional flags to pass to gh pr list (e.g., --state closed, --author @me,
#        --label bug, --search "query", --limit 50)
#        Flags controlled by gh-fzf (--json, --jq, --template) are filtered out
#
# RETURNS:
#   0 - Success (user performed an action or exited normally)
#   1 - Failure (no pull requests found or not in a GitHub repository)
#
# KEYBOARD SHORTCUTS:
#   ctrl-o    - Open PR in web browser
#   ctrl-r    - Reload PR list with current filters
#   ctrl-w    - View PR checks in web browser
#   alt-c     - Comment on PR using editor
#   alt-a     - Approve PR with "LGTM" comment
#   alt-e     - Edit PR details
#   alt-r     - Mark PR as ready for review
#   alt-x     - Close PR
#   alt-m     - Merge PR (with review and delete branch)
#   alt-w     - Watch PR checks in terminal
#   alt-v     - View PR details in terminal
#
# DEPENDENCIES:
#   - gh (GitHub CLI)
#   - fzf (fuzzy finder)
#   - gum (for spinner and logging)
#
# EXAMPLE:
#   gh-fzf pr
#
_gh_pr_list() {
	# Show help if requested
	if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
		gh pr list --help
		return $?
	fi

	local gh_pr_repo
	gh_pr_repo=$(_gh_get_repo "$@")

	local gh_pr_list_cmd
	gh_pr_list_cmd="$_gh_pr_source_dir/gh_pr_cmd.sh"
	[ $# -gt 0 ] && gh_pr_list_cmd+="$(printf ' %q' "$@")"

	local gh_pr_footer
	gh_pr_footer=$(_gh_fzf_base_footer "GitHub Pull Requests" "$gh_pr_repo")

	local gh_core_cmd q_core q_footer q_list_cmd
	gh_core_cmd="$_gh_pr_source_dir/gh_core.sh"
	q_core=$(printf '%q' "$gh_core_cmd")
	q_footer=$(printf '%q' "$gh_pr_footer")
	q_list_cmd=$(printf '%q' "$gh_pr_list_cmd")

	local state_dir
	state_dir=$(mktemp -d "${TMPDIR:-/tmp}/gh-fzf.XXXXXX")
	export GH_FZF_STATE_DIR="$state_dir"

	# Build fzf options with user-provided flags
	_gh_fzf_options "PR"

	# Register tmux bindings only when running inside a tmux session
	if [[ -n "${TMUX:-}" ]]; then
		local gh_tmux_cmd
		gh_tmux_cmd="$_gh_pr_source_dir/gh_tmux_cmd.sh"

		local gh_tmux_title
		gh_tmux_title="$_fzf_icon GitHub Pull Request {1}"

		_fzf_options+=(--bind "alt-w:execute-silent($gh_tmux_cmd display-view '$gh_tmux_title' gh pr checks {1} --watch)")
		_fzf_options+=(--bind "alt-v:execute-silent($gh_tmux_cmd display-view '$gh_tmux_title' gh pr view {1})")
	else
		_fzf_options+=(--bind "alt-w:execute(gh pr checks {1} --watch)")
		_fzf_options+=(--bind "alt-v:execute(gh pr view {1})")
	fi

	# Transform and present in fzf
	local rc=0
	fzf "${_fzf_options[@]}" \
		--accept-nth 1 --with-nth 1.. \
		--footer "$(_gh_fzf_format_footer "$gh_pr_footer" warn "Loading...")" \
		--preview-label " Keyboard Shortcuts " \
		--preview "$_gh_pr_source_dir/gh_pr_cmd.sh preview-help" \
		--bind "start:reload-sync($gh_pr_list_cmd)" \
		--bind "load:transform:$q_core footer $q_footer" \
		--bind "ctrl-o:change-footer~$(_gh_fzf_format_footer "$gh_pr_footer" warn "Opening PR {1} in browser...")~+bg-transform:$q_core run $q_footer 'Opened PR {1} in browser' '' -- gh pr view {1} --web" \
		--bind "ctrl-r:execute-silent($q_core clear-status)+change-footer~$(_gh_fzf_format_footer "$gh_pr_footer" warn "Reloading...")~+reload-sync($gh_pr_list_cmd)" \
		--bind "ctrl-w:change-footer~$(_gh_fzf_format_footer "$gh_pr_footer" warn "Opening checks for {1}...")~+bg-transform:$q_core run $q_footer 'Opened checks for {1}' '' -- gh pr checks {1} --web" \
		--bind "alt-c:execute(gh pr comment {1} --editor)" \
		--bind "alt-a:change-footer~$(_gh_fzf_format_footer "$gh_pr_footer" warn "Approving PR {1}...")~+bg-transform:$q_core run $q_footer 'Approved PR {1}' $q_list_cmd -- gh pr review {1} --approve -c 'LGTM'" \
		--bind "alt-e:execute(gh pr edit {1})+reload-sync($gh_pr_list_cmd)" \
		--bind "alt-r:change-footer~$(_gh_fzf_format_footer "$gh_pr_footer" warn "Marking PR {1} as ready...")~+bg-transform:$q_core run $q_footer 'Marked PR {1} as ready' $q_list_cmd -- gh pr ready {1}" \
		--bind "alt-x:change-footer~$(_gh_fzf_format_footer "$gh_pr_footer" warn "Closing PR {1}...")~+bg-transform:$q_core run $q_footer 'Closed PR {1}' $q_list_cmd -- gh pr close {1}" \
		--bind "alt-m:change-footer~$(_gh_fzf_format_footer "$gh_pr_footer" warn "Merging PR {1}...")~+bg-transform:$q_core run $q_footer 'Merged PR {1}' $q_list_cmd -- gh pr merge -r -d {1}" \
		--bind "alt-h:toggle-preview" \
		</dev/null || rc=$?

	rm -rf "$state_dir"
	unset GH_FZF_STATE_DIR
	return $rc
}
