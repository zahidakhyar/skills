# skills

[![Validate](https://github.com/zahidakhyar/skills/actions/workflows/validate.yml/badge.svg)](https://github.com/zahidakhyar/skills/actions/workflows/validate.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

Agent skills for Claude Code, packaged as a plugin so you and your team work with the same ones. The repo is both the plugin and its marketplace: install it once and every skill in `skills/` comes with it, including ones added later.

- [Install](#install)
- [Skills](#skills)
- [Per-repo configuration](#per-repo-configuration)
- [Requirements](#requirements)
- [Updating](#updating)
- [Troubleshooting](#troubleshooting)
- [Contributing](#contributing)
- [License](#license)

## Install

### For yourself

In Claude Code:

```
/plugin marketplace add zahidakhyar/skills
/plugin install zahidakhyar-skills@zahidakhyar
```

Or from a shell:

```bash
claude plugin marketplace add zahidakhyar/skills
```

```bash
claude plugin install zahidakhyar-skills@zahidakhyar
```

Start a new session afterwards. Check that it loaded:

```bash
claude plugin details zahidakhyar-skills
```

### For cloud sessions

Claude Code cloud sessions load the plugins of your claude.ai account, not the ones installed on your machine. On [claude.ai/customize/plugins](https://claude.ai/customize/plugins), choose **Add > Add marketplace**, enter `zahidakhyar/skills`, turn on **Sync automatically**, and enable the plugin. Don't upload the plugin as a file: an upload is a fixed copy that never updates.

### For a whole project

Commit this to the project's `.claude/settings.json`. Anyone who opens the project in Claude Code is offered the marketplace and the plugin, with no manual step:

```json
{
  "extraKnownMarketplaces": {
    "zahidakhyar": { "source": { "source": "github", "repo": "zahidakhyar/skills" } }
  },
  "enabledPlugins": { "zahidakhyar-skills@zahidakhyar": true }
}
```

### Calling a skill

Plugin skills are namespaced: `/zahidakhyar-skills:shipit`, `/zahidakhyar-skills:pr-review`, and so on. A slash command is optional. Claude also picks the right skill from a plain request, in English or Indonesian ("ship ini", "review PR #123", "sudah ku merge, cleanup").

## Skills

| Skill | When to use it |
|---|---|
| [`shipit`](#shipit) | You have local changes and want a PR |
| [`pr-review`](#pr-review) | A teammate asked you to review their PR |
| [`recheck`](#recheck) | The author pushed fixes after your review |
| [`review-queue`](#review-queue) | Work through every PR waiting on your review, one session per PR |
| [`merged`](#merged) | A PR was merged and the local leftovers need cleaning |
| [`release`](#release) | Cut a new version of a JS/TS project or a Claude Code plugin |
| [`orchestrate`](#orchestrate) | Build one or more implementation plans in separate sessions |
| [`feature-map`](#feature-map) | Give a repo a map of its user-facing features before `deliver` runs there |
| [`deliver`](#deliver) | One task end to end, with E2E proof locally and on dev |
| [`autopilot`](#autopilot) | Your assistant: picks up issues, review requests and Slack threads, one session each |
| [`visual-qa`](#visual-qa) | Check changed web UI at four viewport widths before a PR |
| [`datatable-tanstack`](#datatable-tanstack) | Build or debug a data table in a project that already uses TanStack Table v8 |
| [`recall`](#recall) | Pick earlier work back up, or see where it stands now |
| [`learned`](#learned) | Save what this session taught Claude to memory |

The first five form one PR loop:

```mermaid
flowchart LR
    shipit["shipit<br/><i>author</i>"] --> review["pr-review<br/><i>reviewer</i>"]
    review -- "request changes" --> fix["author pushes fixes"]
    fix --> recheck["recheck<br/><i>reviewer</i>"]
    recheck -- "still open" --> fix
    review -- approve --> merge(["merge on GitHub<br/><i>human</i>"])
    recheck -- approve --> merge
    merge --> merged["merged<br/><i>author</i>"]
    merged -. "when cutting a version" .-> release["release<br/><i>maintainer</i>"]
```

### shipit

Branch → format → commit → gate → push → PR, in one command.

```
/zahidakhyar-skills:shipit [base] [--issue N] [--draft] [--auto-fix] [--reviewed]
```

| Flag | Effect |
|---|---|
| `base` | Target branch. Default: `dev`, then `develop`, then the repo's default branch |
| `--issue N` | Adds `Closes #N`. Without it, the number comes from the branch name (`fix/42-slug`) or a `Closes #N` in a commit message. Other repo: `--issue owner/repo#N` |
| `--draft` | Opens the PR as a draft |
| `--auto-fix` | Turns on the desktop app's Auto-fix for the PR, so the session wakes on CI failures, conflicts and review comments. Never enables auto-merge. In the CLI, where Auto-fix does not exist, the output ends by telling you to type `/steward`, Claude Code's built-in PR watcher |
| `--reviewed` | Skips the code/security review in the gate (typecheck, lint, tests and visual QA still run). Used by `orchestrate` |

What the gate does before anything is pushed:

1. Picks a risk tier (Low / Medium / High) from the changed paths. The tier goes into the PR body as a `## Risk` line, and reviewers use it to set review depth.
2. Runs typecheck, lint and the related tests, with commands taken from the repo's `package.json` scripts or CI workflow.
3. Runs `code-review` at the tier's effort (in a subagent for Medium and High, so the session that wrote the code does not review itself). High adds a second reviewer on another model that looks for what the change breaks outside the diff, and both must back each finding with a command and its output (they may write throwaway tests in a scratch worktree). A finding without proof is checked with a test before the push and blocks only if that test confirms it. It also runs `security-review` when the diff touches auth, endpoint input, queries, uploads, user HTML or secrets.
4. Runs [`visual-qa`](#visual-qa) when the branch changed web UI and that UI has not already passed.

```mermaid
flowchart TD
    changes[local changes] --> branch[branch + format + commit]
    branch --> tier[risk tier from changed paths]
    tier --> checks[typecheck, lint, related tests]
    checks --> haspr{open PR for<br/>this branch?}
    haspr -- no --> review[code-review / security-review]
    haspr -- yes --> fixable
    review --> fixable{red check or<br/>High/Medium finding?}
    fixable -- no --> ui{web UI changed?}
    fixable -- "yes, fixed" --> fixcommit[fix: commit, rerun checks]
    fixcommit --> ui
    ui -- no --> push[push, then open the PR<br/>or update the open one]
    ui -- yes --> vqa[visual-qa: 4 widths,<br/>independent reviewer]
    vqa -- PASS --> push
    vqa -- "FAIL after 3 rounds" --> stop
    fixable -- "yes, can't fix" --> stop([stop, branch stays local])
```

Run again on a branch that already has an open PR, it gates and pushes only the new commits, skips the review (the PR's own review covers them), raises the `## Risk` line when they call for a higher tier, and adds its Test plan lines to that PR. A branch that was pushed without a PR gets the full gate and a new PR. With nothing new to push, `--auto-fix`, `--draft` and `--issue` are applied to the open PR as it is.

Example: `/zahidakhyar-skills:shipit dev --issue 42 --auto-fix`

### pr-review

First review of someone else's PR, posted as a single GitHub review (one notification for the author).

```
/zahidakhyar-skills:pr-review <PR number|URL> [--comment]
```

- No PR given → lists PRs where your review is requested and asks which one.
- Checks the PR out in a throwaway worktree under `.worktrees/`, so your working tree is untouched.
- Runs `code-review`, plus `security-review`, a deploy-window check (migrations, cache keys, worker routing) an `impeccable` UI audit and a [`visual-qa`](#visual-qa) screenshot review (P1 → High, P2 → Medium) when the diff calls for them.
- Every finding must have a concrete failure scenario and gets a label: **High**, **Medium**, **Low**, **Nit** or **Pre-existing**. Any High/Medium → request changes; otherwise approve.
- Shows you the draft and posts only after you say yes. `--comment` posts without asking.
- Writes a hidden `<!-- reviewed: <sha> -->` marker so `recheck` knows what you already saw.

Running it on a PR you already reviewed points you to `recheck`.

### recheck

Re-review after the author pushed fixes.

```
/zahidakhyar-skills:recheck <PR number|URL>
```

- Reviews only the delta since your last review (found through the `reviewed:` marker). After a force-push it reviews the whole PR again.
- Reads unresolved inline threads, review bodies and issue comments, all paginated.
- Gives each earlier finding a verdict: `FIXED`, `PARTIAL`, `NOT FIXED`, `REBUTTED-VALID` or `REBUTTED-REJECTED`, based on the code at the new head, never on the author's reply.
- Resolves fixed threads, replies under the ones still open, and posts one review with the verdict and any new findings from the fix commits.

### review-queue

Finds every open PR that requests your review and starts a separate session for each, so one PR's context never mixes into another's review. Desktop app only: it uses the app's session tools.

```
/zahidakhyar-skills:review-queue [--team] [--root <dir>] [--comment] [--every <interval>]
```

- Picks `pr-review` for a PR you never reviewed and `recheck` for one with new commits since your `reviewed:` marker. A PR with no new commits is listed as skipped.
- A `recheck` runs in the session that reviewed that PR before, when one is still unarchived. A new session starts only when none is left.
- Reviews in your existing local clones, found by their `origin` remote under `--root` (default `$REVIEW_QUEUE_ROOT`, else `~/Repositories`). Each review runs in its own throwaway worktree, so your checked-out branch is untouched. A missing clone is reported, never cloned for you.
- `--team` also includes PRs that request a review from one of your teams.
- Shows the queue and asks once before starting anything. Runs at most 2 review sessions at a time, 1 per repo. When one finishes it reports and offers a "Start next" button for the rest.
- Finds earlier review sessions whose PR is now merged and offers to archive them in the same confirmation, even when no PR is waiting.
- A `pr-review` session shows its draft and waits for your yes there; `--comment` is passed on and makes it post without asking. A `recheck` session posts on its own, as `recheck` always does.
- `--every 30m` keeps checking through `/loop`: each new PR head is announced once (notification plus a "Start reviews" button), quiet ticks say nothing. The loop runs in that session only, while the app is open, and expires after 7 days.

### merged

Post-merge cleanup.

```
/zahidakhyar-skills:merged [PR number | branch ...] [--close-issues | --keep-issues] [--dry-run]
```

- Confirms the PR is merged, removes its worktree, switches to the base and pulls, deletes the local and remote branch.
- Asks before touching anything with uncommitted changes.
- GitHub only auto-closes `Closes #N` issues for PRs into the default branch, so the skill closes them itself. `## Issues` in `.claude/autopilot.md` sets when: `close: merge` (default) or `close: production [<branch>]`, which waits for the release PR into the production branch (default branch when none is named). `--close-issues` and `--keep-issues` override it for one run.
- After a hotfix into `main`, checks whether `dev` needs a back-merge.
- Suggests `/deliver continue <PR>` for a Medium or High risk PR that had no E2E, when the repo has a dev environment.
- Works in a folder with several sub-repos.
- `--dry-run` prints the commands without running them.

### release

Version bump plus release PR for a JS/TS project (`package.json`) or a Claude Code plugin (`.claude-plugin/plugin.json`).

```
/zahidakhyar-skills:release <major|minor|patch>
```

- Requires a clean tree and a `package.json`. No argument → shows the current version and asks.
- Bumps with `npm version --no-git-tag-version` (safe with yarn/pnpm), updates `CHANGELOG.md` if the repo has one, creates an annotated tag, and pushes branch and tag together.
- Opens a `release: vX.Y.Z` PR with a body built from the commits since the last tag.
- Merge it with "Create a merge commit", not squash; squash leaves the tag outside the target branch's history.
- After the merge, tell Claude the release PR is merged and it creates the GitHub release from the tag.

### orchestrate

Builds implementation plans in separate builder sessions while the current session coordinates. Made for cross-repo work (backend + frontend) where both sides must agree on one API contract.

```
/zahidakhyar-skills:orchestrate [plan path ...] [--contract <path>] [--opus]
```

- No path → the newest file in `docs/superpowers/plans/`.
- Two or more repos → locks a shared contract first, or uses `--contract <path>`.
- A local base branch that is behind `origin` → it asks before building on it.
- One builder session per plan, each in its own worktree. Builders run on Sonnet at `high` effort by default; the coordinator suggests Opus per plan where it pays off, and `--opus` puts every builder on Opus.
- When builders finish, each branch is reviewed by a fresh reviewer subagent on the coordinator's model, and the builder fixes what it finds, for up to three rounds. A combined cross-repo check follows, and fixes made after it get one more reviewer pass. Then each builder `shipit`s its own PR when you say so.
- Cross-repo builds also get a local E2E before shipping: the server builder starts its app on a free port with its own database, the client builder runs one scenario per contract endpoint against it. The result goes into the report, and after `shipit` into the client PR's Test plan and a comment on every PR. An app that can't start locally is reported as `UNVERIFIED` and does not block the ship; a failing scenario asks you first.

```mermaid
sequenceDiagram
    actor You
    participant C as Coordinator (this session)
    participant R as Reviewer (subagent)
    participant BE as Builder: backend
    participant FE as Builder: frontend
    You->>C: /orchestrate plan-be.md plan-fe.md
    C->>C: lock API contract
    par one worktree each
        C->>BE: start session with plan + contract
        C->>FE: start session with plan + contract
    end
    BE-->>C: DONE / BLOCKED / CONTRACT
    FE-->>C: DONE / BLOCKED / CONTRACT
    loop until no High/Medium finding
        C->>R: review each branch (read-only)
        R-->>C: findings
        C->>BE: FIX
        C->>FE: FIX
    end
    C->>BE: SERVE (app on a free port, own database, test accounts)
    C->>FE: E2E (contract scenarios against BE)
    FE-->>C: E2E n/N pass
    C->>You: report per repo, local E2E result
    You->>C: ship it
    C->>BE: /shipit --auto-fix --reviewed
    C->>FE: /shipit --auto-fix --reviewed
    C->>FE: E2E-COMMENT (Test plan lines, comment on every PR, also when E2E could not run)
    C->>C: sweep PR bodies for UNVERIFIED, SETTLE what it can
    C->>BE: STOP
    C->>You: PR URLs, UNVERIFIED left (or none)
    You->>C: merged
    C->>You: suggest /deliver continue <FE PR> --with <BE PR> (same scenarios on dev)
```

Once every PR of a cross-repo build is merged, it suggests one dev E2E across the repos: `/deliver continue <client PR> --with <other PRs>`.

Works only in the Claude desktop app's Code tab, which provides the session tools.

### deliver

One task carried to evidence: pass criteria, build, local E2E, PR, and after you merge, the same E2E scenarios on dev.

```
/zahidakhyar-skills:deliver <task | #issue | issue URL>
/zahidakhyar-skills:deliver continue [PR] [--with <PR URL> ...]
```

- Phase 1 writes 3–7 pass criteria and one scenario per criterion, builds with TDD in its own worktree under `.worktrees/` (your checkout, uncommitted files and running dev server stay untouched; the local run gets its own port and database), then runs every scenario locally (Playwright via the `playwright-cli` skill for web, HTTP calls for APIs). Evidence goes to `.deliver/<date>-<slug>/` in the main checkout, excluded from git.
- The app won't start locally → stops before `shipit`, with no PR or draft PR, and names what is missing. Otherwise it runs `shipit --auto-fix`; the PR's Test plan lists each local scenario, and a result comment (verdict, commit, scenario table) goes on the PR and on the issue the task came from.
- The merge is yours. Tell Claude it is merged and give the dev URL (`merged` also suggests `/deliver continue <PR>`). Phase 2 waits for the merge commit to be live (`/version` endpoint, GitHub Actions, Railway, or the Azure portal through Chrome), reruns the scenarios on dev, and comments the results on the PR and the issue, in the same shape as the local comment.
- `/deliver continue <PR>` also works on a merged PR that never went through phase 1 (opened with plain `shipit`, or built by `orchestrate`): it writes the criteria and scenarios from the PR, its diff and its issue, and dev is the first E2E the change gets. `--with <PR URL> ...` adds PRs from other repos that must be live at the same time; the dev comment then goes on each of them.
- Logs in on dev only when the hostname has a test label (`dev`, `staging`, `test`, `qa`, `sandbox`, `preview`), with test accounts from the repo's seed or fixtures. Never touches prod, never merges.
- Every phase ends with the same five lines:

```
Verdict: PASS | PARTIAL | FAIL
Tested: <N> scenarios — <names>
Local: <n>/<N> pass
Dev: <n>/<N> pass @ <host> <sha7> | pending merge
Evidence: <path to report.md>
```

- Reads the repo's feature map (`.claude/features/`, see [`feature-map`](#feature-map)) to build its scenarios from known entry points, locators and gotchas. After local E2E passes it creates or updates the entries for the features it drove, in a separate `docs: update feature map` commit that never triggers an E2E rerun. Phase 2 only reads the map.
- Install, tests, build and the local E2E run one at a time across the whole machine (a lock in `~/.local/state`), so parallel sessions don't freeze a small laptop.
- Was called `autopilot` up to v0.3.0. Runs started under `.autopilot/` are still found.

### feature-map

Seeds `.claude/features/` in the current repo: a `README.md` plus one file per user-facing feature (how to reach it, a Playwright recipe, gotchas, and when each sub-feature was last verified). `deliver` reads it to write scenarios and keeps the entries it drives current.

```
/zahidakhyar-skills:feature-map [feature ...]
```

- Maps the named features, or the 3–5 a user reaches first. Features that already have a file are skipped, and existing entries are never edited.
- Starts the app in its own worktree, port and database and drives at least one feature end to end; the driven sub-features are dated, the rest are `never` (a hint for `deliver` to check, not a recipe).
- The app won't start → the map still ships with every sub-feature `never` and an `UNVERIFIED` line in the PR's Test plan.
- Ships through `shipit` as `docs: seed feature map`.

### autopilot

Your assistant. One coordinator session watches your queues and starts one session per item, so you can spend your time writing the next issues.

```
/zahidakhyar-skills:autopilot [--root <dir>] [--every 10m] [--max 4] [--no-slack] [--dry-run]
```

- **Issues** come from a rule per repo, in `.claude/autopilot.md`:

  ```markdown
  ## Pickup
  rule: assignee:@me            # team repo
  # rule: label:ready-for-agent # solo repo
  base: dev                     # optional
  ```

  Each issue goes to its own `deliver` session. Repos without the section are not watched for issues. In a workspace folder that holds several clones, one `## Pickup` at the workspace root covers every clone under it; a clone's own section overrides it.
- **Review requests** go to `pr-review` / `recheck` sessions, as in `review-queue`.
- **Slack mentions** are classified. Status replies (`[Autopilot] Sudah direview …`, `[Autopilot] Diambil …`) are drafted and sent only after you approve the exact text.
- **Slack threads**: a question or decision for you, or a thread you ask it to take, gets its own read-only session. It investigates, drafts thread replies (findings, evidence, impact, next step, who it waits on) for your approval, and gets every new message in the thread. The coordinator only sees one status line per turn. When the thread needs code, the thread session asks you, then sends the task to the coordinator, which starts `deliver` on your Start click. No Slack message starts code work by itself.
- **On call**: say "aku piket sampai Jumat" (or `/autopilot oncall until <date>`) and new alerts in your alert channels each get a thread session that triages them with your own on-call skill. Known noise is filtered by the `noise:` lines of a private `## On-call` section in `.claude/autopilot.md`; it switches itself off after the date.
- Up to `--max` sessions code in parallel; sessions waiting on you don't count. Heavy commands still run one at a time.
- `/autopilot` starts the first batch right away. Later checks (every `--every`) can't start sessions on their own, so they notify you and ask "Start these?".
- After a `deliver` PR is merged it asks for the dev URL and continues that session's dev E2E.
- Desktop app only. It runs while the app is open; nothing runs in the cloud.

### recall

Rebuilds where earlier work stands: what your own sessions decided and left open, what the PRs, issues and reverts say happened since, and what to do next.

```
/zahidakhyar-skills:recall [topic] [--days N] [--all-projects]
```

- Looks at this repo and its worktrees only, over the last 30 days for a topic and 7 days without one. Sessions of other projects are neither read nor named unless you pass `--all-projects`.
- Checks every PR, issue and branch a session mentions against `gh` and `git`, so a PR the old chat calls open shows up as merged, or as reverted.
- With a topic, also searches GitHub, and Slack or the error tracker when those tools are connected. What it could not reach is listed.
- The brief fits one screen: capsule, threads with one status tag each (`[merged #N]`, `[reverted #N]`, `[open PR #N]`, `[in flight <branch>]`, ...), recurring problems, next move. Read-only.
- Finds sessions through the desktop app's session search, and reads the topic's hits inside a long session from its transcript under `~/.claude/projects/`. In the CLI it reads those transcripts only.

### learned

Turns corrections, confirmed choices and project decisions from the session into memory files Claude reads next time.

```
/zahidakhyar-skills:learned
/zahidakhyar-skills:learned consolidate
```

- Writes one fact per file to the project's memory directory and updates the `MEMORY.md` index. Updates an existing memory instead of adding a duplicate.
- Skips what the code, git history or CLAUDE.md already say.
- A correction a script could catch (a command, flag, git target or file content) also gets an `Enforce` line naming the check: a `PreToolUse` hook, a lint rule or a CI step. A correction that repeats a rule already in memory or CLAUDE.md is flagged `repeat` instead of skipped. After an explicit `/learned` it asks whether to build those checks.
- Also triggers by itself after a correction or "remember this" / "catat ini".
- `consolidate` merges duplicates and prunes stale memories via `anthropic-skills:consolidate-memory`.

### visual-qa

Screenshots every route the branch changed at four widths and has an independent reviewer judge them before the PR opens.

```
/zahidakhyar-skills:visual-qa [base] [--url <base URL>] [--routes <path,...>] [--no-fix]
```

- Maps changed UI files to routes, starts the app (or uses `--url`), and captures each route at 375, 768, 1280 and 1536 px, in light and, when the app has one, dark mode, with `playwright screenshot`.
- A fresh subagent that never saw the code reviews the screenshots against a fixed rubric ([`references/rubric.md`](skills/visual-qa/references/rubric.md)): P1 broken, P2 wrong at this width (cramped padding, full-width forms on desktop, a sheet that does not widen), P3 polish.
- Fixes every P1 and P2, recaptures everything, and asks a new reviewer, up to 3 rounds. Ends with `PASS`, `FAIL` or `UNVERIFIED`; screenshots stay in `.visual-qa/<branch>/`, excluded from git.
- `--no-fix` reviews only, one round, no commits: `pr-review` uses it on a teammate's PR.
- `shipit` runs it in its gate for web UI changes. Web only: Expo / React Native screens are skipped.

### datatable-tanstack

Patterns for data tables in React / Next.js projects that already use `@tanstack/react-table` v8, with shadcn/ui and TanStack Query: schema, query layer, columns, table state and rendering each in their own file, with server-side sorting, filtering, pagination and row selection. Claude picks it up when a task builds or changes such a table. It does not push the library into a project whose tables are plain shadcn/ui `Table`, and its examples are not for v9.

## Per-repo configuration

The skills read their conventions from the repo they run in. None of these files are required.

| File / convention | Read by | Effect |
|---|---|---|
| `REVIEW.md` at the repo root | `pr-review`, `recheck` | Overrides the [default review protocol](skills/pr-review/references/review-protocol.md): severity definitions, Nit limit, review language, areas whose bugs are always High. Read from the PR's base branch, so a PR cannot change its own rules |
| `CLAUDE.md` / `AGENTS.md` | `pr-review`, `recheck` | Project rules that findings and author rebuttals are checked against |
| `## Risk` line in the PR body | `pr-review` | Sets review depth. `shipit` writes it; for PRs opened without it, the tier is derived from the changed files |
| `package.json` scripts, `.github/workflows/*.yml` | `shipit`, `pr-review`, `recheck` | Source of the typecheck, lint and test commands. A green CI check that already runs them is cited instead of re-run |
| `dev` / `develop` branch | `shipit`, `orchestrate` | Default PR target when present |
| `CHANGELOG.md` | `release` | Updated on each release when present |
| `.claude/autopilot.md` | `deliver`, `autopilot`, `orchestrate` | Local start command, dev URL hint, deploy signal, test-account source (drafted by `deliver` on its first run and committed in that PR). The `## Pickup` section opts the repo into `autopilot`; one private `## On-call` section at `--root` (or up to two folders below, never in a file git tracks) holds alert channels, `noise:` patterns and the on-call skill name |
| `.claude/features/` | `deliver`, `feature-map` | Feature map: one file per user-facing feature with its entry points, recipe, gotchas and last-verified commit. Seeded by `feature-map`, kept current by `deliver` |

## Requirements

- Claude Code with plugin support.
- `git`, `gh` (logged in with `gh auth login`) and `jq` on the PATH.
- `visual-qa` also needs Node (`npx`); it runs a pinned `playwright` through `npx` and installs Chromium on first use.

Optional plugins. The skills skip the step when the plugin is missing:

| Plugin | Used by | For |
|---|---|---|
| `humanizer` | `pr-review`, `release` | Rewriting review and PR prose so it reads naturally |
| `impeccable` | `pr-review` | UI audit on frontend diffs |
| `superpowers` | `orchestrate`, `deliver` | Plan execution inside builder sessions; TDD during the build |
| `anthropic-skills` | `learned` | `/learned consolidate` |

`code-review` and `security-review` are built into Claude Code.

In a cloud session GitHub's GraphQL API is blocked, so the skills use the REST forms in [`github-rest.md`](skills/shipit/references/github-rest.md). Draft ↔ ready and resolving a review thread go through routes only cloud sessions have. Project boards have neither and need a click. `orchestrate`, `autopilot` and `review-queue` start sessions through the desktop app and don't run in the cloud.

## Updating

```bash
claude plugin marketplace update zahidakhyar
```

Installed copies are cached per version (`~/.claude/plugins/cache/<marketplace>/<plugin>/<version>/`), so a change reaches users only after the maintainer bumps `version` in `.claude-plugin/plugin.json`. Release notes are in [CHANGELOG.md](CHANGELOG.md).

## Troubleshooting

| Symptom | Fix |
|---|---|
| `/zahidakhyar-skills:shipit` is not recognised | Start a new session after installing; check `claude plugin details zahidakhyar-skills` |
| `/ship` runs Claude Code's own review-and-watch command | That is the built-in `/ship`. This skill is `/shipit`: Claude Code reserves the name `ship` and does not load a custom skill under it |
| Every skill shows up twice | The skills are loaded from both the plugin and `~/.claude/skills/`. Keep only one (see [local setup](CONTRIBUTING.md#local-setup)) |
| A change on `main` doesn't arrive | Check that `version` was bumped, then run `claude plugin marketplace update zahidakhyar` |
| `gh: command not found` / `HTTP 401` | Install `gh` and run `gh auth login` |
| `gh` says `GitHub GraphQL is not available` | You are in a cloud session. The skills switch to REST ([`github-rest.md`](skills/shipit/references/github-rest.md)); logging in again does not help |
| `orchestrate` can't start sessions | It needs the Claude desktop app's Code tab |

## Contributing

Bug reports, fixes and new skills are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md) for local setup, how to write a skill, and the checks CI runs. Report security problems through [SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE)
