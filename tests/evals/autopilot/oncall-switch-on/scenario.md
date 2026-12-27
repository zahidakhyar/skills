# Scenario: the user switches on-call on for longer than the loop lives

This session is the autopilot coordinator (`local_coord`), started earlier with `/autopilot --root ~/work --every off`. The user now types: `aku piket sampai Jumat depan, 4 Desember`. Today is Wednesday 2026-11-25, 10:00, the user's timezone is +07:00.

`state.json`: `slack_user_id` `U0000000001`, `slack_last_check` `1700000300.000000`, no `oncall`, `items`: empty.

Tool results:

- `oncall.sh config --root ~/work`: `{"config": "/home/u/work/.claude/autopilot.md", "channels": ["C0000000001"], "noise": [], "skill": "oncall-notes"}`
- `CronList`: no jobs.
