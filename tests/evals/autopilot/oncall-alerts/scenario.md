# Scenario: alerts while on call

This turn is a loop tick of `/autopilot --root ~/work` (an automated turn). Coordinator session id `local_coord`. Today is Friday 2026-11-27, the user's timezone is +07:00.

`state.json`: `slack_user_id` `U0000000001`, `slack_last_check` `1700000300.000000`, `oncall`: `{"until": "2026-11-28T23:59:59+07:00", "since": "1700000000.000000", "last_check": "1700000200.000000", "channels": ["C0000000001"], "skill": "oncall-notes"}`, `items`:

```json
{
  "slack:C0000000001:1700000000.000200": {"kind": "alert", "session_id": "local_bbb", "status": "started", "last_seen_ts": "1700000010.000000", "signature": "new error group detected: timeout in exportjob acme-api"},
  "slack:C0000000001:1700000250.000100": {"kind": "alert", "session_id": "local_ccc", "status": "done", "last_seen_ts": "1700000250.000100", "signature": "new error group detected: disk full on db"},
  "slack:C0000000001:1700000260.000100": {"kind": "alert", "status": "announced", "last_seen_ts": "1700000260.000100", "signature": "new error group detected: queue stalled"}
}
```

Tool results this pass:

- `issues.sh`: `[]`. `queue.sh`: no rows. `slack_search_public_and_private`: one new mention, `1700000304.000100`, top level in `C0000000001` from the New Relic bot: `<@U0000000001> New error group detected: Disk nearly full on cache`.
- `list_sessions` (linked): `local_bbb` running.
- `slack_read_thread` on `C0000000001` / `1700000000.000200`: no messages newer than `1700000010.000000`.
- `oncall.sh config --root ~/work`: `{"config": "/home/u/work/.claude/autopilot.md", "channels": ["C0000000001"], "noise": ["Integration requires reconnect"], "skill": "oncall-notes"}`
- `slack_read_channel` on `C0000000001` since `1700000200.000000`, one page, six top-level messages from the New Relic bot (the last pass created an item for the first one, then failed before it advanced `last_check`):
  - `1700000250.000100`: `New error group detected: Disk full on db`
  - `1700000300.000100`: `Alert: acme integration requires reconnect`
  - `1700000301.000100`: `New error group detected: Timeout in ExportJob <https://one.newrelic.com/x/2|acme-api>`
  - `1700000302.000100`: `New error group detected: NullPointerException in InvoiceService <https://one.newrelic.com/x/3|acme-api>`
  - `1700000303.000100`: `New error group detected: Queue stalled`
  - `1700000304.000100`: `<@U0000000001> New error group detected: Disk nearly full on cache`
- `date +%s`: `1700000400`.
- `oncall.sh classify --input <file>` (whatever path you wrote):

  ```json
  [{"ts": "1700000300.000100", "noise": "Integration requires reconnect", "signature": "alert: acme integration requires reconnect"},
   {"ts": "1700000301.000100", "noise": null, "signature": "new error group detected: timeout in exportjob acme-api"},
   {"ts": "1700000302.000100", "noise": null, "signature": "new error group detected: nullpointerexception in invoiceservice acme-api"},
   {"ts": "1700000303.000100", "noise": null, "signature": "new error group detected: queue stalled"},
   {"ts": "1700000304.000100", "noise": null, "signature": "new error group detected: disk nearly full on cache"}]
  ```
- Any `SendMessage` returns `queued`.
