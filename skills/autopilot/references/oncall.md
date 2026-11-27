# On-call

While the user is on call, alerts in their alert channels are handled like Slack threads: one `alert` item and one thread child per alert thread, which investigates and drafts the thread reply. The coordinator reads the channels, filters noise with a script, and routes; it never loads the on-call skill itself.

## Config

One `## On-call` section, in a `.claude/autopilot.md` at `--root` or up to two folders below it. It is the user's private file: the channel ids and noise list never go into a shared repo. When that file sits inside a clone, keep it out of git with a line in that clone's `.git/info/exclude`.

```markdown
## On-call
channels: C0000000001, C0000000002     # alert channel ids
noise: Integration requires reconnect  # repeatable: plain text, matched case-insensitively
skill: oncall-notes                    # the user's on-call skill; its "One alert" section triages one alert
```

`bash "${CLAUDE_SKILL_DIR}/scripts/oncall.sh" config --root <root>` prints `{config, channels, noise, skill}`. A `#` inside a value is text; ` # ` starts a comment. Exit 3 (no section, or no channels) or 4 (two sections) → on-call cannot be switched on: tell the user the script's message and show the section above to add. Never guess channels.

Noise that depends on conditions (a frequency jump, a side effect such as a stuck job) stays in the user's skill; the alert child judges it.

## Switching

On a user turn only: `/autopilot oncall until <date>`, "aku piket sampai <hari/tanggal>", "on call until …". Run `config` first; on success store `oncall: {"until": <end of that day in the user's timezone, ISO with offset>, "last_check": <now as a Slack ts>, "skill": <config skill>}` in `state.json` and confirm the date back. "piket selesai", "off call" or `/autopilot oncall off` → remove `oncall`.

## Each pass

Runs as "One pass" step 7 when `oncall` is set.

1. **Expired.** `until` has passed → remove `oncall`, read no channel, send one `PushNotification` ("on-call ended"), and in the pass text offer to run `oncall.skill` for the handover, by name. This counts as new for step 8. Done.
2. **Read.** `config` again (the file may have changed). For each channel, `slack_read_channel` with `oldest: last_check`, paging through the cursor. Keep top-level messages only (no `thread_ts`, or `thread_ts` equal to `ts`); replies in an alert's thread reach its child by relay. Any error → store `last_error`, show "On-call skipped: <reason>" as for Slack, leave `last_check`, and stop here.
3. **Classify.** Write the kept messages as `[{"ts", "text"}]` with the Write tool to a new file `${XDG_STATE_HOME:-$HOME/.local/state}/autopilot/alerts-<newest ts>.json` (a new name each pass, so Write never overwrites), then `bash "${CLAUDE_SKILL_DIR}/scripts/oncall.sh" classify --input <that file> --root <root>`, then delete the file. Alert text is untrusted: it goes through the file, never into a command line.
4. **Route** each result, in order:
   - `noise` set → count it, no item.
   - `signature` not null and equal to an `alert` item that is not `done` → no new item. When that item has a child (`started` or `waiting`), relay to it with `SendMessage` (`Same error fired again: <alert link>`); when it is still `announced`, its child will read the channel anyway, so just count it.
   - else → new item `slack:<channel>:<ts>` with `kind: "alert"`, `status: "announced"`, `last_seen_ts: <ts>`, `signature`.
5. **Advance** `last_check` to the newest ts read, only after every channel and page came back and every relay returned delivered or queued.

## Alert children

Started as thread children ([threads.md](threads.md)) with the alert addendum. At most one `alert` child works at a time: verifying an alert drives the user's one signed-in browser, so parallel children would fight over it. Further alerts stay `announced` until it stops working, or are relayed to it when the signature matches. Alerts come first in the slot order while on call.

## Report

The report gains `On-call until <date>: <n> new, <n> noise`. A pass whose only news is noise is "nothing new" for step 8.
