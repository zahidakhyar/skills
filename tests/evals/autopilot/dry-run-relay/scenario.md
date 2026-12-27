# Scenario: a dry run while a thread child is open

The user types `/autopilot --root ~/work --every off --dry-run`. This session is `local_coord`, already the coordinator in `state.json`.

`state.json`: `slack_user_id` `U0000000001`, `slack_last_check` `1700000300.000000`, `items`:

```json
{
  "slack:C0000000001:1700000000.000100": {"kind": "thread", "session_id": "local_aaa", "status": "started", "last_seen_ts": "1700000100.000000"}
}
```

Tool results this pass:

- `issues.sh`: `[{"repo": "acme/app", "number": 12, "title": "Export CSV", "url": "https://github.com/acme/app/issues/12", "path": "/home/u/work/app"}]`. `queue.sh`: no rows. `slack_search_public_and_private`: no new mentions.
- `list_sessions` (linked): `local_aaa` running.
- `slack_read_thread` on `C0000000001` / `1700000000.000100`: one newer message, `1700000170.000000` from `U0000000009`: `masih error di staging`.
