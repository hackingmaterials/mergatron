#!/usr/bin/env bash
# Ultra-mayhem's scheduled fix: on a schedule, the autofix bot fixes one
# open issue per run, unasked, if the scan opened it ("found by bot") or a
# maintainer labelled it "bot fix", it isn't labelled "fix attempted", and
# it has no open bot PR. Only in ultra-mayhem (load_conf), only with the
# schedule setup.sh writes, and the bot labels what it tried.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
repo=mergatron-test/scheduled-fix-test
out=output/scheduled-fix-test
tmp=$(mktemp -d)
trap 'rm -rf "$out" "$out.previous" "$tmp"' EXIT
failed=0
bad() {
  echo "FAIL: $1"
  failed=1
}
wf=github-template/workflows/mergatron_autofix.yml

# load_conf: on by default in ultra-mayhem only; never in other modes.
conf_says() {
  (
    source github-template/mergatron_lib.sh
    printf '%b\n' "$1" >"$tmp/c.conf"
    load_conf "$tmp/c.conf"
    echo "$scheduled_fix"
  )
}
[[ $(conf_says 'mode = ultra-mayhem') == on ]] || bad "not on by default in ultra-mayhem"
[[ $(conf_says 'mode = ultra-mayhem\nscheduled_fix = off') == off ]] || bad "scheduled_fix = off ignored"
[[ $(conf_says 'mode = mayhem\nscheduled_fix = on') == off ]] || bad "on in mayhem"
[[ $(conf_says 'mode = ultra-mayhem\nautofix_issues = off') == off ]] || bad "on without issue fixes"

# The target step on a schedule: run its script with a gh stub.
awk '/- name: Find what to change/ { s = 1 } s && /^        run: \|/ { r = 1; next } r && /^      - / { exit } r' "$wf" |
  sed 's/^          //' >"$tmp/target.sh"
mkdir "$tmp/bin"
cat >"$tmp/bin/gh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$STUB_LOG"
case "$*" in
  "issue list"*) printf '%s\n' $STUB_ISSUES ;;
  "pr list"*"autofix/issue-"*)
    all="$*"; n="${all##*autofix/issue-}"; n="${n%% *}"
    if [[ " $STUB_OPEN " == *" $n "* ]]; then echo 1; else echo 0; fi ;;
  *) echo "unexpected: gh $*" >&2; exit 1 ;;
esac
STUB
chmod +x "$tmp/bin/gh"
# Usage: picked "<labelled issues, oldest first>" "<issues with open bot PRs>"
picked() {
  : >"$tmp/out"
  STUB_ISSUES="$1" STUB_OPEN="$2" STUB_LOG="$tmp/log" GITHUB_OUTPUT="$tmp/out" GITHUB_EVENT_NAME=schedule \
    REPO=o/r PATH="$tmp/bin:$PATH" bash "$tmp/target.sh" >/dev/null 2>&1 || echo "error"
  if grep -qx 'go=false' "$tmp/out"; then echo none; return; fi
  grep -qx 'action=claude_fix_issue' "$tmp/out" || { echo "wrong action"; return; }
  sed -n 's/^issue=//p' "$tmp/out"
}
[[ $(picked "4 9 12" "") == 4 ]] || bad "didn't pick the oldest labelled issue: $(picked "4 9 12" "")"
[[ $(picked "4 9 12" "4") == 9 ]] || bad "picked an issue with an open bot PR"
[[ $(picked "" "") == none ]] || bad "ran with no labelled issue"
grep -qF -- 'label:"found by bot","bot fix" -label:"fix attempted"' "$tmp/log" ||
  bad "doesn't search for found-by-bot or bot-fix issues not yet attempted"

# The gate step stops unless scheduled_fix is on, and labels the issue.
gate=$(awk '/- name: Set up the gate/ { s = 1 } s && /^      - name: Lock the gate/ { exit } s' "$wf")
grep -q 'GITHUB_EVENT_NAME" == schedule' <<<"$gate" || bad "the gate step doesn't handle a scheduled run"
grep -qF '[[ "$scheduled_fix" == on ]] ||' <<<"$gate" || bad "the gate step doesn't check scheduled_fix"
grep -qF -- '--add-label "fix attempted"' <<<"$gate" || bad "the gate step doesn't label what it tries"
# Only GitHub's scheduler or a person starts it: no requester check is
# skipped for any other event.
grep -qF "if: github.event_name == 'workflow_dispatch'" "$wf" || bad "the requester check doesn't cover every dispatch"
grep -qF 'Follow "Scheduled fix" in the rules' "$wf" || bad "the prompt doesn't name the scheduled fix"
grep -q '^\*\*Scheduled fix.\*\*' github-template/mergatron_autofix_rules.md || bad "the rules don't cover the scheduled fix"

# setup.sh: the schedule only in ultra-mayhem, by default, set by --fix-cron.
setup() { bash setup.sh --repo "$repo" --maintainer @a "$@" </dev/null >"$tmp/report" 2>&1; }
cron_of() { sed -n 's/^    - cron: "\(.*\)"$/\1/p' "$out/.github/workflows/mergatron_autofix.yml"; }
setup --mode ultra-mayhem || bad "setup.sh --mode ultra-mayhem failed"
[[ $(cron_of) == "0 16 * * 1-5" ]] || bad "ultra-mayhem: schedule is '$(cron_of)'"
grep -qx 'scheduled_fix = on' "$out/.github/mergatron.conf" || bad "ultra-mayhem: scheduled_fix isn't on"
setup --mode ultra-mayhem --fix-cron "30 2 * * 3" || bad "setup.sh --fix-cron failed"
[[ $(cron_of) == "30 2 * * 3" ]] || bad "--fix-cron: schedule is '$(cron_of)'"
grep -qx 'fix-cron = 30 2 \* \* 3' "$out/.github/MY_PREFERENCES.md" || bad "--fix-cron isn't saved"
setup --mode ultra-mayhem --scheduled-fix off || bad "setup.sh --scheduled-fix off failed"
[[ -z $(cron_of) ]] || bad "--scheduled-fix off left a schedule"
setup --mode mayhem || bad "setup.sh --mode mayhem failed"
[[ -z $(cron_of) ]] || bad "mayhem has a scheduled fix"
if setup --mode mayhem --scheduled-fix on; then bad "setup.sh took --scheduled-fix on in mayhem"; fi
exit $failed
