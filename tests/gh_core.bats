#!/usr/bin/env bats

# Unit tests for core utility functions in gh_core.sh
#
# Requires bats-core: https://github.com/bats-core/bats-core
# Run: bats tests/gh_core.bats

REPO_ROOT="$(cd "$(dirname "$BATS_TEST_DIRNAME")" && pwd)"

setup() {
	# Mock external commands not under test
	gh() { echo ""; }
	gum() { :; }
	export -f gh gum

	# Source core functions into test scope using eval + declare pattern.
	# This prevents set -eo pipefail from gh_core.sh leaking into the test runner.
	# shellcheck disable=SC2155
	eval "$(
		# shellcheck source=../scripts/gh_core.sh
		source "$REPO_ROOT/scripts/gh_core.sh"
		declare -p _fzf_icon _fzf_split _fzf_color_warn _fzf_color_ok _fzf_color_err _fzf_color_reset
		declare -f _gh_parse_list_args _gh_fzf_options _gh_get_repo \
			_gh_fzf_base_footer _gh_fzf_sanitize_msg _gh_fzf_format_footer \
			_gh_fzf_exec_list _gh_fzf_footer_action _gh_fzf_clear_status _gh_fzf_run_action
	)"

	# Reset fzf environment to avoid test pollution
	unset GH_FZF_STATE_DIR
	unset GH_REPO
	unset GH_FZF_FLAGS
	unset GH_FZF_PR_OPTS
	unset GH_FZF_ISSUE_OPTS
	unset GH_FZF_RUN_OPTS
	unset GH_FZF_REPO_OPTS
	unset GH_FZF_SEARCH_REPO_OPTS
	unset GH_FZF_SEARCH_ISSUE_OPTS
	unset GH_FZF_SEARCH_PR_OPTS
}

# ---------------------------------------------------------------------------
# _gh_parse_list_args
# ---------------------------------------------------------------------------

@test "_gh_parse_list_args: passes through non-controlled flags and values" {
	local -a result=()
	_gh_parse_list_args result --state open --author @me

	[[ ${#result[@]} -eq 4 ]]
	[[ "${result[0]}" == "--state" ]]
	[[ "${result[1]}" == "open" ]]
	[[ "${result[2]}" == "--author" ]]
	[[ "${result[3]}" == "@me" ]]
}

@test "_gh_parse_list_args: strips --json and its argument" {
	local -a result=()
	_gh_parse_list_args result --state open --json fields

	[[ ${#result[@]} -eq 2 ]]
	[[ "${result[0]}" == "--state" ]]
	[[ "${result[1]}" == "open" ]]
}

@test "_gh_parse_list_args: strips --jq and its argument" {
	local -a result=()
	_gh_parse_list_args result --jq '.[]' --label bug

	[[ ${#result[@]} -eq 2 ]]
	[[ "${result[0]}" == "--label" ]]
	[[ "${result[1]}" == "bug" ]]
}

@test "_gh_parse_list_args: strips --template and its argument" {
	local -a result=()
	_gh_parse_list_args result --template '{{.}}' --limit 50

	[[ ${#result[@]} -eq 2 ]]
	[[ "${result[0]}" == "--limit" ]]
	[[ "${result[1]}" == "50" ]]
}

@test "_gh_parse_list_args: strips -q and its argument" {
	local -a result=()
	_gh_parse_list_args result -q '.[]' --assignee @me

	[[ ${#result[@]} -eq 2 ]]
	[[ "${result[0]}" == "--assignee" ]]
	[[ "${result[1]}" == "@me" ]]
}

@test "_gh_parse_list_args: strips -t and its argument" {
	local -a result=()
	_gh_parse_list_args result -t '{{.}}' --search "bug"

	[[ ${#result[@]} -eq 2 ]]
	[[ "${result[0]}" == "--search" ]]
	[[ "${result[1]}" == "bug" ]]
}

@test "_gh_parse_list_args: strips --json=value form" {
	local -a result=()
	_gh_parse_list_args result --json=fields --state closed

	[[ ${#result[@]} -eq 2 ]]
	[[ "${result[0]}" == "--state" ]]
	[[ "${result[1]}" == "closed" ]]
}

@test "_gh_parse_list_args: strips --jq=value form" {
	local -a result=()
	_gh_parse_list_args result --jq='.[]' --limit 10

	[[ ${#result[@]} -eq 2 ]]
	[[ "${result[0]}" == "--limit" ]]
	[[ "${result[1]}" == "10" ]]
}

@test "_gh_parse_list_args: strips --template=value form" {
	local -a result=()
	_gh_parse_list_args result --template='{{.}}' --limit 10

	[[ ${#result[@]} -eq 2 ]]
	[[ "${result[0]}" == "--limit" ]]
	[[ "${result[1]}" == "10" ]]
}

@test "_gh_parse_list_args: returns empty result when given no arguments" {
	local -a result=()
	_gh_parse_list_args result

	[[ ${#result[@]} -eq 0 ]]
}

@test "_gh_parse_list_args: passes through positional arguments" {
	local -a result=()
	_gh_parse_list_args result octocat --limit 50

	[[ ${#result[@]} -eq 3 ]]
	[[ "${result[0]}" == "octocat" ]]
	[[ "${result[1]}" == "--limit" ]]
	[[ "${result[2]}" == "50" ]]
}

@test "_gh_parse_list_args: strips all controlled flags when multiple present" {
	local -a result=()
	_gh_parse_list_args result --json fields --jq '.[]' --template '{{.}}' --state open

	[[ ${#result[@]} -eq 2 ]]
	[[ "${result[0]}" == "--state" ]]
	[[ "${result[1]}" == "open" ]]
}

@test "_gh_parse_list_args: returns empty result when only controlled flags given" {
	local -a result=()
	_gh_parse_list_args result --json fields

	[[ ${#result[@]} -eq 0 ]]
}

# ---------------------------------------------------------------------------
# _gh_fzf_options
# ---------------------------------------------------------------------------

@test "_gh_fzf_options: includes --ansi in default options" {
	_gh_fzf_options
	[[ "${_fzf_options[*]}" == *"--ansi"* ]]
}

@test "_gh_fzf_options: includes --header-lines in default options" {
	_gh_fzf_options
	[[ "${_fzf_options[*]}" == *"--header-lines"* ]]
}

@test "_gh_fzf_options: returns non-empty options array by default" {
	_gh_fzf_options
	[[ ${#_fzf_options[@]} -gt 0 ]]
}

@test "_gh_fzf_options: appends GH_FZF_FLAGS when set" {
	export GH_FZF_FLAGS="--multi"
	_gh_fzf_options
	[[ "${_fzf_options[*]}" == *"--multi"* ]]
}

@test "_gh_fzf_options: leaves default options unchanged when GH_FZF_FLAGS is empty" {
	export GH_FZF_FLAGS=""
	_gh_fzf_options
	[[ "${_fzf_options[*]}" == *"--ansi"* ]]
}

@test "_gh_fzf_options: appends GH_FZF_PR_OPTS for PR command" {
	export GH_FZF_PR_OPTS="--multi"
	_gh_fzf_options "PR"
	[[ "${_fzf_options[*]}" == *"--multi"* ]]
}

@test "_gh_fzf_options: appends GH_FZF_ISSUE_OPTS for ISSUE command" {
	export GH_FZF_ISSUE_OPTS="--reverse"
	_gh_fzf_options "ISSUE"
	[[ "${_fzf_options[*]}" == *"--reverse"* ]]
}

@test "_gh_fzf_options: appends GH_FZF_RUN_OPTS for RUN command" {
	export GH_FZF_RUN_OPTS="--border"
	_gh_fzf_options "RUN"
	[[ "${_fzf_options[*]}" == *"--border"* ]]
}

@test "_gh_fzf_options: appends GH_FZF_REPO_OPTS for REPO command" {
	export GH_FZF_REPO_OPTS="--height=80%"
	_gh_fzf_options "REPO"
	[[ "${_fzf_options[*]}" == *"--height=80%"* ]]
}

@test "_gh_fzf_options: does not apply per-command opts to a different command" {
	export GH_FZF_PR_OPTS="--multi"
	_gh_fzf_options "ISSUE"
	[[ "${_fzf_options[*]}" != *"--multi"* ]]
}

@test "_gh_fzf_options: skips per-command opts when no command ID given" {
	export GH_FZF_PR_OPTS="--multi"
	_gh_fzf_options
	[[ "${_fzf_options[*]}" != *"--multi"* ]]
}

@test "_gh_fzf_options: appends both GH_FZF_FLAGS and per-command opts" {
	export GH_FZF_FLAGS="--multi"
	export GH_FZF_PR_OPTS="--reverse"
	_gh_fzf_options "PR"
	[[ "${_fzf_options[*]}" == *"--multi"* ]]
	[[ "${_fzf_options[*]}" == *"--reverse"* ]]
}

@test "_gh_fzf_options: preserves bind value with pipe as a single token using printf %q serialization" {
	export GH_FZF_ISSUE_OPTS="$(printf '%q' "--bind=alt-I:execute(gh ai issue plan {1} | claude)")"
	_gh_fzf_options "ISSUE"
	local found=0
	for opt in "${_fzf_options[@]}"; do
		[[ "$opt" == "--bind=alt-I:execute(gh ai issue plan {1} | claude)" ]] && found=1
	done
	[[ "$found" -eq 1 ]]
}

# ---------------------------------------------------------------------------
# _gh_get_repo
# ---------------------------------------------------------------------------

@test "_gh_get_repo: extracts repo from -R flag" {
	local repo
	repo=$(_gh_get_repo --state open -R owner/from-flag)
	[[ "$repo" == "owner/from-flag" ]]
}

@test "_gh_get_repo: extracts repo from --repo= flag" {
	local repo
	repo=$(_gh_get_repo --repo=owner/eq-flag)
	[[ "$repo" == "owner/eq-flag" ]]
}

@test "_gh_get_repo: falls back to GH_REPO env var" {
	export GH_REPO="owner/from-env"
	local repo
	repo=$(_gh_get_repo --state open)
	[[ "$repo" == "owner/from-env" ]]
}

@test "_gh_get_repo: parses git origin URL when no flag or GH_REPO set" {
	git() { echo "git@github.com:gh-extensions/gh-fzf.git"; }
	export -f git
	local repo
	repo=$(_gh_get_repo)
	[[ "$repo" == "gh-extensions/gh-fzf" ]]
}

# ---------------------------------------------------------------------------
# Inline indicator helpers
# ---------------------------------------------------------------------------

@test "_gh_fzf_base_footer: omits separator when context is empty" {
	local out
	out=$(_gh_fzf_base_footer "GitHub Repositories" "")
	[[ "$out" == "$_fzf_icon GitHub Repositories" ]]
}

@test "_gh_fzf_base_footer: includes separator when context is present" {
	local out
	out=$(_gh_fzf_base_footer "GitHub Pull Requests" "owner/repo")
	[[ "$out" == "$_fzf_icon GitHub Pull Requests $_fzf_split owner/repo" ]]
}

@test "_gh_fzf_sanitize_msg: takes first non-empty line and replaces tilde" {
	local out
	out=$(_gh_fzf_sanitize_msg $'\n  first ~ error  \nsecond line')
	[[ "$out" == "first - error" ]]
}

@test "_gh_fzf_sanitize_msg: truncates long messages with ellipsis" {
	local long_msg
	long_msg=$(printf 'a%.0s' {1..100})
	local out
	out=$(_gh_fzf_sanitize_msg "$long_msg" 20)
	[[ ${#out} -eq 20 ]]
	[[ "$out" == *... ]]
}

@test "_gh_fzf_exec_list: captures error to state dir without failing when GH_FZF_STATE_DIR is set" {
	export GH_FZF_STATE_DIR="$BATS_TEST_TMPDIR/state"
	mkdir -p "$GH_FZF_STATE_DIR"
	failing_cmd() { echo "not a git repository" >&2; return 1; }

	run _gh_fzf_exec_list failing_cmd
	[[ "$status" -eq 0 ]]
	[[ "$(cat "$GH_FZF_STATE_DIR/error")" == "not a git repository" ]]
}

@test "_gh_fzf_exec_list: clears previous error on success" {
	export GH_FZF_STATE_DIR="$BATS_TEST_TMPDIR/state"
	mkdir -p "$GH_FZF_STATE_DIR"
	echo "old error" >"$GH_FZF_STATE_DIR/error"
	ok_cmd() { echo "ok"; }

	run _gh_fzf_exec_list ok_cmd
	[[ "$status" -eq 0 ]]
	[[ "$output" == "ok" ]]
	[[ ! -f "$GH_FZF_STATE_DIR/error" ]]
}

@test "_gh_fzf_run_action: persists ok status and emits change-footer + reload-sync" {
	export GH_FZF_STATE_DIR="$BATS_TEST_TMPDIR/state"
	mkdir -p "$GH_FZF_STATE_DIR"
	ok_action() { return 0; }

	run _gh_fzf_run_action "base" "Approved PR #1" "reload_cmd" -- ok_action
	[[ "$status" -eq 0 ]]
	[[ "$output" == *"change-footer~base"*"✓ Approved PR #1"*"+reload-sync~reload_cmd~" ]]
	[[ "$(cat "$GH_FZF_STATE_DIR/status")" == "ok:Approved PR #1" ]]
}

@test "_gh_fzf_run_action: persists err status and skips reload-sync on failure" {
	export GH_FZF_STATE_DIR="$BATS_TEST_TMPDIR/state"
	mkdir -p "$GH_FZF_STATE_DIR"
	fail_action() { echo "merge conflict" >&2; return 1; }

	run _gh_fzf_run_action "base" "Merged PR #1" "reload_cmd" -- fail_action
	[[ "$status" -eq 0 ]]
	[[ "$output" == *"change-footer~base"*"✗ merge conflict"* ]]
	[[ "$output" != *"reload-sync"* ]]
	[[ "$(cat "$GH_FZF_STATE_DIR/status")" == "err:merge conflict" ]]
}

@test "_gh_fzf_footer_action: prefers error over status and resets after clear-status" {
	export GH_FZF_STATE_DIR="$BATS_TEST_TMPDIR/state"
	mkdir -p "$GH_FZF_STATE_DIR"
	echo "ok:Done" >"$GH_FZF_STATE_DIR/status"
	echo "API rate limit" >"$GH_FZF_STATE_DIR/error"

	run _gh_fzf_footer_action "base"
	[[ "$output" == *"✗ API rate limit"* ]]

	_gh_fzf_clear_status
	run _gh_fzf_footer_action "base"
	[[ "$output" == "change-footer~base~" ]]
}
