# Customizing mergatron for a repository

Instructions for an agent, working in the mergatron directory.
You are given a repository, `OWNER/REPO`, and possibly a mode. `setup.sh`
does the mechanical part: it writes the files for the mode, with working
defaults, to `output/REPO/.github/`. You do the part that needs judgment:
filling in what's specific to this repo, in those output files. The person
copies the folder into their repo afterwards.

REPO below is the part of `OWNER/REPO` after the slash.

**First, look for saved preferences, and ask the person about them.** Every
setup saves the choices made in a `MY_PREFERENCES.md`, so a later update
doesn't ask them again. Always check the repo's own copy, even if `output/`
has one: the repo's copy is the one in use, and `output/` may hold an older
run's. A 404 means the repo has none:

`gh api -H "Accept: application/vnd.github.raw" repos/OWNER/REPO/contents/.github/MY_PREFERENCES.md`

Repos set up before `MY_PREFERENCES.md` existed have mergatron files
without one. List the repo's `.github/` and look for `mergatron.conf`, or
`autotriage.conf` from before the rename:

`gh api repos/OWNER/REPO/contents/.github --jq '.[].name'`

Then ask the person. This is always your first question, alone in its
message, unless they asked to update or already named the file to use. Say
what you found, and ask the question for it:

| You found | Ask |
|---|---|
| The repo's `MY_PREFERENCES.md` | OWNER/REPO has a `MY_PREFERENCES.md` from an earlier mergatron setup. Do you want to start from it, or start fresh? |
| Mergatron files, but no `MY_PREFERENCES.md` | OWNER/REPO already has mergatron files, but no `MY_PREFERENCES.md`. Do you have one for it somewhere else, e.g. on another branch or on your computer? If not, I'll offer the settings it uses now as the defaults. |
| Neither, or you couldn't read the repo | I found no earlier mergatron setup in OWNER/REPO. Do you have a `MY_PREFERENCES.md`, or other mergatron files for it, somewhere else that I should start from? |

Then:
- **If the person asked to update, or wants to start from a
  `MY_PREFERENCES.md`,** follow "Update from saved preferences" below. Use
  the file they name, else the repo's copy, else
  `output/REPO/.github/MY_PREFERENCES.md`. But if they say they already
  ran `setup.sh`, use the one in `output/REPO/.github/`: it is the newer
  one.
- **If the repo has mergatron files, and there is no `MY_PREFERENCES.md`
  for it anywhere,** read its `.github/mergatron.conf` and the `cron` line
  of its `.github/workflows/mergatron.yml`. Then go on as for a new setup:
  ask every question, and offer what the repo uses now as each default.
  Say when a default comes from there.
- **Otherwise,** check for existing output. Don't ask any question that
  "Customizations" in `output/REPO/.github/MY_PREFERENCES.md` already
  answers.

## Walk the person through it

This is mandatory, however you were asked ("set up", "walk me through",
"just do it"), and also when the files already exist.

- **One question per message.** Ask it, then stop and wait for the answer
  before you ask the next. Never put two questions in one message, and
  never give the person a list or a table of questions to answer.
- **The question tables in this file are your script, not a form.** Never
  show the person the table of questions 0-7 or the settings tables. Ask
  each row as its own question, in order, with its default.
- **The person sees a table only where this file says to show one:** the
  mode table, the table of who can trigger the bot, and the two style
  tables. Each comes with one question.
- **Ask every question on the chosen path, and no others.** A preset mode
  (conservative, normal, mayhem, ultra-mayhem) takes the quick path: only
  the few questions in "The quick path" below. Custom takes the full path:
  every question in this step. The full path is the whole question set;
  the quick path is a subset of it, and the mode answers the rest. Don't
  skip a question on the path because you think you know the answer,
  because you found it in the repo, or because the person seems in a
  hurry. Only the person skips questions: with saved preferences that
  already answer them, or by telling you to stop asking. Then use the
  defaults for the rest, and say which those are.
- **Name whose default it is.** On the quick path, show every default as
  the chosen mode's, e.g. "(mayhem default: weekdays at 9am Pacific)" or
  "(normal default: no)", never a bare "default". On the full path, show
  them as normal's, which custom starts from, e.g. "(normal default:
  yes)".
- **Don't run `setup.sh` or edit the files until the questions are done,**
  except in "Update from saved preferences", which makes the files first.
- **Keep what the person says, word for word.** You record their answers
  in their exact words (step 5), so don't reword them in your head as you
  go.

**Then, check for existing output.** Look for `output/REPO/.github/`.
- **If it exists,** those are the files to customize. Don't run `setup.sh`
  again unless step 2 says to.
  1. Read the mode and settings in `output/REPO/.github/mergatron.conf`,
     and the `cron` line in `output/REPO/.github/workflows/mergatron.yml`.
  2. Show the table from step 1, and say which mode and settings the files
     use.
  3. Ask whether to keep that mode or pick another, or custom, as step 1
     says, then ask the questions on that path, skipping any the files
     already answer the way the person wants.
  4. Make any changes the person asks for by editing those files (step 4),
     or rerun `setup.sh` where step 4 says to, and record them (step 5).
  5. Go on to step 3 on the full path, or step 5 on the quick path.
- **If it doesn't exist,** start at step 1.

Ground rules:
- Only write under `output/`. Gather facts about the target repo read-only:
  don't push, open PRs, comment, create labels or secrets, or change its
  settings unless the person asks.
- The steps `setup.sh` lists under "To install" and "Anthropic API key" are
  the person's to do: setting secrets, installing the Claude GitHub App, and
  changing repo settings. Show them the steps and links; don't run them.
  Never ask the person to paste an API key or token into the chat.
- Base every filled-in value on evidence (files, settings, PR and issue
  history), and record it in the report. Never guess a maintainer handle.
- When unsure, choose the more restrictive option and list it under
  "Questions for you" in the report.
- Record every answer, in the person's exact words, and every change you
  make to the generated files under "Customizations" in
  `output/REPO/.github/MY_PREFERENCES.md` (step 5). An update makes them
  again from there. Never record as the person's something they didn't
  say.
- Make new files only with `setup.sh`, and never delete `output/REPO/` or
  its `.github/` yourself. A rerun moves the last run's `.github/` to
  `.github.previous/` (replacing any older one) and writes a fresh one, so
  old and new files never mix in `output/`. Deleting it instead loses that
  copy and its `MY_PREFERENCES.md`.
- Old and new files do mix in the repo: copying into its `.github/`
  replaces files with the same names but never removes any. When
  `setup.sh` lists files to delete from the repo, put that step in your
  report. Never tell the person to delete the repo's whole `.github/`: it
  holds their other workflows and files.

## Update from saved preferences

Use this to make new files for a repo that was set up before, e.g. after
mergatron changed, without asking the person again.

1. **Make the files.** Skip this if the person already ran
   `setup.sh --preferences`. Otherwise, if you chose the repo's copy, save
   all of it:
   `mkdir -p output/REPO && gh api -H "Accept: application/vnd.github.raw" repos/OWNER/REPO/contents/.github/MY_PREFERENCES.md > output/REPO/MY_PREFERENCES.md`
   Then run `./setup.sh --preferences FILE` on the file you chose. Never
   swap in another copy because it looks the same: every copy starts with
   the same text, and they differ further down. Add an option only for
   something the person wants to change: options given win over the file.
   `setup.sh` reads the file before it moves anything, so
   `output/REPO/.github/MY_PREFERENCES.md` itself works too. It reuses the
   setup options and copies "Customizations" into the new
   `MY_PREFERENCES.md`.
2. **See what changed.** The old file names the commit that made it. If
   this checkout has that commit, this shows what changed since:
   `git diff COMMIT -- github-template/ setup.sh CUSTOMIZE.md`
3. **Make the customizations again.** Make each change listed under
   "Customizations" in the new files in `output/REPO/.github/`. If its
   section moved, put it where it fits now. If it no longer applies, e.g.
   the new files already do it, leave it out and say so in the report.
4. **Ask only what's new.** Ask only the questions from step 1 that
   "Customizations" doesn't answer, e.g. ones added since, one per
   message. Don't read the
   repo for auto-adjust again unless the person asks.
5. **Record, check, and report** (step 5). In the report, list what you
   made again, what you left out and why, any new answers, and the files
   `setup.sh` said to delete from the repo.

## 1. Pick the mode and settings

Always start this step by showing the person this table and the note
under it, word for word. Do this even if they already named a mode.

> | | conservative | normal | mayhem | ultra-mayhem |
> |---|---|---|---|---|
> | Review PRs: comment, label, escalate | yes | yes | yes | yes |
> | Review each PR as it opens and on each push (needs a GitHub setting on public repos) | no | no | no | yes |
> | Merge docs, dependency upgrades, small changes with tests | no | yes | yes | yes |
> | Merge anything that passes CI and review | no | no | yes | yes |
> | "@claude fix" on an issue opens a PR | no | yes, a draft | yes, ready | yes, ready |
> | "@claude fix" on a PR commits to it | no | yes | yes | yes |
> | Retry its own fix PRs until CI passes (up to 3 times), then hand them to a maintainer | no | yes | yes | yes |
> | Merge its own fixes | no | no | yes | yes |
> | Scan the repo weekly and open issues for problems it finds | no | no | yes | yes |
> | Revisit PRs where its own comment is the latest | no | no | no | yes |
> | Merge packaging, build, and license files (`setup.py`, `Dockerfile*`, `LICENSE*`, ...) | no | no | no | yes |
> | Add dependencies when a fix needs them | no | no | no | yes |
> | Fix issues unasked, on a schedule: ones the scan opened or a maintainer labelled "bot fix" | no | no | no | yes |
> | Fix fork PRs on a copy in this repo, whose CI runs the fork's code with its secrets | no | no | no | yes |
> | Always escalate security and cost risks, protected files, domain risk areas | yes | yes | yes | yes |
>
> **Use ultra-mayhem only on private repositories.**
>
> **Or choose custom** to answer every question yourself, starting from
> normal.
>
> **You can adjust any of this later.** Switch modes by editing the `mode`
> line in `.github/mergatron.conf`. Change single behaviors with the other
> lines in that file, e.g. how many PRs each sweep handles, whether
> maintainers can tag "@claude", which kinds of PR merge, turning off
> "@claude fix", or protecting more files. Change how often the bot sweeps
> with the `cron` line in `.github/workflows/mergatron.yml`. Conservative
> mode always wins: it stops every merge and commit.

If the person named a mode, say which column applies and carry on.
Otherwise ask which they want. Offer conservative, normal, mayhem,
ultra-mayhem (on a private repository only), and custom, and mark one as
recommended. If you ask with a multiple-choice tool, give exactly those
five options (four on a public repository). Recommend one this way:
- **Recommend conservative** if any of these hold:
  - merging deploys or publishes with no further human step;
  - it is a running service, or touches production data or credentials;
  - many projects or a public database depend on its outputs;
  - CI doesn't run tests on PRs, or the default branch's CI is red;
  - no human has merged anything in 12 months.
- **Otherwise recommend normal.**
- **Mayhem** is always available. Offer it like the others.
- **Ultra-mayhem** turns on everything the bot can do. Offer it only if
  the repository is private (check with `gh repo view OWNER/REPO --json
  visibility`). On a public repository don't offer it; if the person asks
  for it anyway, say it is for private repositories only, because anyone
  can open a PR there and put text in front of the bot, and ask them to
  confirm before using it.

### The quick path: a preset mode

With conservative, normal, mayhem, or ultra-mayhem, ask only these, one
per message, in order, each with the chosen mode's default named as such:

1. **Maintainers:** who the bot escalates to, and who else maintains the
   repo, as "Maintainers" below says, unless the person already named them
   (MODE default: the person running this, `gh api user --jq .login`).
2. **Sweep schedule:** how often the bot sweeps open PRs, with the choices
   in the first settings table below (MODE default: weekdays at 9am
   Pacific).
3. **Scan schedule**, only in mayhem and ultra-mayhem, which scan: how
   often the bot scans the repo for issues, with the choices in the second
   settings table below (MODE default: weekly, Mondays at 9am Pacific).
4. **Scan guidance**, only in mayhem and ultra-mayhem: the scan guidance
   question below (MODE default: none).
5. **Fix schedule**, only in ultra-mayhem: how often the bot fixes one
   labelled issue unasked, with the same choices as the sweep, or never
   (ultra-mayhem default: weekdays at 9am Pacific). Pass it as
   `--fix-cron`; for never, pass `--scheduled-fix off`.

Skip everything else in this step: questions 0-7, the other settings,
auto-adjust (treat it as no), the style questions, and the custom
guidance. In step 2, pass only `--mode`, `--maintainer`, `--cron`, and in
a mode that scans, `--scan-cron` and `--scan-guidance` if they gave
guidance, and in ultra-mayhem, `--fix-cron` or `--scheduled-fix off`. Skip step 3.

Then, after `setup.sh` runs, show the person the "Setup options" block of
`output/REPO/.github/MY_PREFERENCES.md` and ask:

> These are all your setup choices, saved in `MY_PREFERENCES.md`. Do you
> want to change any of them? (MODE default: no)

If yes, edit those lines and rerun `./setup.sh --preferences
output/REPO/.github/MY_PREFERENCES.md`. Then go on to step 5.

### The full path: custom

With custom, ask every question below, in order: questions 0-7, the
settings, the scan guidance (if 7 is yes), auto-adjust, the maintainers,
the style questions, and the custom guidance. Start from normal: pass
`--mode normal`, or `--mode conservative` if every one of 1-6 is no, and
show each default as normal's.

Then ask these questions **one at a time**, in order. Each is yes or no,
except 0b, where the person picks any of four choices; offer the chosen
mode's answer as the default. The table shows conservative / normal /
mayhem; ultra-mayhem's answers are mayhem's, except 0b. Skip 0a and 0b if
0 is no, and 5a and 5b if 5 is no. The comment-only questions (0, 0a, 0b)
come before the ones that merge or change code (1-6), and the scan (7)
comes last.

| # | Question | conservative / normal / mayhem |
|---|---|---|
| 0 | Should Claude review PRs: comment, label, and escalate to maintainers? | yes / yes / yes |
| 0a | Should maintainers be able to tag "@claude" on issues and PRs for answers, investigations, and reviews? Claude only replies with a comment. This is separate from "@claude fix" (questions 4 and 5), which changes code. | yes / yes / yes |
| 0b | When should Claude act on PRs without being asked? Ask it as "Acting unasked" below says. | schedule only / schedule only / schedule only (ultra-mayhem: schedule, opens, push) |
| 1 | Should Claude auto-merge dependency upgrades? | no / yes / yes |
| 2 | Should Claude auto-merge trivial doc updates and typo fixes? | no / yes / yes |
| 3 | Should Claude auto-merge PRs that pass CI and follow the code guidance (tests included, nothing risky, no protected files like CI workflows)? | no / yes / yes |
| 4 | Should Claude commit fixes to PRs failing CI or the code guidance, when a maintainer asks ("@claude fix" on the PR)? | no / yes / yes |
| 4a | On a PR from a fork, which the bot can't push to: should "@claude fix" copy the PR to a branch in this repo and fix it there, as a new PR that links back? The copy's CI runs the fork's code with this repo's secrets, so say yes only for a private repo or trusted contributors. Skip if 4 is no. Pass it as `--fork-copy on` or `off`. | no / no / no (ultra-mayhem: yes) |
| 5 | Should Claude open PRs fixing issues, when a maintainer asks ("@claude fix" on the issue)? | no / yes / yes |
| 5a | Should Claude merge its own issue-fix PRs once CI passes? | no / no / yes |
| 5b | Should Claude retry its own issue-fix PRs when CI fails? It fixes the PR again, up to 3 times, until CI passes, then merges it (if 5a is yes) or hands it to the maintainer who asked. Each retry is another Claude run. | no / yes / yes |
| 6 | Should Claude be able to merge and commit changes to `.github/`, such as issue templates and Dependabot config? Workflows and Claude's own rules and settings stay protected either way. | no / no / yes |
| 7 | Should Claude read the whole repo on a schedule and open issues for real problems it finds: bugs, security problems, and docs that contradict the code? It opens at most 3 per scan, labeled "found by bot", and doesn't fix them by itself; a maintainer can comment "@claude fix" on one. Each scan is one Claude run. | no / no / yes |

**Acting unasked (0b).** Ask this as one question where the person can
pick several choices, or none. If you ask with a multiple-choice tool, make
it multi-select, with exactly these four choices; otherwise show them as
this list and ask which ones they want:

> When should Claude act on PRs without being asked?
> Pick any, or none.
>
> - **On a schedule.** It sweeps the open PRs, e.g. every weekday.
> - **When a PR opens.** It reviews each new PR at once, and each draft
>   when it is marked ready.
> - **On each push to a PR.** It reviews a PR again every time commits are
>   pushed to it.
> - **Again on PRs it touched last.** On a sweep, it goes back to PRs where
>   its own comment is the latest thing: it acts on what changed since,
>   such as CI finishing, or reminds whoever the PR waits on. Otherwise it
>   skips those PRs until someone else does something.

The default is the schedule only, in every mode but ultra-mayhem, whose
default adds "opens", "push", and "touched last". With none, Claude acts only when a
maintainer tags it or runs the workflow by hand. When you ask, also say:
- Each review is a Claude run. With "opens" or "push", anyone who can open
  a PR starts one; someone without write access who has more than 3 open
  PRs waits for the sweep.
- "Opens" and "push" need the `pull_request_target` trigger, which GitHub
  blocks on public repositories. If the repo is public and they pick
  either, tell them they must allow it, and how: in the repo, Settings →
  Actions → Policies → new policy; set it to active (not Evaluate), target
  `.github/workflows/mergatron.yml`, and under Restrict events allow
  `pull_request_target`. Until then each PR open or push starts a run that
  fails at startup. Offer to wait while they do it, and check with
  `gh api repos/OWNER/REPO/actions/policies/ID` that the policy's `rules`
  list isn't empty. `setup.sh` lists the step too.

Pass the answer to `setup.sh` as one option per choice: without the
schedule, `--cron never`; with "opens", `--review-on-open on`; with "push",
`--review-on-push on`; with "touched last", `--revisit on`. In ultra-mayhem,
pass `--review-on-open off`, `--review-on-push off`, or `--revisit off` for
the ones they don't pick. The others are off by default.

Merging a PR after Claude commits to it (4) follows the answer to 3.
If the mode is conservative and any of 1-6 is yes, switch to normal and
say why: conservative never merges or commits. The scan (7) only opens
issues, so it works in every mode.

Pass the answer to 0a to `setup.sh` as `--mentions on` or `--mentions off`,
the answer to 5b as `--autofix-retries 3` or `--autofix-retries 0`, the
answer to 6 as `--edit-github yes` or `--edit-github no`, and the answer to
7 as `--scan on` or `--scan off`. If the person wants a different number of
retries, pass that number.

Then ask about two settings, one per message, offering the defaults. Ask
how often it sweeps only if 0b has the schedule. If 0 is no, skip them:
the bot then never acts on PRs by itself and ignores mentions
(`--cron never --mentions off`); only "@claude fix" works.

| Setting | Choices | Default | `setup.sh` option |
|---|---|---|---|
| How often the bot sweeps open PRs | Weekdays, daily, weekly, every 6 hours, or a custom time | Weekdays at 9am Pacific | `--cron weekdays\|daily\|weekly\|6h\|"<cron>"` |
| How many PRs each sweep may act on | Any whole number | 5; 10 for repos with dozens of open PRs; 3 if dormant | `--max-prs N` |

For a custom time, ask when in plain words ("Tuesdays at 2pm Eastern"),
turn it into a 5-field cron expression in UTC, say the expression and what
it means back to the person, and pass it quoted. GitHub may start
scheduled runs late, and skips them in repositories with no activity for
60 days.

If 7 is yes, also ask about these two, one per message, whatever the
answer to 0:

| Setting | Choices | Default | `setup.sh` option |
|---|---|---|---|
| How often the bot scans the repo for issues | Weekly, daily, weekdays, every 6 hours, a custom time, or never (only when run by hand) | Weekly, Mondays at 9am Pacific | `--scan-cron weekly\|daily\|weekdays\|6h\|"<cron>"\|never` |
| How many issues each scan may open | Any whole number above 0 | 3 | `--max-issues N` |

If 7 is yes (or, on the quick path, the mode scans), also ask the scan
guidance question, as an open question:

> Any guidance for the scan? For example, what to report or skip ("only
> report security problems"), or how to suggest fixes in the issues it
> opens ("always include a suggested patch"). Say "none" to use the
> standard rules: bugs, security problems, docs that contradict the code,
> and tests that can't catch a bug, with a fix when it is clear.

Pass it to `setup.sh` as `--scan-guidance "<their words>"`, on one line,
in their own words. It goes into `mergatron_scan_rules.md` and is saved
in `MY_PREFERENCES.md`.

If the repo uses pip-tools (`--pip-tools`, see step 2), also ask how often
the dependency upgrade PR opens: weekly (Mondays at 8:00 UTC), daily,
weekdays, a custom time, or never (only when run by hand). Pass it as
`--deps-cron`.

Then ask this, word for word, as yes or no, with no as the default:

> Auto-adjust setup based on agent reading the target repo? The agent
> would read the repo's code, docs, workflows, merged PRs, and closed
> issues, and tune the setup to them: who maintains what, risk areas,
> protected files, and contribution rules. (@ardunn strong recommendation:
> no)

- **If no,** don't read the target repo to change the setup. Skip
  "Gather facts" and the fill-ins in step 3, and leave every default in
  `mergatron_rules.md` and `mergatron.conf` as `setup.sh` wrote it. Use
  only maintainer handles the person gives; if they give none, leave out
  `--maintainer` so `setup.sh` uses its default. Still ask the style
  questions.
- **If yes,** follow every step below.

**Maintainers.** Then always ask who the bot escalates to, and who else
maintains the repo, unless the person already named maintainers. First show this, word for word, so the person knows the list doesn't
decide who can use the bot:

> The handles you give are who the bot escalates to and @-mentions. They
> don't decide who can trigger it: anyone with write or admin access to
> the repo can tag "@claude" or ask for "@claude fix". GitHub checks this
> each time someone comments.
>
> | Repo role | Can trigger the bot? |
> |---|---|
> | Admin, including org owners | yes |
> | Maintain (reported as `write`) | yes |
> | Write | yes |
> | Triage (reported as `read`) | no |
> | Read, outside contributors, the public | no |
> | Bots | no |
>
> Access through a team counts the same as direct access.

Offer a default and accept "keep the default":
- **If no to auto-adjust:** the person running this
  (`gh api user --jq .login`), which is what `setup.sh` uses without
  `--maintainer`.
- **If yes:** the person who merged the most of others' PRs in the last 12
  months, with the next few as other maintainers (see `--maintainer` in
  step 2). Show the counts you based this on.

Pass each handle they confirm as `--maintainer` in step 2, the escalation
contact first.

### The style questions: comment style, then code style

On the full path, always ask these, even when the files already exist or
the person seems in a hurry. They are two
questions, each in its own message with its table of defaults. First:

> Next question: comment style. This is how the bot writes its reviews
> and replies on PRs and issues. The defaults are below. Tell me what to
> change, or say "keep the defaults".

**Comment style**

| Topic | Default |
|---|---|
| Tone | Concise and friendly |
| Length | Bottom line only, if possible. Then bullets of 10 words max. Then one collapsed section, only if necessary |
| Contributors | Assume many are first-time contributors |
| Language | ASD-STE100 Simplified Technical English; spelling matches the repo's docs |
| Callouts | GitHub alerts ([!IMPORTANT] and similar) for must-read points |
| Formulas and code | Formulas in LaTeX; code in fenced blocks |
| Emoji | None |
| Sign-off | None, except any wording the AI policy requires |
| Terms to use or avoid | The repo's own names for its parts, e.g. what it calls its plug-ins |
| Anything maintainers dislike in bot comments | Nothing listed |

Then, after they answer, the second. If "@claude fix" is off for both
issues and PRs, the bot never writes code: skip this question.

> Next question: code style. This is how the bot writes the code in its
> "@claude fix" changes. The defaults are below. Tell me what to change,
> or say "keep the defaults".

**Code style** (only for "@claude fix")

| Topic | Default |
|---|---|
| Size | The smallest change that fixes the issue; on a PR, only what was asked |
| Tests | A regression test for each issue fix, in the repo's test layout |
| Dependencies | Never added or upgraded |
| Formatting, naming, docstrings, type hints, comments | Nothing listed |
| Anything maintainers dislike in bot code | Nothing listed |

Step 3 says where the answers go.

### The final question: custom guidance

On the full path, always end with this one, as an open question, not
multiple choice, even when the person answered no to auto-adjust, the
files already exist, or the person seems in a hurry. It is the person's
chance to add what no other question covers. On the quick path, skip it:
they can ask for it later, as the report says.

> Last question: is there anything specific to this repo you want the bots
> to do or watch for? For example:
>
> - Extra scrutiny for some kind of PR, and what to check, e.g. "check
>   benchmark submissions for data leakage".
> - Files or areas that always need a human.
> - Rules contributors must follow.
> - Who to tag for certain areas.
> - Anything the bots must never do.
>
> Describe it in your own words, or say "nothing".

If they give guidance, ask follow-up questions only where you can't write
it as clear rules otherwise. Step 3 says where the answers go.

Stop instead if the repo is archived, a fork, or a template, or its or its
organization's AI policy forbids AI bots.

## 2. Run setup.sh

In this directory:

```sh
./setup.sh --repo OWNER/REPO --mode MODE --maintainer @DEFAULT \
  --cron WHEN --revisit on|off --review-on-open on|off \
  --review-on-push on|off --max-prs N --mentions on|off \
  --autofix-retries N \
  --edit-github yes|no --scan on|off --scan-cron WHEN --max-issues N \
  --scan-guidance "TEXT" --deps-cron WHEN --fork-copy on|off
```

Add these as needed:
- **`--ci-workflow NAME`, repeated.** Only if `setup.sh` says it found no
  CI workflows (it looks them up with `gh`, which needs access to the
  repo). NAME is the `name:` line of each workflow file that tests PRs.
  Without any, retries (5b) are off.
- **`--maintainer @HANDLE`, repeated.** The handles the person confirmed
  in step 1. The first is who the bot escalates to; with auto-adjust, the
  default is the person who merged the most of others' PRs in the last 12
  months. The rest are other maintainers. Only list people with write
  access (`gh api repos/OWNER/REPO/collaborators/HANDLE/permission`). If
  the person answered no to auto-adjust, use only the handles they give.
- **`--pip-tools`** only if the repo keeps pip-tools lock files in
  `requirements/`.
- **`--allow-no-ci`** if the repo has no CI at all and the person still
  wants the bot to merge, on its own review. It has no effect once the repo
  has any CI.

Only run `setup.sh` when there is no output yet, or to switch between
conservative and the other modes, or to or from ultra-mayhem. Those
switches change which files exist or which triggers the workflow has;
normal to mayhem and back is just the `mode` line.
To rerun it, pass `--preferences output/REPO/.github/MY_PREFERENCES.md`
and only the options that change: it keeps the rest, and the
"Customizations" record. Then make those customizations again, as in
"Update from saved preferences", step 3. The rerun moves the old folder to
`output/REPO/.github.previous/`, where you can check what you made before.

Then write the answers to questions 1-5a into
`output/REPO/.github/mergatron.conf`, so the file says exactly what was
chosen. On the quick path, leave the file as `setup.sh` wrote it. `setup.sh` already wrote 5b as `autofix_retries`, together with
the workflow triggers retries need; don't change that line by hand.

| Answer | Line |
|---|---|
| 1, 2, 3 | `merge = deps`, `merge = docs`, `merge = tested`: one line per yes. In mayhem, also `merge = reviewed`. If all are no, `merge = none`. |
| 4 | `autofix_prs = on` or `off` |
| 5 | `autofix_issues = on` or `off` |
| 5a | `merge_own_fixes = yes` or `no` |

`pyproject.toml` is protected unless the mode is mayhem or the answer to 5
is yes. `setup.sh` removes `protected = pyproject.toml` whenever "@claude
fix" is on; if 5 is no and the mode isn't mayhem, add that line back.

`.github/` is protected unless the answer to 6 is yes: `setup.sh
--edit-github yes` removes `protected = .github/*`, and is the default in
mayhem. The `protected` lines after it always stay: GitHub doesn't let the
Claude app write `.github/workflows/`, and the bots must not change their
own files (`.github/mergatron*`, which covers the autofix files) or `CODEOWNERS`.

`setup.sh` prints the setup checklist; put it in your report.

## 3. Fill in the repo-specific sections

On the quick path, skip this step and go on to step 5. If the person
answered no to auto-adjust, skip to "Write the style answers".

Gather facts. A 403 or 404 means no access or no such setting, so note which.

```sh
R=OWNER/REPO
gh repo view $R --json description,visibility,defaultBranchRef,primaryLanguage,pushedAt,squashMergeAllowed,mergeCommitAllowed,rebaseMergeAllowed
gh api "repos/$R/collaborators?per_page=100" --jq '.[] | [.login, .role_name] | @tsv'
gh pr list -R $R --state merged --limit 200 --json number,title,author,mergedBy,mergedAt,closingIssuesReferences
gh api repos/OWNER/.github/contents --jq '.[].path'   # org-wide policies
```

Read README, CONTRIBUTING, the PR template, CODEOWNERS, any `AGENTS.md` or
`CLAUDE.md`, and every workflow. Then read about 10 merged PRs with review
discussion and 5 issues closed by a PR (`gh pr view N -R $R --comments`).
For each, note who made the decision and what evidence settled it.

In `output/REPO/.github/mergatron_rules.md`, replace each "not assessed
yet" or "none listed yet":

| Section | How to fill it |
|---|---|
| Activity | Last human merge within 3 months: active; within 12: low; else dormant. Add what that means, e.g. "escalations may go unanswered; make summaries self-contained". |
| Related repositories | Upstream and downstream repos, and any code that moved to another repo. |
| AI policy | A link from the repo or `OWNER/.github`, or "none". |
| Additional escalation | The lead or PI whose word settles disputes; ask if unclear. |
| Area owners | Who resolves each area's questions in PR and issue history. |
| Domain risk areas | 3-10 real paths, each with a few words. Look for constants, units, defaults and tolerances; data files; parsers for external formats; base classes; serialization; and what past breaking PRs touched. |
| Contribution requirements | Musts from CONTRIBUTING, the PR template, and repeated reviewer requests. |
| Known dependents | The packages, databases, or services to check for impact. |

Leave a default in place if you find nothing better. Also:
- For a private or team-only repo, delete the fork CI-approval case in rule
  3 and the "first-time contributors" line.
- For a repo that isn't scientific, delete the LaTeX line.

In `output/REPO/.github/mergatron.conf`:
- **Dependency PRs:** set `deps_branch` and `deps_paths` for the repo's
  dependency bot.

  | Bot | Setting |
  |---|---|
  | pip-tools (`--pip-tools`) | Keep the defaults. Match the Python versions in `upgrade-dependencies.yml` to CI. Ask how often it should open the upgrade PR, offering weekly (Mondays at 8:00 UTC, the default), daily, weekdays, a custom time, or never (only when run by hand), and pass it as `--deps-cron`. |
  | Dependabot | `deps_branch = dependabot/*`, plus the lock files it edits. |
  | Renovate | `deps_branch = renovate/*`, plus the lock files it edits. |
  | None | Delete both lines. |
- **Paths:** match `docs_paths` and `test_paths` to the repo's layout.
- **Protected files:** add patterns for what the repo has. Packaging files
  for other ecosystems (`package.json`, `Cargo.toml`, `go.mod`).
  Infrastructure for services (`migrations/*`, `*.tf`, `docker-compose*`,
  `deploy/*`). Prompt and skill directories. Data directories.
- **Merge method:** set `merge_method` to one the repo allows.

### Write the style answers

Write the answers to the style questions from step 1:
- **Comments:** each answer that differs from a default is one bullet
  under "Style for this repo", in "Writing comments" in
  `output/REPO/.github/mergatron_rules.md`. Both bots follow that
  section. The bottom line up front is fixed: style can change what goes
  in it, not remove it.
- **Code:** each answer that differs from a default is one bullet under
  "Code style for this repo", in "Make the change" in
  `output/REPO/.github/mergatron_autofix_rules.md`. The "Never" list there still
  wins.

Where they kept every default, leave "None listed yet."

### Write the custom guidance

Write the answer to the custom guidance question from step 1. If they
said "nothing", skip this.

Turn their words into concrete rules the bots can follow. Expand short
guidance with what an expert in the repo's field would check. For example,
"check submissions for leakage" becomes a checklist of the ways data can
leak in that kind of work. You may read the parts of the target repo the
guidance is about (e.g. its submission docs and CI), read-only, to make the
rules accurate, even if the person answered no to auto-adjust. Don't change
anything else from that reading.

Put each rule where it fits:

| The guidance is about | Where it goes |
|---|---|
| A kind of PR that needs its own review, e.g. submissions or plug-ins | A new `## <Kind of PR>` section in `mergatron_rules.md`, before "Commands and actions": how to recognize it, what to check, and what to put in the comment. If it must always reach a human, also list its paths under "Domain risk areas" and add a `protected` pattern in `mergatron.conf`. |
| Paths that always need a human | "Domain risk areas" in `mergatron_rules.md`, and a `protected` pattern in `mergatron.conf` |
| Rules for contributors | "Contribution requirements" in `mergatron_rules.md` |
| Who handles which area | "Area owners" in `mergatron_rules.md`. Only handles the person gives, with write access. |
| How the bot writes comments | "Style for this repo" in `mergatron_rules.md` |
| How the bot writes code | "Code style for this repo" in `mergatron_autofix_rules.md` |
| What the scan bot looks for, or must skip, when it opens issues | "What to report" in `mergatron_scan_rules.md`, if the scan is on |
| What the bots must never do | "General conduct" in `mergatron_rules.md`, and the "Never" list in `mergatron_autofix_rules.md` |

Write only checks the bots can do. The triage bot reads the diff, files,
PRs, issues, CI logs, and `git log`, but can't run code, open binary or
compressed files, or fetch web pages. Where guidance needs more, say so in the rule,
e.g. "judge the results from the source that produced them".

Where a rule says more than the person did, e.g. a checklist you expanded
from a short remark, show them the rule before you write it, and ask if it
is what they meant. Write what they confirm. Their own words go in as they
said them wherever they already work as a rule.

When unsure about a rule, choose the more restrictive version and list it
under "Questions for you" in the report.

## 4. Refine, if the person asks

Each refinement is a line in `.github/mergatron.conf`, except the
schedule. The ones about merging and committing don't apply in conservative
mode, which never merges or commits.

| The person wants | Set |
|---|---|
| The bot to sweep more or less often | The `cron` line in `.github/workflows/mergatron.yml`. A maintainer can also comment `@claude sweep` on any issue or PR to sweep now. |
| More or fewer PRs handled per sweep | `max_prs_per_run` |
| Maintainers unable to tag "@claude" | `mentions = off` |
| The bot to act on PRs by itself more or less often | `revisit`, `review_on_open`, `review_on_push` = `on` or `off`. Turning off works here; turning `review_on_open` or `review_on_push` on when `workflows/mergatron.yml` lacks the `pull_request_target` trigger needs `setup.sh` with `--review-on-open on` or `--review-on-push on`. The sweep's schedule is the `cron` line in that workflow. |
| Different kinds of PR merged | `merge = docs`, `deps`, `tested`, `reviewed`, or `none`. Repeat for several; the list replaces the mode's. |
| No "@claude fix" on PRs, or on issues | `autofix_prs = off`, `autofix_issues = off`. With both off, delete the autofix files. |
| The bot to merge its own issue-fix PRs, or not | `merge_own_fixes = yes` or `no` |
| The bot to retry its own fix PRs more or fewer times when CI fails, or never | `autofix_retries = N`; 0 = never. To turn retries on when they are 0, rerun `setup.sh` with `--autofix-retries N` instead: it also adds the `workflow_run` triggers they need. |
| "@claude fix" on a fork's PR to work on a copy in this repo, or to stop | `fork_copy = on` or `off` (on by default in ultra-mayhem). The copy's CI runs the fork's code with this repo's secrets. |
| The bot to fix labelled issues unasked on a schedule, or to stop (ultra-mayhem only) | `scheduled_fix = on` or `off`; the schedule is the `cron` line in `.github/workflows/mergatron_autofix.yml`. To turn it on when that workflow has no schedule, rerun `setup.sh` with `--scheduled-fix on`. Other modes ignore it. |
| The bot to scan the repo and open issues, or to stop | `scan = on` or `off`. To turn it on when the scan files don't exist, rerun `setup.sh` with `--scan on`. |
| The bot to scan more or less often, or open more or fewer issues | The `cron` line in `.github/workflows/mergatron_scan.yml`; `scan_max_issues`. It can also be run by hand from the Actions tab, with an optional focus. |
| The bot kept away from more files | More `protected` patterns |
| The bot kept away from `pyproject.toml`, or allowed to edit it | Add or delete `protected = pyproject.toml`. Setup leaves it out in mayhem or when "@claude fix" opens PRs. |
| The bot kept away from `.github/`, or allowed to edit it | Add or delete `protected = .github/*`. Setup leaves it out in mayhem or with `--edit-github yes`. Keep the `.github/` lines after it. |
| Bot changes kept to some directories | `autofix_paths` patterns |
| Some branches never merged by the bot | `block_branch` patterns |
| Different size limits | `max_changed_lines`, `autofix_max_files`, `autofix_max_changed_lines`, `max_comment_words` |
| A different Claude model for a bot | Add `--model <id>` (for example `--model opus`) to `claude_args` in that bot's workflow, `workflows/mergatron.yml`, `workflows/mergatron_autofix.yml`, or `workflows/mergatron_scan.yml`. Unset, the action's default model is used. |

Before the files are copied into the repo, they are under
`output/REPO/.github/`; edit them there.

To change the mode itself, between normal and mayhem, edit the `mode` line.
To or from ultra-mayhem, rerun `setup.sh`, so the workflow gets or drops the
`pull_request_target` trigger.
To or from conservative, rerun `setup.sh` (step 2), so the files match the
mode. Switching to conservative by editing the
`mode` line alone also works at once: both gate scripts then refuse
everything.

## 5. Check and report

Check:
- Every maintainer handle has write access, and every risk-area path exists.
- The config still loads:
  `bash -c 'cd output/REPO && source .github/mergatron_lib.sh && load_conf .github/mergatron.conf && echo "$mode"'`.
- The workflows in `output/REPO/.github/workflows/` pass `actionlint`, if it
  is installed.

### Record the preferences

Under "Customizations" in `output/REPO/.github/MY_PREFERENCES.md`, record
what was chosen and done, so an update can do it again without asking.
Leave "Setup options" and "Files" as `setup.sh` wrote them.

- **If it says "Nothing recorded yet.",** replace that line with the
  record.
- **If it already has a record** (an update), edit it in place: add what's
  new, and remove what you left out. Keep one copy of each item. Records
  quote rule text such as "None listed yet.", so when you edit, match
  whole bullets, not those words alone.

The record has two parts:

- **Answers:** one bullet per question the person answered in step 1: the
  mode, and on the quick path the maintainers, schedules, scan guidance,
  and the `MY_PREFERENCES.md` question; on the full path 0-7, the
  settings, the scan guidance, auto-adjust, the maintainers, comment
  style, code style, and the custom guidance. Each bullet is the question's name, then
  the person's answer in their exact words, in quotes.
  - Copy the words from the conversation. Don't paraphrase, summarize,
    tidy, or add to them, and keep their spelling.
  - A short answer stays short: "yes", "keep the defaults", "nothing".
  - Record only what the person said. Nothing you recommended, inferred
    from the repo, or would have chosen is an answer. A question they
    didn't answer gets no bullet. On the quick path, say that the mode
    answered the rest.
- **Changes:** one bullet per change to a generated file: the file, the
  section or `mergatron.conf` line, and the text, in a fenced block if it
  is longer than a line. Each names the answer it carries out. Mark text
  that isn't the person's own words as "(agent wording, confirmed)"; it
  must be wording they saw and confirmed (see "Write the custom
  guidance"). Include what you filled in with auto-adjust, marked
  "(auto-adjust)", with its evidence.

Every preference must be in `MY_PREFERENCES.md`: a choice `setup.sh` takes
is in "Setup options", and everything else, such as a `mergatron.conf`
line you set for an answer, is under "Changes". If an answer changed a
file and has no bullet, the next update loses it.

It is a record, not a report: only what was chosen and done. Before you
finish, check every quote under "Answers" against the conversation: each
must be there word for word, in a message the person wrote.

### Report

Report to the person:
1. This, word for word, first:
   > **Nothing runs until these files are on your repository's default
   > branch (usually `main`).** Copy the contents of `output/REPO/.github/`
   > into the repo's `.github/` folder, commit, and merge to the default
   > branch. GitHub only runs scheduled and comment-triggered workflows from
   > there.
2. The mode and settings, why, and any warning you gave. Repeat that they
   can adjust any of it later in `.github/mergatron.conf`, and the schedule
   in `.github/workflows/mergatron.yml`.
3. What you filled in, with one line of evidence each, the style they
   chose, and one line for each piece of custom guidance and where it went.
4. The setup checklist `setup.sh` printed, with any step to delete old
   files from the repo, and its "Anthropic API key" note. If the key isn't
   set, give them the link it printed. Don't offer to set the key
   yourself; they paste it in their own terminal.
5. Questions for you: anything you couldn't settle.
6. This, word for word, last:
   > **You can change any of this at any time:** ask your agent to
   > customize the existing mergatron setup for REPO. All your
   > preferences are in `.github/MY_PREFERENCES.md`.
