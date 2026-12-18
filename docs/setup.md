---
title: Setup
---

# Setup

## 1. Generate the files

### With an agent

From the mergatron directory, ask your agent:

```markdown
Read CUSTOMIZE.md and walk me through setting up mergatron for
hackingmaterials/my_repo
```

It asks you to choose a mode: <span class="m-c">conservative</span>, <span class="m-n">normal</span>, <span class="m-m">mayhem</span>, <span class="m-u">ultra-mayhem</span>
(<span class="important">private repositories only</span>), or custom.

- A preset mode asks only who maintains the repo, when to sweep, and, in
  modes that scan, when to scan and any guidance for the scan. Each default
  names its mode, e.g. "(<span class="m-m">mayhem</span> default: weekdays at 9am Pacific)". It then
  shows the saved choices and asks whether to change any.
- Custom asks every question.

### By hand

```sh
./setup.sh --repo hackingmaterials/my_repo --mode normal --maintainer @someone
```

| Option | Meaning |
|---|---|
| `--repo OWNER/REPO` | Required. The target repository. |
| `--mode` | <span class="m-c">conservative</span>, <span class="m-n">normal</span>, <span class="m-m">mayhem</span>, or <span class="m-u">ultra-mayhem</span>. |
| `--maintainer @handle` | Who the bot escalates to. Repeat for more; the first is the default contact. |
| `--cron`, `--scan-cron`, `--deps-cron`, `--fix-cron` | When the sweep, the scan, the pip-tools upgrade PR, and the scheduled fix (<span class="m-u">ultra-mayhem</span> only) run: `weekdays`, `daily`, `weekly`, `6h`, `never`, or a cron expression in UTC such as `"30 3 * * 2"`. |
| `--fork-copy on\|off` | `@claude fix` on a fork's PR works on a copy in this repository, whose CI runs the fork's code with its secrets. On by default in <span class="m-u">ultra-mayhem</span>, off elsewhere. |
| `--scheduled-fix on\|off` | <span class="m-u">ultra-mayhem</span> only: fix one labelled issue per scheduled run, unasked. On by default in ultra-mayhem. |
| `--scan-guidance "TEXT"` | Guidance for the scan, e.g. `"only report security problems"`. |
| `--preferences FILE` | Reuse the options saved in a `MY_PREFERENCES.md`. Options also given on the command line win. |

`setup.sh --help` lists the rest. Output goes to `output/REPO/.github/`,
with a `MY_PREFERENCES.md` that records every choice.

To customize further, have your agent follow `CUSTOMIZE.md` (`setup.sh`
prints the prompt), or edit `mergatron_rules.md` and `mergatron.conf`
yourself and list the edits under "Customizations" in `MY_PREFERENCES.md`
so an update can make them again.

## 2. Install

1. Copy `output/REPO/.github/` into the repository's `.github/` and merge
   to `main`. <span class="important">Nothing runs until it is on the default branch.</span> Keep
   `MY_PREFERENCES.md` with the rest.
2. Set the API key: `gh secret set ANTHROPIC_API_KEY -R OWNER/REPO`. To bill
   a Claude subscription instead, set `CLAUDE_CODE_OAUTH_TOKEN` to the token
   `claude setup-token` prints. If both are set, the API key is used.
3. Run `/install-github-app` in Claude Code from the repository, so the bot
   posts as `claude[bot]`. Skip its own workflows.

To choose a model, add `--model <id>` to `claude_args` in the bot's
workflow.

**`review_on_open` and `review_on_push`** (on by default in <span class="m-u">ultra-mayhem</span>)
use the `pull_request_target` trigger, which <span class="important">GitHub blocks on public
repositories</span>. Until it is allowed, each PR open or push starts a run that
fails at startup. To allow it: Settings → Actions → Policies → new policy;
enforcement active (not Evaluate); target
`.github/workflows/mergatron.yml`; under Restrict events allow
`pull_request_target`, `issue_comment`, `schedule`, `workflow_dispatch`,
and `workflow_run`. Private repositories don't need this.

## 3. Update

`MY_PREFERENCES.md` holds every choice, including custom instructions. To
regenerate after mergatron changes, ask your agent:

```markdown
Read CUSTOMIZE.md and update the mergatron files for
hackingmaterials/my_repo from its MY_PREFERENCES.md
```

Or by hand, which reuses the options but not the customizations:

```sh
./setup.sh --preferences path/to/my_repo/.github/MY_PREFERENCES.md
```

To change anything else, ask your agent to customize the existing setup.
