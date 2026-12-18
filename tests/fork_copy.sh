#!/usr/bin/env bash
# "@claude fix" on a PR from a fork: the bot can't push to the fork, so
# mergatron_autofix_publish.sh commits to a copy of the PR, autofix/pr-<n>,
# opens that as a PR that links back, and comments on the original. It
# continues the copy on a later request, and never copies a fork's changes
# to protected files. Only with fork_copy on: on by default in
# ultra-mayhem, off elsewhere (load_conf). "gh" is a stub that logs its calls; "origin" is a
# local bare repository whose refs/pull/7/head is the fork's commit.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
failed=0
bad() {
  echo "FAIL: $1"
  failed=1
}

mkdir "$tmp/bin"
cat >"$tmp/bin/gh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$GH_LOG"
case "$1 $2" in
  "api repos/{owner}/{repo}/issues/7") echo '{"state":"open","title":"Add y","pull_request":{}}' ;;
  "repo view") echo main ;;
  "pr view") printf '{"headRefName":"add-y","headRefOid":"%s","isCrossRepository":true,"author":{"login":"contrib"}}\n' "$STUB_HEAD" ;;
  "pr list") echo "${STUB_LIST:-}" ;;
  "pr create") echo "https://github.com/o/r/pull/20" ;;
esac
EOF
chmod +x "$tmp/bin/gh"

g() { git -c user.name=t -c user.email=t@example.com -c init.defaultBranch=main "$@"; }

# Usage: make_case <name> plain|protected|copied
# origin has main, and the fork's commit at refs/pull/7/head (adds y.py, or
# also edits a workflow). With "copied", origin also has the bot's copy,
# autofix/pr-7, one bot commit on top. work is a clone at what the bot
# starts from: the copy if there is one, else the PR's head.
make_case() {
  local d="$tmp/$1"
  mkdir -p "$d"
  g init -q --bare "$d/origin.git"
  g clone -q "$d/origin.git" "$d/seed" 2>/dev/null
  (
    cd "$d/seed"
    g checkout -q -B main
    mkdir -p .github/workflows
    printf 'x = 1\n' >x.py
    printf 'on: push\n' >.github/workflows/ci.yml
    g add -A
    g commit -q -m init
    g push -q origin main
    g checkout -q -b add-y
    printf 'y = 1\n' >y.py
    if [[ "$2" == protected ]]; then printf 'on: [push, pull_request]\n' >.github/workflows/ci.yml; fi
    g add -A
    git -c user.name=contrib -c user.email=contrib@example.com commit -q -m "Add y"
    g push -q origin "HEAD:refs/pull/7/head"
    if [[ "$2" == copied ]]; then
      printf 'y = 2\n' >y.py
      g add -A
      g commit -q -m "Apply changes requested by @someone to #7"
      g push -q origin "HEAD:refs/heads/autofix/pr-7"
    fi
  )
  g clone -q "$d/origin.git" "$d/work" 2>/dev/null
  git -C "$d/work" fetch -q origin "refs/pull/7/head"
  if [[ "$2" == copied ]]; then
    git -C "$d/work" checkout -q origin/autofix/pr-7
  else
    git -C "$d/work" checkout -q FETCH_HEAD
  fi
  mkdir -p "$d/gate"
  cp "$root"/github-template/{mergatron_lib.sh,mergatron_autofix_publish.sh} "$d/gate/"
  printf 'mode = normal\nfork_copy = on\nprotected = .github/*\n' >"$d/gate/mergatron.conf"
  git -C "$d/work" rev-parse HEAD >"$d/gate/base.sha"
}
head_of() { git -C "$tmp/$1/origin.git" rev-parse refs/pull/7/head; }
# Usage: publish <name> [PR head the API reports] [open copy PR URL]
publish() {
  local d="$tmp/$1"
  echo "Summary." >"$d/work/.autofix_summary.md"
  (cd "$d/work" && NUMBER=7 REQUESTER=someone GH_TOKEN=x GH_LOG="$d/gh.log" STUB_HEAD="${2:-$(head_of "$1")}" \
    STUB_LIST="${3:-}" PATH="$tmp/bin:$PATH" GITHUB_SERVER_URL="file://$tmp" GITHUB_REPOSITORY="$1/origin.git" \
    RUNNER_TEMP="$d" bash "$d/gate/mergatron_autofix_publish.sh" 2>&1) || true
}
copy() { git -C "$tmp/$1/origin.git" "${@:2}"; }

# First request: the copy starts from the fork's commit, gets one bot
# commit, and is opened as a draft PR that links back.
make_case first plain
printf 'y = 3\n' >"$tmp/first/work/y.py"
out=$(publish first)
[[ "$out" == *"PUSHED"*"autofix/pr-7"* ]] || bad "first request: got '$out'"
[[ $(copy first show autofix/pr-7:y.py) == "y = 3" ]] || bad "first request: the copy doesn't have the change"
[[ $(copy first rev-parse 'autofix/pr-7^') == $(head_of first) ]] || bad "first request: not one commit on the fork's"
[[ $(copy first log -1 --format=%an 'autofix/pr-7^') == contrib ]] || bad "first request: lost the contributor's commit"
grep -q -- '^pr create --draft --base main --head autofix/pr-7' "$tmp/first/gh.log" || bad "first request: no draft PR from the copy"
grep -qF 'Builds on #7 by @contrib' "$tmp/first/gh.log" || bad "first request: the copy's PR doesn't link back"
grep -qF 'https://github.com/o/r/pull/20' "$tmp/first/gh.log" || bad "first request: no comment linking the copy"
if grep -q '^pr comment 20\|push.*add-y' "$tmp/first/gh.log"; then bad "first request: touched the fork's branch"; fi

# A later request continues the copy and updates its PR.
make_case again copied
before=$(copy again rev-parse autofix/pr-7)
printf 'y = 4\n' >"$tmp/again/work/y.py"
out=$(publish again "" "https://github.com/o/r/pull/20")
[[ "$out" == *PUSHED* ]] || bad "later request: got '$out'"
[[ $(copy again rev-parse 'autofix/pr-7^') == "$before" ]] || bad "later request: didn't build on the copy"
grep -q '^pr edit https://github.com/o/r/pull/20' "$tmp/again/gh.log" || bad "later request: didn't update the copy's PR"
if grep -q '^pr create' "$tmp/again/gh.log"; then bad "later request: opened a second PR"; fi

# The fork changes a protected file: nothing is copied.
make_case protected protected
printf 'y = 3\n' >"$tmp/protected/work/y.py"
out=$(publish protected)
[[ "$out" == *"changes protected file .github/workflows/ci.yml"* ]] || bad "protected: got '$out'"
if copy protected rev-parse -q --verify autofix/pr-7 >/dev/null; then bad "protected: pushed a copy anyway"; fi

# The PR moved on while the bot worked: nothing is copied.
make_case moved plain
printf 'y = 3\n' >"$tmp/moved/work/y.py"
out=$(publish moved 0000000000000000000000000000000000000000)
[[ "$out" == *"changed while the bot worked"* ]] || bad "moved: got '$out'"
if copy moved rev-parse -q --verify autofix/pr-7 >/dev/null; then bad "moved: pushed a copy anyway"; fi

# fork_copy off: nothing is copied.
make_case off plain
sed -i.bak 's/^fork_copy = on$/fork_copy = off/' "$tmp/off/gate/mergatron.conf"
printf 'y = 3\n' >"$tmp/off/work/y.py"
out=$(publish off)
[[ "$out" == *"fork_copy is off"* ]] || bad "fork_copy off: got '$out'"
if copy off rev-parse -q --verify autofix/pr-7 >/dev/null; then bad "fork_copy off: pushed a copy anyway"; fi

# load_conf: on by default in ultra-mayhem only; can be set in other modes.
conf_says() {
  (
    source "$root/github-template/mergatron_lib.sh"
    printf '%b\n' "$1" >"$tmp/c.conf"
    load_conf "$tmp/c.conf"
    echo "$fork_copy"
  )
}
[[ $(conf_says 'mode = ultra-mayhem') == on ]] || bad "fork_copy not on by default in ultra-mayhem"
[[ $(conf_says 'mode = mayhem') == off ]] || bad "fork_copy on by default in mayhem"
[[ $(conf_says 'mode = normal\nfork_copy = on') == on ]] || bad "fork_copy = on ignored in normal"

# The workflow replies "can't" and stops when fork_copy is off.
grep -qF '[[ "$ACTION" == claude_fix_pr_fork && "$fork_copy" != on ]]' "$root/github-template/workflows/mergatron_autofix.yml" ||
  bad "the workflow doesn't check fork_copy"

exit $failed
