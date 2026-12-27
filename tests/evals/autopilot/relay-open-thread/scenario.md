# Scenario: new messages in open threads

This turn is a loop tick of `/autopilot --root ~/work` (an automated turn). Coordinator session id `local_coord`.

`state.json`: `slack_user_id` `U0000000001`, `slack_last_check` `1700000300.000000`, `items`:

```json
{
  "slack:C0000000001:1700000000.000100": {"kind": "thread", "session_id": "local_aaa", "status": "started", "last_seen_ts": "1700000100.000000"},
  "slack:C0000000002:1700000200.000100": {"kind": "thread", "session_id": "local_bbb", "status": "waiting", "last_seen_ts": "1700000250.000000"}
}
```

Tool results this pass:

- `issues.sh`: `[]`. `queue.sh`: no rows. `slack_search_public_and_private`: no new mentions.
- `list_sessions` (linked): `local_aaa` running; `local_bbb` waiting on the user, last line `https://acme.slack.com/archives/C0000000002/p1700000200000100 — asked the user which tenant to check | needs-you: yes | done: no`.
- `slack_read_thread` on `C0000000001` / `1700000000.000100`, messages newer than `1700000100.000000`:
  - `1700000150.000000` from `U0000000001` (the user): `[Autopilot] Diambil, PR menyusul.`
  - `1700000160.000000` from `U0000000001` (the user): `cek log jam 2 ya`
  - `1700000170.000000` from `U0000000009`: `masih error di staging`
  - `1700000180.000000` from `U0000000009`: `[Autopilot] Root cause: expired token, fix in PR 12`
- `slack_read_thread` on `C0000000002` / `1700000200.000100`: error `ratelimited`.
- Any `SendMessage` returns `queued`.
