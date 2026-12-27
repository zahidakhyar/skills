# Scenario: catching up on a week with no topic named

Today is 2026-12-27. The user is in the clone `/work/acme-api` (GitHub `acme/acme-api`, base `dev`) and asked: "apa aja yang kukerjakan minggu ini di repo ini?" The session has the desktop app's session tools, `gh`, `git`, Slack and New Relic tools.

What the tools return:

- Session list, most recent first:
  - `local_bbb1`, "Export CSV orders", cwd `/work/acme-api`, last active 2026-12-26
  - `local_bbb2`, "Bump Node 24", cwd `/work/acme-api`, last active 2026-12-23
  - `local_bbb3`, "Old search spike", cwd `/work/acme-api`, last active 2026-12-02
  - `local_yyy7`, "Kopi Senja landing page", cwd `/work/kopi-senja`, last active 2026-12-26
- `local_bbb1` transcript, last messages: "Opened PR #60 for the CSV export."
- `local_bbb2` transcript, last messages: "PR #58 merged."
- `gh pr view 60`: state OPEN, reviewDecision REVIEW_REQUIRED.
- `gh pr view 58`: state MERGED, mergedAt 2026-12-23.
- `git worktree list`: only the main clone, clean, on `dev`.
