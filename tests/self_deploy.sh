#!/usr/bin/env bash
# (authored by claude, not human ardunn) deploy_self.sh puts this checkout's
# mergatron files in .github/ from the saved options, changes nothing when
# they are already there, and deletes only what an earlier deploy made.
# Runs on a copy of the repository, so the real .github/ is not touched.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
failed=0
fail() {
  echo "FAIL: $1"
  failed=1
}
git ls-files -co --exclude-standard -z -- .github github-template setup.sh deploy_self.sh |
  tar --null -T - -cf - | tar -xf - -C "$tmp"
gh_dir="$tmp/.github"
prefs="$gh_dir/MY_PREFERENCES.md"

# Usage: deploy [--check]; its output goes to $tmp/log.
deploy() { (cd "$tmp" && bash deploy_self.sh "$@") >"$tmp/log" 2>&1; }

# A deploy works, and then there is nothing left to deploy.
deploy || fail "deploy_self.sh failed: $(tail -1 "$tmp/log")"
deploy --check || fail "--check says .github/ is out of date right after a deploy"
cp -R "$gh_dir" "$tmp/snapshot"
deploy || fail "a second deploy failed"
diff -r "$tmp/snapshot" "$gh_dir" >/dev/null || fail "a second deploy changed files"

# --check reports a file that differs, and leaves it alone. A deploy fixes it.
echo "# drift" >>"$gh_dir/mergatron_guard.sh"
if deploy --check; then fail "--check missed a changed file"; fi
grep -qx '# drift' "$gh_dir/mergatron_guard.sh" || fail "--check changed a file"
deploy || fail "deploy_self.sh failed on a changed file"
if grep -qx '# drift' "$gh_dir/mergatron_guard.sh"; then fail "a deploy left a changed file as it was"; fi

# A file the last deploy made and this one doesn't is deleted. Files that
# are not mergatron's stay.
awk '{ print } $0 == "- `MY_PREFERENCES.md`" { print "- `mergatron_old.sh`" }' "$prefs" >"$prefs.tmp"
mv "$prefs.tmp" "$prefs"
touch "$gh_dir/mergatron_old.sh" "$gh_dir/keep.txt"
deploy || fail "deploy_self.sh failed with an old file listed"
[[ ! -e "$gh_dir/mergatron_old.sh" ]] || fail "a file the deploy no longer makes was left in .github/"
for f in keep.txt workflows/ci.yml workflows/self_deploy.yml check_shell.sh; do
  [[ -e "$gh_dir/$f" ]] || fail "the deploy removed .github/$f, which is not a mergatron file"
done

# The templates become the bots' own files, so the bots may not change them.
for line in 'protected = github-template/*' 'protected = setup.sh' 'protected = deploy_self.sh' \
  'protected = .github/mergatron*' 'protected = .github/workflows/*'; do
  grep -qxF -- "$line" "$gh_dir/mergatron.conf" || fail "the deployed mergatron.conf lacks '$line'"
done
(cd "$tmp" && source .github/mergatron_lib.sh && load_conf .github/mergatron.conf >/dev/null) ||
  fail "the deployed mergatron.conf doesn't load"

# Customizations need an agent, so a deploy refuses them.
awk '$0 == "Nothing recorded yet." { print "- mergatron_rules.md: something"; next } { print }' "$prefs" >"$prefs.tmp"
mv "$prefs.tmp" "$prefs"
if deploy; then fail "a deploy accepted customizations it can't make"; fi

# The workflow deploys with its own token, and only on main.
wf=.github/workflows/self_deploy.yml
grep -q 'bash deploy_self.sh' "$wf" || fail "$wf doesn't run deploy_self.sh"
grep -q 'secrets.SELF_DEPLOY_TOKEN' "$wf" || fail "$wf doesn't use SELF_DEPLOY_TOKEN"
grep -q 'branches: \[main\]' "$wf" || fail "$wf isn't limited to main"

exit $failed
