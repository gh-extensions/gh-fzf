#!/usr/bin/env bash

[ -z "${DEBUG:-}" ] || set -x

set -euo pipefail

_gh_search_source_dir=$(dirname "${BASH_SOURCE[0]}")
# shellcheck source=gh_core.sh
source "$_gh_search_source_dir/gh_core.sh"

# gh_search.sh - GitHub Search commands for gh-fzf
#
# This file provides interactive search functionality for GitHub using fzf's
# dynamic reload pattern. Searches update live as the user types.
#

# _gh_search_repos_list()
#
# Interactive repository search
#
# DESCRIPTION:
#   Provides an interactive search interface for GitHub repositories using fzf
#   with dynamic reload. Results update as the user types their query.
#
# PARAMETERS:
#   $1 - Optional initial search query
#
# RETURNS:
#   0 - Success (user performed an action or exited normally)
#
# KEYBOARD SHORTCUTS:
#   ctrl-o    - Open repository in web browser
#   ctrl-r    - Manual reload with current query
#   alt-c     - Clone repository
#   alt-v - View repository details in terminal
#
_gh_search_repos_list() {
	local initial_query="${1:-}"

	local gh_search_cmd
	gh_search_cmd="$_gh_search_source_dir/gh_search_cmd.sh"

	local gh_search_footer
	gh_search_footer=$(_gh_fzf_base_footer "GitHub Repositories")

	local gh_core_cmd q_core q_footer
	gh_core_cmd="$_gh_search_source_dir/gh_core.sh"
	q_core=$(printf '%q' "$gh_core_cmd")
	q_footer=$(printf '%q' "$gh_search_footer")

	local state_dir
	state_dir=$(mktemp -d "${TMPDIR:-/tmp}/gh-fzf.XXXXXX")
	export GH_FZF_STATE_DIR="$state_dir"

	# Build fzf options with user-provided flags
	_gh_fzf_options "SEARCH_REPO"

	# Register tmux bindings only when running inside a tmux session
	if [[ -n "${TMUX:-}" ]]; then
		local gh_tmux_cmd
		gh_tmux_cmd="$_gh_search_source_dir/gh_tmux_cmd.sh"

		local gh_tmux_title
		gh_tmux_title="$_fzf_icon GitHub Repository {1}"

		_fzf_options+=(--bind "alt-v:execute-silent($gh_tmux_cmd display-view '$gh_tmux_title' gh repo view {1})")
	else
		_fzf_options+=(--bind "alt-v:execute(gh repo view {1})")
	fi

	local start_footer="$gh_search_footer"
	[[ -n "$initial_query" ]] && start_footer=$(_gh_fzf_format_footer "$gh_search_footer" warn "Searching...")

	# Note: Using --disabled to disable fzf's fuzzy matching, allowing us to
	# pass the query directly to GitHub's search API
	local rc=0
	fzf "${_fzf_options[@]}" \
		--disabled \
		--query "$initial_query" \
		--footer "$start_footer" \
		--preview-label " Keyboard Shortcuts " \
		--preview "$gh_search_cmd repos-preview-help" \
		--bind "start:reload-sync($gh_search_cmd repos {q})" \
		--bind "change:execute-silent($q_core clear-status)+change-footer~$(_gh_fzf_format_footer "$gh_search_footer" warn "Searching...")~+reload-sync(sleep 0.3; $gh_search_cmd repos {q})" \
		--bind "load:transform:$q_core footer $q_footer" \
		--bind "ctrl-o:change-footer~$(_gh_fzf_format_footer "$gh_search_footer" warn "Opening {1} in browser...")~+bg-transform:$q_core run $q_footer 'Opened {1} in browser' '' -- gh repo view {1} --web" \
		--bind "ctrl-r:execute-silent($q_core clear-status)+change-footer~$(_gh_fzf_format_footer "$gh_search_footer" warn "Reloading...")~+reload-sync($gh_search_cmd repos {q})" \
		--bind "alt-c:change-footer~$(_gh_fzf_format_footer "$gh_search_footer" warn "Cloning {1}...")~+bg-transform:$q_core run $q_footer 'Cloned {1}' '' -- $_gh_search_source_dir/gh_repo_cmd.sh clone {1}" \
		--bind "alt-h:toggle-preview" \
		</dev/null || rc=$?

	rm -rf "$state_dir"
	unset GH_FZF_STATE_DIR
	return $rc
}

# _gh_search_issues_list()
#
# Interactive issue search
#
# DESCRIPTION:
#   Provides an interactive search interface for GitHub issues using fzf
#   with dynamic reload. Results update as the user types their query.
#   Issues from all repositories are searched.
#
# PARAMETERS:
#   $1 - Optional initial search query
#
# RETURNS:
#   0 - Success (user performed an action or exited normally)
#
# KEYBOARD SHORTCUTS:
#   ctrl-o    - Open issue in web browser
#   ctrl-r    - Manual reload with current query
#   alt-c     - Comment on issue
#   alt-v - View issue details in terminal
#
_gh_search_issues_list() {
	local initial_query="${1:-}"

	local gh_search_cmd
	gh_search_cmd="$_gh_search_source_dir/gh_search_cmd.sh"

	local gh_search_footer
	gh_search_footer=$(_gh_fzf_base_footer "GitHub Issues")

	local gh_core_cmd q_core q_footer
	gh_core_cmd="$_gh_search_source_dir/gh_core.sh"
	q_core=$(printf '%q' "$gh_core_cmd")
	q_footer=$(printf '%q' "$gh_search_footer")

	local state_dir
	state_dir=$(mktemp -d "${TMPDIR:-/tmp}/gh-fzf.XXXXXX")
	export GH_FZF_STATE_DIR="$state_dir"

	# Build fzf options with user-provided flags
	_gh_fzf_options "SEARCH_ISSUE"

	# Register tmux bindings only when running inside a tmux session
	if [[ -n "${TMUX:-}" ]]; then
		local gh_tmux_cmd
		gh_tmux_cmd="$_gh_search_source_dir/gh_tmux_cmd.sh"

		local gh_tmux_title
		gh_tmux_title="$_fzf_icon GitHub Issue {1}"

		_fzf_options+=(--bind "alt-v:execute-silent($gh_tmux_cmd display-view '$gh_tmux_title' gh issue view {1} --repo {2})")
	else
		_fzf_options+=(--bind "alt-v:execute(gh issue view {1} --repo {2})")
	fi

	local start_footer="$gh_search_footer"
	[[ -n "$initial_query" ]] && start_footer=$(_gh_fzf_format_footer "$gh_search_footer" warn "Searching...")

	local rc=0
	fzf "${_fzf_options[@]}" \
		--disabled \
		--query "$initial_query" \
		--footer "$start_footer" \
		--preview-label " Keyboard Shortcuts " \
		--preview "$gh_search_cmd issues-preview-help" \
		--bind "start:reload-sync($gh_search_cmd issues {q})" \
		--bind "change:execute-silent($q_core clear-status)+change-footer~$(_gh_fzf_format_footer "$gh_search_footer" warn "Searching...")~+reload-sync(sleep 0.3; $gh_search_cmd issues {q})" \
		--bind "load:transform:$q_core footer $q_footer" \
		--bind "ctrl-o:change-footer~$(_gh_fzf_format_footer "$gh_search_footer" warn "Opening issue {1} in browser...")~+bg-transform:$q_core run $q_footer 'Opened issue {1} in browser' '' -- gh issue view {1} --repo {2} --web" \
		--bind "ctrl-r:execute-silent($q_core clear-status)+change-footer~$(_gh_fzf_format_footer "$gh_search_footer" warn "Reloading...")~+reload-sync($gh_search_cmd issues {q})" \
		--bind "alt-c:execute(gh issue comment {1} --repo {2} --editor)" \
		--bind "alt-h:toggle-preview" \
		</dev/null || rc=$?

	rm -rf "$state_dir"
	unset GH_FZF_STATE_DIR
	return $rc
}

# _gh_search_prs_list()
#
# Interactive pull request search
#
# DESCRIPTION:
#   Provides an interactive search interface for GitHub PRs using fzf
#   with dynamic reload. Results update as the user types their query.
#   PRs from all repositories are searched.
#
# PARAMETERS:
#   $1 - Optional initial search query
#
# RETURNS:
#   0 - Success (user performed an action or exited normally)
#
# KEYBOARD SHORTCUTS:
#   ctrl-o    - Open PR in web browser
#   ctrl-r    - Manual reload with current query
#   alt-c     - Comment on PR
#   alt-v - View PR details in terminal
#
_gh_search_prs_list() {
	local initial_query="${1:-}"

	local gh_search_cmd
	gh_search_cmd="$_gh_search_source_dir/gh_search_cmd.sh"

	local gh_search_footer
	gh_search_footer=$(_gh_fzf_base_footer "GitHub Pull Requests")

	local gh_core_cmd q_core q_footer
	gh_core_cmd="$_gh_search_source_dir/gh_core.sh"
	q_core=$(printf '%q' "$gh_core_cmd")
	q_footer=$(printf '%q' "$gh_search_footer")

	local state_dir
	state_dir=$(mktemp -d "${TMPDIR:-/tmp}/gh-fzf.XXXXXX")
	export GH_FZF_STATE_DIR="$state_dir"

	# Build fzf options with user-provided flags
	_gh_fzf_options "SEARCH_PR"

	# Register tmux bindings only when running inside a tmux session
	if [[ -n "${TMUX:-}" ]]; then
		local gh_tmux_cmd
		gh_tmux_cmd="$_gh_search_source_dir/gh_tmux_cmd.sh"

		local gh_tmux_title
		gh_tmux_title="$_fzf_icon GitHub Pull Request {1}"

		_fzf_options+=(--bind "alt-v:execute-silent($gh_tmux_cmd display-view '$gh_tmux_title' gh pr view {1} --repo {2})")
	else
		_fzf_options+=(--bind "alt-v:execute(gh pr view {1} --repo {2})")
	fi

	local start_footer="$gh_search_footer"
	[[ -n "$initial_query" ]] && start_footer=$(_gh_fzf_format_footer "$gh_search_footer" warn "Searching...")

	local rc=0
	fzf "${_fzf_options[@]}" --disabled \
		--query "$initial_query" \
		--footer "$start_footer" \
		--preview-label " Keyboard Shortcuts " \
		--preview "$gh_search_cmd prs-preview-help" \
		--bind "start:reload-sync($gh_search_cmd prs {q})" \
		--bind "change:execute-silent($q_core clear-status)+change-footer~$(_gh_fzf_format_footer "$gh_search_footer" warn "Searching...")~+reload-sync(sleep 0.3; $gh_search_cmd prs {q})" \
		--bind "load:transform:$q_core footer $q_footer" \
		--bind "ctrl-o:change-footer~$(_gh_fzf_format_footer "$gh_search_footer" warn "Opening PR {1} in browser...")~+bg-transform:$q_core run $q_footer 'Opened PR {1} in browser' '' -- gh pr view {1} --repo {2} --web" \
		--bind "ctrl-r:execute-silent($q_core clear-status)+change-footer~$(_gh_fzf_format_footer "$gh_search_footer" warn "Reloading...")~+reload-sync($gh_search_cmd prs {q})" \
		--bind "alt-c:execute(gh pr comment {1} --repo {2} --editor)" \
		--bind "alt-h:toggle-preview" \
		</dev/null || rc=$?

	rm -rf "$state_dir"
	unset GH_FZF_STATE_DIR
	return $rc
}

# _gh_search_list()
#
# Main dispatcher for search commands
#
# DESCRIPTION:
#   Routes search commands to the appropriate search type handler.
#   Validates the search type and shows help if needed.
#
# PARAMETERS:
#   $1 - Search type (repos|issues|prs)
#   $@ - Additional arguments (initial query, etc.)
#
# RETURNS:
#   0 - Success
#   1 - Error (unknown search type)
#
_gh_search_list() {
	local search_type="${1:-}"
	shift || true

	# Show help if requested
	if [[ "$search_type" == "--help" || "$search_type" == "-h" ]]; then
		cat <<'EOF'
gh-fzf search - Interactive search across GitHub

USAGE:
    gh-fzf search <type> [query]

SEARCH TYPES:
    repos       Search repositories
    issues      Search issues
    prs         Search pull requests

EXAMPLES:
    gh-fzf search repos              # Interactive repository search
    gh-fzf search issues "bug"       # Search issues with initial query
    gh-fzf search prs "fix"          # Search pull requests

KEYBOARD SHORTCUTS:
    ctrl-o      Open in web browser
    ctrl-r      Reload search results
    alt-c       Clone repo (repos only)
    alt-c       Comment on issue or PR
    alt-v   View details in terminal
    ESC         Exit
EOF
		return 0
	fi

	case "$search_type" in
	repos | repositories)
		_gh_search_repos_list "$@"
		;;
	issues)
		_gh_search_issues_list "$@"
		;;
	prs | pull-requests)
		_gh_search_prs_list "$@"
		;;
	"")
		gum log --level error "Search type required"
		gum log --level info "Available types: repos, issues, prs"
		gum log --level info "Run 'gh fzf search --help' for detailed usage information"
		return 1
		;;
	*)
		gum log --level error "Unknown search type '$search_type'"
		gum log --level info "Available types: repos, issues, prs"
		gum log --level info "Run 'gh fzf search --help' for detailed usage information"
		return 1
		;;
	esac
}
