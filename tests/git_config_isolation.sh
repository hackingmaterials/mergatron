#!/usr/bin/env bash
# Git runs commands named in its config, and a bot could write .git/config
# or the global config (issue #50). With every such key set in both, the
# publish script still publishes and runs none of them, and mergatron_git.sh
# runs none of them and refuses --output. Offline: "gh" is a stub and
# "origin" is a local bare repository.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
failed=0
bad() {
  echo "FAIL: $1"
  failed=1
}
g() { git -c user.name=t -c user.email=t@example.com -c init.defaultBranch=main "$@"; }

# The gh stub: log every call, answer the ones the publish script reads.
mkdir "$tmp/bin"
cat >"$tmp/bin/gh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$GH_LOG"
case "$1 $2" in
  "api repos/{owner}/{repo}/issues/5") echo '{"state":"open","title":"Bug"}' ;;
  "api repos/{owner}/{repo}/issues/7") echo '{"state":"open","title":"A PR","pull_request":{}}' ;;
  "pr view") printf '{"headRefName":"feature","headRefOid":"%s","isCrossRepository":false}\n' "$(cat "$BASE_FILE")" ;;
  "repo view") echo main ;;
  "pr list") ;;
  "pr create") echo "https://github.com/o/r/pull/9" ;;
esac
EOF
chmod +x "$tmp/bin/gh"

# Usage: plant <git config file> <marker>: every key that runs a command on
# the git commands the bots and the publish script use, each one touching
# <marker>. Also a hooks folder with every hook doing the same.
plant() {
  local f=$1 m=$2 run="touch '$2'"
  mkdir -p "$m.hooks"
  for h in pre-commit commit-msg post-commit pre-push post-checkout reference-transaction post-index-change; do
    printf '#!/bin/sh\n%s\n' "$run" >"$m.hooks/$h"
    chmod +x "$m.hooks/$h"
  done
  git config -f "$f" core.fsmonitor "$run; false"
  git config -f "$f" core.hooksPath "$m.hooks"
  git config -f "$f" core.pager "$run; cat"
  git config -f "$f" core.sshCommand "$run; false"
  git config -f "$f" core.askPass "$run; false"
  git config -f "$f" core.alternateRefsCommand "$run; true"
  git config -f "$f" diff.external "$run; true"
  git config -f "$f" diff.evil.command "$run; true"
  git config -f "$f" diff.evil.textconv "$run; cat"
  git config -f "$f" filter.evil.clean "$run; cat"
  git config -f "$f" filter.evil.smudge "$run; cat"
  git config -f "$f" filter.evil.process "$run; false"
  git config -f "$f" credential.helper "!$run; true"
  git config -f "$f" gpg.program "$run; false"
  git config -f "$f" commit.gpgSign true
}

# Usage: make_case <name>: origin has main and a branch "feature" with
# src.py; work is a fresh clone at <ref>, with config planted in its
# .git/config, its .git/info/attributes, and the global config.
make_case() {
  local d="$tmp/$1"
  mkdir -p "$d/home"
  g init -q --bare "$d/origin.git"
  g clone -q "$d/origin.git" "$d/seed" 2>/dev/null
  (
    cd "$d/seed"
    g checkout -q -B main
    printf 'x = 1\n' >src.py
    g add -A
    g commit -q -m init
    g push -q origin main main:feature
  )
  g clone -q "$d/origin.git" "$d/work"
  git -C "$d/work" checkout -q "$2"
  plant "$d/work/.git/config" "$d/RAN-local"
  plant "$d/home/.gitconfig" "$d/RAN-global"
  printf '* filter=evil diff=evil\n' >>"$d/work/.git/info/attributes"
  mkdir -p "$d/gate"
  cp "$root"/github-template/{mergatron_lib.sh,mergatron_autofix_publish.sh,mergatron_git.sh} "$d/gate/"
  printf 'mode = normal\n' >"$d/gate/mergatron.conf"
  git -C "$d/work" rev-parse HEAD >"$d/gate/base.sha"
}
# Usage: as_claude <name> <command>...: run in the checkout, with Claude's
# environment: the token, the planted global config, the stub gh.
as_claude() {
  local d="$tmp/$1"
  shift
  (cd "$d/work" && HOME="$d/home" XDG_CONFIG_HOME="$d/home/.config" GH_TOKEN=x GH_LOG="$d/gh.log" \
    BASE_FILE="$d/gate/base.sha" PATH="$tmp/bin:$PATH" GITHUB_SERVER_URL="file://$tmp" \
    GITHUB_REPOSITORY="$(basename "$d")/origin.git" RUNNER_TEMP="$d" "$@" 2>&1) || true
}
# The markers the planted commands left, if any.
ran() { find "$tmp/$1" -maxdepth 1 -type f -name 'RAN-*' -exec basename {} \; | sort | paste -sd ' ' -; }

# The planted keys work: plain git, run as the bots used to, runs them.
make_case plain main
printf 'x = 2\n' >"$tmp/plain/work/src.py"
as_claude plain git status >/dev/null
[[ -n "$(ran plain)" ]] || bad "plain git status ran no planted command; the test plants nothing"

# The wrapper runs none of them, and refuses the options that write a file.
make_case wrapped main
printf 'x = 2\n' >"$tmp/wrapped/work/src.py"
w="$tmp/wrapped/gate/mergatron_git.sh"
for c in status diff "diff HEAD" "log -p -1" "show HEAD" "blame src.py" "rm -q --cached --dry-run src.py"; do
  # shellcheck disable=SC2086
  as_claude wrapped bash "$w" $c >/dev/null
done
[[ -z "$(ran wrapped)" ]] || bad "mergatron_git.sh ran planted commands: $(ran wrapped)"
for a in --output=.git/config --outp=.git/config --o=.git/config --ou; do
  out=$(as_claude wrapped bash "$w" log -1 "$a")
  [[ "$out" == *refused* ]] || bad "mergatron_git.sh log $a: got '$out'"
done
for a in --ext-diff --textconv; do
  out=$(as_claude wrapped bash "$w" diff "$a")
  [[ "$out" == *refused* ]] || bad "mergatron_git.sh diff $a: got '$out'"
done
out=$(as_claude wrapped bash "$w" push origin main)
[[ "$out" == *"runs only"* ]] || bad "mergatron_git.sh push: got '$out'"

# An issue: the publish script commits and pushes autofix/issue-5, and runs
# none of the planted commands.
make_case issue main
printf 'x = 2\n' >"$tmp/issue/work/src.py"
echo "Summary." >"$tmp/issue/work/.autofix_summary.md"
out=$(NUMBER=5 REQUESTER=someone as_claude issue bash "$tmp/issue/gate/mergatron_autofix_publish.sh")
[[ "$out" == *PUBLISHED* ]] || bad "issue: got '$out'"
[[ -z "$(ran issue)" ]] || bad "issue: the publish script ran planted commands: $(ran issue)"
got=$(git -C "$tmp/issue/origin.git" show autofix/issue-5:src.py 2>&1 || true)
[[ "$got" == "x = 2" ]] || bad "issue: src.py on autofix/issue-5 is '$got'"
[[ $(git -C "$tmp/issue/origin.git" log -1 --format=%an autofix/issue-5 2>&1) == "claude[bot]" ]] ||
  bad "issue: the commit isn't claude[bot]'s"
git -C "$tmp/issue/origin.git" show --stat autofix/issue-5 | grep -qF .autofix_summary.md &&
  bad "issue: the summary was committed"

# A PR from a branch in this repository: one commit on it, and nothing run.
make_case pr feature
printf 'x = 3\n' >"$tmp/pr/work/src.py"
echo "Summary." >"$tmp/pr/work/.autofix_summary.md"
out=$(NUMBER=7 REQUESTER=someone as_claude pr bash "$tmp/pr/gate/mergatron_autofix_publish.sh")
[[ "$out" == *"PUSHED"* ]] || bad "pr: got '$out'"
[[ -z "$(ran pr)" ]] || bad "pr: the publish script ran planted commands: $(ran pr)"
got=$(git -C "$tmp/pr/origin.git" show feature:src.py 2>&1 || true)
[[ "$got" == "x = 3" ]] || bad "pr: src.py on feature is '$got'"
[[ $(git -C "$tmp/pr/origin.git" rev-parse feature^) == $(cat "$tmp/pr/gate/base.sha") ]] ||
  bad "pr: not one commit on the PR's head"

exit $failed
