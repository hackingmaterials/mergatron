#!/usr/bin/env bash
# Every schedule mergatron writes can be set in setup: the sweep (--cron),
# the scan (--scan-cron), and the pip-tools upgrade PR (--deps-cron), each
# as a preset, a cron expression, or never. The choices are saved.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
repo=mergatron-test/schedules-test
out=output/schedules-test
tmp=$(mktemp -d)
trap 'rm -rf "$out" "$out.previous" "$tmp"' EXIT
failed=0
fail() {
  echo "FAIL: $1"
  failed=1
}
setup() { bash setup.sh --repo "$repo" --mode mayhem --maintainer @a --pip-tools "$@" </dev/null >"$tmp/report" 2>&1 || fail "setup.sh $* failed"; }
# Usage: sched <workflow> <expected cron, or none>
sched() {
  local f="$out/.github/workflows/$1" got
  got=$(sed -n 's/^    - cron: *["'\'']\(.*\)["'\'']$/\1/p' "$f")
  if [[ "$2" == none ]]; then
    [[ -z "$got" ]] && ! grep -q '^  schedule:' "$f" || fail "$1 still has a schedule ($got)"
  else
    [[ "$got" == "$2" ]] || fail "$1's schedule is '$got', expected '$2'"
  fi
  python3 -c 'import sys, yaml; yaml.safe_load(open(sys.argv[1]))' "$f" 2>/dev/null || fail "$1 is not valid YAML"
}

setup
sched mergatron.yml "0 16 * * 1-5"
sched mergatron_scan.yml "0 16 * * 1"
sched upgrade-dependencies.yml "0 8 * * 1"

setup --cron daily --scan-cron 6h --deps-cron weekdays
sched mergatron.yml "0 16 * * *"
sched mergatron_scan.yml "0 */6 * * *"
sched upgrade-dependencies.yml "0 16 * * 1-5"

setup --cron "15 2 * * 3" --scan-cron "0 0 1 * *" --deps-cron "30 3 * * 2"
sched mergatron.yml "15 2 * * 3"
sched mergatron_scan.yml "0 0 1 * *"
sched upgrade-dependencies.yml "30 3 * * 2"
prefs="$out/.github/MY_PREFERENCES.md"
for line in "cron = 15 2 * * 3" "scan-cron = 0 0 1 * *" "deps-cron = 30 3 * * 2"; do
  grep -qxF "$line" "$prefs" || fail "MY_PREFERENCES.md doesn't save '$line'"
done
cp "$prefs" "$tmp/saved.md"
bash setup.sh --preferences "$tmp/saved.md" </dev/null >"$tmp/report" 2>&1 || fail "setup.sh --preferences failed"
sched upgrade-dependencies.yml "30 3 * * 2"

setup --cron never --scan-cron never --deps-cron never
sched mergatron.yml none
sched mergatron_scan.yml none
sched upgrade-dependencies.yml none

if bash setup.sh --repo "$repo" --deps-cron "every tuesday" </dev/null >/dev/null 2>&1; then
  fail "setup.sh took a --deps-cron that isn't a schedule"
fi
exit $failed
