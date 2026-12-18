#!/usr/bin/env bash
# Commands and actions map one to one (issue #42). The command table in
# mergatron_lib.sh reads each "@claude" comment; the command job in
# mergatron.yml is the only place that reads comments, and it starts the
# same run the automatic trigger for that action starts. "gh" is a stub that
# logs its calls, so this runs offline and changes nothing.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
failed=0
bad() {
  echo "FAIL: $1"
  failed=1
}
# shellcheck disable=SC1091
source github-template/mergatron_lib.sh
t=github-template/workflows

# The command in a comment: the word after its first @claude.
cmd_is() {
  local got
  got=$(comment_command "$1")
  [[ "$got" == "$2" ]] || bad "$(printf '%q' "$1"): command '$got', expected '$2'"
}
cmd_is "@claude sweep" sweep
cmd_is "  @CLAUDE  Sweep " sweep
cmd_is $'@claude sweep\r\n' sweep
cmd_is "@claude sweep the PRs" sweep
cmd_is "@claude review" review
cmd_is "@claude fix" fix
cmd_is "@claude fix: the typo in README" fix
cmd_is $'@claude fix\nplease' fix
cmd_is "Thanks! @claude fix the parser" fix
cmd_is "@claude scan the parsers" scan
cmd_is "@claude ask why is this slow" ask
cmd_is "@claude why is this slow?" ask
cmd_is "@claude fixed it?" ask
cmd_is "@claude sweeping changes?" ask
cmd_is "@claude, fix this" ask
cmd_is "@claude cron" ask
cmd_is "@claudebot fix" ask
cmd_is "@claude what does @claude fix do?" ask
cmd_is "no mention here" ""

text_is() {
  local got
  got=$(command_text "$1")
  [[ "$got" == "$2" ]] || bad "$(printf '%q' "$1"): text '$got', expected '$2'"
}
text_is "@claude scan the File parsers " "the File parsers"
text_is "@claude scan: the parsers" "the parsers"
text_is "@CLAUDE SCAN" ""
text_is "see @claude scan units" "units"

# Each workflow's triggers, and the actions they start. Only mergatron.yml
# reads comments, with no command test in a job's "if".
triggers() { awk '/^on:/ { s = 1; next } s && /^[^ #]/ { exit } s && /^  [a-z_]+:/ { sub(/:.*/, ""); sub(/^  /, ""); print }' "$1" | sort | tr '\n' ' '; }
[[ "$(triggers $t/mergatron.yml)" == "issue_comment pull_request_target schedule workflow_dispatch workflow_run " ]] ||
  bad "mergatron.yml triggers: $(triggers $t/mergatron.yml)"
[[ "$(triggers $t/mergatron_autofix.yml)" == "schedule workflow_dispatch workflow_run " ]] ||
  bad "mergatron_autofix.yml triggers: $(triggers $t/mergatron_autofix.yml)"
[[ "$(triggers $t/mergatron_scan.yml)" == "schedule workflow_dispatch " ]] ||
  bad "mergatron_scan.yml triggers: $(triggers $t/mergatron_scan.yml)"
if grep -n "comment.body, '@claude " $t/*.yml; then bad "a workflow tests for a command itself"; fi

# Every action in the table is one that a workflow names.
for a in claude_sweep claude_review_pr claude_answer; do
  grep -q "action=$a" $t/mergatron.yml || bad "mergatron.yml never picks $a"
  grep -qF "If \`$a\`" $t/mergatron.yml || bad "the triage prompt says nothing for $a"
done
for a in claude_review_pr claude_answer; do
  grep -q "^## $a" github-template/mergatron_rules.md || bad "the rules have no section for $a"
done
for a in claude_fix_issue claude_fix_pr claude_fix_pr_fork; do
  grep -q "out action $a" $t/mergatron_autofix.yml || bad "mergatron_autofix.yml never picks $a"
done
for a in claude_sweep claude_review_pr claude_fix_issue claude_fix_pr claude_fix_pr_fork claude_scan claude_answer; do
  grep -q "  $a " github-template/mergatron_lib.sh || bad "$a is not in the table in mergatron_lib.sh"
done
for c in "${mergatron_commands[@]}"; do
  grep -qE "^            $c\)" $t/mergatron.yml || bad "the command job doesn't handle '$c'"
done
# The on_pr job starts the same run as "@claude review".
grep -qF 'gh workflow run mergatron.yml -R "$REPO" --ref "$BRANCH" -f pr="$PR_NUMBER"' $t/mergatron.yml ||
  bad "the on_pr job doesn't start claude_review_pr"

# Run the command job's script with a gh that logs what it does.
awk '/^  command:/ { s = 1; next } /^  [a-z_]+:$/ { s = 0 } s && /^        run: \|/ { r = 1; next } s && r' \
  $t/mergatron.yml | sed 's/^          //' >"$tmp/command.sh"
mkdir -p "$tmp/bin" "$tmp/repo/.github/workflows"
cp github-template/mergatron_lib.sh "$tmp/repo/.github/"
cat >"$tmp/bin/gh" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  *collaborators/*) echo "$STUB_PERM" ;;
  *reactions*) ;;
  "workflow run"* | "issue comment"*) echo "$*" >>"$STUB_LOG" ;;
  *) echo "unexpected: gh $*" >&2; exit 1 ;;
esac
EOF
chmod +x "$tmp/bin/gh"
# Usage: ran "<comment>" <permission> <mentions> <is PR> <workflows...>;
# prints what it started, or the action it left for the triage job.
ran() {
  local body=$1 perm=$2 mentions=$3 is_pr=$4 w
  shift 4
  printf 'mode = mayhem\nmentions = %s\n' "$mentions" >"$tmp/repo/.github/mergatron.conf"
  rm -f "$tmp/repo/.github/workflows/"*
  for w in "$@"; do : >"$tmp/repo/.github/workflows/$w"; done
  : >"$tmp/log"
  : >"$tmp/out"
  (cd "$tmp/repo" && PATH="$tmp/bin:$PATH" STUB_PERM="$perm" STUB_LOG="$tmp/log" GITHUB_OUTPUT="$tmp/out" \
    REPO=o/r BRANCH=main COMMENTER=bob COMMENT_ID=1 BODY="$body" NUMBER=7 IS_PR="$is_pr" \
    bash -euo pipefail "$tmp/command.sh" >/dev/null) || bad "the command job failed on '$body'"
  cat "$tmp/log" "$tmp/out"
}
all=(mergatron.yml mergatron_autofix.yml mergatron_scan.yml)
started() {
  local want=$1 got
  shift
  got=$(ran "$@")
  [[ "$got" == "$want" ]] || bad "'$1' ($2, mentions $3, PR $4): got '$got', expected '$want'"
}
r="workflow run"
started "$r mergatron.yml -R o/r --ref main -f requester=bob" "@claude sweep" write on false "${all[@]}"
started "$r mergatron.yml -R o/r --ref main -f pr=7 -f requester=bob" "@claude review" admin on true "${all[@]}"
started "issue comment 7 -R o/r --body \`@claude review\` works on PRs only; #7 is an issue." \
  "@claude review" write on false "${all[@]}"
started "$r mergatron_autofix.yml -R o/r --ref main -f number=7 -f comment_id=1" \
  "@claude fix it" write on true "${all[@]}"
started "issue comment 7 -R o/r --body \`@claude fix\` is off here: mode is mayhem, so the bot makes no changes." \
  "@claude fix it" write on true mergatron.yml
started "$r mergatron_scan.yml -R o/r --ref main -f focus=the parsers" "@claude scan the parsers" write on false "${all[@]}"
started "action=claude_answer" "@claude why?" write on false "${all[@]}"
# Maintainers only; mentions off leaves fix and scan to their own settings.
started "" "@claude fix it" read on true "${all[@]}"
started "" "@claude why?" write off false "${all[@]}"
started "" "@claude review" write off true "${all[@]}"
started "$r mergatron_autofix.yml -R o/r --ref main -f number=7 -f comment_id=1" \
  "@claude fix" write off true "${all[@]}"

# Every workflow the command job starts runs as github-actions[bot], which
# Claude's action refuses unless it is in allowed_bots.
for w in mergatron.yml mergatron_autofix.yml mergatron_scan.yml; do
  grep -qE 'allowed_bots: "([^"]*,)?github-actions\[bot\]' $t/$w || bad "$w doesn't let the command job's runs through"
done

# Autofix takes who asked and the instructions from the comment itself,
# never from what the workflow that started it says.
if grep -q 'inputs.requester' $t/mergatron_autofix.yml; then bad "autofix trusts inputs.requester"; fi
awk '/^      - name: Check requester is a maintainer/ { s = 1 } s && /^        run: \|/ { r = 1; next } r && /^      [^ ]/ { exit } r' \
  $t/mergatron_autofix.yml | sed 's/^          //' >"$tmp/who.sh"
cat >"$tmp/bin/gh" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  *issues/comments/*) cat "$STUB_COMMENT" ;;
  *collaborators/alice/*) echo write ;;
  *collaborators/*) echo read ;;
  *) echo "unexpected: gh $*" >&2; exit 1 ;;
esac
EOF
# Usage: who <actor> <comment JSON> [typed instructions]; prints the requester, or "stopped".
who() {
  printf '%s' "$2" >"$tmp/comment.json"
  : >"$tmp/env"
  : >"$tmp/out"
  if (cd "$tmp" && PATH="$tmp/bin:$PATH" STUB_COMMENT="$tmp/comment.json" GITHUB_ENV="$tmp/env" GITHUB_OUTPUT="$tmp/out" \
    NUMBER=7 REPO=o/r ACTOR="$1" COMMENT_ID=55 TYPED="${3-}" bash -e "$tmp/who.sh" >/dev/null 2>&1); then
    sed -n 's/^REQUESTER=//p' "$tmp/env"
  else
    echo stopped
  fi
}
now=$(date -u +%Y-%m-%dT%H:%M:%SZ)
cj() { printf '{"issue_url":"https://api.github.com/repos/o/r/issues/%s","user":{"login":"%s","type":"%s"},"created_at":"%s","body":"@claude fix it"}' "$@"; }
gha="github-actions[bot]"
[[ "$(who "$gha" "$(cj 7 alice User "$now")")" == alice ]] || bad "autofix didn't take the requester from the comment"
grep -q '^@claude fix it$' "$tmp/out" || bad "autofix didn't take the instructions from the comment"
[[ "$(who "$gha" "$(cj 7 mallory User "$now")")" == stopped ]] || bad "autofix ran for a non-maintainer's comment"
[[ "$(who "$gha" "$(cj 8 alice User "$now")")" == stopped ]] || bad "autofix ran for a comment on another issue"
[[ "$(who "$gha" "$(cj 7 alice Bot "$now")")" == stopped ]] || bad "autofix ran for a bot's comment"
[[ "$(who "$gha" "$(cj 7 alice User 2020-01-01T00:00:00Z)")" == stopped ]] || bad "autofix ran for an old comment"
[[ "$(who alice "" "do it")" == alice ]] || bad "a maintainer's run by hand didn't go on"
[[ "$(who mallory "" "do it")" == stopped ]] || bad "a non-maintainer's run by hand went on"

# The triage job names its action for each way it starts.
awk '/^      - name: Decide whether to run/ { s = 1 } s && /^        run: \|/ { r = 1; next } r && /^      [^ ]/ { exit } r' \
  $t/mergatron.yml | sed -e 's/^          //' -e 's/\${{ github.event_name }}/'"\$EVENT"'/' >"$tmp/decide.sh"
cat >"$tmp/bin/gh" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  "pr view"*) echo OPEN ;;
  *) echo "unexpected: gh $*" >&2; exit 1 ;;
esac
EOF
decided() {
  printf 'mode = normal\n' >"$tmp/repo/.github/mergatron.conf"
  : >"$tmp/out"
  (cd "$tmp/repo" && PATH="$tmp/bin:$PATH" GITHUB_OUTPUT="$tmp/out" EVENT="$1" PR_INPUT="$2" REPO=o/r \
    HEAD_BRANCH="" HEAD_SHA="" bash -euo pipefail "$tmp/decide.sh" >/dev/null) || bad "the decide step failed ($1)"
  sed -n 's/^action=//p' "$tmp/out"
}
[[ "$(decided schedule "")" == claude_sweep ]] || bad "a schedule run isn't claude_sweep"
[[ "$(decided workflow_dispatch "")" == claude_sweep ]] || bad "a run with no PR isn't claude_sweep"
[[ "$(decided workflow_dispatch 7)" == claude_review_pr ]] || bad "a run for a PR isn't claude_review_pr"
[[ "$(decided issue_comment "")" == claude_answer ]] || bad "a comment isn't claude_answer"

exit $failed
