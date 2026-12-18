---
title: Home
hide:
  - navigation
---

<div class="hero" markdown>
<img src="assets/bot.jpeg" alt="the mergatron">
<div markdown>
<h1>mergatron</h1>
<p>Configurable automated code maintenance with claude[bot] and Claude Code.</p>
<p class="caption">pictured: the mergatron</p>
</div>
</div>

Generate an AI auto-triage, fix, and merge configuration for GitHub. The idea
is that the repos run themselves, exactly as you intend.

## Modes

Four presets make it easier to use:

<div class="mode-cards" markdown>
<div class="c" markdown>
<span class="mode conservative">conservative</span>

The bot just reviews.
</div>
<div class="n" markdown>
<span class="mode normal">normal</span>

The bot reviews everything and automerges small things.
</div>
<div class="m" markdown>
<span class="mode mayhem">mayhem</span>

The bot merges its own code.
</div>
<div class="u" markdown>
<span class="mode ultra">ultra-mayhem</span>

Everything it can: mayhem, plus reviews on every PR open and push,
revisits, and fewer protected files. **Private repos only.**
</div>
</div>

!!! danger "Ultra-mayhem is for private repositories only"
    <span class="mode ultra">ultra-mayhem</span> turns on everything the bot
    can do: it reviews every PR the moment it opens and on each push,
    including PRs from strangers, merges packaging, build, and license
    changes, and adds dependencies in its fixes. On a public repository
    anyone can open a PR and put text in front of the bot. Use
    <span class="mode mayhem">mayhem</span> or below there.

Each mode gains capability over the one before it:

<div class="modes-line" markdown>
<span class="mode conservative">conservative</span> →
<span class="mode normal">normal</span> →
<span class="mode mayhem">mayhem</span> →
<span class="mode ultra">ultra-mayhem</span>
</div>

!!! tip
    **All modes are fully adjustable and tunable through the script or agent
    setup.**

Mergatron auto-runs and auto-deploys on its own repo.

[Set it up :material-arrow-right:](setup.md){ .md-button .md-button--primary }
[What it can do](reference.md){ .md-button }

## How does it work?

This configurator creates:

1. Workflows for GitHub Actions.
2. Deterministic gates (scripts) which prevent the agent from doing crazy
   stuff (e.g., merging or committing what the mode doesn't allow).
3. Agent behavior in an `md` file.
4. Settings, including the mode, in `mergatron.conf`.

The agent takes code-changing action (merges and commits) through the
scripts. The rest of the agent's behavior, such as when it takes action, how,
and what it says, is set in the `md` file. Change the mode and settings later
in `mergatron.conf`.
