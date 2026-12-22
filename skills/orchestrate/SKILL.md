---
name: orchestrate
description: Use when one or more implementation plans are ready and the user wants them built in separate builder sessions while this session stays the coordinator — types `/orchestrate [plan path ...] [--contract <path>] [--opus]`, or says "orchestrate ini", "kerjakan plan 1", "jalankan plan ini di session lain", "handoff ke builder", "session ini planner/parent, buat child-nya", "task cross repo", "BE dan FE sekaligus", "kerjakan di 2 repo", "jadi parent untuk ini". Especially use it for cross-repo work (backend + frontend, service + client) where several repos must agree on one API contract. Not for writing the plans (writing-plans) and not for interval loops (/loop).
---

# Orchestrate

This session is the **coordinator**. It hands each plan to its own child session (one per repo), keeps the shared contract, relays changes between children, and reviews the combined result. It never edits code itself: once it starts building, its context fills up and nobody is left holding the overall picture.

One plan in one repo is just the N=1 case of the same flow.

Children execute their plan **inline** (`superpowers:executing-plans`) by default, whatever execution skill the plan recommends. This skill already reviews at the end (step 5 review-fix loop, step 6 seam check, the coordinator's diff review), so the per-task review of `superpowers:subagent-driven-development` mostly duplicates it, while costing a cold-start subagent per task and handing tasks it judges mechanical to a cheap model. Inline, the child's own model writes every line, so the model choice below is what actually shapes the code. Exception: a plan with more than 10 tasks uses `subagent-driven-development`, because one context carrying that many tasks degrades by the last ones, and a fresh subagent per task is worth its cost there.

Children run on Sonnet at `high` effort. Quality comes from two backstops rather than a pricier default: a review of each finished branch by a fresh reviewer on the coordinator's model, or on Opus when the coordinator runs on Sonnet or Haiku (step 5), and a temporary escalation to the coordinator's model when a child is stuck, which needs a coordinator above the child's tier (see "Escalation").

The model is set **per child**, because in cross-repo work usually only one side needs it: a UI-heavy frontend plan benefits from Opus, while the backend child does fine on Sonnet. An Opus child costs several times a Sonnet one, so the coordinator recommends it per plan (step 3) and the user decides. `--opus` skips the question and runs every child on Opus.

Steps 5 to 8 and the builder prompt live in `references/`. Read the file when its step starts, and again when a compaction happened since you last read it: the messages in it are sent as written, never from memory.

| When | Read |
|---|---|
| Step 3, before the first spawn | [`references/builder-prompt.md`](references/builder-prompt.md) |
| Step 5, every child is DONE | [`references/review-loop.md`](references/review-loop.md) |
| Step 6, 2+ repos and every repo clean | [`references/seam.md`](references/seam.md) |
| Step 7, before the report | [`references/ship.md`](references/ship.md) |
| Step 8, the user says the PRs are merged | [`references/cleanup.md`](references/cleanup.md) |

`heavy.sh` in those files is `${CLAUDE_SKILL_DIR}/../deliver/scripts/heavy.sh` (write its absolute path in a prompt); its lines apply only when that file exists.

## Flow

### 1. Collect the plans

Arguments = plan paths, or unambiguous references from context ("plan 1 and 2" = plan files already named in the conversation). No argument → `ls -t docs/superpowers/plans/*.md | head -1` in the current repo. Any path ambiguous or missing → stop and ask.

For each plan, read sparingly. Do not `Read` whole plans, do not explore the codebases:
- `sed -n '1,25p' <plan>` → Goal.
- `grep -nE '^#{2,3} (Task|Phase) [0-9]+' <plan>` → N tasks (0 → ask whether this is a plan file). Execution skill: N ≤ 10 → `superpowers:executing-plans`, N > 10 → `superpowers:subagent-driven-development`.
- Repo root: `git -C "$(dirname <plan>)" rev-parse --show-toplevel`. Two plans in the same repo → ask whether they should run in one child, sequentially; two writers in one repo collide.
- Slug: file name without date prefix and `.md`.
- Base branch: `dev` → `develop` → the repo's default branch, first that exists as a local branch (`git -C <repo root> show-ref --verify --quiet refs/heads/<b>`). The worktree is cut from it, so a remote-only `origin/dev` does not count. Then `git -C <repo root> fetch origin <base>` and `git -C <repo root> rev-list --count <base>..origin/<base>`. Above 0 → the child would build on old code: tell the user how many commits the local base is behind and ask whether to fast-forward it first (`git -C <repo root> merge --ff-only origin/<base>` when `<base>` is the branch checked out there, otherwise `git -C <repo root> fetch origin <base>:<base>`) or to build on it as it is. Git refuses the fast-forward (the local base has commits of its own, or local changes are in the way) → leave it and let the user decide. No `origin` remote, or the fetch fails → carry on and say so in the report.
- Final verification: the `test`/`lint`/`typecheck` scripts in that repo's `package.json`, or the test command in its CLAUDE.md.
- Already done? `ls` the first and last `Create:` paths. Last exists → report it and drop that plan.
- UI-heavy? Run:
  ```bash
  files=$(grep -E '^\s*- (Create|Modify):' <plan> | grep -oE '`[^`]+`' | tr -d '`' | sed -E 's/:[0-9,-]+$//' | grep -E '\.[a-z]+$' | grep -vE '\.(test|spec|stories)\.' | sort -u)
  echo "$(echo "$files" | grep -cE '\.(tsx|jsx|vue|svelte|css|scss)$|tailwind\.config\.') of $(echo "$files" | grep -c .)"
  ```
  It takes every backticked path on `Create:`/`Modify:` lines (plans often list several per line), strips line ranges like `:86-122`, and drops tests, which do not need a design eye. UI files = component and style files; in a Next.js app router, components sit next to `page.tsx`, so file type beats folder name. More than half → UI-heavy. Keep the "X of Y" for the question in step 3.

### 2. Lock the contract (only when there are 2+ repos)

The contract is everything both sides must agree on: routes and methods, request/response shapes, field names and types, error codes, event names and payloads, env vars one side reads from the other.

- `--contract <path>` given → use it.
- Otherwise look for a contract section in the plans. Found → copy it into `docs/superpowers/contracts/<slug>.md` in the repo that owns the source of truth (usually the backend).
- Neither → draft it from the plans' Goal and task headers, write it to that path, and show it to the user. Spawn nothing until they confirm: a wrong contract means two children build the wrong thing in parallel.

Children read the contract by absolute path and must not edit it. A change goes through the coordinator (step 4), which is the whole point of having one.

Single repo → skip this step.

### 3. Spawn the children

Default: children in parallel, since the locked contract lets each side build against it, but **at most 2 working at once**. The limit is local RAM: agent reasoning runs remotely, while each child's `tsc`, test runs, and builds run on this machine and can take 1–2 GB each. With 3+ repos, run them in batches of 2: this session gets a turn only once every working child is idle (step 4), so the next batch starts when the whole current batch has reported DONE, not when one of the two finishes. Run one after another only when one child needs the other's output to exist (a client generated from the backend's OpenAPI file, a migration the other side queries). Then spawn the dependent child after the first reports DONE. That output sits on the first child's unmerged branch, which the dependent child's own repo cannot see, so its builder prompt carries the input line with the file's absolute path inside the first child's worktree (`git -C <first repo root> worktree list --porcelain`, the entry whose `branch` is the first child's, plus the path the first plan's `Create:` line gives that file; no such line, because a command generates it → ask the first child for the path; `ls` it before spawning). A later `FIX` that changes that file → `SendMessage` the dependent child what changed, like a contract change.

A later spawn (second batch, dependent child) runs on a turn a child's note started, not the user, and the app can refuse `start_session` there, in particular for a repo outside this session's folder. Refused → do not retry, and do not build that plan yourself. Tell the user in one line which child is waiting and that a message from them starts it, finish this turn's step 4 reviews, end the turn, and make the same call on their reply. A plan whose child has not started is not DONE, so step 5 waits for it. Ask in plain text, not through a question dialog (`AskUserQuestion`): its answer comes back inside the same turn, which is still not the user's.

First `mcp__ccd_session_mgmt__get_session("self")` → the coordinator's `local_…` id, which every builder prompt needs, its model, and its effort.

**Pick each child's model.**
- `--opus` → every child on Opus, no question.
- Otherwise, any UI-heavy plan → ask once, before spawning, in the same message as the contract confirmation when step 2 drafted one: "The <repo> plan is UI-heavy (<count> files). Run the <repo> child on Opus?" Yes → that child on Opus. The other children stay on Sonnet.
- No UI-heavy plan → all Sonnet, no question.

Any child on Opus → the coordinator must be on Opus or a tier above it (Fable): the app caps a child at its parent's model, so on a cheaper coordinator the choice would silently do nothing. Coordinator on Sonnet or Haiku → stop and ask the user to switch this session to Opus in the model menu first.

**Every child runs at `high` effort**, whatever its model. A builder works through its plan with nobody steering it, and that is the case higher effort is for: it checks more edge cases and verifies more of its work before it reports. `start_session` cannot give a child more effort than its parent, so the way to get there depends on this session's effort:
- `high` or above → pass `effort: "high"` to `start_session`.
- Below `high` → leave `effort` out and include the READY line of the builder prompt. When the child's `READY` message arrives: `mcp__ccd_session_mgmt__set_session_effort(<child id>, "high")`, then `SendMessage` the child `GO`. A new level applies from the child's next turn, which is why the child waits before its first task instead of being raised mid-build. The app may ask the user to approve the raise. Declined → send `GO` anyway: the child stays at the effort it inherited from this session (`get_session(<child id>)` shows it), and the report names that level.

For each plan, call `mcp__ccd_session__start_session`:
- `initiation`: `"user_asked"` (the user asked for builder sessions by invoking this skill)
- `context`: `"fresh"`
- `title`: `Build (<repo name>): <plan title without "Implementation Plan">`
- `name`: `<repo-name>-<slug>`, trimmed to 24 chars
- `cwd`: the repo root, when it differs from this session's folder
- `use_worktree`: `true`, `branch_name`: the slug, `source_branch`: the base branch
- `model`: the model picked above. Sonnet and Opus = the current id of that tier from the system prompt's model list (e.g. `claude-sonnet-5-5`, `claude-opus-5-5`), also when this session runs on a tier above Opus. A wrong id is silently ignored
- `effort`: `"high"` when this session is at `high` or above, otherwise omitted (see above)
- `wake_when_done`: `true`
- `prompt`: the builder prompt from [`references/builder-prompt.md`](references/builder-prompt.md), filled in
- `background`: the overall goal across all repos, the other children's repos and what they build, and that the contract is locked

Record each child's `local_…` session id from the result, and the model it was started on. Link each one to the user as `[title](#<id>)`.

### 4. Coordinate

Two channels reach this session, and they arrive at different times:
- `READY`, `BLOCKED` and `CONTRACT` come as cross-session messages from the child, the moment it sends them. This matters: end-of-turn notes only wake the coordinator once **every** child is idle, so a contract question sent only as a final message would wait while the other child keeps building against the old contract.
- `DONE` comes as the end-of-turn note, quoting the start of the child's final message.

Always address a child with `SendMessage` `to` = its `local_…` id from the `start_session` result, not its display name.

- `READY` → raise that child's effort and send `GO` (step 3), once per child: the end-of-turn note of that same turn needs no second `GO`.
- `BLOCKED: <question>` → answer it from the plans, the contract, or the code. If they cannot settle it, ask the user and send the answer to the child.
- `CONTRACT: <proposed change>` → decide with the user. Accepted → edit the contract file, then `SendMessage` every affected child: the exact change and the contract path. Rejected → tell the requesting child to build against the contract as it stands.
- `DONE` → review that repo: `git -C <repo root> log --oneline <base>..<branch>` and `git -C <repo root> diff <base>...<branch>` against the plan's Goal. A finding to fix → `SendMessage` that child `FIX: <finding>, then <final verification>, commit, end your turn with FIXED`, and check the fix diff on `FIXED`. This pass checks that the branch does what the plan says; the bug review is step 5's, by a separate reviewer.
- An end-of-turn note that opens with none of these lines, nor with the reply line a later step asked for (`FIXED`, `SERVING`, `E2E`, `STOPPED`, `SHIPPED`, `DRAFT`, `COMMENTED`, `SETTLED`, `PUSHED`, their `CANNOT` and `NOT` forms) (a question, an error, a child that stopped before `READY`) → the child is idle and nothing will move it. Read the note, then `SendMessage` the child what it needs: the answer, or the step it skipped, and the line its turn must end with. The same child does it a second time → tell the user instead of sending a third message. A note that opens with a PR URL after `/shipit` is not this case: step 7 handles it.
- `DONE` from a child that was given the READY line and never sent it → it built at the effort it inherited. Review it as usual, name that level in the report, and raise the child to `high` (step 3's `set_session_effort` call) before its first `FIX`.

A note is the child's claim, not proof. Check the diff before telling the user anything is done.

#### Escalation

Skip this for a child already on this session's tier (Opus child, Opus coordinator, whatever the exact ids): there is nothing to escalate to, and a child stuck there points at the plan or contract.

Two signals mean the child's model is the bottleneck, not the plan:
- the same child sends `BLOCKED` twice on the same task, or
- the review-fix loop (step 5) reaches round 3 with High/Medium still open.

Then, before sending the answer or the round-3 `FIX`: `mcp__ccd_session_mgmt__set_session_model(<child id>, <this session's own model id>)`. The child is idle while it waits, so the switch applies to exactly the turn you are about to start. Using the coordinator's own model avoids an approval prompt and the app's rule that a child cannot outrank its parent. When that turn ends, switch the child back to the model it was started on (step 3), and mention the escalation in the final report. Escalate one child at a time and only for that turn; escalating as a default just turns the whole run into one on the coordinator's model.

### 5. Review-fix loop per repo (automatic)

Runs without asking the user, once every child is DONE: a fresh reviewer subagent on the reviewer tier reviews each branch, the child fixes, up to 3 rounds, at most 2 repos at once. A repo leaves clean when no High or Medium is left, and its reviewed commit is noted. Follow [`references/review-loop.md`](references/review-loop.md), which holds the reviewer brief and the severity definitions.

### 6. Combined review and fix (2+ repos, automatic)

Seam check against the contract, a second look by one reviewer, a local E2E of the client against the server, then a review of this step's fixes. Follow [`references/seam.md`](references/seam.md), which holds the `SERVE`, `E2E` and `STOP` messages. One repo → skip to step 7.

### 7. Report and ship

Report, then wait: nothing is pushed until the user says to ship. After that `/shipit` runs in each child, the E2E result goes on the PRs, the PR bodies are swept for lines this session can settle, and the servers get `STOP`. Follow [`references/ship.md`](references/ship.md).

### 8. Cleanup after merge

Runs when the user says the PRs are merged: archive the children, then `/merged` per repo. Follow [`references/cleanup.md`](references/cleanup.md).

## Common mistakes

| Mistake | Fix |
|---|---|
| Coordinator starts editing code in one repo | It only plans, relays, and reviews |
| Spawning before the user confirmed a drafted contract | Children build the wrong thing in parallel; confirm first |
| A child edits the contract to unblock itself | The other child never learns; changes go through `CONTRACT:` |
| Relaying a contract change to only the child that asked | Send it to every child that builds against that part |
| Prompt says "the plan above" or "as discussed" | Children never saw this conversation; name every path and value |
| Trusting a DONE note | Read the diff before reporting |
| Two children writing in the same repo | One child per repo; run same-repo plans in sequence |
| Retrying a refused `start_session` for a later child, or building its plan here | The turn was not the user's; name the waiting child, end the turn, spawn on their reply |
| More than 2 repos building or in review at once | Cap at 2; local `tsc`/tests across 3+ repos can exhaust a small machine's RAM |
| Asking the child to review its own branch | It repeats the assumptions it built with; step 5 spawns a fresh reviewer subagent on the reviewer tier |
| Passing the reviewer the DONE note or your own read of the diff | It then confirms what it was told; the brief carries paths, base, branch and effort only |
| Trusting FIXED without the fix diff | A child can fix past High/Medium or past the plan; check the diff stays in scope |
| Sending `/shipit` without `--reviewed` | The branch gets a second full review on top of step 5 |
| Shipping seam or E2E fix commits that no reviewer saw | `--reviewed` skips `/shipit`'s review, so step 6 runs one reviewer over `<reviewed commit>..<branch>` first |
| Cutting the worktree from a local base that is behind `origin` | Fetch in step 1 and ask before building on old code |
| Pointing a dependent child at the other repo's root for its input | The file is on an unmerged branch; give the path inside the first child's worktree |
| Looping forever on a stubborn finding | Stop after the round cap and report it; it is likely a plan or contract issue |
| Calling the result "bug-free" | Say no High/Medium findings remain from review and seam check |
| Raising a child's effort while it is already building | The level applies from its next turn; raise it between `READY` and `GO` |
| Leaving an escalated child on the coordinator's model | Switch it back to the model it was started on as soon as the escalated turn ends |
| Server app started through `heavy.sh` for the local E2E | It holds the machine-wide lock while it runs, so the client's E2E waits forever; `SERVE` starts it in the background, outside the lock |
| Reporting local E2E from the child's `E2E:` note | Read `result.md`; the note is a claim, and a fail needs the response to pick the side to fix |
| Leaving the server app running after shipping | Send `STOP` whatever the outcome, once `/shipit` and the PR body sweep are done |
| `STOP` before `/shipit`'s visual gate, or telling a child not to start servers | The visual gate has nothing to open and lands as `UNVERIFIED`; keep the servers up until every child answered `/shipit` |
| Reporting while PR bodies hold `UNVERIFIED` lines this session could settle | Run the PR body sweep first: start, re-run or fix what it can, and ask the user for credentials before the report |
| Running `/merged` while the child still holds its worktree | Archive the children first, then `/merged` |
