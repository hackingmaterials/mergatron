#!/usr/bin/env bash
# With review_on_open on, a PR that opens starts a review of that PR alone.
# The job that reacts to the PR holds no secrets and never takes the PR's
# code; setup.sh removes it and its trigger when the setting is off.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
repo=mergatron-test/review-on-open-test
out=output/review-on-open-test
tmp=$(mktemp -d)
trap 'rm -rf "$out" "$tmp"' EXIT
failed=0
fail() {
  echo "FAIL: $1"
  failed=1
}
setup() { bash setup.sh "$@" </dev/null >/dev/null 2>&1 || fail "setup.sh $* failed"; }
wf="$out/.github/workflows/mergatron.yml"
conf="$out/.github/mergatron.conf"
prefs="$out/.github/MY_PREFERENCES.md"

# Off by default, because GitHub blocks pull_request_target on public
# repositories: no trigger and no job, and the rest of the workflow is there.
setup --repo "$repo" --mode conservative --maintainer @alice
grep -qx 'review_on_open = off' "$conf" || fail "review_on_open isn't off by default"
if grep -q 'pull_request_target' "$wf"; then fail "the trigger is there with review_on_open off"; fi
if grep -q 'on_open:' "$wf"; then fail "the on_open job is there with review_on_open off"; fi
for line in '  triage:' '  issue_comment:' '  schedule:'; do
  grep -qxF -- "$line" "$wf" || fail "review_on_open off removed '$line'"
done

# On: the setting, the trigger, the job, and a step to allow the trigger.
bash setup.sh --repo "$repo" --mode conservative --maintainer @alice --review-on-open on </dev/null >"$tmp/report" 2>&1 ||
  fail "setup.sh --review-on-open on failed"
grep -qx 'review_on_open = on' "$conf" || fail "--review-on-open on didn't reach mergatron.conf"
grep -q '^  pull_request_target:' "$wf" || fail "--review-on-open on made no pull_request_target trigger"
grep -q '^  on_open:' "$wf" || fail "--review-on-open on made no on_open job"
grep -qx 'review-on-open = on' "$prefs" || fail "MY_PREFERENCES.md doesn't save review-on-open"
grep -q 'allow the pull_request_target trigger' "$tmp/report" ||
  fail "setup.sh doesn't say to allow pull_request_target on a public repository"
# ...and a saved "on" stays on.
cp "$prefs" "$tmp/saved.md"
setup --preferences "$tmp/saved.md"
grep -q '^  pull_request_target:' "$wf" || fail "--preferences turned review_on_open off"

# A settings file without the line means off.
printf 'mode = normal\n' >"$tmp/old.conf"
(
  source github-template/mergatron_lib.sh
  load_conf "$tmp/old.conf"
  [[ "$review_on_open" == off ]]
) || fail "a mergatron.conf without review_on_open doesn't mean off"

# The job that a PR starts: no secrets, no Claude, and the default branch's
# files, never the PR's.
t=github-template/workflows/mergatron.yml
job=$(awk '/^  on_open:/ { s = 1 } /^  triage:/ { s = 0 } s' "$t")
[[ -n "$job" ]] || fail "$t has no on_open job"
if grep -q 'secrets\.' <<<"$job"; then fail "the on_open job uses a secret"; fi
if grep -q 'claude-code-action' <<<"$job"; then fail "the on_open job runs Claude"; fi
grep -qF 'ref: ${{ github.event.repository.default_branch }}' <<<"$job" ||
  fail "the on_open job doesn't check out the default branch"
# The run it starts comes from github-actions[bot], which the action must accept.
grep -qF 'allowed_bots: "github-actions[bot],claude[bot]"' "$t" ||
  fail "$t doesn't let the on_open job's run through"

# Run the job's script with a gh that answers from STUB_PERM and STUB_OPEN,
# and records the review it starts.
awk '/^  on_open:/ { s = 1 } /^  triage:/ { s = 0 } s && /^        run: \|/ { r = 1; next } s && r' "$t" |
  sed 's/^          //' >"$tmp/on_open.sh"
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
# Usage: started <on|off> <permission> <open PRs>; true if a review started.
started() {
  printf 'mode = normal\nreview_on_open = %s\n' "$1" >"$tmp/repo/.github/mergatron.conf"
  : >"$tmp/log"
  (cd "$tmp/repo" && PATH="$tmp/bin:$PATH" STUB_PERM="$2" STUB_OPEN="$3" STUB_LOG="$tmp/log" \
    REPO="$repo" BRANCH=main PR_NUMBER=7 PR_AUTHOR=mallory bash -euo pipefail "$tmp/on_open.sh" >/dev/null) ||
    fail "the on_open script failed (review_on_open=$1, $2, $3 open PRs)"
  grep -qxF "workflow run mergatron.yml -R $repo --ref main -f pr=7" "$tmp/log"
}
started on read 1 || fail "a newcomer's first PR didn't start a review"
started on read 3 || fail "a newcomer's third open PR didn't start a review"
if started on read 4; then fail "a newcomer's fourth open PR started a review"; fi
started on write 9 || fail "a maintainer's PR didn't start a review"
if started off write 1; then fail "review_on_open = off still started a review"; fi

exit $failed
