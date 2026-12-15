#!/usr/bin/env bash
# (authored by claude, not human ardunn)
# setup.sh lists the CI workflows, quoted, in the workflow_run trigger of
# both mergatron workflows, and writes autofix_retries. With retries off
# (0, no autofix, or conservative), the trigger is gone.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
repo=mergatron-test/retry-setup-test
out=output/retry-setup-test/.github
trap 'rm -rf output/retry-setup-test' EXIT
failed=0
bad() {
  echo "FAIL: $1"
  failed=1
}
run() {
  bash setup.sh --repo "$repo" --maintainer @someone "$@" </dev/null >/dev/null 2>&1 ||
    bad "setup.sh $* exited with an error"
}
# Usage: expect "<setup.sh options>" <retries> <workflows line, or "none">
expect() {
  local opts=$1 want_retries=$2 want_line=$3 f got
  # shellcheck disable=SC2086
  run $opts
  got=$(sed -n 's/^autofix_retries = //p' "$out/mergatron.conf")
  [[ "$got" == "$want_retries" ]] || bad "setup.sh $opts: autofix_retries '$got', expected '$want_retries'"
  for f in "$out"/workflows/mergatron.yml "$out"/workflows/mergatron_autofix.yml; do
    [[ -f "$f" ]] || continue
    if [[ "$want_line" == none ]]; then
      ! grep -q '^  workflow_run:' "$f" || bad "setup.sh $opts: ${f##*/} still has workflow_run"
    else
      grep -qxF "    workflows: $want_line" "$f" || bad "setup.sh $opts: ${f##*/} lacks '$want_line'"
    fi
  done
}

expect "--mode normal --ci-workflow ci" 3 '["ci"]'
expect "--mode mayhem --ci-workflow ci --autofix-retries 5" 5 '["ci"]'
expect "--mode mayhem --ci-workflow ci --autofix-retries 0" 0 none
expect "--mode normal --no-autofix --ci-workflow ci" 0 none
expect "--mode conservative --ci-workflow ci" 0 none

# A name with a quote and a colon stays one YAML string.
run --mode normal --ci-workflow ci --ci-workflow 'Te"st: x'
grep -qxF '    workflows: ["ci", "Te\"st: x"]' "$out/workflows/mergatron_autofix.yml" ||
  bad "a quoted workflow name wasn't escaped"
if python3 -c 'import yaml' 2>/dev/null; then
  python3 - "$out"/workflows/mergatron.yml "$out"/workflows/mergatron_autofix.yml <<'EOF' || bad "workflows don't parse, or the trigger is wrong"
import sys, yaml
for path in sys.argv[1:]:
    on = yaml.safe_load(open(path))[True]
    assert on["workflow_run"] == {
        "workflows": ["ci", 'Te"st: x'],
        "types": ["completed"],
        "branches": ["autofix/issue-*"],
    }, (path, on["workflow_run"])
EOF
fi

if bash setup.sh --repo "$repo" --maintainer @someone --autofix-retries x </dev/null >/dev/null 2>&1; then
  bad "setup.sh accepted --autofix-retries x"
fi

exit $failed
