---
hide:
  - navigation
title: Setup
---

# Setup

## Step 1: Generate files

=== "Option A: with an agent"

    Run `setup.sh` through your agent, from the mergatron directory, for your
    repo, e.g.:

    ```markdown
    Read CUSTOMIZE.md and walk me through setting up mergatron for
    hackingmaterials/my_repo
    ```

    The agent asks you to pick a mode: conservative, normal, mayhem,
    ultra-mayhem (private repos only), or **custom**.

    - **A preset mode** asks only the essentials: who maintains the repo,
      when to sweep, and, in modes that scan, when to scan and any guidance
      for the scan. Each default names its mode, e.g. *(mayhem default:
      weekdays at 9am Pacific)*. Then it shows your saved choices and asks
      if you want to change any.
    - **Custom** walks you through every question.

    Every choice is saved in `.github/MY_PREFERENCES.md`. To change
    anything later, ask your agent to customize the existing setup.

=== "Option B: by hand, then refine"

    **B1. Run**

    ```sh
    ./setup.sh --repo hackingmaterials/my_repo --mode normal --maintainer @someone
    ```

    `setup.sh --help` tells you more. Important parameters are:

    - `--repo OWNER/REPO` (required): for example, `hackingmaterials/matminer`.
    - `--mode`: a preset list of options and scripts that can be set easily,
      refined later. Values are `conservative`, `normal`, `mayhem`, and
      `ultra-mayhem`. Use `ultra-mayhem` only on private repositories.
    - `--maintainer`: maintainers the bot tags when it escalates. The first is
      the default; repeat the option to list more.
    - `--cron`, `--scan-cron`, `--deps-cron`: when the sweep, the scan, and
      the pip-tools upgrade PR run: `weekdays`, `daily`, `weekly`, `6h`,
      `never`, or any cron expression in UTC, such as `"30 3 * * 2"`.
    - `--scan-guidance "TEXT"`: guidance for the scan, e.g. `"only report
      security problems"`.
    - `--preferences FILE`: reuse the options saved in a `MY_PREFERENCES.md`
      (see [Step 3](#step-3-update-later-with-repo-specific-preferences)).
      Options you also give win.

    The files go to `output/REPO/.github/`, with a `MY_PREFERENCES.md` that
    saves your choices.

    **B2. Customize further.** Either:

    - have your agent guide you through `CUSTOMIZE.md`, using the prompt
      `setup.sh` prints at the end, or
    - edit `output/REPO/.github/mergatron_rules.md` (and `mergatron.conf` for
      settings) yourself. List your edits under "Customizations" in
      `MY_PREFERENCES.md`, so an update can make them again.

## Step 2: Put in your repo

Copy the contents of `output/REPO/.github/` into your repo's `.github/` and
merge to `main`. Nothing runs until it's there. Keep `MY_PREFERENCES.md` with
the rest: updates read it.

If the API key isn't set yet:

```sh
gh secret set ANTHROPIC_API_KEY -R OWNER/REPO
```

To bill a Claude subscription instead, set `CLAUDE_CODE_OAUTH_TOKEN` to the
one-year token `claude setup-token` prints. If both secrets are set, the API
key is used.

To choose a model for either bot, add `--model <id>` to `claude_args` in its
workflow (see "Refine" in `CUSTOMIZE.md`).

Run `/install-github-app` in Claude Code, from your repo, so the bot posts as
`claude[bot]`. Skip its own workflows.

!!! warning "Reviews on PR open and push need a GitHub setting"
    `review_on_open` and `review_on_push` (on by default in
    <span class="mode ultra">ultra-mayhem</span>) use the
    `pull_request_target` trigger, which GitHub blocks on public repositories.
    Until you allow it, each PR open or push starts a run that fails at
    startup. In the repo: **Settings → Actions → Policies → new policy**. Set
    it to active (not Evaluate), target `.github/workflows/mergatron.yml`, and
    under **Restrict events** allow `pull_request_target`, along with
    `issue_comment`, `schedule`, `workflow_dispatch`, and `workflow_run`.
    Private repositories don't need this.

## Step 3: Update later with repo-specific preferences

`MY_PREFERENCES.md` saves your preferences during setup, including custom
instructions.

Agents read:

```markdown
Read CUSTOMIZE.md and update the mergatron files for
hackingmaterials/my_repo from its MY_PREFERENCES.md
```

Or by hand, which reuses the options but not the customizations:

```sh
./setup.sh --preferences path/to/my_repo/.github/MY_PREFERENCES.md
```
