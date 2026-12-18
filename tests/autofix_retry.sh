#!/usr/bin/env bash
# The retry loop's parts, offline: ci_state and marker_value in
# mergatron_lib.sh, replaying the bot's earlier attempt (replay_attempt),
# and how mergatron_autofix_publish.sh publishes or hands off a PR. "gh" is
# a stub that logs its calls; "origin" is a local bare repository.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
failed=0
bad() {
  echo "FAIL: $1"
  failed=1
}
# shellcheck disable=SC1091
source "$root/github-template/mergatron_lib.sh"

# ci_state: pending until every check is done, then failed or passed.
check_state() {
  local got
  got=$(ci_state <<<"{\"statusCheckRollup\":[$1]}")
  [[ "$got" == "$2" ]] || bad "ci_state [$1]: got $got, expected $2"
}
ok='{"status":"COMPLETED","conclusion":"SUCCESS"}'
red='{"status":"COMPLETED","conclusion":"FAILURE"}'
running='{"status":"IN_PROGRESS","conclusion":""}'
check_state "" none
check_state "$ok,{\"state\":\"SUCCESS\"}" passed
check_state "$ok,{\"status\":\"COMPLETED\",\"conclusion\":\"SKIPPED\"}" passed
check_state "$red,$running" pending
check_state "$red,{\"state\":\"PENDING\"}" pending
check_state "$red,$ok" failed
check_state '{"state":"ERROR"}' failed
check_state '{"status":"COMPLETED","conclusion":"CANCELLED"}' other
check_state '{"status":"COMPLETED","conclusion":"SKIPPED"},{"status":"COMPLETED","conclusion":"NEUTRAL"}' other

# marker_value: the last hidden mergatron line wins.
body=$'Fix.\n\nFixes #5\n\n<!-- mergatron: requester=old retries=1 -->\n<!-- mergatron: requester=some-one retries=2 -->'
[[ $(marker_value retries <<<"$body") == 2 ]] || bad "marker_value retries"
[[ $(marker_value requester <<<"$body") == some-one ]] || bad "marker_value requester"
[[ -z $(marker_value retries <<<"no marker here") ]] || bad "marker_value without a marker"

# The gh stub: log every call, answer the ones the publish script reads.
mkdir "$tmp/bin"
cat >"$tmp/bin/gh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$GH_LOG"
case "$1 $2" in
  "api repos/{owner}/{repo}/issues/5") echo '{"state":"open","title":"Bug"}' ;;
  "repo view") echo main ;;
  "pr list" | "pr create") echo "https://github.com/o/r/pull/9" ;;
esac
EOF
chmod +x "$tmp/bin/gh"

bot_email="209825114+claude[bot]@users.noreply.github.com"
g() { git -c user.name=t -c user.email=t@example.com -c init.defaultBranch=main "$@"; }

# Usage: make_case <name> none|docs|conflict
# origin has main and the bot's autofix/issue-5 PR branch (x = 1 -> 2, with
# a test). Then main gets nothing new, a new docs file, or a change that
# conflicts with the bot's. work is a fresh clone, on main.
make_case() {
  local d="$tmp/$1"
  mkdir -p "$d"
  g init -q --bare "$d/origin.git"
  g clone -q "$d/origin.git" "$d/seed" 2>/dev/null
  (
    cd "$d/seed"
    g checkout -q -B main
    mkdir tests
    printf 'x = 1\n' >src.py
    printf 'def test_x():\n    assert 1\n' >tests/test_src.py
    g add -A
    g commit -q -m init
    g push -q origin main
    g checkout -q -b autofix/issue-5
    printf 'x = 2\n' >src.py
    printf 'def test_x():\n    assert 2\n' >tests/test_src.py
    g add -A
    git -c user.name='claude[bot]' -c user.email="$bot_email" commit -q -m "Fix #5: Bug"
    g push -q origin autofix/issue-5
    g checkout -q main
    case "$2" in
      docs) printf 'notes\n' >notes.md ;;
      conflict) printf 'x = 10\n' >src.py ;;
    esac
    if [[ "$2" != none ]]; then
      g add -A
      g commit -q -m "main moves on"
      g push -q origin main
    fi
  )
  g clone -q "$d/origin.git" "$d/work"
}

# Usage: setup_gate <name> [retry]
# What the workflow's "Set up the gate" step does for the bot's PR for
# issue 5. Prints the files with conflicts.
setup_gate() {
  local d="$tmp/$1"
  mkdir -p "$d/gate"
  cp "$root"/github-template/{mergatron_lib.sh,mergatron_autofix_publish.sh} "$d/gate/"
  printf 'mode = normal\ntest_paths = tests/*\ndocs_paths = *.md\n' >"$d/gate/mergatron.conf"
  echo 5 >"$d/gate/issue"
  if [[ -n "${2:-}" ]]; then echo "$2" >"$d/gate/retry"; fi
  cd "$d/work"
  git rev-parse HEAD >"$d/gate/base.sha"
  if replay_attempt origin/autofix/issue-5; then git rev-parse HEAD >"$d/gate/replay.sha"; fi
  cd - >/dev/null
}

# Usage: publish <name>: run the publish script as Claude would, for a
# request on the bot's PR, #9. It pushes to the repository the workflow
# names, here <name>/origin.git.
publish() {
  local d="$tmp/$1"
  echo "Summary." >"$d/work/.autofix_summary.md"
  (cd "$d/work" && NUMBER=9 REQUESTER=someone GH_TOKEN=x GH_LOG="$d/gh.log" PATH="$tmp/bin:$PATH" \
    GITHUB_SERVER_URL="file://$tmp" GITHUB_REPOSITORY="$1/origin.git" RUNNER_TEMP="$d" \
    bash "$d/gate/mergatron_autofix_publish.sh" 2>&1) || true
}
branch_sha() { git -C "$tmp/$1/origin.git" rev-parse autofix/issue-5; }
main_sha() { git -C "$tmp/$1/origin.git" rev-parse main; }
on_branch() { git -C "$tmp/$1/origin.git" show "autofix/issue-5:$2"; }

# A retry where Claude changes nothing: hand the PR to a person, push nothing.
make_case handoff none
setup_gate handoff 1 >/dev/null
before=$(branch_sha handoff)
out=$(publish handoff)
[[ "$out" == *"HANDED OFF #9"* ]] || bad "retry without a change: got '$out'"
grep -qF 'issues/9/labels -f labels[]=review requested' "$tmp/handoff/gh.log" || bad "retry without a change: no label"
[[ $(branch_sha handoff) == "$before" ]] || bad "retry without a change: pushed anyway"

# A retry with a fix: one commit on main, the count in the PR body.
make_case retry none
setup_gate retry 1 >/dev/null
printf 'x = 3\n' >"$tmp/retry/work/src.py"
out=$(publish retry)
[[ "$out" == *PUBLISHED* ]] || bad "retry with a fix: got '$out'"
[[ $(on_branch retry src.py) == "x = 3" ]] || bad "retry with a fix: src.py is '$(on_branch retry src.py)'"
[[ $(on_branch retry tests/test_src.py) == *"assert 2"* ]] || bad "retry with a fix: lost the earlier test"
[[ $(git -C "$tmp/retry/origin.git" rev-parse 'autofix/issue-5^') == $(main_sha retry) ]] ||
  bad "retry with a fix: not one commit on main"
grep -qF -- '<!-- mergatron: requester=someone retries=1 -->' "$tmp/retry/gh.log" || bad "retry with a fix: no count in the body"
grep -qF 'automatic retry 1 of 3' "$tmp/retry/gh.log" || bad "retry with a fix: no retry note"

# Main changed the same line: the replay leaves conflict markers, and the
# publish script refuses them.
make_case conflict conflict
conflicts=$(setup_gate conflict)
[[ "$conflicts" == src.py ]] || bad "conflict: replay listed '$conflicts', expected src.py"
before=$(branch_sha conflict)
out=$(publish conflict)
[[ "$out" == *"conflict markers left in"* ]] || bad "conflict: got '$out'"
[[ $(branch_sha conflict) == "$before" ]] || bad "conflict: pushed anyway"

# A person asks after main moved on: with no new edit, the result is the
# earlier attempt rebased onto main.
make_case rebase docs
setup_gate rebase >/dev/null
out=$(publish rebase)
[[ "$out" == *PUBLISHED* ]] || bad "rebase: got '$out'"
[[ $(git -C "$tmp/rebase/origin.git" rev-parse 'autofix/issue-5^') == $(main_sha rebase) ]] || bad "rebase: not on main"
[[ $(on_branch rebase src.py) == "x = 2" ]] || bad "rebase: lost the earlier fix"
grep -qF -- 'retries=0' "$tmp/rebase/gh.log" || bad "rebase: a person's request didn't reset the count"

# A person asks, nothing moved, and Claude changes nothing: no push.
make_case same none
setup_gate same >/dev/null
before=$(branch_sha same)
out=$(publish same)
[[ "$out" == *"NO CHANGE"* ]] || bad "no change: got '$out'"
[[ $(branch_sha same) == "$before" ]] || bad "no change: pushed anyway"

exit $failed
