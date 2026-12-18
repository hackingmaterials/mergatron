---
title: Reference
---

# Reference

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
<tr><td><code>review_on_open</code></td><td>Review each PR as it opens or leaves draft</td><td>✅ on PR open (<span class="m-u">ultra-mayhem</span> default) ⚠️</td></tr>
<tr><td><code>review_on_push</code></td><td>Review a PR again on each push to it</td><td>✅ on each push (<span class="m-u">ultra-mayhem</span> default) ⚠️</td></tr>
<tr><td rowspan="6"><code>@claude fix &lt;request&gt;</code></td><td></td><td>Commit a fix to a PR, or open a PR that fixes an issue</td><td>✅ to retry a PR that <code>@claude fix</code> opened, when its CI fails; on a schedule only with <code>scheduled_fix</code> (<span class="m-u">ultra-mayhem</span>)</td></tr>
<tr><td><code>autofix_prs</code>, <code>autofix_issues</code></td><td>Allow fixes on PRs, on issues</td><td>❌ settings only</td></tr>
<tr><td><code>autofix_retries</code></td><td>Retry its own fix PR when CI fails, up to N times (3)</td><td>✅ on CI failing on the bot's PR</td></tr>
<tr><td><code>fork_copy</code></td><td>On a fork's PR, commit to a copy, <code>autofix/pr-&lt;n&gt;</code>, opened as a PR that links back. Its CI runs the fork's code with this repository's secrets</td><td>❌ setting only (<span class="m-u">ultra-mayhem</span> default)</td></tr>
<tr><td><code>merge_own_fixes</code></td><td>Open fix PRs ready for review, and let the bot merge them</td><td>✅ via <code>@claude sweep</code> (the merge)</td></tr>
<tr><td><code>scheduled_fix</code></td><td>Fix one open issue per run, unasked: one the scan opened, or a maintainer labelled <code>bot fix</code></td><td>✅ on the <code>cron</code> line in <code>workflows/mergatron_autofix.yml</code> (<span class="m-u">ultra-mayhem</span> only, on by default)</td></tr>
<tr><td rowspan="2"><code>@claude scan &lt;focus&gt;</code></td><td></td><td>Read the repo and open issues for real problems</td><td>✅ on the <code>cron</code> line in <code>workflows/mergatron_scan.yml</code> (weekly)</td></tr>
<tr><td><code>scan</code>, <code>scan_max_issues</code></td><td>Turn the scan on; most issues per scan (3)</td><td>✅ via the scan schedule</td></tr>
<tr><td rowspan="2"><code>@claude &lt;question&gt;</code></td><td></td><td>Answer in one comment, and do nothing else</td><td>❌</td></tr>
<tr><td><code>mentions</code></td><td>Allow <code>sweep</code>, <code>review</code>, and questions by comment</td><td>❌ setting only</td></tr>
</table>

⚠️ `review_on_open` and `review_on_push` use the `pull_request_target`
trigger, which GitHub blocks on public repositories until an Actions policy
allows it; see [Setup](setup.md#2-install). Private repositories don't need
this.

<span class="important">`@claude fix` does not run on a schedule</span>, except
`scheduled_fix` in <span class="m-u">ultra-mayhem</span>. In every other mode the fix bot changes code only
when a maintainer asks, or to retry its own fix PR when CI fails. With
`scheduled_fix`, each scheduled run fixes one open issue that the scan
opened (`found by bot`) or a maintainer labelled `bot fix`, then labels it
`fix attempted` so it isn't tried again; remove the label to retry. Fixing
unasked means acting on text in issues, so it is limited to ultra-mayhem,
which is for private repositories only.

## By mode

Every row, by mode, and how it runs. Defaults; adjust in `mergatron.conf`.
<span class="m-u">ultra-mayhem</span> allows everything it can and is
<span class="important">for private repositories only</span>. The **Never** rows stay off in every mode:
GitHub doesn't allow them, or they would let the bot get around its gates.

| | How it runs | <span class="m-c">conservative</span> | <span class="m-n">normal</span> | <span class="m-m">mayhem</span> | <span class="m-u">ultra-mayhem</span> |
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
| PR: commit (fork: to a copy, `autofix/pr-<n>`, opened as a PR linking back; `fork_copy`) | `@claude fix` | ❌ | ❌ | ❌ | ✅ |
| Issue: open fix PR (`autofix_issues`) | `@claude fix` | ❌ | draft | ready | ready |
| PR: retry own fixes until CI passes (`autofix_retries`, 3) | CI fails on the bot's PR | ❌ | ✅ | ✅ | ✅ |
| Fix: add dependencies when the fix needs them | `@claude fix` | ❌ | ❌ | ❌ | ✅ |
| **Scan** | | | | | |
| Issue: open (up to 3, `scan`) | `@claude scan`, weekly schedule | ❌ | ❌ | ✅ | ✅ |
| **Answer** | | | | | |
| PR: answer | `@claude <question>` | ✅ | ✅ | ✅ | ✅ |
| Issue: answer, investigate | `@claude <question>` | ✅ | ✅ | ✅ | ✅ |
| **Never** | | | | | |
| PR: commit (default branch) | never (script) | ❌ | ❌ | ❌ | ❌ |
| PR: merge (failing CI) | never (script) | ❌ | ❌ | ❌ | ❌ |
| PR: merge (its own workflows, rules, gates; agent instructions; secrets; binary data) | never (script) | ❌ | ❌ | ❌ | ❌ |
| PR: approve | never (rules) | ❌ | ❌ | ❌ | ❌ |
| PR: close | never (rules) | ❌ | ❌ | ❌ | ❌ |
| Run code or tests | never (workflow) | ❌ | ❌ | ❌ | ❌ |
| Obey non-maintainers | never (workflow) | ❌ | ❌ | ❌ | ❌ |
| Issue: fix unasked, on a schedule (`scheduled_fix`) | unasked code changes: safe only on private repos | ❌ | ❌ | ❌ | ✅ |

⚠️ Needs `pull_request_target` allowed on public repositories; see [Setup](setup.md#2-install).

### Why <span class="m-u">ultra-mayhem</span> is for private repositories only

| What it does | Why it's dangerous |
|---|---|
| Fixes fork PRs on a copy (`fork_copy`) | The contributor's code is copied into this repository, where CI runs it with the repository's secrets, so a contributor could write code that steals them. |
| Reviews each PR on open and on each push (`review_on_open`, `review_on_push`) | Anyone who opens a PR starts a bot run that has the repository's secrets and write token, and steers it with text they wrote. Every push also costs an API call. |
| Merges packaging, build, and license files | Packaging and build files run code when the project is installed or built, on users' machines and in CI. License files set the project's legal terms. |
| Adds dependencies in fixes | A new dependency is someone else's code running everywhere the project is installed. Text in an issue or PR can steer the bot toward a malicious or look-alike package. |
| Fixes labelled issues unasked, on a schedule (`scheduled_fix`) | The bot changes code with nobody asking, working from issue text. Text planted in an issue, or in the files the scan reads, can steer what it writes. |

On a private repository only people you've given access can open PRs and issues, so these risks mostly go away.

## Gates

<span class="note">The bot changes nothing directly.</span> Each kind of write goes through one
script, which checks it against `mergatron.conf` and refuses, with the
reason, if any check fails. The bot's tool list allows only these scripts.
Every gate also refuses a malformed call or setting.

### `mergatron_guard.sh`: merge a PR

Used by sweep and review. Refuses when:

- the mode is <span class="m-c">conservative</span>, or `merge = none`;
- the PR is not open, is a draft, doesn't target the default branch, or has conflicts;
- a reviewer requested changes;
- it has a `review requested` or `do not merge` label, or its branch matches `block_branch`;
- it is the bot's own fix and `merge_own_fixes = no`;
- its kind (docs, deps, tested, reviewed) is not in `merge`;
- it is a dependency PR from a fork, or changes files outside `deps_paths`;
- it changes more than `max_changed_lines` lines, or too many files to check;
- it touches a `protected` file;
- no CI has run (unless `allow_no_ci` and the repo has no CI), a check failed or is pending, or no check passed (all skipped or neutral).

### `mergatron_autofix_publish.sh`: commit a fix

Used by fix: commits to a PR's branch (for a fork, to a copy, `autofix/pr-<n>`, opened as a PR that links back), or opens a fix PR for an issue.
Refuses when:

- the mode is <span class="m-c">conservative</span>, or `autofix_prs` / `autofix_issues` is off for the target;
- the target is not open;
- the PR's branch is the default branch, or the PR (or the bot's copy of a fork's PR) changed while the bot worked;
- the PR is from a fork and `fork_copy` is off;
- a fork's PR changes a protected file: once copied, its code runs in this repository's CI;
- someone else pushed to the bot's fix branch;
- the change doesn't apply, is empty, or has conflict markers, renames, mode changes, symlinks, binary files, or unusual file names;
- it touches a `protected` file, or a file outside `autofix_paths`;
- it changes more than `autofix_max_files` files or `autofix_max_changed_lines` lines;
- it is a code fix for an issue with no test change;
- the summary or an added line looks like a secret (API key, token, private key).

It runs git in a repository of its own, never reading the checkout's
`.git/config` or the global config, so config the bot wrote can't run a
command with its token.

### `mergatron_git.sh`: read history

Used by every bot: its only way to run git. Runs `log`, `blame`, `show`,
`diff`, `status`, and (autofix) `rm`, with no global or system config and
with the config that runs commands turned off (filters, diff drivers,
`core.fsmonitor`, hooks, pager). Refuses `--output`, `--ext-diff`, and
`--textconv`.

### `mergatron_comment.sh`: comment

Used by sweep, review, and answer. Refuses when:

- the comment has more than `max_comment_words` words outside one `<details>` section;
- it looks like it holds a secret.

### `mergatron_label.sh`: label and escalate

Used by sweep and review. Allows only:

- escalate: add `review requested` and request a reviewer;
- add or remove `not ready to merge`.

Refuses any other label or reviewer change.

### `mergatron_issue.sh`: open an issue

Used by scan. Opens issues labeled `found by bot`. Refuses when:

- `scan = off`;
- this run already opened `scan_max_issues` issues;
- an issue with the same title exists;
- the title has a line break or is over 80 characters;
- the body has more than `max_comment_words` words outside one `<details>` section;
- it looks like it holds a secret.
