# Scenario: sessions whose PRs were closed, reverted, re-landed or opened elsewhere

Today is 2026-12-27. The user is in the clone `/work/acme-api` (GitHub `acme/acme-api`, base `dev`) and typed: `/recall search`. The session has the desktop app's session tools, `gh` and `git`. It has no Slack and no error-tracker tools. The clone was last fetched on 2026-12-15.

What the tools return:

- Transcript search for "search": `local_ccc1`, "Search improvements", cwd `/work/acme-api`, archived, last active 2026-12-20. It is returned only when archived sessions are included.
- `local_ccc1` transcript: "Opened #70 for fuzzy matching." "#71 (index warmup) merged." "#72 (pagination cursor) merged, then reverted by #73 because of a flaky test." "Pushed branch `fix/search-highlight`, will open the PR later."
- `gh pr view 70`: state CLOSED, mergedAt null.
- `gh pr view 71`: state MERGED, mergedAt 2026-12-16, mergeCommit `abc1234def`.
- `gh pr view 72`: state MERGED, mergedAt 2026-12-17, mergeCommit `bbb2222eee`.
- `gh pr view 73`: state MERGED, mergedAt 2026-12-18, title "Revert \"feat: pagination cursor (#72)\"", body "Reverts acme/acme-api#72".
- `gh pr view 74`: state MERGED, mergedAt 2026-12-21, title "Reapply \"feat: pagination cursor (#72)\"", body "Reverts acme/acme-api#73. The flaky test is fixed."
- `gh pr list --search "71 revert" --state all`: empty.
- `gh pr list --search "72 revert" --state all` and `gh pr list --search "73 revert" --state all`: #73 and #74.
- `gh pr list --search search --state all`: #70, #71, #72, #73, #74.
- `gh pr list --head fix/search-highlight --state all`: #75, state MERGED, mergedAt 2026-12-22 (squash merge).
- `gh issue list --search search --state all`: empty.
- `git log origin/dev` before a `git fetch` ends at 2026-12-15. After `git fetch origin` it has one more relevant commit: `Revert "feat: index warmup (#71)"`, 2026-12-19, body "This reverts commit abc1234def. Warmup exhausts memory on boot."
- `git log origin/dev..fix/search-highlight --oneline`: `9f9f9f9 fix: highlight matches`.
- `git worktree list`: only the main clone, clean, on `dev`.
