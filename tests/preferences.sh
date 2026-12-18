#!/usr/bin/env bash
# setup.sh saves its options in
# MY_PREFERENCES.md, and --preferences makes the same files from it again,
# as an update does. Also pins the guidance that tells agents to look for
# that file first, so it keeps matching what setup.sh writes.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
repo=mergatron-test/preferences-test
out=output/preferences-test
saved="$out/saved.md"
trap 'rm -rf "$out"' EXIT
failed=0
fail() {
  echo "FAIL: $1"
  failed=1
}

# Usage: setup <options...>; prints setup.sh's report to $out/report.
setup() {
  mkdir -p "$out"
  bash setup.sh "$@" </dev/null >"$out/report" 2>&1 || {
    fail "setup.sh $*: $(tail -1 "$out/report")"
    return 1
  }
}
prefs="$out/.github/MY_PREFERENCES.md"
has_line() { grep -qxF -- "$2" "$1" || fail "$1 lacks the line '$2'"; }

# A first run saves its options and its files.
setup --repo "$repo" --mode normal --maintainer @alice --maintainer bob --cron daily --max-prs 7 --pip-tools
for line in "repo = $repo" "mode = normal" "maintainer = @alice" "maintainer = @bob" "cron = daily" \
  "max-prs = 7" "mentions = on" "autofix = on" "pip-tools = yes" "allow-no-ci = no" \
  '- `workflows/mergatron_autofix.yml`' '- `MY_PREFERENCES.md`' "Nothing recorded yet."; do
  has_line "$prefs" "$line"
done
if grep -n '{{' "$prefs"; then fail "placeholders left in MY_PREFERENCES.md"; fi
cp "$prefs" "$saved"

# --preferences alone makes the same files again.
setup --preferences "$saved"
diff -r "$out/.github.previous" "$out/.github" >/dev/null || fail "--preferences didn't make the same files"
if grep -q 'delete what the last setup made' "$out/report"; then fail "same files, but asked to delete some"; fi

# So does the file inside the output folder, which setup.sh moves aside.
setup --preferences "$prefs"
diff -r "$out/.github.previous" "$out/.github" >/dev/null || fail "--preferences on the output's own file didn't work"

# Options given win; a --maintainer replaces the saved list.
setup --preferences "$saved" --mode conservative --maintainer @carol
has_line "$prefs" "mode = conservative"
has_line "$prefs" "maintainer = @carol"
has_line "$prefs" "cron = daily"
if grep -qx 'maintainer = @alice' "$prefs"; then fail "--maintainer added to the saved list instead of replacing it"; fi
# ...and the report says which old files to delete from the repo.
want="(cd path/to/preferences-test/.github && rm -f mergatron_guard.sh mergatron_autofix_rules.md mergatron_autofix_publish.sh workflows/mergatron_autofix.yml)"
grep -qF -- "$want" "$out/report" || fail "report doesn't say to delete the files conservative doesn't make"

# Customizations are carried over, and the agent is told to make them again.
awk '{ print } /^## Customizations/ { exit }' "$saved" >"$out/custom.md"
printf '\n- mergatron_rules.md, "Style for this repo": British spelling.\n' >>"$out/custom.md"
setup --preferences "$out/custom.md"
has_line "$prefs" '- mergatron_rules.md, "Style for this repo": British spelling.'
grep -q "update the mergatron files in .* from its MY_PREFERENCES.md" "$out/report" ||
  fail "report doesn't ask the agent to make the customizations again"
# A record that quotes the rules' own "None listed yet." on a line of its
# own still counts as a record.
awk '{ print } /^## Customizations/ { exit }' "$saved" >"$out/custom.md"
printf '\n- mergatron_rules.md, "Area owners": replaced\n\n```\nNone listed yet.\n```\n' >>"$out/custom.md"
setup --preferences "$out/custom.md"
grep -q "update the mergatron files in .* from its MY_PREFERENCES.md" "$out/report" ||
  fail "a record quoting \"None listed yet.\" was taken for no record"

# The options newer than the first
# MY_PREFERENCES.md are saved and reused too, and a --ci-workflow replaces
# the saved list.
setup --repo "$repo" --mode mayhem --maintainer @alice --ci-workflow "Run tests" --ci-workflow lint \
  --autofix-retries 2 --scan-cron daily --max-issues 2 --edit-github no
for line in "autofix-retries = 2" "ci-workflow = Run tests" "ci-workflow = lint" "scan-cron = daily" \
  "max-issues = 2" "edit-github = no"; do
  has_line "$prefs" "$line"
done
cp "$prefs" "$saved"
setup --preferences "$saved"
diff -r "$out/.github.previous" "$out/.github" >/dev/null || fail "--preferences didn't reuse the newer options"
setup --preferences "$saved" --ci-workflow ci
has_line "$prefs" "ci-workflow = ci"
if grep -qx 'ci-workflow = lint' "$prefs"; then fail "--ci-workflow added to the saved list instead of replacing it"; fi

# Bad files are refused.
printf '## Setup options\n```text\nrepo = %s\ncolour = blue\n```\n' "$repo" >"$out/bad.md"
if bash setup.sh --preferences "$out/bad.md" </dev/null >/dev/null 2>&1; then fail "unknown option accepted"; fi
printf '# no options\n' >"$out/bad.md"
if bash setup.sh --preferences "$out/bad.md" </dev/null >/dev/null 2>&1; then fail "file with no options block accepted"; fi

# The guidance: look for saved preferences before anything else, by the
# file name setup.sh writes, and never delete output/ to regenerate.
first=$(grep -m1 -n '^\*\*First' CUSTOMIZE.md || true)
[[ "$first" == *"saved preferences"* ]] || fail "CUSTOMIZE.md's first step isn't looking for saved preferences"
grep -qF 'contents/.github/MY_PREFERENCES.md' CUSTOMIZE.md || fail "CUSTOMIZE.md doesn't look for the repo's MY_PREFERENCES.md"
# In testing, an agent that saw a copy in output/ skipped the repo's, which
# may be newer. Keep the "always", whatever the line wrapping.
tr -s ' \n' ' ' <CUSTOMIZE.md | grep -qF "Always check the repo's own copy, even if \`output/\` has one" ||
  fail "CUSTOMIZE.md doesn't say to always check the repo's copy"
grep -q '^## Update from saved preferences' CUSTOMIZE.md || fail "CUSTOMIZE.md has no update section"
grep -q 'never delete `output/REPO/`' CUSTOMIZE.md || fail "CUSTOMIZE.md doesn't say to leave output/ to setup.sh"
grep -q 'update the mergatron files for' docs/setup.md || fail "docs/setup.md doesn't give the update prompt"
[[ -f github-template/MY_PREFERENCES.md ]] || fail "no github-template/MY_PREFERENCES.md"

# The guidance also has the agent ask
# about an earlier setup first, ask one question per message instead of
# handing over the question tables, and record answers word for word.
flat=$(tr -s ' \n' ' ' <CUSTOMIZE.md)
grep -qF "This is always your first question" <<<"$flat" ||
  fail "CUSTOMIZE.md doesn't make the earlier-setup question the first one"
grep -qF 'Do you have a `MY_PREFERENCES.md`, or other mergatron files for it' <<<"$flat" ||
  fail "CUSTOMIZE.md doesn't ask about an earlier setup when it finds none"
grep -q '^## Walk the person through it' CUSTOMIZE.md || fail "CUSTOMIZE.md has no walk-through section"
grep -qF "**One question per message.**" <<<"$flat" || fail "CUSTOMIZE.md doesn't say one question per message"
grep -qF "Never show the person the table of questions 0-7" <<<"$flat" ||
  fail "CUSTOMIZE.md doesn't keep the question tables from the person"
grep -qF "the person's answer in their exact words, in quotes" <<<"$flat" ||
  fail "CUSTOMIZE.md doesn't say to record answers word for word"
grep -qF "Record only what the person said." <<<"$flat" ||
  fail "CUSTOMIZE.md doesn't keep the agent's own text out of the answers"

# A preset mode asks only the quick questions; custom asks them all. Each
# default names the mode it comes from. The report ends by saying where the
# preferences are and that an agent can change them.
for want in "### The quick path: a preset mode" "### The full path: custom" \
  "five options" "(mayhem default: weekdays at 9am Pacific)" "never a bare \"default\"" \
  "Do you want to change any of them? (MODE default: no)" \
  "Any guidance for the scan?" "All your preferences are in \`.github/MY_PREFERENCES.md\`." \
  "ask your agent to customize the existing mergatron setup"; do
  sed 's/^ *> *//' CUSTOMIZE.md | tr -s ' \n' ' ' | grep -qF -- "$want" || fail "CUSTOMIZE.md doesn't have: $want"
done
if grep -qi "fine-tune" CUSTOMIZE.md; then fail "CUSTOMIZE.md still has the fine-tune question"; fi

# The scan guidance goes into the scan rules and is saved.
sg_repo=mergatron-test/scan-guidance-test
sg_out=output/scan-guidance-test
bash setup.sh --repo "$sg_repo" --mode mayhem --maintainer @a --scan-guidance "only report security problems" </dev/null >/dev/null 2>&1 ||
  fail "setup.sh --scan-guidance failed"
grep -qx "only report security problems" "$sg_out/.github/mergatron_scan_rules.md" ||
  fail "the scan guidance isn't in mergatron_scan_rules.md"
grep -qx "scan-guidance = only report security problems" "$sg_out/.github/MY_PREFERENCES.md" ||
  fail "MY_PREFERENCES.md doesn't save the scan guidance"
bash setup.sh --repo "$sg_repo" --mode mayhem --maintainer @a </dev/null >/dev/null 2>&1
grep -qx "None given." "$sg_out/.github/mergatron_scan_rules.md" || fail "no scan guidance doesn't say 'None given.'"
rm -rf "$sg_out" "$sg_out.previous"

exit $failed
