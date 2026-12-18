#!/usr/bin/env bash
# Defenses against text that steers a bot (issues #35, #41, and #50):
# - the gate scripts, rules, and settings are locked (root-owned,
#   read-only) before each Claude step, and the publish script writes only
#   outside its locked folder;
# - Claude can't read the process environment or the runner's temp folder;
# - every script that publishes text refuses text that holds a secret;
# - the bots run git only through mergatron_git.sh, and the autofix bot
#   can't edit git's config (tests/git_config_isolation.sh runs them).
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
failed=0
bad() {
  echo "FAIL: $1"
  failed=1
}
t=github-template/workflows

# Usage: locks <workflow> <path the lock must cover>...
locks() {
  local wf=$1 lock claude p
  shift
  lock=$(grep -n '^      - name: Lock the gate$' "$t/$wf" | cut -d: -f1)
  claude=$(grep -n 'anthropics/claude-code-action' "$t/$wf" | cut -d: -f1)
  [[ -n "$lock" ]] || { bad "$wf has no 'Lock the gate' step"; return; }
  [[ "$lock" -lt "$claude" ]] || bad "$wf locks the gate after the Claude step"
  local step
  step=$(sed -n "$lock,$((lock + 8))p" "$t/$wf")
  grep -q 'sudo chown -R root:root' <<<"$step" || bad "$wf doesn't make the gate root-owned"
  grep -q 'sudo chmod -R a-w' <<<"$step" || bad "$wf doesn't make the gate read-only"
  for p in "$@"; do
    grep -qF -- "$p" <<<"$step" || bad "$wf doesn't lock $p"
  done
}
locks mergatron.yml .github
locks mergatron_scan.yml .github
locks mergatron_autofix.yml '$RUNNER_TEMP/gate' .mergatron-trusted
# The publish script runs from the locked folder, so it writes elsewhere.
if grep -nE '>>? *"\$here/' github-template/mergatron_autofix_publish.sh; then
  bad "mergatron_autofix_publish.sh writes into its own (locked) folder"
fi
grep -qF 'mergatron-work/ran' $t/mergatron_autofix.yml || bad "the autofix report doesn't look for 'ran' in the work folder"

# Each Claude step denies reads of /proc, /sys, and the runner's temp folder.
for wf in mergatron.yml mergatron_scan.yml mergatron_autofix.yml; do
  for rule in 'Read(//proc/**)' 'Read(//sys/**)' 'Read(/${{ runner.temp }}/**)'; do
    grep -E '^ +--disallowedTools ' "$t/$wf" | grep -qF -- "$rule" || bad "$wf doesn't deny $rule"
  done
done

# Git only through mergatron_git.sh, never git itself, and the autofix bot
# can't edit git's or gh's config (issue #50).
for wf in mergatron.yml mergatron_scan.yml mergatron_autofix.yml; do
  allowed=$(grep -E '^ +--allowedTools ' "$t/$wf")
  if grep -qF 'Bash(git ' <<<"$allowed"; then bad "$wf lets Claude run git itself"; fi
  grep -qF 'mergatron_git.sh:*)' <<<"$allowed" || bad "$wf doesn't allow mergatron_git.sh"
done
grep -qF '.mergatron-trusted/.github/mergatron_git.sh' $t/mergatron_autofix.yml || bad "the autofix gate has no mergatron_git.sh"
for rule in 'Edit(./.git/**)' 'Write(./.git/**)' 'Edit(~/.gitconfig)' 'Write(~/.gitconfig)' 'Edit(~/.config/**)' 'Write(~/.config/**)'; do
  grep -E '^ +--disallowedTools ' "$t/mergatron_autofix.yml" | grep -qF -- "$rule" || bad "mergatron_autofix.yml doesn't deny $rule"
done

# refuse_secrets, through the comment and issue gates. "gh" is a stub that
# records what would be posted.
cp github-template/{mergatron_lib.sh,mergatron_comment.sh,mergatron_issue.sh} "$tmp/"
printf 'mode = mayhem\nscan = on\n' >"$tmp/mergatron.conf"
mkdir "$tmp/bin"
cat >"$tmp/bin/gh" <<STUB
#!/usr/bin/env bash
case "\$1 \$2" in
  "issue list") ;;
  "label create") ;;
  "issue create") echo posted >"$tmp/posted"; echo https://example/1 ;;
  "issue comment") echo posted >"$tmp/posted" ;;
esac
STUB
chmod +x "$tmp/bin/gh"
token="token-value-0123456789abcdef"
# Usage: gated comment|issue "<text>" posted|refused
gated() {
  rm -f "$tmp/posted" "$tmp/mergatron_scan_count"
  if [[ "$1" == comment ]]; then
    PATH="$tmp/bin:$PATH" GH_TOKEN="$token" RUNNER_TEMP="$tmp" bash "$tmp/mergatron_comment.sh" 7 "$2" >/dev/null 2>&1 || true
  else
    PATH="$tmp/bin:$PATH" GH_TOKEN="$token" RUNNER_TEMP="$tmp" bash "$tmp/mergatron_issue.sh" "A title" "$2" >/dev/null 2>&1 || true
  fi
  local got=refused
  [[ ! -f "$tmp/posted" ]] || got=posted
  [[ "$got" == "$3" ]] || bad "$1 with '$2': $got, expected $3"
}
for kind in comment issue; do
  gated $kind "Looks fine to me." posted
  gated $kind "the key is sk-ant-api03-abcdefghijklmnop" refused
  gated $kind "token ghp_abcdefghijklmnopqrstuvwxyz0123" refused
  gated $kind "pat github_pat_11ABCDEFG0123456789_abcdef" refused
  gated $kind "here: $token" refused
  gated $kind "encoded: $(printf %s "$token" | base64)" refused
  gated $kind "-----BEGIN RSA PRIVATE KEY-----" refused
done
# The publish script checks its summary and the lines its change adds.
grep -q 'refuse_secrets "$summary"' github-template/mergatron_autofix_publish.sh ||
  bad "the publish script doesn't check its summary for secrets"
grep -qF "refuse_secrets \"\$(grep '^+' \"\$patch\"" github-template/mergatron_autofix_publish.sh ||
  bad "the publish script doesn't check its change for secrets"

exit $failed
