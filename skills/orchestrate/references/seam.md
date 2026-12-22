# Step 6: Combined review and fix (2+ repos, automatic)

Once every repo is clean, check the seams that no single child could see:
- Every contract route exists on the server side with the same method, path, and status codes.
- Client types and calls match the server's DTOs and response shapes field by field: names, optional vs required, enums, date formats.
- Error codes the client handles are ones the server actually returns.

Each mismatch is a finding with a severity label, by the definitions in step 5's reviewer brief ([`review-loop.md`](review-loop.md)). Send it to the child that has to change (the side that deviates from the contract), with `FIX: <finding>, then <final verification>, commit, end your turn with FIXED`. Check the diff, then re-run this seam check. Up to 2 rounds, then carry what is left into the report.

## Second look at the seam

Step 5's reviewers each saw one repo, and the seam check above is this session's own reading. So when it ends, clean or at its round cap, one reviewer compares the sides, before the local E2E: `Agent` (foreground), `subagent_type: "general-purpose"`, `model` = step 5's reviewer tier, with this prompt and nothing else. Do not add what your own check found.

```
These repos were built separately against one API contract: <absolute contract path>.
<one line per repo:> <repo>: <serves|calls> it, checkout at <absolute worktree path>, branch <branch>, base <base>.
Your shell's `cd` does not carry over between commands: use absolute paths and `git -C <path>`. Read only: no edit, commit, checkout, test run or GitHub comment.
For every endpoint in the contract, read the server's route, DTO and error handling and the client's call, types and error handling, and compare all three: method, path, status codes, field names, optional vs required, enums, date formats, pagination, auth. Read the code itself, not type names or comments.
Reply with one line per mismatch, most severe first: <High|Medium|Low> <repo that deviates> `path:line` vs <other repo> `path:line`: <the mismatch>. Fails when: <request or response → wrong result>. Then one line naming every endpoint you compared.
```

An endpoint missing from its last line was not compared: check that one yourself. Verify each mismatch in the code, then send the real ones as `FIX`, as in the seam check. Its findings get one round and no second reviewer; what is still open goes into the report. A later `FIX` that changes a file serving or calling a contract endpoint → add "seam check: <commit> came after the second look" to the report. No `Agent` tool → skip it and add "seam check: no second look" to the report.

## Local E2E across the seam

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

## Review of this step's fixes

Runs after the last seam check and the local E2E, and just the same when the E2E never started (the seam check hit its round cap with findings open) or ended in `CANNOT SERVE` or `CANNOT RUN`. The commits this step's `FIX`es added are the only ones no reviewer has seen, and `/shipit --reviewed` will not review them either.

For each repo whose branch moved past its reviewed commit (step 5): one reviewer as in step 5, with the round 2+ lines of the brief, earlier findings = this step's findings sent to that child, fix commits = `<reviewed commit>..<branch>`. High or Medium → one `FIX` to the child, check its diff, then the seam check once more, and when the local E2E ran, `SERVE` and `E2E` once more, recording the tested commit again. No second reviewer: what is still open goes into the report, which also says that this last fix was read by the coordinator only. No branch moved → skip this.
