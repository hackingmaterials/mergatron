#!/usr/bin/env bash
# The command job, the only place that reads a maintainer's "@claude"
# comment, acknowledges it with an 👀 reaction (issue #5), whatever the
# command.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
wf=github-template/workflows/mergatron.yml
job=$(awk '/^  command:/ { s = 1; next } /^  [a-z_]+:$/ { s = 0 } s' "$wf")
if ! grep -qF 'issues/comments/$COMMENT_ID/reactions' <<<"$job" || ! grep -qF 'content=eyes' <<<"$job"; then
  echo "$wf: the command job doesn't react 👀 to the comment"
  exit 1
fi
