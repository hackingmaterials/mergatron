#!/usr/bin/env bash
# The guard refuses a PR whose checks were all skipped or neutral: no test
# ran, so CI is not green. One passing check among skipped ones is fine.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/.github" "$tmp/bin"
cp "$root"/github-template/{mergatron_guard.sh,mergatron_lib.sh} "$tmp/.github/"
sed 's/^mode = .*/mode = normal/' "$root/github-template/mergatron.conf" >"$tmp/.github/mergatron.conf"

# A stand-in gh: "pr view" prints $PR_JSON, "pr merge" records the merge.
cat >"$tmp/bin/gh" <<'EOF'
#!/usr/bin/env bash
case "$1 $2" in
  "pr view") echo "$PR_JSON" ;;
  "repo view") echo main ;;
  "pr merge") echo merged >"$MERGED" ;;
esac
EOF
chmod +x "$tmp/bin/gh"
export PATH="$tmp/bin:$PATH" MERGED="$tmp/merged"
failed=0

# Usage: check '<statusCheckRollup entries>' merged|refused
check() {
  rm -f "$MERGED"
  PR_JSON='{"state":"OPEN","isDraft":false,"mergeable":"MERGEABLE","baseRefName":"main",
    "headRefName":"feature","headRefOid":"abc123","isCrossRepository":true,
    "files":[{"path":"src/a.py"},{"path":"tests/test_a.py"}],"changedFiles":2,
    "additions":10,"deletions":2,"labels":[],"reviewDecision":"",
    "statusCheckRollup":['"$1"']}'
  export PR_JSON
  (cd "$tmp" && bash .github/mergatron_guard.sh 7 >/dev/null 2>&1) || true
  local got=refused
  [[ ! -f "$MERGED" ]] || got=merged
  if [[ "$got" != "$2" ]]; then
    echo "FAIL: checks [$1]: $got, expected $2"
    failed=1
  fi
}

skipped='{"name":"tests","status":"COMPLETED","conclusion":"SKIPPED"}'
neutral='{"name":"lint","status":"COMPLETED","conclusion":"NEUTRAL"}'
passed='{"name":"tests","status":"COMPLETED","conclusion":"SUCCESS"}'
check "$skipped" refused
check "$skipped,$neutral" refused
check "$passed,$skipped" merged

exit $failed
