#!/usr/bin/env bash
# The annoyance factor: when the bot acts on PRs without being asked. Any of
# cron (the scheduled sweep), open (a PR opens), push (commits are pushed to
# a PR), and revisit (a sweep goes back to PRs the bot touched last).
# setup.sh writes the triggers that the choices need and no others. The job
# that reacts to a PR holds no secrets and never takes the PR's code.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
repo=mergatron-test/annoyance-test
out=output/annoyance-test
tmp=$(mktemp -d)
trap 'rm -rf "$out" "$out.previous" "$tmp"' EXIT
failed=0
fail() {
  echo "FAIL: $1"
  failed=1
}
setup() { bash setup.sh "$@" </dev/null >"$tmp/report" 2>&1 || fail "setup.sh $* failed"; }
wf="$out/.github/workflows/mergatron.yml"
conf="$out/.github/mergatron.conf"
prefs="$out/.github/MY_PREFERENCES.md"
# Usage: made <setup.sh options> -- <annoyance line> <schedule: yes|no> <PR event types, or none>
made() {
  local args=()
  while [[ "$1" != -- ]]; do
    args+=("$1")
    shift
  done
  shift
  setup --repo "$repo" --mode conservative --maintainer @alice ${args[@]+"${args[@]}"}
  local what="setup.sh ${args[*]-}"
  grep -qx "annoyance = $1" "$conf" || fail "$what: mergatron.conf doesn't say 'annoyance = $1'"
  grep -qx "annoyance = $1" "$prefs" || fail "$what: MY_PREFERENCES.md doesn't save 'annoyance = $1'"
  local sched=no
  if grep -qx '  schedule:' "$wf"; then sched=yes; fi
  [[ "$sched" == "$2" ]] || fail "$what: schedule in the workflow is $sched, expected $2"
  if [[ "$3" == none ]]; then
    if grep -q 'pull_request_target\|on_pr:' "$wf"; then fail "$what: left the PR trigger or its job"; fi
  else
    grep -qxF "    types: [$3]" "$wf" || fail "$what: the PR trigger's types aren't [$3]"
    grep -qx '  on_pr:' "$wf" || fail "$what: no on_pr job"
  fi
  for line in '  triage:' '  issue_comment:' '  workflow_dispatch: # run manually from the Actions tab'; do
    grep -qxF -- "$line" "$wf" || fail "$what: removed '$line'"
  done
  python3 -c 'import sys, yaml; yaml.safe_load(open(sys.argv[1]))' "$wf" 2>/dev/null ||
    fail "$what: the workflow is not valid YAML"
}

# The schedule alone by default: GitHub blocks pull_request_target on public
# repositories, so open and push are for those who ask.
made -- cron yes none
made --annoyance all -- cron,open,push,revisit yes 'opened, ready_for_review, synchronize'
grep -q 'allow the pull_request_target trigger' "$tmp/report" ||
  fail "setup.sh doesn't say to allow pull_request_target on a public repository"
# ...and saved choices stay.
cp "$prefs" "$tmp/saved.md"
setup --preferences "$tmp/saved.md"
grep -qx 'annoyance = cron,open,push,revisit' "$conf" || fail "--preferences lost the annoyance choices"
grep -q '^  on_pr:' "$wf" || fail "--preferences lost the on_pr job"
made --annoyance open -- open no 'opened, ready_for_review'
made --annoyance revisit,push -- push,revisit no 'synchronize'
made --annoyance none -- none no none
# "--cron never" takes cron out, whatever --annoyance says.
made --cron never -- none no none
made --cron never --annoyance cron,open -- open no 'opened, ready_for_review'
if bash setup.sh --repo "$repo" --maintainer @alice --annoyance cron,daily </dev/null >/dev/null 2>&1; then
  fail "setup.sh took an unknown annoyance choice"
fi

# A settings file without the line means cron; a typo closes the gate.
(
  source github-template/mergatron_lib.sh
  printf 'mode = normal\n' >"$tmp/old.conf"
  load_conf "$tmp/old.conf"
  annoys cron && ! annoys open && ! annoys push && ! annoys revisit
) || fail "a mergatron.conf without annoyance doesn't mean cron alone"
(
  source github-template/mergatron_lib.sh
  printf 'mode = normal\nannoyance = cron, push\n' >"$tmp/list.conf"
  load_conf "$tmp/list.conf"
  annoys cron && annoys push && ! annoys open
) || fail "'annoyance = cron, push' isn't read as cron and push"
if (
  source github-template/mergatron_lib.sh
  printf 'mode = normal\nannoyance = always\n' >"$tmp/bad.conf"
  load_conf "$tmp/bad.conf"
) >/dev/null 2>&1; then
  fail "load_conf took 'annoyance = always'"
fi

# The job that a PR starts: no secrets, no Claude, and the default branch's
# files, never the PR's.
t=github-template/workflows/mergatron.yml
job=$(awk '/^  on_pr:/ { s = 1 } /^  triage:/ { s = 0 } s' "$t")
[[ -n "$job" ]] || fail "$t has no on_pr job"
if grep -q 'secrets\.' <<<"$job"; then fail "the on_pr job uses a secret"; fi
if grep -q 'claude-code-action' <<<"$job"; then fail "the on_pr job runs Claude"; fi
grep -qF 'ref: ${{ github.event.repository.default_branch }}' <<<"$job" ||
  fail "the on_pr job doesn't check out the default branch"
# The run it starts comes from github-actions[bot], which the action must accept.
grep -qF 'allowed_bots: "github-actions[bot],claude[bot]"' "$t" ||
  fail "$t doesn't let the on_pr job's run through"

# Run the job's script with a gh that answers from STUB_PERM and STUB_OPEN,
# and records the review it starts.
awk '/^  on_pr:/ { s = 1 } /^  triage:/ { s = 0 } s && /^        run: \|/ { r = 1; next } s && r' "$t" |
  sed 's/^          //' >"$tmp/on_pr.sh"
mkdir -p "$tmp/bin" "$tmp/repo/.github"
cp github-template/mergatron_lib.sh "$tmp/repo/.github/"
cat >"$tmp/bin/gh" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  *collaborators/*) echo "$STUB_PERM" ;;
  *"pulls?state=open"*) echo "$STUB_OPEN" ;;
  "workflow run"*) echo "$*" >>"$STUB_LOG" ;;
  *) echo "unexpected: gh $*" >&2; exit 1 ;;
esac
EOF
chmod +x "$tmp/bin/gh"
# Usage: started <annoyance> <PR event action> <permission> <open PRs>; true
# if a review started.
started() {
  printf 'mode = normal\nannoyance = %s\n' "$1" >"$tmp/repo/.github/mergatron.conf"
  : >"$tmp/log"
  (cd "$tmp/repo" && PATH="$tmp/bin:$PATH" STUB_PERM="$3" STUB_OPEN="$4" STUB_LOG="$tmp/log" \
    REPO="$repo" BRANCH=main PR_NUMBER=7 PR_AUTHOR=mallory ACTION="$2" bash -euo pipefail "$tmp/on_pr.sh" >/dev/null) ||
    fail "the on_pr script failed (annoyance=$1, $2, $3, $4 open PRs)"
  grep -qxF "workflow run mergatron.yml -R $repo --ref main -f pr=7" "$tmp/log"
}
started open opened read 1 || fail "a newcomer's first PR didn't start a review"
started cron,open ready_for_review read 3 || fail "a newcomer's third open PR, leaving draft, didn't start a review"
if started open opened read 4; then fail "a newcomer's fourth open PR started a review"; fi
started open opened write 9 || fail "a maintainer's PR didn't start a review"
started push synchronize read 1 || fail "a push didn't start a review with push on"
if started push synchronize read 4; then fail "a push to a newcomer's fourth open PR started a review"; fi
# Each event needs its own word.
if started open synchronize write 1; then fail "a push started a review with only open on"; fi
if started push opened write 1; then fail "an opened PR started a review with only push on"; fi
if started cron,revisit opened write 1; then fail "an opened PR started a review with neither open nor push on"; fi
if started none synchronize write 1; then fail "annoyance = none still started a review"; fi

# The sweep: a schedule run does nothing without cron, and the bot is told
# whether revisit is on.
awk '/^      - name: Decide whether to run/ { s = 1 } s && /^        run: \|/ { r = 1; next } r && /^      [^ ]/ { exit } r' "$t" |
  sed -e 's/^          //' -e 's/\${{ github.event_name }}/'"\$EVENT"'/' >"$tmp/decide.sh"
# Usage: decided <annoyance> <event>; prints the step's outputs.
decided() {
  printf 'mode = normal\nannoyance = %s\n' "$1" >"$tmp/repo/.github/mergatron.conf"
  : >"$tmp/outputs"
  (cd "$tmp/repo" && PATH="$tmp/bin:$PATH" GITHUB_OUTPUT="$tmp/outputs" EVENT="$2" REPO="$repo" \
    COMMENTER="" BODY="" HEAD_BRANCH="" HEAD_SHA="" PR_INPUT="" bash -euo pipefail "$tmp/decide.sh" >/dev/null) ||
    fail "the decide step failed (annoyance=$1, $2)"
  tr '\n' ' ' <"$tmp/outputs"
}
[[ "$(decided cron schedule)" == *"revisit=off "*"run=true "* ]] || fail "a scheduled sweep didn't run with cron on"
[[ "$(decided open,push schedule)" == *"run=false "* ]] || fail "a scheduled sweep ran without cron"
[[ "$(decided none workflow_dispatch)" == *"run=true "* ]] || fail "a sweep by hand didn't run with annoyance = none"
[[ "$(decided cron,revisit schedule)" == *"revisit=on "*"run=true "* ]] || fail "revisit isn't passed on to the bot"
grep -qF 'Revisit is ${{ steps.settings.outputs.revisit }}' "$t" || fail "the prompt doesn't say whether revisit is on"
grep -q '^## Revisiting PRs' github-template/mergatron_rules.md || fail "the rules don't cover revisit"

exit $failed
