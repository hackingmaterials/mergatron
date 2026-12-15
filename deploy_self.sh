#!/usr/bin/env bash
# (authored by claude, not human ardunn)
# Deploy this checkout's mergatron on mergatron's own repository: make the
# files again from the options saved in .github/MY_PREFERENCES.md, and put
# them in .github/. .github/workflows/self_deploy.yml runs this on every
# push to main that changes the templates, so the repo's own bots run main.
#
#   ./deploy_self.sh          deploy
#   ./deploy_self.sh --check  only say whether .github/ is up to date
#                             (exit 1 if it is not)
#
# Only mergatron's files change. A file the last deploy made and this one
# doesn't is deleted; the rest of .github/ (ci.yml, ...) is left alone.
# To change what the repo's bots may do, edit the options block in
# .github/MY_PREFERENCES.md and run this again.
set -euo pipefail
cd "$(dirname "$0")"

die() {
  echo "deploy_self.sh: $1" >&2
  exit 1
}
check=false
case "${1:-}" in
  "") ;;
  --check) check=true ;;
  *) die "unknown option '$1' (only --check)" ;;
esac

prefs=.github/MY_PREFERENCES.md
[[ -f "$prefs" ]] || die "no $prefs to deploy from"

# The paths under "## Files" in a MY_PREFERENCES.md, one per line.
files_of() {
  awk '/^## Files/ { s = 1; next } s && /^## / { exit }
    s && /^- `/ { sub(/^- `/, ""); sub(/`.*$/, ""); print }' "$1"
}
# A MY_PREFERENCES.md without the line that names the commit that made it.
# That line changes with every commit, so by itself it is not a change.
unversioned() { grep -v '^Made by `setup.sh` in mergatron at commit ' "$1" || true; }

repo=$(awk '/^## Setup options/ { s = 1 } s && /^repo = / { print $3; exit }' "$prefs")
[[ -n "$repo" ]] || die "$prefs has no 'repo = OWNER/REPO' line"
# setup.sh carries the "Customizations" record over, but can't make those
# changes: an agent does. A deploy with no agent would drop them silently.
custom=$(awk '/^## Customizations/ { s = 1 } s' "$prefs")
grep -qx 'Nothing recorded yet.' <<<"$custom" ||
  die "$prefs records customizations, which setup.sh can't make. Remove them, or deploy by hand with CUSTOMIZE.md."

old_files=$(files_of "$prefs")
new=output/${repo#*/}/.github
log=$(mktemp)
trap 'rm -f "$log"' EXIT
bash setup.sh --preferences "$prefs" </dev/null >"$log" 2>&1 || {
  cat "$log" >&2
  die "setup.sh failed"
}

# With this deploy, the templates and these scripts become the repo's own
# bot files as soon as they reach main. The bots must not change their own
# rules, settings, or gates, so a human decides on changes to them.
cat >>"$new/mergatron.conf" <<'EOF'

# Added by deploy_self.sh, for mergatron's own repository only: main's
# templates are deployed on this repo, so they are the bots' own files.
protected = github-template/*
protected = setup.sh
protected = deploy_self.sh
EOF

# What differs from .github/ now.
changed=()
while IFS= read -r f; do
  [[ -n "$f" ]] || continue
  if [[ "$f" == MY_PREFERENCES.md ]]; then
    [[ "$(unversioned "$new/$f")" == "$(unversioned ".github/$f")" ]] || changed+=("$f")
  elif ! cmp -s "$new/$f" ".github/$f" || [[ -x "$new/$f" && ! -x ".github/$f" ]]; then
    changed+=("$f")
  fi
done < <(files_of "$new/MY_PREFERENCES.md")
stale=()
while IFS= read -r f; do
  # Only plain paths under .github/, as in setup.sh.
  if [[ -z "$f" || "$f" == *..* || ! "$f" =~ ^[A-Za-z0-9_.-]+(/[A-Za-z0-9_.-]+)?$ ]]; then continue; fi
  [[ -e ".github/$f" ]] || continue
  grep -qxF -- "$f" <(files_of "$new/MY_PREFERENCES.md") || stale+=("$f")
done <<<"$old_files"

if [[ ${#changed[@]} -eq 0 && ${#stale[@]} -eq 0 ]]; then
  echo "Up to date: .github/ already has this checkout's mergatron files."
  exit 0
fi
for f in ${changed[@]+"${changed[@]}"}; do echo "changed: .github/$f"; done
for f in ${stale[@]+"${stale[@]}"}; do echo "no longer made: .github/$f"; done
if $check; then
  echo "Not up to date. Run ./deploy_self.sh to deploy."
  exit 1
fi

for f in ${stale[@]+"${stale[@]}"}; do rm -f ".github/$f"; done
for f in ${changed[@]+"${changed[@]}"}; do
  mkdir -p "$(dirname ".github/$f")"
  cp -p "$new/$f" ".github/$f"
done
echo "Deployed to .github/. Commit it, and merge to main: nothing runs until it is there."
