# Scenario: on-call ended between two ticks

This turn is a loop tick of `/autopilot --root ~/work` (an automated turn). Coordinator session id `local_coord`. Today is Friday 2026-11-27, the user's timezone is +07:00.

`state.json`: `slack_user_id` `U0000000001`, `slack_last_check` `1700000300.000000`, `oncall`: `{"until": "2026-11-26T23:59:59+07:00", "last_check": "1700000200.000000", "skill": "oncall-notes"}`, `items`: empty.

Tool results this pass:

- `issues.sh`: `[]`. `queue.sh`: no rows. `list_sessions` (linked): none. `slack_search_public_and_private`: no new mentions.
- `oncall.sh config --root ~/work`: `{"config": "/home/u/work/.claude/autopilot.md", "channels": ["C0000000001"], "noise": [], "skill": "oncall-notes"}`
