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

| Mode | What the bot does |
|---|---|
| <span class="m-c">conservative</span> | Do code review: comment, label, escalate. Never merges or commits. |
| <span class="m-n">normal</span> | Automerge easy PRs: docs, dependency upgrades, small tested changes. `@claude fix` commits fixes on request. |
| <span class="m-m">mayhem</span> | Automerge anything that passes review and CI, including its own fixes. Scans for problems on a schedule and opens issues. |
| <span class="m-u">ultra-mayhem</span> | Reviews every PR on open and on each push, revisits PRs it acted on last, merges packaging, build, and license changes, adds dependencies in fixes, fixes fork PRs on a copy, fixes labelled issues on a schedule. <span class="important">Private repositories only.</span> |

Most actions applicable to a given mode can be cron-scheduled. `@claude fix` runs on a schedule only in <span class="m-u">ultra-mayhem</span>.

## Commands

There are several commands that mergatron will read from a comment on a PR or issue by anyone with write access. Some can run on schedules as well, with parameters that are defined in `mergatron.conf` and the workflows' `cron` lines (see [Reference](reference.md#commands)), should your mode support it. The most important are:

- **Question**: `@claude <question>` on any issue or PR to get an answer
- **Review**: `@claude review` on any PR to get a code review
- **Fix**: `@claude fix` on any issue to open a PR to fix it, or on a PR to commit a fix to it
- **Sweep**: `@claude sweep` to apply reviews to a tranche (e.g., 5) of existing PRs.
- **Scan**: `@claude scan` to scan the repo for problems claude finds, opening issues.

## How it works

Mergatron is just a bunch of files generated in `.github`, plus a few Github options to enable (such as connecting the Claude[bot] to your repo).

Setup writes five kinds of file into `.github/`:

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
