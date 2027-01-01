---
name: merged
description: 'Use when a pull request has just been merged and the local checkout still carries its leftovers — the user says "sudah ku merge, cleanup", "PR-nya sudah merge, bersihin", "cleanup branch", "post-merge cleanup", or types `/merged [PR number | branch ...] [--close-issues | --keep-issues] [--dry-run]`, also for several PRs at once ("keduanya sudah merge"). Also use right after a hotfix PR to main is merged, when dev may need a back-merge check, and when a merged PR''s `Closes #N` did not close the issue because the PR targeted a non-default branch, or when a PR is merged and the user asks what to do next ("habis ini ngapain"). Not for merging the PR itself.'
---

# Merged

Clean up after a PR merge, then point to the next piece of work. Runs without confirmation except at the points marked **ask**.

## Arguments

A token starting with `--` is a flag; every other token is a PR ref: a number, a branch name, or in a workspace of several repos `repo#N` (the sub-repo directory `repo`, PR `N`) or `owner/repo#N` (`-R owner/repo`, run in the clone whose `origin` is that repo). Split those before any `gh` call; `gh pr view` takes only the number. No ref → the current branch. Several refs → steps 0–7 run once per PR, one table row each, and step 8 runs once for all of them. Words instead of refs ("keduanya", "ketiganya", "both", "all") → the PRs this conversation opened or named; none found → **ask**.

| Flag | Effect |
|---|---|
| `--dry-run` | Show the commands that would run; execute nothing that changes state. |
| `--close-issues` | Step 6 closes every `OPEN` issue it collects, whatever the repo's close mode. |
| `--keep-issues` | Step 6 closes nothing and only reports. |

## Flow

`gh` answers `HTTP 403: GitHub GraphQL is not available` (a Claude Code cloud session) → read `${CLAUDE_SKILL_DIR}/../shipit/references/github-rest.md` once and use its REST form of every `gh` command below. It is not an authentication error.

0. **Repo** — detect sub-repos: `for d in */; do [ -d "$d.git" ] && echo "$d"; done`. No output → the current repo only. Output (a layout like `acme/` or the `workspace/` root) → look for the PR in each sub-repo (`gh pr view <ref>` from inside that directory); steps 1–7 run in the sub-repo that holds the PR. Other sub-repos are left alone: not pulled, not in the table. PR found in more than one sub-repo → pick the one whose head branch still exists locally (`git -C <dir> branch --list <head>`); still more than one, or none → **ask** which repo.

1. **PR** — from the ref or the current branch.
   `gh pr view <ref> --json number,url,state,mergedAt,baseRefName,headRefName,body,closingIssuesReferences`
   `state` is not `MERGED` → stop, report the state. Delete nothing. Cleanup is only for PRs already in base.
   `<head>` is a long-lived branch (`dev`, `develop`, `main`, `master`, or the repo's default branch; the case of a `dev` → `main` release PR) → steps 2, 4 and 5 are skipped, their columns `-`. Steps 3, 6 and 7 still run.

2. **Worktree** — `git worktree list --porcelain`. If `<head>` is checked out in another worktree: `git -C <path> status --porcelain` must be empty → `git worktree remove <path>`. Has changes → **ask**.

3. **Base** — `git status --porcelain` in the current checkout must be empty; changes → **ask** before switching branches. Then `git checkout <base>`, `git pull --ff-only`, record `git rev-parse --short <base>` for the `base@sha` column. Fast-forward fails → report, never reset/force.

4. **Local branch** — if `git branch --list <head>` exists → `git branch -D <head>` (`-d` refuses squash-merged branches; `-D` is safe because step 1 already confirmed MERGED). Missing → column `clean`, no command. Also leftover review branches: `git branch --list 'pr-*'`, take the number from `pr-<N>[-suffix]` or `pr-review-<N>` (what `pr-review` leaves behind when it stops early), `gh pr view <N> --json state`; `MERGED` → `git branch -D`, otherwise leave it. The count goes in the `local branch` column.

5. **Remote** — `git fetch --prune`. If `git ls-remote --heads origin <head>` still exists → `git push origin --delete <head>`.

6. **Issue** — GitHub acts on `Closes #N` only for PRs into the default branch, so a PR into `dev` leaves its issue open; this step closes it, when the repo's close mode says so. The mode is the first uncommented `close:` line of the `## Issues` section in `.claude/autopilot.md`: `close: merge` (the work is done once merged) or `close: production [<branch>]` (an issue closes once its change reaches the production branch: `<branch>` when given, else the repo's default branch). A repo whose file has no uncommented `close:` line there takes the nearest `.claude/autopilot.md` above it that has one, so one file at a workspace root covers every clone under it; none anywhere → `merge`.

   Collect issue refs, without duplicates:
   - `closingIssuesReferences` from step 1 (GitHub fills it only for PRs into the default branch; for PRs into `dev` it is empty).
   - `body` from step 1, matched against GitHub's closing keywords (case-insensitive):
     `\b(close[sd]?|fix(e[sd])?|resolve[sd]?)\s+([\w.-]+/[\w.-]+)?#(\d+)` — `#N` = this repo, `owner/repo#N` = another repo (use `-R owner/repo` in the `gh issue` command).
   - Mode `production` and base is the production branch (a release PR) → also the refs of the PRs it carries: `gh api repos/{owner}/{repo}/pulls/<N>/commits --paginate --jq '.[].commit.message | split("\n")[0]'`, take every `(#M)` (a squash merge) and every `Merge pull request #M` (a merge commit), then collect each `gh pr view <M> --json body,closingIssuesReferences` the same two ways.

   No refs → column `-`. For each ref: `gh issue view <N> [-R owner/repo] --json state,url`.
   - `CLOSED` → `clean`.
   - `OPEN` → closed when `--close-issues` is set, or when `--keep-issues` is not set and either the mode is `merge`, or the mode is `production` and base is the production branch. Close with `gh issue close <N> [-R owner/repo] --comment "Merged in <PR url>"` (`Released in <PR url>` in mode `production`) → column `closed`. The comment is required: GitHub's auto-close links the PR, and a manual close without a comment loses that trail. The board moves the issue to Done on its own through the built-in "Item closed" workflow; do not touch the board.
   - `OPEN` and not closed → column `open`, and one line below the table with the reason: `#N closes when a release reaches <production branch> (close: production)` or `#N kept open (--keep-issues)`.

7. **Back-merge** — if base is `main` and a `dev` branch exists: `git merge-tree --write-tree origin/dev origin/main`, then compare its first line with `git rev-parse origin/dev^{tree}`. Equal → dev is not behind (merge or squash commits from a release do not count). Different → report "main has changes that dev does not have yet" plus `git log --no-merges --oneline origin/dev..origin/main` as information (it may include release squash commits); do not merge yourself. The user decides.

8. **Next** — read-only, runs even with `--dry-run`. Collect candidates in the repo steps 1–7 worked on:
   - **Deliver** — `bash ${CLAUDE_SKILL_DIR}/../deliver/scripts/run_dir.sh --find <N>` exits 0 and that folder's `state.json` has a `phase` other than `done` or `dev-testing` → candidate "`/deliver continue <N>`": dev E2E for this PR is still pending.
   - **Dev E2E** — `run_dir.sh --find <N>` finds nothing (the PR did not come through `deliver`), the PR's base is the branch dev deploys from (`dev` or `develop` when the repo has one; in a repo without either, the default branch, and only when `.claude/autopilot.md` has a `## dev_url` section), and the PR's tier is Medium or High (the body's `## Risk` line, `Low|Medium|High: …`; no such line → the table in the `shipit` skill, step 6a, on the PR's files) → candidate "`/deliver continue <N>`": nothing has tested this PR end to end, and `deliver` writes the scenarios from the PR and comments the dev result on it. Any of the three missing → no candidate.
   - **Plan** — `grep -c -- '- \[ \]' docs/superpowers/plans/*.md` (missing dir → skip). A plan whose title or filename matches this PR (head branch, PR title) and still has unchecked tasks → candidate "skipped step": list the unchecked task titles, unless the plan already shipped. Other plans with unchecked tasks → candidate "next plan", oldest file first, unless the plan already shipped. Check each such plan:
     ```bash
     d=$(basename <plan> | grep -oE '^[0-9]{4}-[0-9]{2}-[0-9]{2}')
     grep -E '^\s*- Create:' <plan> | grep -oE '`[^`]+`' | tr -d '`' | sed -E 's/:[0-9,-]+$//' | grep -E '\.[a-z]+$' | sort -u |
       while read -r p; do [ -n "$(git log --since="$d 00:00" --format=%h -1 -- "$p")" ] && echo "built $p" || echo "open $p"; done
     ```
     Every path `built` → the plan was carried out and its boxes were never ticked: drop it, and say so in one line below the table with the command that removes it and its spec (the file in `docs/superpowers/specs/` sharing its date and topic, when one exists): `<plan file> looks shipped, checkboxes never ticked. Remove: rm <plan file> [<spec file>]`. Do not run it: these files are untracked, so a deletion cannot be undone, and the user says yes first. Any path `open`, no date prefix, or no `Create:` path → it stays a candidate. The check asks git for a commit since the plan's date, not `ls` for the file: a later change may have moved the file away, and a path the plan reuses existed before the plan did. A spec in `docs/superpowers/specs/` whose phases have no plan file yet → candidate "plan not written".
   - **Session** — what this conversation left open and no other source records: work the user deferred ("later", "after this", "after merge", in any language); follow-ups you named in replies or `wrap_up` recaps, and items reported as not done or not verified; `start_session` cards proposed but not started. When `/merged` runs in a session other than the one that built the PR, search that session instead: `search_session_transcripts` with the PR number and head branch (desktop app only; tool missing → skip this source and say so in one line). Drop any item a later message or this PR already settled.
   - **Follow-up** — `gh api repos/{owner}/{repo}/pulls/<N>/comments --jq '.[] | select(.body | test("^\\*\\*(Low|Pre-existing)\\*\\*")) | {path, line, body}'`. Keep only items no open issue references yet (`gh issue list --search "<path>" --state open`).
   - **Release** — base is `dev` → `git rev-list --count origin/main..origin/dev`; non-zero → candidate "`/release`" with the count.
   - **Issue** — `gh issue list --assignee @me --state open --limit 5 --json number,title,labels`, excluding issues step 6 just closed.

   Pick exactly one recommendation, in this priority: deliver > skipped step > deferred by the user > dev E2E > next plan > plan not written > release > follow-up (session or review) > issue.


## Output

One table, one row per repo that steps 1–7 worked on, no narration:

| repo | base@sha | local branch | remote | worktree | issue | back-merge |

Cell values: `deleted` / `removed` / `closed` = done, `clean` = already gone (or already closed) before cleanup, `open` = issue still open and the flag was not given, `-` = not relevant to this PR (e.g. no issue ref, base is not `main`). Anything needing a decision (dirty checkout, dirty worktree, issue still open, dev behind) is written below the table, one line per item.

Last, the result of step 8, always present:

```
Next: <recommendation> — <reason, under 12 words>
Others: <at most 2 other candidates, one line each>
```

No candidates → only `Next: no tracked work left.` Whenever a candidate exists, ask it: first option = the recommendation; second = the top `Others` item, when there is one. Another skill running `/merged` as one of its steps (`orchestrate`) asks in its own report instead; print the output only.

- Host has `mcp__ccd_turn__wrap_up` → call it before the output above, so the output is the turn's final message: the app can cut text written before a tool call to a short summary. That order holds with no candidates too, where `wrap_up` carries the recap alone. With a candidate, first send one `PushNotification` naming the recommendation (the `wrap_up` box does not reach the user's phone), then put the question in `ask` and one button per option. A button is a 1–3 word name for its candidate with no leading `/` ("Continue deliver", "Release"); the full command stays in the `Next:` line.
- Host without it → `AskUserQuestion` (it reaches the user's phone) after the output, the first option labelled "(Recommended)".

## Never

- force-push, `reset --hard`, or delete a branch whose PR is not `MERGED`
- close an issue against the repo's close mode or `--keep-issues`, or one step 6 did not collect for this PR — issues are closed only through step 6
- merge `dev` ← `main` yourself — report only
- start the recommended work yourself — step 8 only suggests; the user picks
- repeat inspections (`git log`, `git branch -a`, `git status`) beyond what the flow names; `gh pr view` + `git worktree list` already give enough data
