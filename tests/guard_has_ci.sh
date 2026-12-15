#!/usr/bin/env bash
# The guard's has_ci ignores mergatron's own workflows, the scan included, so
# allow_no_ci works in a repo whose only workflows are mergatron's.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
eval "$(sed -n '/^has_ci() {/,/^}/p' "$root/github-template/mergatron_guard.sh")"
here="$tmp/.github"
mkdir -p "$here/workflows"
touch "$here"/workflows/{mergatron.yml,mergatron_autofix.yml,mergatron_scan.yml,upgrade-dependencies.yml}
if has_ci; then echo "FAIL: mergatron's own workflows count as CI"; exit 1; fi
touch "$here/workflows/tests.yml"
has_ci || { echo "FAIL: a repo workflow doesn't count as CI"; exit 1; }
