# Step 7: Report and ship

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

## PR body sweep, STOP, report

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
