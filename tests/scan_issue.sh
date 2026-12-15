#!/usr/bin/env bash
# (authored by claude, not human ardunn)
# mergatron_issue.sh, the scan bot's only way to open issues: on only with
# scan = on, at most scan_max_issues per run, short titles, no repeated
# titles, and the comment word limit. "gh" is a stub that logs its calls.
# Also: setup.sh adds the scan files only with --scan on.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"; rm -rf "$root/output/scan-test"' EXIT
failed=0
bad() {
  echo "FAIL: $1"
  failed=1
}
cp "$root"/github-template/{mergatron_lib.sh,mergatron_issue.sh} "$tmp/"
mkdir "$tmp/bin" "$tmp/run"
cat >"$tmp/bin/gh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$GH_LOG"
case "$1 $2" in
  "issue list") printf '4\tParser drops the last site\n' ;;
  "issue create") echo "https://github.com/o/r/issues/12" ;;
esac
EOF
chmod +x "$tmp/bin/gh"

# Usage: open "<conf lines>" "<title>" "<body>": prints the script's output.
open() {
  printf '%b\n' "$1" >"$tmp/mergatron.conf"
  RUNNER_TEMP="$tmp/run" GH_LOG="$tmp/gh.log" PATH="$tmp/bin:$PATH" \
    bash "$tmp/mergatron_issue.sh" "$2" "$3" 2>&1 || true
}
on="scan = on\nscan_max_issues = 2\nmax_comment_words = 10"

[[ $(open "scan = off" "A bug" "Body.") == *"scan is off"* ]] || bad "opened with scan off"
[[ $(open "mode = mayhem" "A bug" "Body.") == *"scan is off"* ]] || bad "scan isn't off by default"
[[ $(open "$on" "$(printf 'x%.0s' {1..81})" "Body.") == *"limit 80"* ]] || bad "a long title passed"
[[ $(open "$on" $'Two\nlines' "Body.") == *"line break"* ]] || bad "a two-line title passed"
[[ $(open "$on" "A bug" "one two three four five six seven eight nine ten eleven") == *"limit 10"* ]] ||
  bad "a long body passed"
[[ $(open "$on" "PARSER drops the last site" "Body.") == *"#4 already has this title"* ]] || bad "a repeated title passed"
[[ ! -s "$tmp/run/mergatron_scan_count" ]] || bad "a refusal counted as an issue"

# Words inside a closed <details> section don't count; the issue gets the label.
long_details=$'Bottom line.\n\n<details><summary>Details</summary>\n\none two three four five six seven eight nine ten\n\n</details>'
[[ $(open "$on" "First bug" "$long_details") == *"OPENED https://github.com/o/r/issues/12"* ]] || bad "first issue not opened"
grep -qF -- '--label found by bot' "$tmp/gh.log" || bad "the issue wasn't labeled"
[[ $(open "$on" "Second bug" "Body.") == *OPENED* ]] || bad "second issue not opened"
[[ $(open "$on" "Third bug" "Body.") == *"already opened 2 issues"* ]] || bad "opened more than scan_max_issues"

# setup.sh: the scan files only with --scan on, and the schedule filled in.
cd "$root"
out=output/scan-test/.github
NO_COLOR=1 bash setup.sh --repo mergatron-test/scan-test --maintainer @someone --mode normal </dev/null >/dev/null 2>&1
[[ ! -e "$out/workflows/mergatron_scan.yml" ]] || bad "normal mode added the scan without --scan on"
grep -qx 'scan = off' "$out/mergatron.conf" || bad "normal mode didn't write scan = off"
NO_COLOR=1 bash setup.sh --repo mergatron-test/scan-test --maintainer @someone --mode conservative \
  --scan on --scan-cron daily --max-issues 5 </dev/null >/dev/null 2>&1
for f in mergatron_issue.sh mergatron_scan_rules.md workflows/mergatron_scan.yml; do
  [[ -e "$out/$f" ]] || bad "--scan on didn't add $f"
done
[[ -x "$out/mergatron_issue.sh" ]] || bad "mergatron_issue.sh isn't executable"
grep -qx 'scan = on' "$out/mergatron.conf" || bad "--scan on didn't write scan = on"
grep -qx 'scan_max_issues = 5' "$out/mergatron.conf" || bad "--max-issues 5 didn't write scan_max_issues"
grep -qxF '    - cron: "0 16 * * *"' "$out/workflows/mergatron_scan.yml" || bad "--scan-cron daily didn't set the schedule"
NO_COLOR=1 bash setup.sh --repo mergatron-test/scan-test --maintainer @someone --mode mayhem \
  --scan-cron never </dev/null >/dev/null 2>&1
grep -qx 'scan = on' "$out/mergatron.conf" || bad "mayhem didn't turn the scan on"
! grep -q 'schedule:' "$out/workflows/mergatron_scan.yml" || bad "--scan-cron never kept the schedule"

exit $failed
