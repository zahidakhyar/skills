# Changelog

All notable changes to this plugin are recorded here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the plugin uses [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [0.16.0] - 2027-01-01

### Added

- `datatable-tanstack`: patterns for data tables in projects that already use TanStack Table v8, with shadcn/ui and TanStack Query. (#83)

### Fixed

- `shipit`, `pr-review`, `recheck`, `merged`, `release`, `deliver` and `recall` work in Claude Code cloud sessions, where GitHub's GraphQL API is blocked. They switch to the REST forms in `skills/shipit/references/github-rest.md`, and the `recheck` scripts fall back to REST on their own. (#83)
- `shipit` finds `dev` or `develop` in a clone that fetched only one branch, instead of targeting the default branch. (#83)
- `recheck` no longer reports an empty delta in a clone that fetched only the PR branch. (#83)
- `release` runs without `rtk` installed. (#83)
- `visual-qa` uses the browser that cloud sessions ship with instead of downloading one. (#83)

## [0.15.2] - 2026-12-30

### Fixed

- `deliver`, `pr-review`, `recheck` and `merged` show Claude their full description again. The unquoted YAML value was cut at the first ` #` (as in `review PR #123`), so the trigger phrases after it were lost.

## [0.15.1] - 2026-12-30

### Fixed

- `heavy.sh` takes over a stale lock in Git Bash on Windows. Its `ps` has no start times, so a lock left by a killed run was never seen as stale and every later heavy command waited up to 2 hours. There it now records the holder's Windows PID instead.

## [0.15.0] - 2026-12-27

### Added

- `autopilot` gives every Slack thread that needs you its own read-only child session. The coordinator only relays new messages and reads one status line; code work goes out as a `THREAD-TASK` brief that starts on your click.
- `autopilot` on-call mode, switched on by hand with an end date: alerts from the channels in your `## On-call` config become one child session each, one at a time, after `oncall.sh` drops the known noise.
- `recall` skill: rebuilds where earlier work stands from your own sessions, GitHub and, when connected, Slack and the error tracker, checks every PR and branch against live state, and returns a one-screen brief with a status tag per thread. A merged fix that was reverted is reported as `[reverted #N]`. Sessions of other projects are neither read nor named without `--all-projects`. The brief says how many of the sessions it found were read, and a transcript the host cuts is read again in smaller pages.

## [0.14.0] - 2026-12-22

### Changed

- `merged` closes the issues a merged PR references without a flag. `## Issues` in `.claude/autopilot.md` (or the workspace root's) picks when: `close: merge`, the default, or `close: production [<branch>]`, which leaves them open on a merge into `dev` and closes them when the release PR into the production branch merges. `autopilot` no longer picks up an issue a merged PR already closes or mentions. `--keep-issues` reports only; `--close-issues` closes regardless. It takes several PRs in one run, and a shipped plan's line now carries the `rm` command for the plan and its spec.
- `shipit` opens an issue when the branch names none (or reuses an open one with exactly that title) and links it with `Closes #N`, instead of putting `## Problem` in the PR body; on a base other than the default branch it points to `/merged --close-issues`. On an open PR it updates the parts of sections that new commits changed, keeping lines a person wrote, and on a clean branch with nothing to push it ticks `UNVERIFIED` lines whose CI check passed. Flow diagrams keep `;` off every line, where Mermaid would end the statement.
- `orchestrate` keeps the local E2E servers running through `/shipit`, so its visual gate has something to open, and sends `STOP` only after shipping. Before the final report it sweeps every PR body for `UNVERIFIED`, skipped or uninvestigated lines: it settles what this session can start or re-run (`SETTLE`, then `PUSH` after one reviewer), asks the user for credentials before the report, and lists what is left. The PR Test plan records the orchestrate review loop instead of "skipped".
- `orchestrate`, `deliver`, `pr-review` and `recheck` no longer call the advisor tool, which Claude Code turns off on January 5, 2027. Where the advisor was the only second look, one fresh reviewer subagent takes its place: `deliver`'s criteria and scenarios, the `pr-review --comment` draft, `recheck` verdicts that close a High or Medium finding, and `orchestrate`'s cross-repo seam. With a Sonnet or Haiku coordinator, `orchestrate`'s reviewers run on Opus. `orchestrate` builders keep Sonnet by default, backed by the step 5 reviewer and the escalation to the coordinator's model.
- `orchestrate` and `shipit` keep their flow in `SKILL.md` and moved the message templates, reviewer prompts and PR body rules to `references/`, read when their step starts. After a compaction Claude Code keeps only the first 5,000 tokens of a skill, which cut both flows off halfway.

### Fixed

- `orchestrate` no longer writes the local E2E off as `UNVERIFIED` for want of a login: `SERVE` creates a test account in the run's own database (a password, or a token signed with the local `.env` secret for OTP and OAuth apps) and hands it to the client and to the visual gate. `E2E-COMMENT` now goes out even when the E2E could not run, as `## E2E local: UNVERIFIED` with the reason, so no PR is left without an E2E trace.
- `shipit` puts the last `visual-qa` round's 375 and 1280 screenshots in the PR body under `## Screenshots`, pushed to a `pr-assets` branch, instead of only a PASS line pointing at a local folder.

## [0.13.0] - 2026-11-27

### Changed

- `shipit` reviews a High-tier branch from two angles at once: `code-review high`, plus a second reviewer on another model (`sonnet`, or `opus` when the session runs on Sonnet or Haiku) that looks for what the change breaks outside the diff (callers, stored data, other readers, migrations). Both must prove each finding with a command and its output and may write throwaway tests in a scratch worktree. An unproven finding is checked with a test in the session and blocks the push only if that test confirms it. Low and Medium are unchanged. (#59)

### Fixed

- `autopilot` no longer sends every pending question through `AskUserQuestion`; it puts them in `wrap_up` after a `PushNotification`, like `merged`. Slack draft approvals keep `AskUserQuestion`. (#58)

## [0.12.0] - 2026-11-26

### Added

- `feature-map` skill: seeds `.claude/features/` in a repo, one file per user-facing feature with its entry points, a Playwright recipe, gotchas and a per-sub-feature `Last verified` line. It drives at least one feature end to end; the rest ship as `never`. (#55)
- `deliver` reads the feature map to build its scenarios, and after local E2E passes it creates or updates the entries of the features it drove in a separate `docs: update feature map` commit. `scripts/code_changed.sh` keeps that commit from triggering an E2E rerun or a `local tested` note. (#55)

## [0.11.0] - 2026-11-26

### Added

- `learned` routes a correction or do/don't preference that a script could catch (a command, flag, git target or file content) to an `Enforce` line in its report that names the check: a `PreToolUse` hook, a lint rule or a CI step. A correction repeating a rule already in memory or CLAUDE.md is reported as `Enforce (repeat)` instead of `Skipped`, since the written rule did not prevent it. After an explicit `/learned` it asks whether to build the checks; auto-invocations only report them. (#53)

## [0.10.0] - 2026-11-26

### Added

- `visual-qa` skill: screenshots every route a branch changed at 375, 768, 1280 and 1536 px (light and dark), has a subagent that never saw the code review them against a fixed rubric, and fixes P1/P2 defects for up to 3 rounds. `shipit` runs it in its gate when the branch changes web UI. `pr-review` runs it with `--no-fix` on a teammate's web UI PR and posts P1/P2 defects as High/Medium findings. (#49)
- `shipit` in the CLI, where the desktop app's Auto-fix is not available, ends its output by telling the user to type `/steward` (Claude Code's built-in PR watcher) so the PR can still be watched for CI failures, conflicts and review comments. (#51)

### Changed

- **Breaking:** `ship` is renamed to `shipit`. Claude Code with the built-in `/ship` (v2.1.330 or later) reserves `ship`, `ship-local` and `steward` for its built-in `/ship` and `/steward` and no longer loads a custom skill with those names, so `/ship`, and the `ship` calls in `deliver` and `orchestrate`, ran the built-in command or nothing. Type `/shipit` (`/zahidakhyar-skills:shipit` for the plugin); with symlinks, replace `~/.claude/skills/ship` with a link to `skills/shipit`. Flags and behaviour are unchanged. (#50)

### Fixed

- `merged` asks its next-step question through `wrap_up` before printing the output, where the host has `wrap_up`, and sends a `PushNotification` first so the question still reaches the phone. It used to call `AskUserQuestion` after the output (#7), which left the output as non-final text that the desktop app can cut to a short summary. Hosts without `wrap_up` keep `AskUserQuestion`. (#47)
- `autopilot` asks about each Slack draft in its own question, with the exact text inside it, so the user can send, edit or drop each one. It used to list every draft before a single "Send all?" question, where the desktop app can cut the drafts to a short summary while the user approves them. (#48)

## [0.9.1] - 2026-11-19

### Fixed

- `review-queue` and `autopilot` send a `recheck` to the session that reviewed that PR before, when one is still unarchived. They used to start a new session for every recheck, so one PR collected a session per round. (#45)

## [0.9.0] - 2026-11-17

### Changed

- `release` keeps the compare links at the foot of `CHANGELOG.md` current: it points `[Unreleased]` at the new tag and adds the new version's link in the release commit. It used to leave them at the last version someone linked by hand. (#43)

## [0.8.0] - 2026-11-17

### Changed

- `orchestrate` offers the reviewer's Low and Nit findings to the builder as optional fixes in round 1 of the review-fix loop. The builder fixes the small ones and the rest stay in the report as open. They still never decide whether a branch is clean. (#40)

## [0.7.4] - 2026-11-15

### Fixed

- `heavy.sh` skips its lock for a nested call only while the `heavy.sh` that started it still holds that same lock. A process that inherited `HEAVY_LOCK_HELD` from a finished holder, or that runs with another `HEAVY_LOCK`, used to run without waiting. `HEAVY_LOCK_HELD` now lists each holder as `pid|start time`; let a heavy command started by an older version finish before updating, since its nested calls would wait for it. (#38)

## [0.7.3] - 2026-11-15

### Fixed

- `ship --auto-fix`, `--draft` and `--issue N` on a clean, pushed branch with an open PR are applied to that PR. The run used to stop with "nothing to ship" and drop the flag. (#36)
- `tests/deliver/heavy_test.sh` passes when it is run under `heavy.sh`, which is how `ship`'s gate runs tests. (#36)
- `ship` run again on a branch with an open PR raises that PR's `## Risk` line when the new commits call for a higher tier, adds its Test plan lines, and turns the PR into a draft when `--draft` is set. The new commits used to leave the body as it was, so `pr-review` could read a stale tier. (#35)
- `ship` skips the review only when the branch has an open PR. A branch that was pushed without one used to reach its first PR unreviewed. (#35)
- `ship` opens the PR for a pushed branch that has none, instead of stopping with "nothing to ship". That was the state left behind when `gh pr create` failed after the push. (#35)
- `ship` checks that `gh` can reach the repo before the gate, formats `fix:` commits made by the gate, and no longer says lint does not block. (#35)
- `orchestrate` reviews the commits that seam-check and local E2E fixes add before it reports. Those commits used to reach the PR unreviewed, because `ship --reviewed` skips the review there. (#34)
- `orchestrate` fetches each repo's base in step 1 and asks before it builds on a local base that is behind `origin`. (#34)
- `orchestrate` gives a dependent builder the path of its input inside the first builder's worktree, where the unmerged output is. (#34)
- `orchestrate` asks a builder for a `SHIPPED`, `DRAFT` or `NOT SHIPPED` line after `ship`, and for `FIXED` after a finding from the DONE review, so those turns are no longer read as a stalled builder. (#34)

### Changed

- `ship --issue N` wins over a number found in the branch name or a commit message. A bare `#N` in a commit message is no longer turned into `Closes #N`; it needs a closing keyword (`Closes`, `Fixes`, `Resolves` and their other forms) in front of it. (#35)
- `ship` runs `code-review` in a subagent for Medium and High tiers, so the review is done by a context that did not write the diff. Low tier still runs inline. (#35)

## [0.7.2] - 2026-11-15

### Fixed

- `heavy.sh` no longer removes a live holder's lock when the previous holder finished while a waiter was still checking it with `ps`. A lock counts as stale only while its info still names the holder that was checked. (#32)

### Changed

- `heavy.sh` takes its lock by hard-linking a finished info file into place, and the lock directory stays between runs. Let a heavy command started by an older version finish before updating: that version removes the directory when it releases. (#32)

## [0.7.1] - 2026-11-15

### Fixed

- `heavy.sh` no longer lets two commands run at once when several waiters meet a dead holder's lock that has no owner file. On systems where `mkdir` also succeeds on an existing directory, one waiter could take that lock while the others removed it as stale. (#30)

## [0.7.0] - 2026-11-15

### Added

- `orchestrate` runs every builder at `high` effort, whatever its model. A coordinator below `high` raises the builder between a `READY` message and `GO`, before the first task, and the report names each builder's model and effort. (#27)

### Fixed

- `orchestrate` works from a coordinator on a tier above Opus: an Opus builder no longer needs the coordinator to be on Opus itself, the Opus id comes from the model list, and an escalated builder returns to the model it started on. (#25)
- `orchestrate` runs 3+ repos in batches of 2, since the coordinator only gets a turn once every builder is idle, and says what to do when the app refuses a later `start_session`. (#26)
- `orchestrate` handles a builder that ends its turn without an expected line: it answers once, goes to the user the second time, and raises a builder that skipped `READY` before its first `FIX`. (#28)

## [0.6.0] - 2026-11-13

### Added

- `deliver continue <PR>` runs dev E2E for a merged PR that never went through `deliver`: it writes the criteria and scenarios from the PR, its diff and its issue, and posts the dev result comment. `--with <PR URL> ...` waits for PRs in other repos to be live too and comments on each. (#19)
- `merged` suggests `/deliver continue <PR>` for a Medium or High risk PR without E2E in a repo that has a dev environment. (#19)
- `orchestrate` runs a local E2E across the repos before shipping: the server builder starts its app, the client builder runs one scenario per contract endpoint against it, and after `ship` the result is added to the client PR's Test plan and commented on every PR. (#20)
- `orchestrate` suggests one cross-repo dev E2E (`/deliver continue <client PR> --with <other PRs>`) once every PR is merged. (#19)

### Changed

- `deliver` posts its E2E results where the team reads them: one result comment per phase (local, then dev) on the PR and on the issue the task came from. Before, local results sat only in the PR body and the issue got nothing. (#18)
- `deliver` passes the issue to `ship`, so its PR carries `Closes #N`. (#18)
- `orchestrate` has each finished branch reviewed by a fresh reviewer subagent on the coordinator's model. Before, the builder reviewed its own branch. The builder now only fixes, can dispute a finding with evidence, and every round of fixes is reviewed again. (#21)

### Fixed

- `recheck` takes its baseline only from your own `reviewed:` markers. A teammate's marker at the PR head used to make a PR you had not re-reviewed look unchanged. (#22)
- `orchestrate`'s reviewer rates a finding by what happens when it fails: damage that cannot be undone is never below Medium, however rare its trigger, so it reaches the builder as a `FIX`. A rare over-deletion used to be labelled Low and stay in the report. (#23)

## [0.5.0] - 2026-11-10

### Added

- `orchestrate`: the coordinator consults its advisor once after the cross-repo seam check, and a builder consults its advisor before sending `BLOCKED`. (#13)
- `release` also releases a Claude Code plugin, bumping `version` in `.claude-plugin/plugin.json` when the repo has no `package.json`. (#14)
- `recheck`, `pr-review --comment` and `deliver` consult the advisor, when the session has one, before the step nobody else reviews: posting the review, and fixing the pass criteria. (#16)

### Changed

- `deliver` asks its two fixed questions in the user's language instead of Indonesian. (#16)
- Gates in `pr-review`, `recheck` and `orchestrate` builders run through the machine-wide `heavy.sh` lock, as `ship` and `deliver` already did. (#14)

### Fixed

- `merged` no longer suggests a plan that already shipped but whose checkboxes were never ticked. (#14)
- `autopilot` finds an open review session by its title; the trimmed session name could lose the PR number. (#14)
- `merged` also removes a leftover `pr-review-<N>` branch once that PR is merged. (#16)
- `heavy.sh` no longer lets two heavy commands run at once on Ubuntu 26.04, where racing `mkdir` calls can all succeed. (#14)

## [0.4.0] - 2026-11-05

### Changed

- `autopilot` is renamed to `deliver` (`/deliver <task>`, `/deliver continue [PR]`). Runs under `.autopilot/` are still found. Install, tests, build and the local E2E now run one at a time across the machine (`heavy.sh`). (#8)

### Added

- `autopilot`: a coordinator that picks up issues by a per-repo rule (`## Pickup` in `.claude/autopilot.md`), review requests and Slack mentions, and starts one session per item. One `## Pickup` at a workspace root covers every clone under it. Slack replies are drafts until you approve them. (#8, #10)
- `review-queue` offers to archive earlier review sessions whose PR has been merged, in the same confirmation as the new reviews. Interval ticks announce each one once. (#11)

### Fixed

- `autopilot` keeps only Slack messages that actually mention you. (#9)
- `merged` asks its Next step through AskUserQuestion, and `review-queue` sends a notification when its queue drains. (#7)

## [0.3.0] - 2026-11-03

### Added

- `autopilot` skill: one task from pass criteria to a PR with local E2E evidence, then the same E2E scenarios on dev after you merge, reported in five lines. `merged` suggests `/autopilot continue <PR>` when a run is pending. (#5)

## [0.2.0] - 2026-11-03

### Added

- `review-queue` skill: finds every PR that requests your review and runs `pr-review` or `recheck` on each in its own session. `--every <interval>` keeps checking on a loop. (#2)

### Fixed

- `review-queue` asks for the clone root when neither `--root` nor `REVIEW_QUEUE_ROOT` is set, instead of defaulting to `~/Repositories`. (#3)

## [0.1.0] - 2026-10-30

### Added

- Installable Claude Code plugin `zahidakhyar-skills`, served from the `zahidakhyar` marketplace in this repo.
- Skills: `ship`, `pr-review`, `recheck`, `merged`, `release`, `orchestrate`, `learned`.
- Bundled default review protocol for `pr-review` and `recheck`, overridable per repo with `REVIEW.md`.

[Unreleased]: https://github.com/zahidakhyar/skills/compare/v0.16.0...HEAD
[0.16.0]: https://github.com/zahidakhyar/skills/compare/v0.15.2...v0.16.0
[0.15.2]: https://github.com/zahidakhyar/skills/compare/v0.15.1...v0.15.2
[0.15.1]: https://github.com/zahidakhyar/skills/compare/v0.15.0...v0.15.1
[0.15.0]: https://github.com/zahidakhyar/skills/compare/v0.14.0...v0.15.0
[0.14.0]: https://github.com/zahidakhyar/skills/compare/v0.13.0...v0.14.0
[0.13.0]: https://github.com/zahidakhyar/skills/compare/v0.12.0...v0.13.0
[0.12.0]: https://github.com/zahidakhyar/skills/compare/v0.11.0...v0.12.0
[0.11.0]: https://github.com/zahidakhyar/skills/compare/v0.10.0...v0.11.0
[0.10.0]: https://github.com/zahidakhyar/skills/compare/v0.9.1...v0.10.0
[0.9.1]: https://github.com/zahidakhyar/skills/compare/v0.9.0...v0.9.1
[0.9.0]: https://github.com/zahidakhyar/skills/compare/v0.8.0...v0.9.0
[0.8.0]: https://github.com/zahidakhyar/skills/compare/v0.7.4...v0.8.0
[0.7.4]: https://github.com/zahidakhyar/skills/compare/v0.7.3...v0.7.4
[0.7.3]: https://github.com/zahidakhyar/skills/compare/v0.7.2...v0.7.3
[0.7.2]: https://github.com/zahidakhyar/skills/compare/v0.7.1...v0.7.2
[0.7.1]: https://github.com/zahidakhyar/skills/compare/v0.7.0...v0.7.1
[0.7.0]: https://github.com/zahidakhyar/skills/compare/v0.6.0...v0.7.0
[0.6.0]: https://github.com/zahidakhyar/skills/compare/v0.5.0...v0.6.0
[0.5.0]: https://github.com/zahidakhyar/skills/compare/v0.4.0...v0.5.0
[0.4.0]: https://github.com/zahidakhyar/skills/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/zahidakhyar/skills/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/zahidakhyar/skills/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/zahidakhyar/skills/releases/tag/v0.1.0
