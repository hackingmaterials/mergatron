# mergatron

### Configurable automated code maintenance with claude[bot] and claude code. 


![bot](assets/bot.jpeg)

*pictured above: the mergatron*

### Description
Generate an AI auto-triage/fix/merge configuration for GitHub. The idea is 
that the repos run themselves, exactly as you intend. 

It has three presets which may make it easier to use, these are:

- conservative (bot just reviews)
- normal (bot reviews everything, automerges small things)
- mayhem (bot merges its own code)

Each mode gains capability over the one before it: ${\color{green}\text
{conservative}} 
\rightarrow {\color{yellow}\text{normal}} \rightarrow {\color{red}\text{mayhem}}$

> [!TIP] 
> **All modes are fully adjustable and tunable thru script or agent setup.**



## Step 1: Generate files

<details>
<summary><b>Option A. Generate files entirely with an agent</b></summary>

Run `setup.sh` through your agent, from this directory, for your repo e.g.:

```markdown
Read CUSTOMIZE.md and walk me through setting up mergatron for
hackingmaterials/my_repo
```

</details>

<details>
<summary><b>Option B. Generate manually and refine with an agent/manually</b></summary>

#### Step B1:

Run

```sh
./setup.sh --repo hackingmaterials/my_repo --mode normal --maintainer @someone
```

`setup.sh --help` will tell you more. Important parameters are

- `--repo OWNER/REPO` (required): Example, `hackingmaterials/matminer`.
- `--mode`: A preset list of options and scripts that can be set easily, refined
  later. Values are `conservative`, `normal`, and `mayhem`.
- `--maintainer`: Maintainers the bot tags when it escalates. The first is the
  default; repeat the option to list more.
- `--preferences FILE`: Reuse the options saved in a `MY_PREFERENCES.md` (see
  [Updating later](#updating-later)). Options you also give win.

The files go to `output/REPO/.github/`, with a `MY_PREFERENCES.md` that saves
your choices.

##### Step B2: Customize further

Either:

- have your agent guide you through `CUSTOMIZE.md`, using the prompt `setup.sh`
  prints at the end
- edit `output/REPO/.github/mergatron_rules.md` (and `mergatron.conf` for
  settings) yourself. List your edits under "Customizations" in
  `MY_PREFERENCES.md`, so an update can make them again.

</details>

## Step 2: Put in your repo

Copy the contents of `output/REPO/.github/` into your repo's `.github/` and
merge to `main`. Nothing runs until it's there. Keep `MY_PREFERENCES.md` with
the rest: updates read it.

If the API key isn't set yet: `gh secret set ANTHROPIC_API_KEY -R OWNER/REPO`

To bill a Claude subscription instead, set `CLAUDE_CODE_OAUTH_TOKEN` to the
one-year token `claude setup-token` prints. If both secrets are set, the API key
is used.

To choose a model for either bot, add `--model <id>` to `claude_args` in its
workflow (see "Refine" in `CUSTOMIZE.md`).

Run `/install-github-app` in Claude Code, from your repo, so the bot posts as
`claude[bot]`. Skip its own workflows.

## Updating later

`MY_PREFERENCES.md` saves every choice from setup: the `setup.sh` options, and
under "Customizations", your answers in your own words and each change made to
the files. After
pulling a newer mergatron, reuse it instead of answering again:

```markdown
Read CUSTOMIZE.md and update the mergatron files for
hackingmaterials/my_repo from its MY_PREFERENCES.md
```

Or by hand, which reuses the options but not the customizations:

```sh
./setup.sh --preferences path/to/my_repo/.github/MY_PREFERENCES.md
```

> [!WARNING]
> Copying new files into your repo's `.github/` replaces files with the same
> names, but never removes old ones. If `setup.sh` lists files to delete, delete
> them first, or old and new mergatron files mix. Don't delete the whole
> `.github/`: it has your other files. In `output/`, `setup.sh` handles this
> itself: a rerun moves the old files to `output/REPO/.github.previous/`.

## How does it work?

This configurator creates

1. Workflows for GitHub Actions
2. deterministic gates (scripts) which prevent the agent from doing crazy stuff
   (e.g., merging or committing what the mode doesn't allow).
3. agent behavior in an md file.
4. settings, including the mode, in `mergatron.conf`.

The agent takes code-changing action (merges and commits) through the scripts.
The rest of the agent's behavior, such as when it takes action, how, and what it
says, is set in the `md` file. Change the mode and settings later in
`mergatron.conf`.

# What it can do

Defaults per mode. Adjust in `mergatron.conf`.

## On its own

| | $\color{green}\text{conservative}$ | $\color{yellow}\text{normal}$ | $\color{red}\text{mayhem}$ |
|---|:---:|:---:|:---:|
| PR: review, label, escalate | ✅ | ✅ | ✅ |
| PR: merge (docs) | ❌ | ✅ | ✅ |
| PR: merge (dependency upgrades) | ❌ | ✅ | ✅ |
| PR: merge (small, tested) | ❌ | ✅ | ✅ |
| PR: merge (anything passing CI + review) | ❌ | ❌ | ✅ |
| PR: merge (outside contributors) | ❌ | ✅ | ✅ |
| PR: retry own fixes until CI passes (up to 3 times) | ❌ | ✅ | ✅ |
| PR: merge (own fixes) | ❌ | ❌ | ✅ |
| PR: merge (`pyproject.toml`) | ❌ | ✅ | ✅ |
| PR: merge (`.github/`, not workflows) | ❌ | ❌ | ✅ |
| Issue: close (by merging own fix) | ❌ | ❌ | ✅ |
| Issue: open (weekly scan of the repo, up to 3) | ❌ | ❌ | ✅ |

## Commands

Write access only.

### `@claude <question>`

| | $\color{green}\text{conservative}$ | $\color{yellow}\text{normal}$ | $\color{red}\text{mayhem}$ |
|---|:---:|:---:|:---:|
| PR: answer, review | ✅ | ✅ | ✅ |
| Issue: answer, investigate | ✅ | ✅ | ✅ |

### `@claude fix <request>`

| | $\color{green}\text{conservative}$ | $\color{yellow}\text{normal}$ | $\color{red}\text{mayhem}$ |
|---|:---:|:---:|:---:|
| PR: commit (same repo) | ❌ | ✅ | ✅ |
| PR: commit (fork) | ❌ | ❌ | ❌ |
| Issue: open fix PR | ❌ | draft | ready |

### `@claude sweep`

| | $\color{green}\text{conservative}$ | $\color{yellow}\text{normal}$ | $\color{red}\text{mayhem}$ |
|---|:---:|:---:|:---:|
| PRs: sweep now | ✅ | ✅ | ✅ |

## Never

| | Enforced by |
|---|---|
| PR: merge (failing CI) | script |
| PR: merge (protected files) | script |
| PR: commit (default branch) | script |
| PR: approve | rules |
| PR: close | rules |
| Fix: add dependencies | rules |
| Run code or tests | workflow |
| Obey non-maintainers | workflow |


# Mergatron on its own repo

This repository's bots run its own `main`. `deploy_self.sh` makes the files in
`.github/` again from `.github/MY_PREFERENCES.md`, and the `self-deploy`
workflow runs it on every push to `main` that changes the templates or
`setup.sh`. To change what the bots here may do, edit the options block in
`.github/MY_PREFERENCES.md`.

The workflow needs a `SELF_DEPLOY_TOKEN` secret: a fine-grained personal access
token for this repository with read and write access to Contents and Workflows.
Without it, run `./deploy_self.sh` yourself and commit `.github/`.
