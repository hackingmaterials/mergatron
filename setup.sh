#!/usr/bin/env bash
# Make mergatron files for a repository. Run it here, in mergatron;
# it writes output/REPO/.github/, which you then copy into the repository:
#
#   ./setup.sh --repo OWNER/REPO --mode normal --maintainer @someone
#   cp -R output/REPO/.github/. path/to/REPO/.github/
#
# It saves the options in MY_PREFERENCES.md, with the other files. After
# mergatron changes, make new files with the same options:
#
#   ./setup.sh --preferences path/to/REPO/.github/MY_PREFERENCES.md
#
# A rerun moves the last run's output/REPO/.github/ to .github.previous/.
#
# Required:
#   --repo OWNER/REPO       the repository to make files for, as in its URL,
#                           e.g. hackingmaterials/matminer
#
# Options (defaults in brackets):
#   --preferences FILE      start from the options saved in a
#                           MY_PREFERENCES.md; options given here win
#   --mode MODE             conservative, normal, mayhem, or ultra-mayhem
#                           [conservative]
#   --maintainer @HANDLE    who the bot escalates to; repeat to list other
#                           maintainers [you, from gh]
#   --cron WHEN             how often the bot sweeps open PRs: weekdays,
#                           daily, weekly, 6h, never, or a cron expression
#                           in UTC [weekdays, 9am Pacific]
#   --max-prs N             PRs each sweep may act on [5]
#   --mentions on|off       maintainers can tag "@claude" on issues and PRs [on]
#   --revisit on|off        a sweep also goes back to PRs where the bot was
#                           the last to comment [on in ultra-mayhem, else
#                           off]
#   --review-on-open on|off review each PR when it opens or leaves draft [on
#                           in ultra-mayhem, else off]
#   --review-on-push on|off review a PR again on each push to it [on in
#                           ultra-mayhem, else off]
#                           On a public repository, GitHub blocks the trigger
#                           these two need until an Actions policy allows it.
#   --scheduled-fix on|off  ultra-mayhem only: fix one issue the scan opened
#                           or a maintainer labelled "bot fix" per run,
#                           unasked [on in ultra-mayhem]
#   --fix-cron WHEN         when the scheduled fix runs, as --cron [weekdays]
#   --fork-copy on|off      "@claude fix" on a fork's PR works on a copy in
#                           this repository, whose CI runs the fork's code
#                           with its secrets [on in ultra-mayhem]
#   --no-autofix            no "@claude fix" in normal or a mayhem mode
#   --autofix-retries N     when CI fails on the bot's own issue-fix PR, fix
#                           it again up to N times, then hand it to a person;
#                           0 = never [3]
#   --ci-workflow NAME      a CI workflow whose failures the bot retries, by
#                           its name: line; repeat for each [every workflow
#                           in the repo besides mergatron's, found with gh]
#   --scan on|off           the scan bot reads the repo on a schedule and
#                           opens issues for real problems it finds [on in
#                           mayhem and ultra-mayhem, else off]
#   --scan-cron WHEN        how often it scans, as --cron [weekly]
#   --max-issues N          issues each scan may open [3]
#   --scan-guidance TEXT    the maintainers' guidance for the scan, e.g.
#                           "only report security problems" [none]
#   --edit-github yes|no    the bots may merge and commit changes to .github/,
#                           except workflows and their own files [yes in
#                           mayhem and ultra-mayhem, else no]
#   --pip-tools             add the weekly pip-tools dependency upgrade workflow
#   --deps-cron WHEN        how often it opens the upgrade PR, as --cron
#                           [Mondays at 8:00 UTC]
#   --allow-no-ci           let the bot merge on its own review if the repo
#                           has no CI at all (ignored once it has any CI)
#
# Modes:
#   conservative  Code review only: comments, labels, escalations.
#   normal        Also merges easy PRs (docs, dependency upgrades, small
#                 changes with tests); "@claude fix" opens draft PRs for
#                 issues, and retries them until CI passes, or commits to
#                 PRs. Never merges its own work.
#   mayhem        Also merges anything that passes CI and its review, its
#                 own fixes included, and scans the repo for issues.
#   ultra-mayhem  Everything it safely can: mayhem, plus reviews on PR open
#                 and push, revisits, merges of packaging, build, and
#                 license files, and fixes that add dependencies. For
#                 private repositories only.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
src="$here/github-template"

die() {
  echo "setup.sh: $1" >&2
  exit 1
}
usage() {
  sed -n '2,/^set -euo pipefail/p' "$0" | sed -e '$d' -e 's/^# \{0,1\}//'
  exit 0
}
need() { [[ $# -ge 2 ]] || die "$1 needs a value"; }

# Read a MY_PREFERENCES.md: the
# "option = value" lines in the block under "## Setup options", where an
# unknown option is an error. Also keep its "## Files" list and its
# "## Customizations" section, for the new MY_PREFERENCES.md.
read_prefs() {
  local file="$1" block line key value
  [[ -f "$file" ]] || die "no preferences file '$file'"
  block=$(awk '/^## Setup options/ { s = 1; next }
    s == 1 && /^```/ { s = 2; next }
    s == 2 && /^```/ { exit }
    s == 2' "$file")
  [[ -n "$block" ]] || die "$file has no options block under '## Setup options'"
  while IFS= read -r line; do
    if [[ "$line" =~ ^[[:space:]]*(#.*)?$ ]]; then continue; fi
    [[ "$line" == *=* ]] || die "$file: '$line' is not 'option = value'"
    key="${line%%=*}"
    key="${key//[[:space:]]/}"
    value="${line#*=}"
    value="${value#"${value%%[![:space:]]*}"}"
    value="${value%"${value##*[![:space:]]}"}"
    case "$key" in
      repo) repo="$value" ;;
      mode) mode="$value" ;;
      maintainer) maintainers+=("$value") ;;
      cron) cron="$value" ;;
      max-prs) max_prs="$value" ;;
      mentions) mentions="$value" ;;
      revisit) revisit="$value" ;;
      review-on-open) review_on_open="$value" ;;
      review-on-push) review_on_push="$value" ;;
      scheduled-fix) scheduled_fix="$value" ;;
      fork-copy) fork_copy="$value" ;;
      fix-cron) fix_cron="$value" ;;
      autofix)
        [[ "$value" =~ ^(on|off)$ ]] || die "$file: autofix must be on or off"
        autofix="$value" ;;
      pip-tools)
        [[ "$value" =~ ^(yes|no)$ ]] || die "$file: pip-tools must be yes or no"
        pip_tools=false
        [[ "$value" == no ]] || pip_tools=true ;;
      allow-no-ci)
        [[ "$value" =~ ^(yes|no)$ ]] || die "$file: allow-no-ci must be yes or no"
        allow_no_ci="$value" ;;
      autofix-retries) retries="$value" ;;
      ci-workflow) ci_workflows+=("$value") ;;
      scan) scan="$value" ;;
      scan-cron) scan_cron="$value" ;;
      deps-cron) deps_cron="$value" ;;
      max-issues) max_issues="$value" ;;
      scan-guidance) scan_guidance="$value" ;;
      edit-github) edit_github="$value" ;;
      *) die "unknown option '$key' in $file" ;;
    esac
  done <<<"$block"
  prefs_files=$(awk '/^## Files/ { s = 1; next } s && /^## / { exit }
    s && /^- `/ { sub(/^- `/, ""); sub(/`.*$/, ""); print }' "$file")
  prefs_custom=$(awk '/^## Customizations/ { s = 1 } s' "$file")
}

# Replace the one line of file $1 that starts with $2 by $3, which may span
# lines. Values pass through the environment, so nothing needs escaping.
set_line() {
  local n
  n=$(PREFIX="$2" awk 'index($0, ENVIRON["PREFIX"]) == 1 { n++ } END { print n + 0 }' "$1")
  [[ "$n" -eq 1 ]] || die "expected one line starting with '$2' in $1, found $n"
  PREFIX="$2" NEW="$3" awk 'index($0, ENVIRON["PREFIX"]) == 1 { print ENVIRON["NEW"]; next } { print }' "$1" >"$1.tmp"
  mv "$1.tmp" "$1"
}

# Delete the one line of file $1 that starts with $2.
drop_line() {
  set_line "$1" "$2" "@@drop@@"
  awk '$0 != "@@drop@@"' "$1" >"$1.tmp"
  mv "$1.tmp" "$1"
}

# Delete the lines of file $1 from the one line that starts with $2 through
# the next line that starts with $3.
drop_block() {
  local n
  n=$(PREFIX="$2" awk 'index($0, ENVIRON["PREFIX"]) == 1 { n++ } END { print n + 0 }' "$1")
  [[ "$n" -eq 1 ]] || die "expected one line starting with '$2' in $1, found $n"
  START="$2" END="$3" awk '
    !skip && index($0, ENVIRON["START"]) == 1 { skip = 1 }
    !skip { print }
    skip && index($0, ENVIRON["END"]) == 1 { skip = 0 }' "$1" >"$1.tmp"
  mv "$1.tmp" "$1"
}

# Replace every "$2" in file $1 by $3.
set_text() {
  OLD="$2" NEW="$3" awk '{
    out = ""; rest = $0; old = ENVIRON["OLD"]
    while ((i = index(rest, old)) > 0) {
      out = out substr(rest, 1, i - 1) ENVIRON["NEW"]
      rest = substr(rest, i + length(old))
    }
    print out rest
  }' "$1" >"$1.tmp"
  mv "$1.tmp" "$1"
}

# Read the options. A --preferences file is read first, so options given
# here win over it.
mode=conservative
cron=weekdays
max_prs=5
mentions=on
revisit=""
review_on_open=""
review_on_push=""
scheduled_fix=""
fork_copy=""
fix_cron=weekdays
autofix=on
retries=3
ci_workflows=()
scan=""
scan_cron=weekly
max_issues=3
scan_guidance=""
edit_github=""
pip_tools=false
deps_cron="0 8 * * 1"
allow_no_ci=no
repo=""
maintainers=()
prefs="" prefs_files="" prefs_custom=""
for ((i = 1; i <= $#; i++)); do
  if [[ "${!i}" == --preferences ]]; then
    j=$((i + 1))
    [[ $j -le $# ]] || die "--preferences needs a value"
    prefs="${!j}"
  fi
done
if [[ -n "$prefs" ]]; then read_prefs "$prefs"; fi
cli_maintainers=false
cli_ci=false
while [[ $# -gt 0 ]]; do
  case "$1" in
    --preferences) need "$@"; shift 2 ;;
    --mode) need "$@"; mode="$2"; shift 2 ;;
    --maintainer)
      need "$@"
      # Handles given here replace
      # the saved list instead of adding to it.
      if ! $cli_maintainers; then
        maintainers=()
        cli_maintainers=true
      fi
      maintainers+=("$2")
      shift 2 ;;
    --cron) need "$@"; cron="$2"; shift 2 ;;
    --max-prs) need "$@"; max_prs="$2"; shift 2 ;;
    --mentions) need "$@"; mentions="$2"; shift 2 ;;
    --revisit) need "$@"; revisit="$2"; shift 2 ;;
    --review-on-open) need "$@"; review_on_open="$2"; shift 2 ;;
    --review-on-push) need "$@"; review_on_push="$2"; shift 2 ;;
    --scheduled-fix) need "$@"; scheduled_fix="$2"; shift 2 ;;
    --fork-copy) need "$@"; fork_copy="$2"; shift 2 ;;
    --fix-cron) need "$@"; fix_cron="$2"; shift 2 ;;
    --no-autofix) autofix=off; shift ;;
    --autofix-retries) need "$@"; retries="$2"; shift 2 ;;
    --ci-workflow)
      need "$@"
      if ! $cli_ci; then
        ci_workflows=()
        cli_ci=true
      fi
      ci_workflows+=("$2")
      shift 2 ;;
    --scan) need "$@"; scan="$2"; shift 2 ;;
    --scan-cron) need "$@"; scan_cron="$2"; shift 2 ;;
    --max-issues) need "$@"; max_issues="$2"; shift 2 ;;
    --scan-guidance) need "$@"; scan_guidance="$2"; shift 2 ;;
    --edit-github) need "$@"; edit_github="$2"; shift 2 ;;
    --pip-tools) pip_tools=true; shift ;;
    --deps-cron) need "$@"; deps_cron="$2"; shift 2 ;;
    --allow-no-ci) allow_no_ci=yes; shift ;;
    --repo) need "$@"; repo="$2"; shift 2 ;;
    -h | --help) usage ;;
    *) die "unknown option '$1' (see --help)" ;;
  esac
done

# Check them.
[[ "$mode" =~ ^(conservative|normal|mayhem|ultra-mayhem)$ ]] || die "--mode must be conservative, normal, mayhem, or ultra-mayhem"
[[ "$max_prs" =~ ^[1-9][0-9]*$ ]] || die "--max-prs must be a whole number above 0"
[[ "$mentions" =~ ^(on|off)$ ]] || die "--mentions must be on or off"
# Print the cron expression for $2 (weekdays, daily, ...), or nothing for
# never. $1 names the option, for errors.
cron_for() {
  local fields
  case "$2" in
    weekdays) echo "0 16 * * 1-5" ;;
    daily) echo "0 16 * * *" ;;
    weekly) echo "0 16 * * 1" ;;
    6h) echo "0 */6 * * *" ;;
    never) ;;
    *)
      read -r -a fields <<<"$2"
      [[ ${#fields[@]} -eq 5 ]] || die "$1 must be weekdays, daily, weekly, 6h, never, or a 5-field cron expression"
      echo "$2"
      ;;
  esac
}
# Say when $1 (as for cron_for) runs, for the report.
when_for() {
  case "$1" in
    weekdays) echo "weekdays at 9am Pacific" ;;
    daily) echo "daily at 9am Pacific" ;;
    weekly) echo "Mondays at 9am Pacific" ;;
    6h) echo "every 6 hours" ;;
    never) echo "never (only when tagged or run by hand)" ;;
    *) echo "cron \"$1\" (UTC)" ;;
  esac
}
cron_expr=$(cron_for --cron "$cron")
# Reviews on open and push, and revisits, are off by default, even in
# mayhem; ultra-mayhem turns them on. Saved only if given, so a new mode
# sets them.
revisit_asked="$revisit"
review_on_open_asked="$review_on_open"
review_on_push_asked="$review_on_push"
for k in revisit review_on_open review_on_push; do
  if [[ -z "${!k}" ]]; then
    printf -v "$k" off
    [[ "$mode" != ultra-mayhem ]] || printf -v "$k" on
  fi
done
[[ "$revisit" =~ ^(on|off)$ ]] || die "--revisit must be on or off"
[[ "$review_on_open" =~ ^(on|off)$ ]] || die "--review-on-open must be on or off"
[[ "$review_on_push" =~ ^(on|off)$ ]] || die "--review-on-push must be on or off"
# Fixing unasked, on a schedule, is for ultra-mayhem only, and on there by
# default. Saved only if given, so a new mode sets it.
scheduled_fix_asked="$scheduled_fix"
if [[ -z "$scheduled_fix" ]]; then
  scheduled_fix=off
  [[ "$mode" != ultra-mayhem || "$autofix" == off ]] || scheduled_fix=on
fi
[[ "$scheduled_fix" =~ ^(on|off)$ ]] || die "--scheduled-fix must be on or off"
[[ "$scheduled_fix" == off || "$mode" == ultra-mayhem ]] || die "--scheduled-fix on needs --mode ultra-mayhem"
[[ "$scheduled_fix" == off || "$autofix" == on ]] || die "--scheduled-fix on needs \"@claude fix\" (not --no-autofix)"
fix_cron_expr=$(cron_for --fix-cron "$fix_cron")
scan_asked="$scan"
if [[ -z "$scan" ]]; then
  scan=off
  [[ ! "$mode" =~ mayhem$ ]] || scan=on
fi
[[ "$scan" =~ ^(on|off)$ ]] || die "--scan must be on or off"
[[ "$max_issues" =~ ^[1-9][0-9]*$ ]] || die "--max-issues must be a whole number above 0"
[[ "$scan_guidance" != *$'\n'* ]] || die "--scan-guidance must be one line"
scan_cron_expr=$(cron_for --scan-cron "$scan_cron")
deps_cron_expr=$(cron_for --deps-cron "$deps_cron")
# The values as asked, before the
# mode and the repo change them, for MY_PREFERENCES.md.
autofix_asked="$autofix"
retries_asked="$retries"
[[ "$mode" != conservative ]] || autofix=off
[[ "$retries" =~ ^[0-9]+$ ]] || die "--autofix-retries must be a whole number (0 = never)"
[[ "$autofix" == on ]] || retries=0
fork_copy_asked="$fork_copy"
if [[ -z "$fork_copy" ]]; then
  fork_copy=off
  [[ "$mode" != ultra-mayhem || "$autofix" == off ]] || fork_copy=on
fi
[[ "$fork_copy" =~ ^(on|off)$ ]] || die "--fork-copy must be on or off"
[[ "$fork_copy" == off || "$autofix" == on ]] || die "--fork-copy on needs \"@claude fix\" (not conservative or --no-autofix)"
[[ -z "$edit_github" || "$edit_github" =~ ^(yes|no)$ ]] || die "--edit-github must be yes or no"
edit_github_asked="$edit_github"
if [[ -z "$edit_github" ]]; then
  edit_github=no
  [[ ! "$mode" =~ mayhem$ ]] || edit_github=yes
fi
[[ "$mode" != conservative ]] || edit_github=no
i=0
while [[ $i -lt ${#maintainers[@]} ]]; do
  handle="${maintainers[$i]#@}"
  [[ "$handle" =~ ^[A-Za-z0-9][A-Za-z0-9-]*$ ]] || die "'${maintainers[$i]}' is not a GitHub handle"
  maintainers[i]="@$handle"
  i=$((i + 1))
done

# The repository, and where its files go.
[[ -n "$repo" ]] || die "pass --repo OWNER/REPO: the repository to make files for"
[[ "$repo" =~ ^[A-Za-z0-9][A-Za-z0-9-]*/[A-Za-z0-9_-][A-Za-z0-9_.-]*$ ]] || die "'$repo' is not OWNER/REPO"
rel="output/${repo#*/}/.github"
out="$here/$rel"
have_gh=false
if command -v gh >/dev/null && gh auth status >/dev/null 2>&1; then have_gh=true; fi
description=""
if $have_gh; then description=$(gh repo view "$repo" --json description --jq '.description // ""' 2>/dev/null || true); fi

# Default the maintainer to whoever runs this.
me_note=""
if [[ ${#maintainers[@]} -eq 0 ]]; then
  me=""
  if $have_gh; then me=$(gh api user --jq .login 2>/dev/null || true); fi
  [[ -n "$me" ]] || die "pass --maintainer @handle: who the bot escalates to"
  maintainers=("@$me")
  me_note=" (you; change with --maintainer)"
fi

# The CI workflows whose failures the bot retries. By default, every
# workflow in the repo besides mergatron's own (old names included); only
# their runs on the bot's autofix/issue-* branches start anything.
ci_note=""
ci_asked=(${ci_workflows[@]+"${ci_workflows[@]}"})
if [[ "$retries" -gt 0 && ${#ci_workflows[@]} -eq 0 ]]; then
  if $have_gh; then
    while IFS= read -r name; do
      [[ -z "$name" ]] || ci_workflows+=("$name")
    done < <(gh api "repos/$repo/actions/workflows?per_page=100" --jq '.workflows[]
      | select(.path | startswith(".github/workflows/"))
      | select(.path | test("/(mergatron[^/]*|autotriage|autofix|upgrade-dependencies)[.]ya?ml$") | not)
      | .name' 2>/dev/null || true)
  fi
  if [[ ${#ci_workflows[@]} -eq 0 ]]; then
    retries=0
    ci_note="Found no CI workflows in $repo, so retries are off. To turn them on, rerun with --ci-workflow NAME for each CI workflow."
  fi
fi

# Choose the files for the mode.
files=(mergatron_rules.md mergatron.conf mergatron_lib.sh mergatron_git.sh mergatron_comment.sh mergatron_label.sh workflows/mergatron.yml)
if [[ "$mode" != conservative ]]; then
  files+=(mergatron_guard.sh)
  if [[ "$autofix" == on ]]; then
    files+=(mergatron_autofix_rules.md mergatron_autofix_publish.sh workflows/mergatron_autofix.yml)
  fi
fi
if [[ "$scan" == on ]]; then files+=(mergatron_scan_rules.md mergatron_issue.sh workflows/mergatron_scan.yml); fi
if [[ "$pip_tools" == true ]]; then files+=(workflows/upgrade-dependencies.yml); fi
files+=(MY_PREFERENCES.md)

# Files the last setup made (from
# --preferences) that this one doesn't. Copying the new files into the repo
# leaves them there, so the report says to delete them. Only plain paths
# under .github/ are listed, since the person runs the delete.
stale=()
while IFS= read -r f; do
  if [[ -z "$f" || "$f" == *..* || ! "$f" =~ ^[A-Za-z0-9_.-]+(/[A-Za-z0-9_.-]+)?$ ]]; then continue; fi
  keep=false
  for g in "${files[@]}"; do
    if [[ "$f" == "$g" ]]; then keep=true; fi
  done
  if ! $keep; then stale+=("$f"); fi
done <<<"$prefs_files"

# Which mergatron commit made the files, so an update can see what changed.
version=$(git -C "$here" rev-parse --short HEAD 2>/dev/null || true)
if [[ -z "$version" ]]; then
  version="unknown (not a git checkout)"
elif [[ -n "$(git -C "$here" status --porcelain -- github-template setup.sh 2>/dev/null)" ]]; then
  version="\`$version\`, with local changes"
else
  version="\`$version\`"
fi

# Copy into a fresh output folder. It becomes the repository's .github/, so
# paths below are relative to that.
previous=""
if [[ -d "$out" ]]; then
  # Keep the last run's files, which may have been edited since.
  rm -rf "$out.previous"
  mv "$out" "$out.previous"
  previous="$rel.previous"
fi
mkdir -p "$out/workflows"
cd "$out"
for f in "${files[@]}"; do cp "$src/$f" "$f"; done
for f in mergatron_git.sh mergatron_comment.sh mergatron_label.sh mergatron_guard.sh mergatron_autofix_publish.sh mergatron_issue.sh; do
  if [[ -f "$f" ]]; then chmod +x "$f"; fi
done

# Fill in the settings.
conf=mergatron.conf
set_line "$conf" "mode = " "mode = $mode"
set_line "$conf" "max_prs_per_run = " "max_prs_per_run = $max_prs"
set_line "$conf" "mentions = " "mentions = $mentions"
set_line "$conf" "revisit = " "revisit = $revisit"
set_line "$conf" "review_on_open = " "review_on_open = $review_on_open"
set_line "$conf" "review_on_push = " "review_on_push = $review_on_push"
set_line "$conf" "scheduled_fix = " "scheduled_fix = $scheduled_fix"
set_line "$conf" "fork_copy = " "fork_copy = $fork_copy"
set_line "$conf" "allow_no_ci = " "allow_no_ci = $allow_no_ci"
if [[ "$mode" != conservative && "$autofix" == off ]]; then set_line "$conf" "# autofix = off" "autofix = off"; fi
set_line "$conf" "autofix_retries = " "autofix_retries = $retries"
set_line "$conf" "scan = " "scan = $scan"
set_line "$conf" "scan_max_issues = " "scan_max_issues = $max_issues"
if [[ "$scan" == on ]]; then
  if [[ -z "$scan_cron_expr" ]]; then
    drop_line workflows/mergatron_scan.yml "  schedule:"
    drop_line workflows/mergatron_scan.yml "    - cron: "
  else
    set_line workflows/mergatron_scan.yml "    - cron: " "    - cron: \"$scan_cron_expr\""
  fi
fi
if [[ "$scan" == on ]]; then
  set_text mergatron_scan_rules.md "{{SCAN_GUIDANCE}}" "${scan_guidance:-None given.}"
fi
if [[ -f workflows/mergatron_autofix.yml ]]; then
  if [[ "$scheduled_fix" == on && -n "$fix_cron_expr" ]]; then
    set_line workflows/mergatron_autofix.yml "    - cron: " "    - cron: \"$fix_cron_expr\""
  else
    drop_block workflows/mergatron_autofix.yml "  # Ultra-mayhem's scheduled fix" "    - cron: "
  fi
fi
if [[ "$pip_tools" == true ]]; then
  if [[ -z "$deps_cron_expr" ]]; then
    drop_line workflows/upgrade-dependencies.yml "  schedule:"
    drop_line workflows/upgrade-dependencies.yml "    # Runs every Monday"
    drop_line workflows/upgrade-dependencies.yml "    - cron: "
  else
    set_line workflows/upgrade-dependencies.yml "    # Runs every Monday" "    # When it runs (UTC); set with setup.sh --deps-cron."
    set_line workflows/upgrade-dependencies.yml "    - cron: " "    - cron: \"$deps_cron_expr\""
  fi
fi
# In a mayhem mode, or when the bot may open PRs, it may edit pyproject.toml.
# (Conservative already turned autofix off above.)
if [[ "$mode" =~ mayhem$ || "$autofix" == on ]]; then drop_line "$conf" "protected = pyproject.toml"; fi
# Ultra-mayhem: packaging, build, and license files aren't protected. The
# bots' own workflows, rules, and gates, agent instructions, secrets, and
# binary data stay protected in every mode.
if [[ "$mode" == ultra-mayhem ]]; then
  for p in .pre-commit-config.yaml setup.py setup.cfg MANIFEST.in "environment*.yml" "Dockerfile*" \
    "LICENSE*" "CITATION*" "SECURITY*"; do
    drop_line "$conf" "protected = $p"
  done
fi
# The bots may change .github/, except its workflows and their own files.
if [[ "$edit_github" == yes ]]; then drop_line "$conf" "protected = .github/*"; fi

wf=workflows/mergatron.yml
if [[ -z "$cron_expr" ]]; then
  drop_line "$wf" "  schedule:"
  drop_line "$wf" "    - cron: "
else
  set_line "$wf" "    - cron: " "    - cron: \"$cron_expr\""
fi
# PRs start the workflow only for the events review_on_open and
# review_on_push need. With both off, they don't start it at all.
if [[ "$review_on_open" == on && "$review_on_push" == on ]]; then
  :
elif [[ "$review_on_open" == on ]]; then
  set_line "$wf" "    types: [opened, " "    types: [opened, ready_for_review]"
elif [[ "$review_on_push" == on ]]; then
  set_line "$wf" "    types: [opened, " "    types: [synchronize]"
else
  drop_block "$wf" "  # A PR opens or leaves draft" "    types: [opened, "
  drop_block "$wf" "  # A PR opened, left draft, or got new commits" "          gh workflow run mergatron.yml"
fi
if [[ "$mode" == conservative ]]; then
  # Conservative never merges, so the bot doesn't get the merge guard.
  set_text "$wf" ",Bash(.github/mergatron_guard.sh:*)" ""
fi

# Both workflows start when CI finishes on the bot's own PRs. List the CI
# workflows there, as quoted YAML strings, or drop the trigger when retries
# are off.
ci_list=""
for name in ${ci_workflows[@]+"${ci_workflows[@]}"}; do
  q="${name//\\/\\\\}"
  q="${q//\"/\\\"}"
  ci_list+="${ci_list:+, }\"$q\""
done
for f in workflows/mergatron.yml workflows/mergatron_autofix.yml; do
  [[ -f "$f" ]] || continue
  if [[ "$retries" -gt 0 ]]; then
    set_line "$f" "    workflows: " "    workflows: [$ci_list]"
  else
    drop_block "$f" "  # CI finished" '    branches: ["autofix/issue-*"]'
  fi
done

rules=mergatron_rules.md
repo_line="$repo"
if [[ -n "$description" ]]; then repo_line="$repo: $description"; fi
others="none listed yet"
if [[ ${#maintainers[@]} -gt 1 ]]; then
  others="${maintainers[1]}"
  i=2
  while [[ $i -lt ${#maintainers[@]} ]]; do
    others="$others, ${maintainers[$i]}"
    i=$((i + 1))
  done
fi
set_text "$rules" "{{REPO}}" "$repo_line"
set_text "$rules" "{{MAINTAINER}}" "${maintainers[0]}"
set_text "$rules" "{{OTHER_MAINTAINERS}}" "$others"

# Save what this run used, in the
# format read_prefs reads, so --preferences can make the same files again.
saved=MY_PREFERENCES.md
options="repo = $repo"$'\n'"mode = $mode"
for m in "${maintainers[@]}"; do options="$options"$'\n'"maintainer = $m"; done
pip_tools_yn=no
if [[ "$pip_tools" == true ]]; then pip_tools_yn=yes; fi
options="$options"$'\n'"cron = $cron"$'\n'"max-prs = $max_prs"$'\n'"mentions = $mentions"
options="$options"$'\n'"autofix = $autofix_asked"$'\n'"pip-tools = $pip_tools_yn"$'\n'"allow-no-ci = $allow_no_ci"
# The options newer than the first MY_PREFERENCES.md. scan and edit-github
# are saved only if given, so a new mode still sets their defaults; so are
# the CI workflows, so an update finds the repo's current ones.
options="$options"$'\n'"autofix-retries = $retries_asked"
for w in ${ci_asked[@]+"${ci_asked[@]}"}; do options="$options"$'\n'"ci-workflow = $w"; done
if [[ -n "$scan_asked" ]]; then options="$options"$'\n'"scan = $scan_asked"; fi
options="$options"$'\n'"scan-cron = $scan_cron"$'\n'"max-issues = $max_issues"
if [[ "$pip_tools" == true ]]; then options="$options"$'\n'"deps-cron = $deps_cron"; fi
if [[ -n "$scan_guidance" ]]; then options="$options"$'\n'"scan-guidance = $scan_guidance"; fi
if [[ -n "$revisit_asked" ]]; then options="$options"$'\n'"revisit = $revisit_asked"; fi
if [[ -n "$review_on_open_asked" ]]; then options="$options"$'\n'"review-on-open = $review_on_open_asked"; fi
if [[ -n "$review_on_push_asked" ]]; then options="$options"$'\n'"review-on-push = $review_on_push_asked"; fi
if [[ -n "$scheduled_fix_asked" ]]; then options="$options"$'\n'"scheduled-fix = $scheduled_fix_asked"; fi
if [[ -n "$fork_copy_asked" ]]; then options="$options"$'\n'"fork-copy = $fork_copy_asked"; fi
if [[ "$mode" == ultra-mayhem ]]; then options="$options"$'\n'"fix-cron = $fix_cron"; fi
if [[ -n "$edit_github_asked" ]]; then options="$options"$'\n'"edit-github = $edit_github_asked"; fi
file_list=""
for f in "${files[@]}"; do file_list="$file_list${file_list:+$'\n'}- \`$f\`"; done
set_text "$saved" "{{REPO}}" "$repo"
set_text "$saved" "{{VERSION}}" "$version"
set_text "$saved" "{{OPTIONS}}" "$options"
set_text "$saved" "{{FILES}}" "$file_list"

# Check the result.
! grep -n '{{' "$rules" "$saved" || die "placeholders left in $rules or $saved"

# Carry the customizations over. setup.sh can't make them; an agent can.
has_custom=false
if [[ -n "$prefs_custom" ]]; then
  awk '/^## Customizations/ { exit } { print }' "$saved" >"$saved.tmp"
  printf '%s\n' "$prefs_custom" >>"$saved.tmp"
  mv "$saved.tmp" "$saved"
  # Its own placeholder, not the rules' "None listed yet.", which records
  # quote when they describe a change.
  if ! grep -qx 'Nothing recorded yet.' <<<"$prefs_custom"; then has_custom=true; fi
fi
for f in mergatron_lib.sh mergatron_git.sh mergatron_comment.sh mergatron_label.sh mergatron_guard.sh mergatron_autofix_publish.sh mergatron_issue.sh; do
  if [[ -f "$f" ]]; then bash -n "$f" || die "syntax error in $f"; fi
done
expected="$mode"
(
  source mergatron_lib.sh
  load_conf "$conf" >/dev/null
  [[ "$mode" == "$expected" ]]
) || die "$conf doesn't read back as mode $expected"
lint_note=""
if command -v actionlint >/dev/null; then
  wfs=()
  for f in "${files[@]}"; do
    if [[ "$f" == workflows/* ]]; then wfs+=("$f"); fi
  done
  actionlint "${wfs[@]}" || lint_note="actionlint reported the problems above; check them."
fi

# Report. Colors only on a terminal, and never with NO_COLOR set.
if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
  bold=$'\033[1m' reset=$'\033[0m'
  cyan=$'\033[36m' green=$'\033[32m' yellow=$'\033[33m' magenta=$'\033[35m'
else
  bold="" reset="" cyan="" green="" yellow="" magenta=""
fi

# Print $2, $1 times.
repeat() {
  local i
  for ((i = 0; i < $1; i++)); do printf '%s' "$2"; done
}
# A section header, 72 columns wide.
section() {
  printf '\n%s━━ %s %s%s\n\n' "$bold$cyan" "$1" "$(repeat $((68 - ${#1})) ━)" "$reset"
}
# A label and its value.
field() { printf '  %-18s %s\n' "$1" "$2"; }
# A command or link, on its own line.
cmd() { printf '     %s%s%s\n' "$green" "$1" "$reset"; }
# Something to watch out for.
note() { printf '  %s!%s %s\n' "$bold$yellow" "$reset" "$1"; }
# A numbered step, then any commands or links for it.
n=1
step() {
  printf '  %s%d.%s %s\n' "$bold" "$n" "$reset" "$1"
  shift
  local c
  for c in "$@"; do cmd "$c"; done
  n=$((n + 1))
}

when=$(when_for "$cron")
url="https://github.com/$repo"

section "Files"
printf '  Made for %s%s%s, in %s:\n\n' "$bold" "$repo" "$reset" "$rel/"
for f in "${files[@]}"; do echo "    $f"; done

section "Settings"
field "Mode" "$mode"
field "Sweeps open PRs" "$when"
field "PRs per sweep" "up to $max_prs"
field '"@claude" mentions' "$mentions"
field "Revisit PRs it acted on last" "$revisit"
field "Review PRs when they open" "$review_on_open"
field "Review PRs on each push" "$review_on_push"
field "Fix fork PRs on a copy" "$fork_copy"
if [[ "$scheduled_fix" == on && -n "$fix_cron_expr" ]]; then
  field "Fix issues unasked" "$(when_for "$fix_cron"), one labelled issue each"
else
  field "Fix issues unasked" "off"
fi
if [[ "$mode" != conservative ]]; then
  field '"@claude fix"' "$autofix"
  if [[ "$autofix" == on ]]; then
    if [[ "$retries" -gt 0 ]]; then
      ci_names=$(printf '%s, ' "${ci_workflows[@]}")
      field "Retry own fix PRs" "up to $retries times when CI fails (${ci_names%, })"
    else
      field "Retry own fix PRs" "no"
    fi
  fi
  field "Edit .github/" "$edit_github (never workflows or its own files)"
  field "Merge without CI" "$allow_no_ci (only if the repo has no CI at all)"
fi
if [[ "$scan" == on ]]; then
  field "Scan, open issues" "$(when_for "$scan_cron"), up to $max_issues issues each"
else
  field "Scan, open issues" "off"
fi
if [[ "$pip_tools" == true ]]; then
  field "Upgrade deps PR" "$(when_for "$deps_cron")"
fi
field "Escalates to" "${maintainers[0]}$me_note"
if [[ ${#maintainers[@]} -gt 1 ]]; then field "Other maintainers" "$others"; fi

section "Modes"
cat <<'EOF'
  |                                                       | conservative | normal       | mayhem     | ultra-mayhem |
  |-------------------------------------------------------|--------------|--------------|------------|--------------|
  | Review PRs: comment, label, escalate                  | yes          | yes          | yes        | yes          |
  | Review each PR when it opens and on each push         | no           | no           | no         | yes          |
  | Revisit PRs it acted on last                          | no           | no           | no         | yes          |
  | Merge packaging, build, and license files             | no           | no           | no         | yes          |
  | Add dependencies in fixes                             | no           | no           | no         | yes          |
  | Fix labelled issues unasked, on a schedule            | no           | no           | no         | yes          |
  | Fix fork PRs on a copy (CI runs it with secrets)      | no           | no           | no         | yes          |
  | Merge docs, dependency upgrades, small tested changes | no           | yes          | yes        | yes          |
  | Merge anything that passes CI and review              | no           | no           | yes        | yes          |
  | "@claude fix" on an issue opens a PR                  | no           | yes, a draft | yes, ready | yes, ready   |
  | "@claude fix" on a PR commits to it                   | no           | yes          | yes        | yes          |
  | Retry its own fix PRs until CI passes (up to 3 times) | no           | yes          | yes        | yes          |
  | Merge its own fixes                                   | no           | no           | yes        | yes          |
  | Scan the repo weekly, open issues for problems found  | no           | no           | yes        | yes          |
  | Always escalate security, cost, protected files,      | yes          | yes          | yes        | yes          |
  | domain risk areas                                     |              |              |            |              |
EOF
printf '\n  These files use %s%s%s mode.\n\n' "$bold" "$mode" "$reset"
printf '  %sYou can adjust any of this later:%s the mode and other settings are\n' "$bold" "$reset"
echo "  lines in .github/mergatron.conf, and the sweep schedule is the cron line"
echo "  in .github/workflows/mergatron.yml. Conservative mode always wins: it"
echo "  stops every merge and commit."

section "To install"
if [[ ${#stale[@]} -gt 0 ]]; then
  step "In your $repo checkout, delete what the last setup made and this one doesn't. Copying doesn't remove old files, and a leftover workflow still runs:" \
    "(cd path/to/${repo#*/}/.github && rm -f ${stale[*]})"
fi
step "Copy the folder's contents into .github/ in your $repo checkout (files with the same names are replaced):" \
  "cp -R $rel/. path/to/${repo#*/}/.github/"
step "Merge it into your default branch (usually main), through a PR or directly. ${bold}Nothing runs until it is there:${reset} GitHub only runs scheduled and comment-triggered workflows from the default branch."
step "Install the Claude GitHub App, so the bot posts as claude[bot]: run /install-github-app in Claude Code, from your repo. Skip its own workflows."
if [[ "$pip_tools" == true ]]; then
  step "For CI on the dependency PRs: add a personal access token as a PAT secret:" \
    "https://github.com/settings/personal-access-tokens/new" "then $url/settings/secrets/actions/new"
fi
if [[ "$review_on_open" == on || "$review_on_push" == on ]]; then
  step "Reviews on PR open or push need the pull_request_target trigger, which GitHub blocks on public repositories. If $repo is public, allow it: under Settings, Actions, Policies, add an active policy that targets .github/workflows/mergatron.yml and, under Restrict events, allows pull_request_target. Until then, each PR open or push starts a run that fails at startup; sweeps and commands still work:" \
    "$url/settings/actions" "https://gh.io/securely-using-pull_request_target"
fi
step "Turn off \"Allow GitHub Actions to create and approve pull requests\":" \
  "$url/settings/actions"
if [[ "$mode" != conservative ]]; then
  step "Protect the default branch: require PRs, with your test jobs as required status checks:" \
    "$url/settings/branches"
fi
step "Run it once by hand and read the summary:" \
  "gh workflow run mergatron -R $repo"

section "Notes"
if [[ -n "$previous" ]]; then
  note "The files from your last run, with any edits, are in $previous/. Copy back anything you want to keep."
fi
note "If $repo already has other workflows that run Claude, make sure they don't answer the same \"@claude\" comments."
if [[ -z "$prefs_files" ]]; then
  note "If $repo already has mergatron files from an earlier setup, delete the ones not listed under \"Files\" before you copy. Copying doesn't remove them."
fi
note "MY_PREFERENCES.md saves these choices. Copy it with the rest; next time, run setup.sh --preferences on it."
if $has_custom; then
  note "MY_PREFERENCES.md lists customizations from $prefs that setup.sh doesn't make. Have your agent make them again (below) before you copy the files."
fi
if [[ -n "$lint_note" ]]; then note "$lint_note"; fi
if [[ -n "$ci_note" ]]; then note "$ci_note"; fi

# The API key: check the repo has it, and offer to set it.
section "Anthropic API key"
new_secret="$url/settings/secrets/actions/new"
names=""
if $have_gh && names=$(gh secret list -R "$repo" --json name --jq '.[].name' 2>/dev/null); then
  if grep -qxE "ANTHROPIC_API_KEY|CLAUDE_CODE_OAUTH_TOKEN" <<<"$names"; then
    printf '  %s✓%s An Anthropic API key or Claude Code OAuth token is set on %s.\n' "$bold$green" "$reset" "$repo"
  else
    note "$repo has no ANTHROPIC_API_KEY or CLAUDE_CODE_OAUTH_TOKEN secret (fine if it's an organization secret)."
    answer=""
    if [[ -t 0 ]]; then
      read -r -p "    Set it now? gh will ask you to paste the key, and won't show it. [y/N] " answer
    fi
    if [[ "$answer" =~ ^[Yy] ]]; then
      if gh secret set ANTHROPIC_API_KEY -R "$repo"; then
        printf '  %s✓%s Set.\n' "$bold$green" "$reset"
      else
        note "That didn't work. Add it here:"
        cmd "$new_secret"
      fi
    else
      echo "    Add it yourself, on this page or with gh in your own terminal:"
      cmd "$new_secret"
      cmd "gh secret set ANTHROPIC_API_KEY -R $repo"
      echo "    Or, to bill a Claude subscription, set CLAUDE_CODE_OAUTH_TOKEN to what"
      echo "    \"claude setup-token\" prints."
    fi
  fi
else
  note "Couldn't check $repo's secrets (gh isn't installed or logged in, or you lack access)."
  echo "    If neither ANTHROPIC_API_KEY nor CLAUDE_CODE_OAUTH_TOKEN is set yet, add one on this page:"
  cmd "$new_secret"
fi

# The next step, impossible to miss.
bar=$(repeat 72 ━)
printf '\n%s%s%s\n\n' "$bold$magenta" "$bar" "$reset"
printf '  %s▶ NOW RUN THIS IN YOUR AGENT:%s\n\n' "$bold$yellow" "$reset"
if $has_custom; then
  printf '    %sRead CUSTOMIZE.md and update the mergatron files in %s for %s from its MY_PREFERENCES.md. I already ran setup.sh.%s\n' \
    "$bold$green" "$rel" "$repo" "$reset"
else
  printf '    %sRead CUSTOMIZE.md and walk me through customizing the mergatron files in %s for %s. I already ran setup.sh.%s\n' \
    "$bold$green" "$rel" "$repo" "$reset"
fi
printf '\n%s%s%s\n' "$bold$magenta" "$bar" "$reset"

# When an agent (or anything non-interactive) runs this, say plainly which
# steps are the person's.
if [[ ! -t 0 ]]; then
  echo
  echo "Note for AI agents running this script: the steps under \"To install\" and"
  echo "\"Anthropic API key\" are for the person to do themselves. Show them these"
  echo "steps and links; don't run them. Never ask the person to paste an API key or"
  echo "token into the chat: they set it in their own terminal or on the web page."
  echo "To tailor the files, follow CUSTOMIZE.md."
fi
