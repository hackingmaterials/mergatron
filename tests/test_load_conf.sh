#!/usr/bin/env bash
# load_conf defaults for autofix_prs, autofix_issues, and merge_own_fixes.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
failed=0

# Usage: check "<conf lines>" "<expected autofix_prs autofix_issues merge_own_fixes>"
check() {
  printf '%b\n' "$1" >"$tmp/mergatron.conf"
  got=$(source "$root/github-template/mergatron_lib.sh"
    load_conf "$tmp/mergatron.conf"
    echo "$autofix_prs $autofix_issues $merge_own_fixes")
  if [[ "$got" != "$2" ]]; then
    echo "FAIL: conf '$1': got '$got', expected '$2'"
    failed=1
  fi
}

check "" "off off no"
check "mode = conservative" "off off no"
check "mode = normal" "on on no"
check "mode = mayhem" "on on yes"
check "mode = normal\nautofix = off" "off off no"
check "mode = normal\nautofix = off\nautofix_issues = on" "off on no"
check "mode = normal\nautofix_prs = off" "off on no"
check "mode = normal\nmerge_own_fixes = yes" "on on yes"
check "mode = mayhem\nmerge_own_fixes = no" "on on no"
# Conservative overrides the file.
check "mode = conservative\nautofix_prs = on\nautofix_issues = on\nmerge_own_fixes = yes" "off off no"

# (authored by claude, not human ardunn)
# autofix_retries: 3 unless set, and 0 whenever issue fixes are off.
check_retries() {
  printf '%b\n' "$1" >"$tmp/mergatron.conf"
  got=$(source "$root/github-template/mergatron_lib.sh"
    load_conf "$tmp/mergatron.conf"
    echo "$autofix_retries")
  if [[ "$got" != "$2" ]]; then
    echo "FAIL: conf '$1': autofix_retries '$got', expected '$2'"
    failed=1
  fi
}
check_retries "" 0
check_retries "mode = normal" 3
check_retries "mode = mayhem" 3
check_retries "mode = normal\nautofix_retries = 1" 1
check_retries "mode = normal\nautofix_retries = 0" 0
check_retries "mode = normal\nautofix_issues = off\nautofix_retries = 3" 0
check_retries "mode = normal\nautofix = off\nautofix_retries = 3" 0
check_retries "mode = conservative\nautofix_retries = 5" 0

exit $failed
