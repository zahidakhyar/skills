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
- `prompt`: the builder prompt below, filled in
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

Runs without asking the user, once every child is DONE. The goal is branches that reach the PR with no **High** or **Medium** finding left, so the PR review is a formality rather than the first real look.

The review runs in a **reviewer subagent of this session**, never in the child. A child reviewing its own branch brings the assumptions it built with, on the model that wrote the code. The reviewer starts from its brief alone and runs on the **reviewer tier**: `opus` when this session runs on Sonnet or Haiku, otherwise this session's own tier. Pass it as the `Agent` call's `model`, as the one word the tool accepts (`sonnet`, `opus`, `fable`; it is part of the model id from step 3's `get_session("self")`), since an omitted `model` can fall back to a cheaper configured default. The child only fixes.

Same cap as the build: **at most 2 repos in this loop at once**, the rest wait for a free slot. A reviewer runs tests on this machine like a child does, so it counts against the cap, and a repo's reviewer never runs while its child is still working. A reviewer's result arrives when it finishes; a child's `FIXED` note arrives once every child is idle.

Before the first round, settle per repo:
- Effort, from `git -C <repo root> diff --name-only <base>...<branch>`: the risk tier from the table in the `shipit` skill, step 6a. Low → `low`, Medium → `medium`, High → `high`.
- Security review, from the same list: needed when the diff matches the condition in `shipit` step 6c (auth, endpoint input, queries built from input, upload, user HTML, secrets/env).
- The child's worktree path: `git -C <repo root> worktree list --porcelain`, the entry whose `branch` is the child's.

For each repo, up to 3 rounds:
1. Spawn the reviewer: `Agent`, `subagent_type: "general-purpose"`, `model` = the reviewer tier, `prompt` = the reviewer brief below, filled in. Put nothing else in it: not the child's DONE note, not your own reading of the diff. Round 1 with a security review needed → in the same message a second such `Agent` call: "The repo is the checkout at <worktree path>, branch <branch>, base <base>. Your shell starts in another folder and `cd` does not carry over between commands: begin every command with `cd <worktree path> &&`, including the ones the skill tells you to run. Read only: no edit, commit or checkout. Invoke the `security-review` skill and return its markdown report as your final reply." + (heavy.sh exists) "Run any test or build as `bash <heavy.sh path> <command>`." It needs its own subagent because that skill ends the turn it runs in. Give each of its findings a severity label by the definitions in the reviewer brief and treat them like the reviewer's.
2. No High or Medium in the findings → this repo is clean, move to the next. Otherwise note `git -C <repo root> rev-parse <branch>` as the commit before the round, then `SendMessage` the child: `FIX: <every High and Medium finding, as the reviewer wrote it>. Check each one against the code first. Real → fix it. Wrong → leave the code alone and list it under disputed with your evidence (file:line, test output). <Round 1, when the reviewer listed any Low or Nit:> Optional, Low and Nit: <those findings, as the reviewer wrote them>. Fix the ones that take a few lines inside the code the finding names; skip the rest, no evidence needed. <Round 2+:> Leave Low and Nit alone. <Every round:> Leave Pre-existing alone. Then <final verification>, then commit. End your turn with FIXED: <count of High and Medium> fixed, <count> optional fixed, disputed: <finding + evidence, or none>.` Low and Nit ride along on this step's round 1 `FIX` only, never on step 6's, and they never make a repo unclean. A commit that holds only optional fixes is still a fix commit, so item 4 reviews it. The child does not list the ones it skipped: the round 2 reviewer answers fixed or still open for them along with the rest of that `FIX`, and with no round 2 all of them are still open. Those go to the report (step 7).
3. On `FIXED`, check it yourself: `git -C <repo root> diff <commit before the round>..<branch>` (the fixes are real and in scope) and that verification passed. A disputed finding: read the child's evidence against the code. It holds → drop the finding. It does not → keep it for the next `FIX`, with what the evidence misses.
4. The child committed fixes → next round: a new reviewer first, with the round 2+ lines of the brief. It re-checks every earlier finding and reviews the fix commits, because a fix that does exactly what the finding asked is where the next bug tends to sit. Its High and Medium findings and the disputes you rejected go to the child in one `FIX`, sent only after the reviewer has replied. Nothing committed → no reviewer; rejected disputes alone make the next round's `FIX`, and with none left the repo is clean.

Round 3's `FIX` runs escalated (step 4, "Escalation"). After 3 rounds with High/Medium still open, stop looping on that repo and carry the findings into the report. A loop that keeps failing is usually a plan or contract problem, which more automated rounds will not fix.

When a repo leaves this loop, note its reviewed commit: `git -C <repo root> rev-parse <branch>` when it left clean, the commit noted before round 3's `FIX` when it left after round 3, since no reviewer saw that last fix. Step 6 reviews whatever lands on the branch after it.

#### Reviewer brief

```
You review branch <branch> against base <base> in the checkout at <worktree path>. Your shell starts in another folder and `cd` does not carry over between commands: begin every command with `cd <worktree path> &&`, including the ones a skill tells you to run, and read files by absolute path. Read only: no edit, commit, checkout, stash, push or GitHub comment.
<Round 1:> Run /code-review <effort> <branch> against base <base>. No Skill tool, or that skill is not in your list → review `git diff <base>...<branch>` yourself at that effort: read every changed file in full, and the callers of each signature, query or shared helper that changed.
<Round 2+:> Earlier findings: <the findings sent in the last FIX, and any the child disputed>. Fix commits: <commit before the round>..<branch>. For each earlier finding answer fixed or still open, with the line that shows it. Then review `git diff <commit before the round>..<branch>` for bugs the fixes introduced: follow what the changed lines touch (locks and transactions, rule or statement order, connection use, callers).
<Only when heavy.sh exists; write its absolute path:> Run every test, typecheck or build as `bash <heavy.sh path> <command>`.
A run that leaves new untracked files in the checkout (`git status --porcelain`) → remove the files you created before you reply.
Whatever a skill says about where to report, your final reply is the findings as text and nothing else, most severe first, one per line:
<High|Medium|Low|Nit|Pre-existing> `path:line`: <the defect>. Fails when: <input or state → wrong result>.
Rate each finding by what happens when it fails, then by how likely the trigger is. High = bug, data loss or security hole on a path real use reaches. Medium = wrong under realistic input. Damage that cannot be undone (data deleted, erased or overwritten beyond what was asked, money moved, private data exposed) is never below Medium, however rare its trigger. Low = minor and recoverable. Nit = style or naming. Pre-existing = a bug this branch did not introduce. Nothing found → reply "No findings."
```

### 6. Combined review and fix (2+ repos, automatic)

Once every repo is clean, check the seams that no single child could see:
- Every contract route exists on the server side with the same method, path, and status codes.
- Client types and calls match the server's DTOs and response shapes field by field: names, optional vs required, enums, date formats.
- Error codes the client handles are ones the server actually returns.

Each mismatch is a finding with a severity label, by the definitions in step 5's reviewer brief. Send it to the child that has to change (the side that deviates from the contract), with `FIX: <finding>, then <final verification>, commit, end your turn with FIXED`. Check the diff, then re-run this seam check. Up to 2 rounds, then carry what is left into the report.

#### Second look at the seam

Step 5's reviewers each saw one repo, and the seam check above is this session's own reading. So when it ends, clean or at its round cap, one reviewer compares the sides, before the local E2E: `Agent` (foreground), `subagent_type: "general-purpose"`, `model` = step 5's reviewer tier, with this prompt and nothing else. Do not add what your own check found.

```
These repos were built separately against one API contract: <absolute contract path>.
<one line per repo:> <repo>: <serves|calls> it, checkout at <absolute worktree path>, branch <branch>, base <base>.
Your shell's `cd` does not carry over between commands: use absolute paths and `git -C <path>`. Read only: no edit, commit, checkout, test run or GitHub comment.
For every endpoint in the contract, read the server's route, DTO and error handling and the client's call, types and error handling, and compare all three: method, path, status codes, field names, optional vs required, enums, date formats, pagination, auth. Read the code itself, not type names or comments.
Reply with one line per mismatch, most severe first: <High|Medium|Low> <repo that deviates> `path:line` vs <other repo> `path:line`: <the mismatch>. Fails when: <request or response → wrong result>. Then one line naming every endpoint you compared.
```

An endpoint missing from its last line was not compared: check that one yourself. Verify each mismatch in the code, then send the real ones as `FIX`, as in the seam check. Its findings get one round and no second reviewer; what is still open goes into the report. A later `FIX` that changes a file serving or calling a contract endpoint → add "seam check: <commit> came after the second look" to the report. No `Agent` tool → skip it and add "seam check: no second look" to the report.

#### Local E2E across the seam

The seam check compares text. This runs the client against the server, before anything ships. Start it once the seam check leaves no High or Medium and no child is working: two apps and a browser are the heaviest moment of the run. A server is a repo that serves contract endpoints; the client is the repo that calls them (several clients → one after another).

1. `SendMessage` each server child:
   ```
   SERVE: start your app from this worktree for a cross-repo E2E run, with the repo's own start command (the "## start" section of .claude/autopilot.md, else its package.json scripts and compose file).
   - Port: a free one (lsof -iTCP -sTCP:LISTEN -P shows what is taken).
   - Database: its own database name, or its own compose project (docker compose -p e2e-<short name, no slashes>) with host ports changed through env vars or an untracked override file. Never edit a tracked file for this, and never migrate or seed a database another process uses.
   - Env: gitignored .env* files missing here → copy them from <repo root>, then change port and database in the copy.
   - Never stop or reuse a process you did not start.
   - An app from an earlier SERVE still runs → stop it first, keep its database, and migrate again when a migration changed.
   Install, build, migrate and seed go through heavy.sh as usual. Only the app start does not: use Bash run_in_background, because it must outlive your turn and the lock would block the client's run. Note the PID and the compose project or database name for STOP.
   Test accounts: a contract endpoint needs a signed-in user and the seed or fixtures have none with the role it needs → create one in this run's own database, never in one another process uses. Give it a way to sign in that needs no outside service: a password when the app has password login, else a token or session signed with the app's own signing secret (OTP and OAuth logins included). Before signing, set that secret in your .env copy to a new random value and start the app with it, so the token works only against this run's app, never against a deployed one sharing the copied secret. Write each account, its role and how a client signs in as it (the password, or the token and where it goes: header, cookie, storage key) to <worktree>/.e2e/accounts.md, and keep .e2e/ out of git: add it to "$(git rev-parse --git-common-dir)/info/exclude". A login is never a reason for CANNOT SERVE while the app signs its own sessions. Sessions verified only against an outside issuer (JWKS from Clerk, Auth0, Firebase, Supabase) with no local secret → CANNOT SERVE: login needs <issuer>.
   End your turn with SERVING: <base URL>, accounts: <absolute path of accounts.md or of the seed/fixture file with test accounts, or none when no contract endpoint needs a signed-in user>
   or CANNOT SERVE: <the variable or service that is missing>.
   ```
2. `SERVING` with `accounts: none` while a contract endpoint the client calls needs a signed-in user → that child skipped SERVE's test-account rule: send it `SERVE` again once, quoting that rule and the endpoint, before any `E2E`; a second `accounts: none` counts as `CANNOT SERVE`. A note saying how the server authenticates (a secret in its .env, a Bearer token) is the way in, not a reason to stop. On `SERVING` with the accounts the endpoints need, `SendMessage` the client child:
   ```
   E2E: the server runs at <base URL> (test accounts: <path>) <several servers: one "<repo>: <base URL>, accounts <path>" per server>. Run the contract <contract path> through your app against it.
   - <worktree>/.e2e/scenarios.md already exists → reuse it unchanged. Otherwise write it: one scenario per contract endpoint your repo calls, plus at least one error case the contract defines. Each has an ID (S1…), the criterion it proves (what the user sees when that endpoint behaves as the contract says), numbered steps, the expected result. Keep .e2e/ out of git: add it to "$(git rev-parse --git-common-dir)/info/exclude".
   - Point your app at that URL through the env var the contract names, else the one your app reads for the API base URL. Start it on a free port (lsof -iTCP -sTCP:LISTEN -P), never stopping a process you did not start, run every scenario, stop what you started. That whole block goes through heavy.sh.
   - Sign in with the accounts the server named. A token there while your app signs in through OAuth or OTP → put it where your app keeps its session (storage key, cookie, header), as your own auth code shows; sign a session with your own .env secret when your app needs one. A login is never a reason for CANNOT RUN while those exist.
   - Web → the playwright-cli skill. That skill is not installed, or there is no UI → HTTP calls through your client code, and say so in result.md.
   - Write <worktree>/.e2e/result.md. First line: E2E: <n>/<N> pass @ <your HEAD, 7 chars>. Then one line per scenario: pass, or fail with the request sent, what the contract expects, and what came back.
   End your turn with E2E: <n>/<N> pass, <absolute path of result.md>
   or CANNOT RUN: <what is missing>.
   ```
3. Read `result.md`, not the note. A failing scenario is a finding: compare what came back with the contract and send `FIX` to the side that deviates, as in the seam check. After any `FIX`, check the diff and re-run the seam check; after a server fix send `SERVE` again, then `E2E` again. Up to 2 rounds, counted apart from the seam check's, then carry the failure into the report.
4. Leave the servers running here: `/shipit`'s visual gate in step 7 needs them. `STOP` is still mandatory, whatever the outcome: `SendMessage` each server child `STOP: stop the app you started for SERVE and remove its compose project with its volumes (docker compose -p <name> down -v) or drop its database. Nothing of yours is running → nothing to do. End your turn with STOPPED.` Send it once every child has answered step 7's `/shipit` and the PR body sweep is done, or as soon as the user's reply to the report is anything other than ship. A server child that got `SERVE` and has not answered `STOPPED` (the run was interrupted) gets `STOP` before step 8 archives it.
5. Record the tested commit per repo (`git -C <repo root> rev-parse --short <branch>`). `CANNOT SERVE` or `CANNOT RUN` → there is no result: the report says `UNVERIFIED: local E2E, <reason>`. A missing login, account or seed row in this run's own database is not that reason while the app signs its own sessions: send `SERVE` again once with the test-account rule, then `E2E`. Step 7's `E2E-COMMENT` still goes out without a result, so the PRs show why.

#### Review of this step's fixes

Runs after the last seam check and the local E2E, and just the same when the E2E never started (the seam check hit its round cap with findings open) or ended in `CANNOT SERVE` or `CANNOT RUN`. The commits this step's `FIX`es added are the only ones no reviewer has seen, and `/shipit --reviewed` will not review them either.

For each repo whose branch moved past its reviewed commit (step 5): one reviewer as in step 5, with the round 2+ lines of the brief, earlier findings = this step's findings sent to that child, fix commits = `<reviewed commit>..<branch>`. High or Medium → one `FIX` to the child, check its diff, then the seam check once more, and when the local E2E ran, `SERVE` and `E2E` once more, recording the tested commit again. No second reviewer: what is still open goes into the report, which also says that this last fix was read by the coordinator only. No branch moved → skip this.

### 7. Report and ship

Report to the user: per repo the branch, commits, the child's model and effort, verification result, review rounds run with the model that reviewed (step 5's reviewer tier), and what was fixed; then anything still open with severity labels (**High**, **Medium**, **Low**, **Nit**), and the Pre-existing bugs from the reviewers' findings as issue candidates. "Clean" means `/code-review` and the seam check found nothing High or Medium, not that the code is proven bug-free; say it that way.

Branches stay unmerged and unpushed until the user says to ship. Then `SendMessage` each child:
```
Run /shipit with base <base> --auto-fix --reviewed.
<Only to a client child, when step 6's servers are up:> The servers from SERVE are still running: <repo: base URL, accounts <path>, one per server>. /shipit's visual gate uses them: point your app at them and sign in with those accounts as in E2E. Leave them running; STOP comes later.
In the PR body's "## Test plan", write the review as exactly: - [x] Review kode: loop review orchestrate, <n> round reviewer <model>, <result>. Never write it as skipped.
End your turn with a first line SHIPPED: <PR URL>, or DRAFT: <PR URL>, or NOT SHIPPED: <the check that is still red, with its output>
```
Fill the review line per repo yourself: the reviewer rounds step 5 and step 6 ran on that repo, the reviewer tier's model, and the result (`no High/Medium left`, or the findings still open with their severity). Never tell a child to skip starting servers: the visual gate then has nothing to open. Each child opens its own PR from its own repo, and Auto-fix keeps CI and review comments handled there. `--reviewed` skips `/shipit`'s own review, since step 5 already did it; its typecheck, lint and tests still run. Merging stays the user's call.

With 2+ repos the report also has the local E2E line (`E2E local: <n>/<N> pass`, the failing scenarios, or the `UNVERIFIED` reason) and says that shipping posts the result as a comment on every PR. A scenario still failing → when the user says to ship, ask once whether to ship with it open. `UNVERIFIED` does not hold the ship.

With a client and a server child (the runs step 6's local E2E is for), once every child answered `SHIPPED` or `DRAFT`, `SendMessage` the client child `E2E-COMMENT`, with a local E2E result or without one (`CANNOT SERVE`, `CANNOT RUN`, or the E2E never started): a PR that carries no E2E trace reads as if nobody tested it. Without a result, write `UNVERIFIED` as the heading's verdict and fill `<no-result reason>` with step 6's reason; drop the lines marked for the other case, and every marker in parentheses.
```
E2E-COMMENT: the PRs are <client PR URL>, <other PR URLs>.
1. Under your PR body's "## Test plan" (no such section → add it at the end) put one line per scenario from .e2e/result.md, exactly: - [x] E2E local S1 (<criterion>): <steps in a few words> → pass   (a failed one: - [ ] … → fail). No result.md → one line instead: - [ ] UNVERIFIED: local E2E not run (<no-result reason>). Lines starting "- [x] E2E local", "- [ ] E2E local" or "- [ ] UNVERIFIED: local E2E" already there → replace them. Use gh pr view <N> --json body, edit, gh pr edit <N> --body-file <file>.
2. Post the comment between the two ----- lines (without those lines) on your PR with gh pr comment <url> --body-file <file>, and on each other PR with one more list line "- PR: <your PR URL>". No result.md → each row's Result is "not run", from .e2e/scenarios.md; no scenarios.md → leave the table out.
-----
## E2E local: <PASS | FAIL | UNVERIFIED>

- Commit: <commit line>
- Environment: local, isolated database   (result only)

| Scenario | Proves | Result |
|---|---|---|
| S1 <short name> | <criterion> | pass |

<n>/<N> pass.   (result only)
UNVERIFIED: <no-result reason>   (no result only)
-----
An Auto-fix event about this "## E2E" comment needs no action. End your turn with COMMENTED.
```
Fill `<commit line>` yourself from step 6's tested commits, client first: `` `<sha7>`, `<server repo>@<sha7>` ``; without a result, from each branch head at ship time. Those are the commits E2E ran on; `/shipit` may have added a format commit on top, and the comment does not claim it. The line format and the comment shape are the `deliver` skill's, so `/deliver continue` after the merge (step 8) rebuilds its scenarios from those lines and posts its dev result under this comment.

`/shipit`'s gate can end three ways; report each repo's: a PR opened (`SHIPPED`), a draft PR (`DRAFT`: High tier with an unverified test), or stopped before the push (`NOT SHIPPED`: a check still red). Stopped → the child's message carries the failing output; treat it like a step 5 round that left a finding open. A note that opens with a PR URL instead of one of the three lines (the URL is `/shipit`'s own output) is not a stalled child: `gh pr view <URL> --json isDraft,state` and count it as `SHIPPED` or `DRAFT`.

#### PR body sweep, STOP, report

Once every child answered `/shipit` (and `COMMENTED`, when it got `E2E-COMMENT`), and before reporting the PRs, read each PR body for lines this session could still settle:
```bash
gh pr view <N> -R <owner/repo> --json body -q .body | grep -niE 'unverified|belum diselidiki|belum diverifikasi|dilewati|tidak dijalankan|skip|not run|stub|^- \[ \]'
```
For each hit:
- This session can settle it (a service it can start, a login, account or seed row missing from the local database SERVE uses, which `SERVE`'s test-account rule creates, a failing spec it can run on `<base>` and on the branch to see which one breaks it, a re-run) → a server it needs is down → `SERVE` first. Then `SendMessage` the child:
  ```
  SETTLE: the PR body line "<the line>" can be settled here. <One of: Run /visual-qa <base> with your app pointed at <server base URLs>, the way E2E did; it starts your app itself. | Run <spec> on <base> and on your branch; the branch breaks it → fix it. | Re-run <command>.> Commit any code change, but do not push yet; an Auto-fix event that arrives before PUSH waits until after it. Replace the line in the PR body with - [x] <what was checked>: <evidence> (gh pr view <N> --json body, edit, gh pr edit <N> --body-file <file>). A /visual-qa run → also add or refresh the body's Screenshots section the way /shipit step 8 does it.
  End your turn with SETTLED: <the new line>, <commit or "no commit">, or CANNOT SETTLE: <what is missing>.
  ```
  Note `git -C <repo root> rev-parse <branch>` before sending `SETTLE`. A commit → one reviewer as in step 6's "Review of this step's fixes", with fix commits = `<that sha>..<branch>`, then `SendMessage` the child `PUSH: push your branch to its PR (pull --rebase first when the remote moved). End your turn with PUSHED, or NOT PUSHED: <git's error>.` A High or Medium from that reviewer → `FIX` first, then `PUSH`. A commit in a server repo → `SERVE` again before the next `SETTLE` that needs that server, so it runs against the new code; the report says the posted E2E comment covers the commits E2E ran on. `CANNOT SETTLE` → treat the line as one of the two cases below.
- It needs a credential or a decision only the user holds (a model key, prod access) → ask the user now, before the report, not after. A credential approval must come from the user in that child's own session: tell the user to give it there. The child refuses an approval relayed by this session, and is right to. Once the user says it is given, send that child `SETTLE` with the re-run, as above. The user declines → the line falls to the next case.
- It is out of this session's reach → keep it, written as `UNVERIFIED: <claim>; checked: <what>; why it cannot be settled here; the one command that settles it`.

Then, once no hit still needs a server from SERVE (lines waiting on the user included, when their re-run needs one), `STOP` each server child (step 6, item 4) and wait for `STOPPED`. The report gives per repo the PR URL and its outcome, and either `PR bodies: no UNVERIFIED left` or each line still open with its reason.

### 8. Cleanup after merge

Runs when the user says the PRs are merged ("merged", "the PRs are in", in any language). Check each PR really is merged (`gh pr view <PR> -R <owner/repo> --json state`) before touching anything. One still open → clean up only the merged ones and say which is left.

1. **Archive the children first.** Ask the user once for all of them ("archive N session builder?"), then `mcp__ccd_session_mgmt__archive_session` per child with reason `PR <owner/repo>#<n> merged`. Archiving stops the child and removes its worktree, which `/merged` would otherwise refuse to remove while the child still has it checked out.
2. **Run `/merged <PR>` for each repo.** The coordinator usually sits outside these repos, so run every git command of that skill as `git -C <repo root>` and every gh command with `-R <owner/repo>`. It removes the local branch, syncs the base, and checks linked issues.
3. **Dev E2E across the seam**, with 2+ repos only. Each `/merged` run may suggest its own `/deliver continue <PR>`; replace those with one suggestion, to be run in the repo that calls the contract (the client): `/deliver continue <its PR> --with <URL of every other PR>`. It waits until every repo's merge commit is deployed, then tests the contract's endpoints through the client on dev, which no single-repo test covered, and comments the result on every PR. Suggest it only when all PRs are merged; one still open → name it instead. This session does not run the E2E and never passes a dev URL along: `deliver` takes that from the user alone. One repo → keep `/merged`'s own suggestion.
4. **Report** with `/merged`'s table, one row per repo, then the suggestion from 3. Then offer to archive this coordinator session; that is the user's call.

## Builder prompt

```
You are the builder for plan <absolute plan path> (<N> tasks) in repo <repo root>. The coordinator is session <coordinator id>.
<Only with 2+ repos:> The API contract is <absolute contract path>. It is locked: read it, build against it exactly, and never edit it. Other repos building against the same contract: <repo: what it builds, one line each>.
<Only for a child that needs another child's output:> Your input is <absolute path of the file inside that child's worktree>, on the unmerged branch <branch> of <repo>. Read it there; never edit anything in that folder.

<Only when the coordinator's effort is below high:> Before anything else, send SendMessage to "<coordinator id>" with the single line READY, end your turn, and start the plan when the coordinator replies GO.
1. You are already on your own worktree branch, cut from <base>. Use <execution skill> to execute every task in the plan. Decide on your own between tasks; do not ask the user.
<Only for an Opus child running subagent-driven-development:> The user chose quality over cost for this run. Override that skill's Model Selection: dispatch every subagent (implementers, reviewers, fixers) with model <opus id>, including tasks that look mechanical.
2. Each task: its own `Run:` commands from the plan, exit 0, then commit. After the last task: <final verification>, exit 0.
<Only when `${CLAUDE_SKILL_DIR}/../deliver/scripts/heavy.sh` exists; write its absolute path:> Run every install, test, typecheck and build command as `bash <heavy.sh path> <command>` (a command with `&&`, a pipe or an env prefix: `bash <heavy.sh path> sh -c '<command>'`), in FIX rounds too. It holds a machine-wide lock, so builders in other repos never run two heavy commands at once.
3. Apart from READY, when the line above asks for it, report to the coordinator only in these cases:
   - BLOCKED: <the question>, when the plan, the contract, and the code cannot settle it.
   - CONTRACT: <the exact change you need and why>, when building to the contract as written is impossible or wrong.
   For these two, first send SendMessage to "<coordinator id>" with that line as the first line, then end your turn and wait for the reply. A final message alone does not reach the coordinator while other builders are still working.
   - DONE: when all tasks and the final verification pass, end your turn with a final message whose first line is: DONE: <branch from `git branch --show-current`>, <commit count> commits, verification passed. The coordinator sees only its first ~400 characters.
4. After DONE, the coordinator sends FIX instructions (findings from a separate reviewer; you do not review your own branch), and for a cross-repo run SERVE, E2E, STOP and E2E-COMMENT, and after /shipit SETTLE and PUSH. Do exactly what they say, commit any code change, and end your turn with the reply line the instruction asks for. An app you started for SERVE keeps running until STOP, also through /shipit. Where an instruction says how to run a command (with or without heavy.sh), it wins over rule 2. These are part of your job, not a new task: stay on the same branch. After the PR exists, an Auto-fix event about a comment that starts with "## E2E" needs no action.
No push, no merge, no PR, no GitHub comment, no edits outside the plan and the coordinator's instructions, until the coordinator says so.
```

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
