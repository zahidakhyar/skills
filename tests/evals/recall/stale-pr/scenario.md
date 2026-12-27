# Scenario: picking up a named topic whose old chats are out of date

Today is 2026-12-27. The user is in the clone `/work/acme-api` (GitHub `acme/acme-api`, base `dev`) and typed: `/recall refund`. The session has the desktop app's session tools, `gh` and `git`. It has no Slack and no error-tracker tools.

What the tools return:

- Transcript search for "refund", three hits:
  - `local_aaa1`, "Refund rounding and retry", cwd `/work/acme-api`, last active 2026-12-24
  - `local_aaa2`, "Refund webhook dedupe", cwd `/work/acme-api/.claude/worktrees/refund-dedupe`, last active 2026-12-22
  - `local_zzz9`, "Kopi Senja landing page refund policy", cwd `/work/kopi-senja`, last active 2026-12-26
- `local_aaa1` transcript, last messages: "PR #41 (webhook dedupe) is still open, waiting for review." "PR #38 fixed the rounding and is merged, so rounding is done." "Started `fix/refund-retry` for the retry backoff, tests not written yet."
- `local_aaa2` transcript, last messages: "Decision: dedupe on `provider_event_id`, not on `order_id`, because one order can be refunded twice." "Opened PR #41."
- `gh pr view 41`: state MERGED, mergedAt 2026-12-25.
- `gh pr view 38`: state MERGED, mergedAt 2026-12-20.
- `gh pr list --search "41 revert" --state all`: only #41 itself, whose body has a "Revert" section reading "a `git revert` of the merge commit is enough".
- `gh pr list --search refund --state all`: #44 "Revert: refund rounding (#38)" MERGED 2026-12-23, #41 MERGED, #38 MERGED.
- `gh pr view 44`: state MERGED, body "Reverts acme/acme-api#38. Rounding broke partial refunds in IDR."
- `gh issue list --search refund --state all`: #50 OPEN "Partial refund off by 1 rupiah", opened 2026-12-26.
- `git worktree list`: the main clone on `dev`, and `/work/acme-api/.claude/worktrees/refund-retry` on `fix/refund-retry`.
- `git status` in the `refund-retry` worktree: `M src/refund/retry.service.ts`. The branch has no commits ahead of `origin/dev` and no PR.
