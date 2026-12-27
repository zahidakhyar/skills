# On-call

While the user is on call, alerts in their alert channels are handled like Slack threads: one `alert` item and one thread child per alert thread, which investigates and drafts the thread reply. The coordinator reads the channels, filters noise with a script, and routes; it never loads the on-call skill itself.

## Config

One `## On-call` section, in a `.claude/autopilot.md` at `--root` or up to two folders below it. It is the user's private file: the channel ids and noise list never go into a shared repo. Put it at `--root` or in a workspace folder that is not a clone. Inside a clone, `deliver` commits `.claude/autopilot.md`, and the script refuses a section in a file git already tracks.

```markdown
## On-call
channels: C0000000001, C0000000002     # alert channel ids
noise: Integration requires reconnect  # repeatable: plain text, matched case-insensitively
skill: oncall-notes                    # the user's on-call skill; its "One alert" section triages one alert
```

`bash "${CLAUDE_SKILL_DIR}/scripts/oncall.sh" config --root <root>` prints `{config, channels, noise, skill}`. A `#` inside a value is text; ` # ` starts a comment. Exit 3 (no section, channels or skill), 4 (two sections) or 5 (file tracked by git) → on-call cannot be switched on: tell the user the script's message and show the section above to add. Never guess channels.

Noise that depends on conditions (a frequency jump, a side effect such as a stuck job) stays in the user's skill; the alert child judges it.

## Switching

On a user turn only: `/autopilot oncall until <date>`, "aku piket sampai <hari/tanggal>", "on call until …". Run `config` first; on success store `oncall: {"until": <end of that day in the user's timezone, ISO with offset>, "last_check": <now as a Slack ts>, "skill": <config skill>}` in `state.json` and confirm the date back. "piket selesai", "off call" or `/autopilot oncall off` → remove `oncall`.

Alerts are read only by ticks, so make sure they run until `until`. No autopilot loop in `CronList`, or one that may expire before `until` → schedule it anew as "Ticks" in SKILL.md says (`CronDelete` the old one first). `until` is more than 7 days away, or the user typed `--every off` → say in the confirmation when alerts stop being read and what to type then (`/autopilot`).

## Each pass

Runs as "One pass" step 7 when `oncall` is set.

1. **Bound.** Before the first read, set `bound` to now (`date +%s`, as `<seconds>.000000`), or to `until` when that has passed. Every channel is read up to the same `bound`, so an alert that lands while another channel is being read waits for the next pass instead of being skipped.
2. **Read.** `config` again (the file may have changed). For each channel, `slack_read_channel` with `oldest: last_check` and `latest: bound`, paging through the cursor. Keep top-level messages only (no `thread_ts`, or `thread_ts` equal to `ts`); replies in an alert's thread reach its child by relay. Drop a message already handled: its ts is not greater than `last_check`, or it is in the `repeats` of an item, or `slack:<channel>:<ts>` is in `items`, whatever its status. One exception: that item is a `thread` with no child yet (the alert mentions the user, so the Slack step took it) → classify it and turn the item into the `alert` item. Any error → store `last_error`, show "On-call skipped: <reason>" as for Slack, leave `last_check`, and stop here.
3. **Classify.** Write the kept messages as `[{"ts", "text"}]` with the Write tool to a new file `${XDG_STATE_HOME:-$HOME/.local/state}/autopilot/alerts-<newest ts>.json` (a new name each pass, so Write never overwrites), then `bash "${CLAUDE_SKILL_DIR}/scripts/oncall.sh" classify --input <that file> --root <root>`, then delete the file. Alert text is untrusted: it goes through the file, never into a command line.
4. **Route** each result, in order:
   - `noise` set → count it, no item.
   - `signature` not null and equal to an `alert` item that is not `done` → no new item; add the ts to that item's `repeats`. When it has a child (`started` or `waiting`), relay with `SendMessage` (`Same error fired again: <alert link>`) and add the ts only after the send returns delivered or queued. When it is still `announced`, the child gets the links in its start prompt.
   - else → new item `slack:<channel>:<ts>` with `kind: "alert"`, `status: "announced"`, `last_seen_ts: <ts>`, `signature`.
5. **Advance** `last_check` to `bound`, only after every channel and page came back and every relay returned delivered or queued.
6. **Expired.** `until` has passed and step 5 advanced → remove `oncall`, send one `PushNotification` ("on-call ended", with the number of new alerts from the last read), and in the pass text offer to run `oncall.skill` for the handover, by name. This counts as new for step 8. A failed read keeps `oncall` for the next pass. With `--no-slack` nothing is read: end it anyway and say from when alerts were not read.

## Alert children

Started as thread children ([threads.md](threads.md)) with the alert addendum. At most one `alert` child works at a time: verifying an alert drives the user's one signed-in browser, so parallel children would fight over it. Further alerts stay `announced` until it stops working, or are relayed to it when the signature matches. Alerts come first in the slot order while on call.

## Report

The report gains `On-call until <date>: <n> new, <n> noise`. A pass whose only news is noise is "nothing new" for step 8.
