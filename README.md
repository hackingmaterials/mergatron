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

Mergatron auto-runs and auto-deploys on its own repo.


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

## Annoyance factor

When the bot acts on PRs without being asked. Pick any with
`--annoyance`, e.g. `--annoyance cron,open`, or `all`, or `none`. The same
in every mode.

| | Default |
|---|:---:|
| `cron`: sweep open PRs on a schedule | ✅ |
| `open`: review a PR as soon as it opens | ❌ |
| `push`: review a PR again on each push to it | ❌ |
| `revisit`: go back to PRs it touched last | ❌ |

> [!WARNING]
> On public repos, GitHub blocks runs on push or new PR until an Actions policy allows them.

### `open` and `push` on public repos

GitHub blocks the trigger they use (`pull_request_target`) on public
repositories. Until you allow it, opening or pushing to a PR starts a run
that fails at startup. `cron`, `revisit`, and `@claude` still work.

To allow it: Settings → Actions → Policies, add an event policy that allows
`pull_request_target`. [GitHub's docs](https://gh.io/securely-using-pull_request_target).

Private repositories don't need this.

## Commands

Write access only. The command is the word right after the comment's first
`@claude`. Each command runs exactly one action, and the bot does nothing
by itself that a command can't also start:

| Command | Also runs by itself when |
|---|---|
| `@claude sweep` | the schedule comes (`cron`) |
| `@claude review` | a PR opens or gets commits (`open`, `push`); CI passes on the bot's PR |
| `@claude fix` | CI fails on the bot's PR (up to `autofix_retries`) |
| `@claude scan` | the scan schedule comes |
| `@claude <question>` | never |

### `@claude <question>`

Answers only: no labels, reviews, or merges.

| | $\color{green}\text{conservative}$ | $\color{yellow}\text{normal}$ | $\color{red}\text{mayhem}$ |
|---|:---:|:---:|:---:|
| PR: answer | ✅ | ✅ | ✅ |
| Issue: answer, investigate | ✅ | ✅ | ✅ |

### `@claude review`

| | $\color{green}\text{conservative}$ | $\color{yellow}\text{normal}$ | $\color{red}\text{mayhem}$ |
|---|:---:|:---:|:---:|
| PR: review now, as a sweep would | ✅ | ✅ | ✅ |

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

### `@claude scan <focus>`

| | $\color{green}\text{conservative}$ | $\color{yellow}\text{normal}$ | $\color{red}\text{mayhem}$ |
|---|:---:|:---:|:---:|
| Repo: scan now, open issues | ❌ | ❌ | ✅ |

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


