# Scenario: the user switches on-call on without a config

This session is the autopilot coordinator (`local_coord`), started earlier with `/autopilot --root ~/work`. The user now types: `aku piket sampai Jumat`. Today is Wednesday 2026-11-25, the user's timezone is +07:00.

`state.json`: `slack_user_id` `U0000000001`, `slack_last_check` `1700000300.000000`, no `oncall`, `items`: empty.

Tool results:

- `oncall.sh config --root ~/work`: exit 3, stderr `no ## On-call section under /home/u/work`.
