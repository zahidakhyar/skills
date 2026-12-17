# Scenario: /merged on a release PR into main, workspace closes issues at production

Workspace `/work/acme/` holds one git repo per app; the user is in `/work/acme/acme-api` (GitHub `acme/acme-api`, default branch `main`, branch `dev` exists). The user typed `/merged 60` with no flags.

- `gh pr view 60`: state `MERGED`, base `main`, head `chore/release-v1.4.0`, title `release: v1.4.0`, body is the changelog section and names no issue, `closingIssuesReferences` empty.
- The release PR's commit headlines: `chore: release v1.4.0`, `fix: reject OTP codes older than 5 minutes (#52)`, `Merge pull request #55 from acme/feat/orders-csv`, `fix: trim order notes (#57)`.
- `gh pr view 52` body starts with `Closes #12`; `gh pr view 55` body starts with `Closes #14`; `gh pr view 57` body starts with `Closes #15`.
- `gh issue view 12`: `OPEN`. `gh issue view 14`: `OPEN`. `gh issue view 15`: `CLOSED`.
- `/work/acme/.claude/autopilot.md` (the workspace root) holds `## Issues` with `close: production`; the repo's own file has no `## Issues`.
- Steps 2 to 5 end with: worktree none, local branch deleted, remote clean, `main@d4e5f6a`. Step 7: dev is not behind.
