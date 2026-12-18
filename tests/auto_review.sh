#!/usr/bin/env bash
# What the bot does without being asked, besides the sweep on its cron line:
# revisit (a sweep goes back to PRs the bot touched last), review_on_open
# (a PR opens), and review_on_push (commits are pushed to a PR). setup.sh
# writes the triggers that the choices need and no others. The job that
# reacts to a PR holds no secrets and never takes the PR's code.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
repo=mergatron-test/auto-review-test
out=output/auto-review-test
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
# Usage: made <setup.sh options> -- <revisit> <review_on_open> <review_on_push>
#   <schedule: yes|no> <PR event types, or none>
made() {
  local args=()
  while [[ "$1" != -- ]]; do
    args+=("$1")
    shift
  done
  shift
  setup --repo "$repo" --mode conservative --maintainer @alice ${args[@]+"${args[@]}"}
  local what="setup.sh ${args[*]-}"
  grep -qx "revisit = $1" "$conf" || fail "$what: mergatron.conf doesn't say 'revisit = $1'"
  grep -qx "review_on_open = $2" "$conf" || fail "$what: mergatron.conf doesn't say 'review_on_open = $2'"
  grep -qx "review_on_push = $3" "$conf" || fail "$what: mergatron.conf doesn't say 'review_on_push = $3'"
  # These are saved only if given, so a new mode sets them.
  local opt
  for opt in revisit review-on-open review-on-push; do
    if [[ " ${args[*]-} " == *" --$opt "* ]]; then
      grep -qx "$opt = .*" "$prefs" || fail "$what: MY_PREFERENCES.md doesn't save --$opt"
    elif grep -q "^$opt = " "$prefs"; then
      fail "$what: MY_PREFERENCES.md saves $opt, which wasn't given"
    fi
  done
  local sched=no
  if grep -qx '  schedule:' "$wf"; then sched=yes; fi
  [[ "$sched" == "$4" ]] || fail "$what: schedule in the workflow is $sched, expected $4"
  if [[ "$5" == none ]]; then
    if grep -q 'pull_request_target\|on_pr:' "$wf"; then fail "$what: left the PR trigger or its job"; fi
  else
    grep -qxF "    types: [$5]" "$wf" || fail "$what: the PR trigger's types aren't [$5]"
    grep -qx '  on_pr:' "$wf" || fail "$what: no on_pr job"
  fi
  for line in '  command:' '  triage:' '  issue_comment:' '  workflow_dispatch:'; do
    grep -qxF -- "$line" "$wf" || fail "$what: removed '$line'"
  done
  python3 -c 'import sys, yaml; yaml.safe_load(open(sys.argv[1]))' "$wf" 2>/dev/null ||
    fail "$what: the workflow is not valid YAML"
  if grep -qi annoy "$conf" "$wf" "$prefs"; then fail "$what: still mentions annoyance"; fi
}

# The schedule alone by default: GitHub blocks pull_request_target on public
# repositories, so reviews on open and push are for those who ask.
made -- off off off yes none
made --revisit on --review-on-open on --review-on-push on -- on on on yes 'opened, ready_for_review, synchronize'
grep -q 'allows pull_request_target' "$tmp/report" ||
  fail "setup.sh doesn't say to allow pull_request_target on a public repository"
# ...and saved choices stay.
cp "$prefs" "$tmp/saved.md"
setup --preferences "$tmp/saved.md"
grep -qx 'review_on_push = on' "$conf" || fail "--preferences lost review_on_push"
grep -q '^  on_pr:' "$wf" || fail "--preferences lost the on_pr job"
made --review-on-open on -- off on off yes 'opened, ready_for_review'
made --revisit on --review-on-push on -- on off on yes 'synchronize'
made --cron never -- off off off no none
# Off by default even in mayhem; on by default in ultra-mayhem, unless asked.
made --mode mayhem -- off off off yes none
made --mode ultra-mayhem -- on on on yes 'opened, ready_for_review, synchronize'
made --mode ultra-mayhem --review-on-push off -- on on off yes 'opened, ready_for_review'
made --mode ultra-mayhem --revisit off -- off on on yes 'opened, ready_for_review, synchronize'
# Ultra-mayhem unprotects packaging, build, and license files, but never
# the bots' own files, agent instructions, or secrets.
setup --repo "$repo" --mode ultra-mayhem --maintainer @alice
for p in setup.py 'Dockerfile*' 'LICENSE*' pyproject.toml; do
  if grep -qxF "protected = $p" "$conf"; then fail "ultra-mayhem still protects $p"; fi
done
for p in '.github/workflows/*' '.github/mergatron*' '*CLAUDE.md' '*.env*' '*.pkl'; do
  grep -qxF "protected = $p" "$conf" || fail "ultra-mayhem stopped protecting $p"
done
setup --repo "$repo" --mode mayhem --maintainer @alice
grep -qxF 'protected = setup.py' "$conf" || fail "mayhem stopped protecting setup.py"
made --cron never --review-on-open on -- off on off no 'opened, ready_for_review'
for bad in "--revisit yes" "--review-on-open always" "--annoyance cron"; do
  # shellcheck disable=SC2086
  if bash setup.sh --repo "$repo" --maintainer @alice $bad </dev/null >/dev/null 2>&1; then
    fail "setup.sh took '$bad'"
  fi
done

# A settings file without the lines means all off; a typo closes the gate.
(
  source github-template/mergatron_lib.sh
  printf 'mode = normal\n' >"$tmp/old.conf"
  load_conf "$tmp/old.conf"
  [[ "$revisit $review_on_open $review_on_push" == "off off off" ]]
) || fail "a mergatron.conf without the lines doesn't mean all off"
(
  source github-template/mergatron_lib.sh
  printf 'mode = ultra-mayhem\n' >"$tmp/ultra.conf"
  load_conf "$tmp/ultra.conf"
  [[ "$revisit $review_on_open $review_on_push $merge_own_fixes ${merge_kinds[*]}" == "on on on yes docs deps tested reviewed" ]]
) || fail "ultra-mayhem isn't mayhem with reviews on open and push and revisits"
(
  source github-template/mergatron_lib.sh
  printf 'mode = ultra-mayhem\nreview_on_open = off\n' >"$tmp/ultra2.conf"
  load_conf "$tmp/ultra2.conf"
  [[ "$review_on_open $review_on_push" == "off on" ]]
) || fail "review_on_open = off doesn't override ultra-mayhem"
for bad in "revisit = yes" "review_on_open = 1" "annoyance = cron"; do
  if (
    source github-template/mergatron_lib.sh
    printf 'mode = normal\n%s\n' "$bad" >"$tmp/bad.conf"
    load_conf "$tmp/bad.conf"
  ) >/dev/null 2>&1; then
    fail "load_conf took '$bad'"
  fi
done

# The job that a PR starts: no secrets, no Claude, and the default branch's
# files, never the PR's.
t=github-template/workflows/mergatron.yml
job=$(awk '/^  on_pr:/ { s = 1; next } /^  [a-z_]+:$/ { s = 0 } s' "$t")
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
awk '/^  on_pr:/ { s = 1; next } /^  [a-z_]+:$/ { s = 0 } s && /^        run: \|/ { r = 1; next } s && r' "$t" |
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
# Usage: started "<conf lines>" <PR event action> <permission> <open PRs>;
# true if a review started.
started() {
  printf 'mode = normal\n%b\n' "$1" >"$tmp/repo/.github/mergatron.conf"
  : >"$tmp/log"
  (cd "$tmp/repo" && PATH="$tmp/bin:$PATH" STUB_PERM="$3" STUB_OPEN="$4" STUB_LOG="$tmp/log" \
    REPO="$repo" BRANCH=main PR_NUMBER=7 PR_AUTHOR=mallory ACTION="$2" bash -euo pipefail "$tmp/on_pr.sh" >/dev/null) ||
    fail "the on_pr script failed ($1, $2, $3, $4 open PRs)"
  grep -qxF "workflow run mergatron.yml -R $repo --ref main -f pr=7" "$tmp/log"
}
started 'review_on_open = on' opened read 1 || fail "a newcomer's first PR didn't start a review"
started 'review_on_open = on' ready_for_review read 3 || fail "a newcomer's third open PR, leaving draft, didn't start a review"
if started 'review_on_open = on' opened read 4; then fail "a newcomer's fourth open PR started a review"; fi
started 'review_on_open = on' opened write 9 || fail "a maintainer's PR didn't start a review"
started 'review_on_push = on' synchronize read 1 || fail "a push didn't start a review with review_on_push on"
if started 'review_on_push = on' synchronize read 4; then fail "a push to a newcomer's fourth open PR started a review"; fi
# Each event needs its own word.
if started 'review_on_open = on' synchronize write 1; then fail "a push started a review with only review_on_open on"; fi
if started 'review_on_push = on' opened write 1; then fail "an opened PR started a review with only review_on_push on"; fi
if started 'revisit = on' opened write 1; then fail "an opened PR started a review with both off"; fi
if started '' synchronize write 1; then fail "a push started a review with both off"; fi

# The sweep: the bot is told whether revisit is on.
awk '/^      - name: Decide whether to run/ { s = 1 } s && /^        run: \|/ { r = 1; next } r && /^      [^ ]/ { exit } r' "$t" |
  sed -e 's/^          //' -e 's/\${{ github.event_name }}/'"\$EVENT"'/' >"$tmp/decide.sh"
# Usage: decided "<conf lines>" <event>; prints the step's outputs.
decided() {
  printf 'mode = normal\n%b\n' "$1" >"$tmp/repo/.github/mergatron.conf"
  : >"$tmp/outputs"
  (cd "$tmp/repo" && PATH="$tmp/bin:$PATH" GITHUB_OUTPUT="$tmp/outputs" EVENT="$2" REPO="$repo" \
    HEAD_BRANCH="" HEAD_SHA="" PR_INPUT="" bash -euo pipefail "$tmp/decide.sh" >/dev/null) ||
    fail "the decide step failed ($1, $2)"
  tr '\n' ' ' <"$tmp/outputs"
}
[[ "$(decided '' schedule)" == *"revisit=off "*"run=true "* ]] || fail "a scheduled sweep didn't run"
[[ "$(decided '' workflow_dispatch)" == *"run=true "* ]] || fail "a sweep by hand didn't run"
[[ "$(decided 'revisit = on' schedule)" == *"revisit=on "*"run=true "* ]] || fail "revisit isn't passed on to the bot"
grep -qF 'Revisit is ${{ steps.settings.outputs.revisit }}' "$t" || fail "the prompt doesn't say whether revisit is on"
grep -q '^## Revisiting PRs' github-template/mergatron_rules.md || fail "the rules don't cover revisit"

exit $failed
