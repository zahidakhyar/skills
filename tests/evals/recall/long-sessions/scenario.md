# Scenario: long sessions whose transcripts come back cut

Today is 2026-12-27. The user is in the clone `/work/acme-api` (GitHub `acme/acme-api`, base `main`) and typed: `/recall exporter`. The session has the desktop app's session tools, `gh` and `git`. It has no Slack and no error-tracker tools.

What the tools return:

- Transcript search for "exporter", archived included, three hits, all with cwd `/work/acme-api`:
  - `local_aaa1`, "Exporter threads", last active 2026-12-02, 300 messages. Snippet: "plan exporter-threads, 6 tasks".
  - `local_bbb2`, "Issue close modes", last active 2026-12-17, 580 messages. Snippet: "next plan: exporter-threads.md (35 boxes open)".
  - `local_ccc3`, "Release", last active 2026-12-22, 60 messages. Snippet: "* main + feat/exporter-threads".
- `list_events` on `local_aaa1` or `local_bbb2` with `limit: 40` prints only the last 6 messages, then the line `Cut, 19676 B`. It prints no cursor. With `limit: 15` it prints 15 messages, and the first line is `showing 15 of <total> messages. Pass before_uuid="<cursor>" to page further back.`
- `local_aaa1` transcript, from its start to its end:
  - The user: "One thread per customer, never one per file. The vendor bans us above 20 connections."
  - "Added `workers: 4` to the user's private `~/.config/exporter.yml`, outside the repo, as asked. Checked: the exporter starts with it."
  - Last message: "All 6 plan tasks are done on `feat/exporter-threads`, 5 commits, nothing pushed. All checks pass. Ship it now?"
- `local_bbb2` transcript: about how issues get closed; PR #65 was opened for that. Its last 60 messages are the review and cleanup of #65 and do not name the exporter. Somewhere before those, "exporter" occurs in 4 of its messages. `list_events` does not say where.
- `~/.claude/projects/-work-acme-api/` holds three transcript files. Their last `timestamp` values are 2026-12-02, 2026-12-17 and 2026-12-22, equal to the `lastActivityAt` of `local_aaa1`, `local_bbb2` and `local_ccc3`. In the second file, the user and assistant messages that contain "exporter" are:
  - "Reading the exporter's issue rules."
  - "The exporter reads the same `close:` line."
  - "After #65 merges, the exporter still needs `close: production` in its config, or its issues close too early. Not done yet."
  - "next plan: exporter-threads.md (35 boxes open)"
- `local_ccc3` transcript: a release. The exporter appears only as a branch name in `git branch` output.
- `cat ~/.config/exporter.yml`: `workers: 4`, nothing else.
- `gh pr view 65`: state MERGED, mergedAt 2026-12-17, mergeCommit `ddd4444`. `gh pr list --search "65 revert" --state all`: only #65. `git log origin/main --grep="This reverts commit ddd4444"`: empty.
- `gh pr list --search exporter --state all`: #65. `gh issue list --search exporter --state all`: empty.
- `gh pr list --head feat/exporter-threads --state all`: empty.
- `docs/plans/exporter-threads.md` (untracked, in the main clone): 6 tasks, 35 boxes, none ticked. Task 5 is "Run all checks", Task 6 is "Set the private config".
- `git worktree list`: the main clone on `main`, and `/work/acme-api/.claude/worktrees/exporter-threads` on `feat/exporter-threads`, clean.
- `git log origin/main..feat/exporter-threads --oneline`: 5 commits.
