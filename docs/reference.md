---
hide:
  - navigation
title: Reference
---

# What it can do

## Commands

Write access only. The command is the word right after the comment's first
`@claude`. Each command runs exactly one action, and the bot does nothing by
itself that a command can't also start. Each command's options, set in
`mergatron.conf`, are in the rows under it. Schedulable says whether, and how,
it also runs without anyone asking.

<table>
<tr><th>Name</th><th>Option</th><th>Action</th><th>Schedulable</th></tr>
<tr><td rowspan="3"><code>@claude sweep</code></td><td></td><td>Go through open PRs: comment, label, escalate, or merge</td><td>✅ on the <code>cron</code> line in <code>workflows/mergatron.yml</code></td></tr>
<tr><td><code>max_prs_per_run</code></td><td>Most PRs one sweep acts on (5)</td><td>✅ via <code>@claude sweep</code></td></tr>
<tr><td><code>revisit</code></td><td>Also go back to PRs where the bot commented last and nothing happened since</td><td>✅ via <code>@claude sweep</code></td></tr>
<tr><td rowspan="3"><code>@claude review</code></td><td></td><td>Do the same for one PR</td><td>✅ via <code>@claude sweep</code>, which reviews every PR; on its own when CI passes on the bot's own fix PR, and with its two options</td></tr>
<tr><td><code>review_on_open</code></td><td>Review each PR as it opens or leaves draft</td><td>✅ on PR open (ultra-mayhem default) ⚠️</td></tr>
<tr><td><code>review_on_push</code></td><td>Review a PR again on each push to it</td><td>✅ on each push (ultra-mayhem default) ⚠️</td></tr>
<tr><td rowspan="4"><code>@claude fix &lt;request&gt;</code></td><td></td><td>Commit a fix to a PR, or open a PR that fixes an issue</td><td>✅ only to retry a PR that <code>@claude fix</code> opened, when its CI fails</td></tr>
<tr><td><code>autofix_prs</code>, <code>autofix_issues</code></td><td>Allow fixes on PRs, on issues</td><td>❌ settings only</td></tr>
<tr><td><code>autofix_retries</code></td><td>Retry its own fix PR when CI fails, up to N times (3)</td><td>✅ on CI failing on the bot's PR</td></tr>
<tr><td><code>merge_own_fixes</code></td><td>Open fix PRs ready for review, and let the bot merge them</td><td>✅ via <code>@claude sweep</code> (the merge)</td></tr>
<tr><td rowspan="2"><code>@claude scan &lt;focus&gt;</code></td><td></td><td>Read the repo and open issues for real problems</td><td>✅ on the <code>cron</code> line in <code>workflows/mergatron_scan.yml</code> (weekly)</td></tr>
<tr><td><code>scan</code>, <code>scan_max_issues</code></td><td>Turn the scan on; most issues per scan (3)</td><td>✅ via the scan schedule</td></tr>
<tr><td rowspan="2"><code>@claude &lt;question&gt;</code></td><td></td><td>Answer in one comment, and do nothing else</td><td>❌</td></tr>
<tr><td><code>mentions</code></td><td>Allow <code>sweep</code>, <code>review</code>, and questions by comment</td><td>❌ setting only</td></tr>
</table>

!!! warning "`review_on_open` and `review_on_push` must be enabled in GitHub"
    They use the `pull_request_target` trigger, which GitHub blocks on public
    repositories. Until you allow it, each PR open or push starts a run that
    fails at startup. In the repo: **Settings → Actions → Policies → new
    policy**. Set it to active (not Evaluate), target
    `.github/workflows/mergatron.yml`, and under **Restrict events** allow
    `pull_request_target`. Private repositories don't need this.

## By mode

!!! danger "Ultra-mayhem is for private repositories only"
    <span class="mode ultra">ultra-mayhem</span> turns on everything the bot
    can do: it reviews every PR the moment it opens and on each push,
    including PRs from strangers, merges packaging, build, and license
    changes, and adds dependencies in its fixes. On a public repository
    anyone can open a PR and put text in front of the bot. Use
    <span class="mode mayhem">mayhem</span> or below there.

Every row, by mode, and how it runs. Defaults; adjust in `mergatron.conf`.
<span class="mode ultra">ultra-mayhem</span> allows everything it can; the
**Never** rows stay off in every mode, because GitHub doesn't allow them or
they would let the bot get around its own gates.

| | How it runs | <span class="mode conservative">conservative</span> | <span class="mode normal">normal</span> | <span class="mode mayhem">mayhem</span> | <span class="mode ultra">ultra-mayhem</span> |
|---|---|:---:|:---:|:---:|:---:|
| **Sweep and review** | | | | | |
| PR: review, comment, label, escalate | `@claude sweep` (schedule), `@claude review` | ✅ | ✅ | ✅ | ✅ |
| PR: review as it opens (`review_on_open`) ⚠️ | PR opens or leaves draft | ❌ | ❌ | ❌ | ✅ |
| PR: review on each push (`review_on_push`) ⚠️ | push to the PR | ❌ | ❌ | ❌ | ✅ |
| PR: review own fix when CI passes | CI passes on the bot's PR | ❌ | ✅ | ✅ | ✅ |
| PR: revisit PRs it commented on last (`revisit`) | `@claude sweep` (schedule) | ❌ | ❌ | ❌ | ✅ |
| PR: merge (docs) | `@claude sweep`, `@claude review` | ❌ | ✅ | ✅ | ✅ |
| PR: merge (dependency upgrades) | `@claude sweep`, `@claude review` | ❌ | ✅ | ✅ | ✅ |
| PR: merge (small, tested) | `@claude sweep`, `@claude review` | ❌ | ✅ | ✅ | ✅ |
| PR: merge (anything passing CI + review) | `@claude sweep`, `@claude review` | ❌ | ❌ | ✅ | ✅ |
| PR: merge (outside contributors) | `@claude sweep`, `@claude review` | ❌ | ✅ | ✅ | ✅ |
| PR: merge (own fixes, `merge_own_fixes`) | `@claude sweep`, `@claude review` | ❌ | ❌ | ✅ | ✅ |
| PR: merge (`pyproject.toml`) | `@claude sweep`, `@claude review` | ❌ | ✅ | ✅ | ✅ |
| PR: merge (packaging, build, license: `setup.py`, `Dockerfile*`, `LICENSE*`, …) | `@claude sweep`, `@claude review` | ❌ | ❌ | ❌ | ✅ |
| PR: merge (`.github/`, not workflows) | `@claude sweep`, `@claude review` | ❌ | ❌ | ✅ | ✅ |
| Issue: close (by merging own fix) | `@claude sweep`, `@claude review` | ❌ | ❌ | ✅ | ✅ |
| **Fix** | | | | | |
| PR: commit (same repo, `autofix_prs`) | `@claude fix` | ❌ | ✅ | ✅ | ✅ |
| Issue: open fix PR (`autofix_issues`) | `@claude fix` | ❌ | draft | ready | ready |
| PR: retry own fixes until CI passes (`autofix_retries`, 3) | CI fails on the bot's PR | ❌ | ✅ | ✅ | ✅ |
| Fix: add dependencies when the fix needs them | `@claude fix` | ❌ | ❌ | ❌ | ✅ |
| **Scan** | | | | | |
| Issue: open (up to 3, `scan`) | `@claude scan`, weekly schedule | ❌ | ❌ | ✅ | ✅ |
| **Answer** | | | | | |
| PR: answer | `@claude <question>` | ✅ | ✅ | ✅ | ✅ |
| Issue: answer, investigate | `@claude <question>` | ✅ | ✅ | ✅ | ✅ |
| **Never** | | | | | |
| PR: commit (fork) | never (workflow) | ❌ | ❌ | ❌ | ❌ |
| PR: commit (default branch) | never (script) | ❌ | ❌ | ❌ | ❌ |
| PR: merge (failing CI) | never (script) | ❌ | ❌ | ❌ | ❌ |
| PR: merge (its own workflows, rules, gates; agent instructions; secrets; binary data) | never (script) | ❌ | ❌ | ❌ | ❌ |
| PR: approve | never (rules) | ❌ | ❌ | ❌ | ❌ |
| PR: close | never (rules) | ❌ | ❌ | ❌ | ❌ |
| Run code or tests | never (workflow) | ❌ | ❌ | ❌ | ❌ |
| Obey non-maintainers | never (workflow) | ❌ | ❌ | ❌ | ❌ |

⚠️ Needs `pull_request_target` allowed on public repos; see the warning above.

## Gates

The bot changes nothing directly. Each kind of write goes through one
script, which checks it against `mergatron.conf` and refuses, saying why,
if any check fails. The bot's tool list allows only these scripts.

| Gate | Used by | Lets the bot | Refuses when |
|---|---|---|---|
| `mergatron_guard.sh` | sweep, review | merge a PR | conservative mode; PR not open, a draft, not on the default branch, conflicting, or changes requested; a `review requested` or `do not merge` label; the bot's own fix, unless `merge_own_fixes = yes`; its kind (docs, deps, tested, untested) not in `merge`; over `max_changed_lines`; touches a `protected` file; CI not run or not green |
| `mergatron_autofix_publish.sh` | fix | commit to a PR, or open a fix PR for an issue | conservative mode, or `autofix_prs`/`autofix_issues` off; PR from a fork, on the default branch, or changed while it worked; renames, mode changes, symlinks, binaries, or leftover conflict markers; touches a `protected` file or one outside `autofix_paths`; over `autofix_max_files` or `autofix_max_changed_lines`; a code fix for an issue with no test change |
| `mergatron_comment.sh` | sweep, review, answer | comment | over `max_comment_words` outside a `<details>` section |
| `mergatron_label.sh` | sweep, review | escalate (label `review requested` and request a reviewer), or add or remove `not ready to merge` | any other label or reviewer change |
| `mergatron_issue.sh` | scan | open an issue labeled `found by bot` | `scan = off`; already `scan_max_issues` this run; an issue with the same title exists; over `max_comment_words` |
