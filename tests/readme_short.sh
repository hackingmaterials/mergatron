#!/usr/bin/env bash
# README.md stays short, at most 100 words, and links to the docs website,
# which holds everything else (docs/, built by .github/workflows/docs.yml).
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
status=0
# Words, counting each $...$ math span as one and leaving out the image.
words=$(sed -e 's/[$][^$]*[$]/X/g' README.md | grep -v '^!\[' | wc -w | tr -d ' ')
[[ "$words" -le 100 ]] || { echo "README.md has $words words (limit 100)"; status=1; }
grep -qF 'https://hackingmaterials.github.io/mergatron/' README.md || { echo "README.md doesn't link to the docs"; status=1; }
pages=$(find docs -name '*.md' | wc -l | tr -d ' ')
[[ "$pages" -le 3 ]] || { echo "docs/ has $pages pages (limit 3)"; status=1; }
exit $status
