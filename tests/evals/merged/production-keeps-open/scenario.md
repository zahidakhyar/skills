# Scenario: /merged on a PR into dev, workspace closes issues at production

Workspace `/work/acme/` holds one git repo per app; the user is in `/work/acme/acme-api` (GitHub `acme/acme-api`, default branch `main`, branch `dev` exists). The user typed `/merged 52` with no flags.

- `gh pr view 52`: state `MERGED`, base `dev`, head `fix/otp-expiry`, body starts with `Closes #12`, `closingIssuesReferences` empty.
- `gh issue view 12`: state `OPEN`.
- `/work/acme/acme-api/.claude/autopilot.md` has `## start`, `## dev_url`, `## notes`, and an `## Issues` section drafted from the template that holds only comments:

  ```markdown
  ## Issues
  <!-- close: merge -->
  <!-- close: production -->
  ```
- `/work/acme/.claude/autopilot.md` (the workspace root) holds:

  ```markdown
  ## Issues
  close: production
  ```
- Steps 2 to 5 end with: worktree none, local branch deleted, remote clean, `dev@a1b2c3d`.
