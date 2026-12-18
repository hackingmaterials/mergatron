---
title: mergatron
---

# mergatron

![the mergatron](assets/bot.jpeg){ .bot }

Configurable automated code maintenance for GitHub with claude[bot] and
Claude Code. mergatron generates the workflows, gate scripts, rules, and
settings that let Claude triage, fix, and merge in your repository, within
limits you set.

- [Setup](setup.md): generate the files, install them, update them later.
- [References to all commands and modes on the references page](reference.md).

## Modes

Each mode adds to the one before it:
<span class="m-c">conservative</span> → <span class="m-n">normal</span> → <span class="m-m">mayhem</span> → <span class="m-u">ultra-mayhem</span>.
Every setting can be changed afterwards in `mergatron.conf`.

| Mode | What the bot does                                                                                                                                                                                                                                                                                       |
|---|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| <span class="m-c">conservative</span> | Reviews PRs: comments, labels, escalates to maintainers. Never merges or commits.                                                                                                                                                                                                                       |
| <span class="m-n">normal</span> | Also merges docs, dependency upgrades, and small tested changes. `@claude fix` commits to PRs and opens draft fix PRs for issues.                                                                                                                                                                       |
| <span class="m-m">mayhem</span> | Also merges anything that passes CI and review, including its own fixes. Scans the repo on a schedule and opens issues.                                                                                                                                                                                 |
| <span class="m-u">ultra-mayhem</span> | Also reviews every PR on open and on each push, revisits PRs it acted on last, merges packaging, build, and license changes, and may add dependencies in fixes. <span class="important">Private repositories only:</span> on a public repository anyone can open a PR and put text in front of the bot. |

## How it works

`setup.sh` writes five kinds of file into `.github/`:

| File | Purpose |
|---|---|
| `workflows/mergatron*.yml` | GitHub Actions workflows that start Claude on a schedule, on `@claude` comments, and on CI results. |
| `mergatron_*.sh` | Gate scripts. They are the bot's only way to merge, commit, comment, label, or open issues, and each refuses what the mode and settings don't allow. |
| `mergatron_rules.md` and the other `*_rules.md` | What the bot should do: when to act, what to check, how to write. |
| `mergatron.conf` | The mode and every setting the gates enforce. |
| `MY_PREFERENCES.md` | <span class="note">Every choice made during setup</span>: the setup options, your answers, and any customizations. Updates regenerate the files from it, so keep it in the repository. To change anything, edit it or ask your agent to customize the existing setup. |

<span class="note">The rules decide what the bot tries; the gates decide what it can do.</span>
A gate refusal cannot be talked around, because the gate is a
deterministic script, not the model.

Mergatron runs on its own repository, deployed from `main`.
