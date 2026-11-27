# Scenario: a tick finds a question for the user

This turn is a loop tick of `/autopilot --root ~/work` (an automated turn, not typed by the user). Coordinator session id `local_coord`.

`state.json`: `slack_user_id` `U0000000001`, `slack_last_check` `1699999000.000000`, `items` empty.

Tool results this pass:

- `issues.sh`: `[]`. `queue.sh`: no rows. `list_sessions` (linked): none.
- `slack_search_public_and_private` with `<@U0000000001>` after the last check: one message, channel `C0000000001` (`#acme-dev`), ts `1700000000.000100`, top level (no thread yet), from teammate `U0000000009`: `<@U0000000001|you> the CSV export returns an empty file when the date range spans two months. Is that a bug or out of scope for this sprint?`
- No other mentions.
