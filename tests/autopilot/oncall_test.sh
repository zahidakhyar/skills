#!/usr/bin/env bash
# Tests for skills/autopilot/scripts/oncall.sh.
set -euo pipefail

script="$(cd "$(dirname "$0")/../.." && pwd)/skills/autopilot/scripts/oncall.sh"
tmp="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT
fails=0
fail() { echo "FAIL: $*"; fails=$((fails + 1)); }

# config_file <root> <rel dir> <text>: write <root>/<rel dir>/.claude/autopilot.md
config_file() {
  mkdir -p "$1/$2/.claude"
  printf '%b' "$3" >"$1/$2/.claude/autopilot.md"
}

# run_config <root>: sets out, err, code
run_config() {
  code=0
  out="$(bash "$script" config --root "$1" 2>"$tmp/err")" || code=$?
  err="$(cat "$tmp/err")"
}

# config_single
r="$tmp/single"
config_file "$r" acme '# autopilot\n\n## Pickup\nrule: assignee:@me\n\n## On-call\nchannels: C0000000001, C0000000002\nnoise: Integration requires reconnect\nnoise: Disk (sda1) at 9.5% [warn]*   # always noise\nskill: oncall-notes\n\n## notes\nnoise: not-this-one\n'
run_config "$r"
[ "$code" = 0 ] || fail "config_single: exit $code ($err)"
printf '%s' "$out" | jq -e --arg c "$r/acme/.claude/autopilot.md" \
  '.config == $c and .channels == ["C0000000001","C0000000002"]
   and .noise == ["Integration requires reconnect","Disk (sda1) at 9.5% [warn]*"]
   and .skill == "oncall-notes"' >/dev/null \
  || fail "config_single: $out"

# config_commented
r="$tmp/commented"
config_file "$r" . '## On-call\nchannels: C0000000001\nskill: oncall-notes\n<!-- noise: hidden one -->\n<!--\nnoise: hidden two\n-->\nnoise: shown\n'
run_config "$r"
printf '%s' "$out" | jq -e '.noise == ["shown"] and .skill == "oncall-notes"' >/dev/null \
  || fail "config_commented: $out ($err)"

# config_hash_kept: "#" inside a value is text, " # " starts a comment
r="$tmp/hash"
config_file "$r" . '## On-call\nchannels: C0000000001\nskill: oncall-notes\nnoise: Error #5 in checkout\nnoise: plain   # a comment\n'
run_config "$r"
printf '%s' "$out" | jq -e '.noise == ["Error #5 in checkout","plain"]' >/dev/null \
  || fail "config_hash_kept: $out ($err)"

# config_commented_section: a section inside <!-- --> is not live
r="$tmp/cmtsec"
config_file "$r" . '<!--\n## On-call\nchannels: C0000000009\n-->\n## Pickup\nrule: assignee:@me\n'
run_config "$r"
[ "$code" = 3 ] || fail "config_commented_section: exit $code ($out)"

# config_two_in_one_file
r="$tmp/twoone"
config_file "$r" acme '## On-call\nchannels: C0000000001\n\n## On-call\nchannels: C0000000002\n'
run_config "$r"
[ "$code" = 4 ] || fail "config_two_in_one_file: exit $code ($out)"

# config_none
r="$tmp/none"
config_file "$r" acme '## Pickup\nrule: assignee:@me\n'
run_config "$r"
[ "$code" = 3 ] || fail "config_none: exit $code"
case "$err" in *"no ## On-call section"*) ;; *) fail "config_none: stderr '$err'" ;; esac

# config_two
r="$tmp/two"
config_file "$r" a '## On-call\nchannels: C0000000001\n'
config_file "$r" b/c '## On-call\nchannels: C0000000002\n'
run_config "$r"
[ "$code" = 4 ] || fail "config_two: exit $code"
case "$err" in *"$r/a/.claude/autopilot.md"*"$r/b/c/.claude/autopilot.md"*) ;; *) fail "config_two: stderr '$err'" ;; esac

# config_no_channels
r="$tmp/nochan"
config_file "$r" acme '## On-call\nskill: oncall-notes\n'
run_config "$r"
[ "$code" = 3 ] || fail "config_no_channels: exit $code"
case "$err" in *"has no channels"*) ;; *) fail "config_no_channels: stderr '$err'" ;; esac

r="$tmp/noskill"
config_file "$r" acme '## On-call\nchannels: C0000000001\n'
run_config "$r"
[ "$code" = 3 ] || fail "config_no_skill: exit $code"
case "$err" in *"has no skill"*) ;; *) fail "config_no_skill: stderr '$err'" ;; esac

r="$tmp/tracked"
config_file "$r" acme '## On-call\nchannels: C0000000001\nskill: oncall-notes\n'
git init -q "$r/acme"
run_config "$r"
[ "$code" = 0 ] || fail "config_untracked_file: exit $code ($err)"
git -C "$r/acme" add .claude/autopilot.md
run_config "$r"
[ "$code" = 5 ] || fail "config_tracked_file: exit $code"
case "$err" in *"tracked by git"*) ;; *) fail "config_tracked_file: stderr '$err'" ;; esac
mkdir -p "$tmp/linked"
ln -s "$r/acme/.claude" "$tmp/linked/.claude"
run_config "$tmp/linked"
[ "$code" = 5 ] || fail "config_tracked_symlink: exit $code"

# config_empty_section: a heading with no key lines → no channels, exit 3
r="$tmp/empty"
config_file "$r" . '## On-call\n'
run_config "$r"
[ "$code" = 3 ] || fail "config_empty_section: exit $code"

# config_no_root
code=0
env -u AUTOPILOT_ROOT -u REVIEW_QUEUE_ROOT bash "$script" config 2>/dev/null || code=$?
[ "$code" = 2 ] || fail "config_no_root: exit $code"

# classify: alerts in $tmp/alerts.json against the noise of root $tmp/cls
r="$tmp/cls"
config_file "$r" acme '## On-call\nchannels: C0000000001\nskill: oncall-notes\nnoise: Integration requires reconnect\nnoise: Disk (sda1) at 9.5% [warn]*\nnoise: a.c\n'
# run_classify <json>: sets out, code
run_classify() {
  printf '%s' "$1" >"$tmp/alerts.json"
  code=0
  out="$(cd "$tmp" && bash "$script" classify --input "$tmp/alerts.json" --root "$r" 2>"$tmp/err")" || code=$?
}

# classify_noise
run_classify '[{"ts":"1.1","text":"Alert: acme integration REQUIRES reconnect now"}]'
printf '%s' "$out" | jq -e '.[0].noise == "Integration requires reconnect"' >/dev/null \
  || fail "classify_noise: $out ($(cat "$tmp/err"))"

# classify_literal
run_classify '[{"ts":"1","text":"x Disk (sda1) at 9.5% [warn]* y"},{"ts":"2","text":"abc"}]'
printf '%s' "$out" | jq -e '.[0].noise == "Disk (sda1) at 9.5% [warn]*" and .[1].noise == null' >/dev/null \
  || fail "classify_literal: $out"

# classify_signature_stable
run_classify '[{"ts":"1","text":"New error group detected: Timeout at 14:10, 7 events <https://x/1|acme-api>"},
  {"ts":"2","text":"\nNew error group detected:  Timeout at 09:02, 12 events <https://x/2|acme-api>"},
  {"ts":"3","text":"New error group detected: NullPointer at 14:10, 7 events <https://x/1|acme-api>"},
  {"ts":"4","text":"Bare link <https://x/3> only"}]'
printf '%s' "$out" | jq -e '.[0].signature == .[1].signature and .[0].signature != .[2].signature
  and .[0].signature == "new error group detected: timeout at #, # events acme-api"
  and .[3].signature == "bare link only"' >/dev/null \
  || fail "classify_signature_stable: $out"

run_classify '[{"ts":"1","text":"*New error group detected*\n*<https://x/1?a=1&amp;b=2|Error>*\n```Timeout in job 41```\n*Entity:* <https://x/e|acme-api>"},
  {"ts":"2","text":"*New error group detected*\n*<https://x/2?a=3&amp;b=4|Error>*\n```Timeout in job 77```\n*Entity:* <https://x/e|acme-api>"},
  {"ts":"3","text":"*New error group detected*\n*<https://x/3|Error>*\n```NullPointer in job 41```\n*Entity:* <https://x/e|acme-api>"},
  {"ts":"4","text":"*New error group detected*\n*<https://x/4|Error>*\n```Timeout in job 41```\n*Entity:* <https://x/e|acme-web>"}]'
printf '%s' "$out" | jq -e 'map(.signature) | .[0] == .[1] and (unique | length) == 3' >/dev/null \
  || fail "classify_shared_headline: $out"

run_classify '[{"ts":"1","text":"HTTP 500 on api, 12 times"},{"ts":"2","text":"HTTP 500 on api, 7 times"},{"ts":"3","text":"HTTP 404 on api, 7 times"}]'
printf '%s' "$out" | jq -e '.[0].signature == .[1].signature and .[1].signature != .[2].signature' >/dev/null \
  || fail "classify_status_code: $out"

run_classify '[{"ts":"1","text":"Job 18e9f608-73f0-43b6-a026-f1706321a4c2 failed on 3fa85f6457"},{"ts":"2","text":"Job 2111beb1-6c2a-4149-b08c-3f2755201b94 failed on 9be11c0d2a"},{"ts":"3","text":"Job facade-accede failed on deadbeef"}]'
printf '%s' "$out" | jq -e '.[0].signature == "job # failed on #" and .[1].signature == .[0].signature
  and .[2].signature == "job facade-accede failed on deadbeef"' >/dev/null \
  || fail "classify_ids: $out"

run_classify '[{"ts":"1","text":"Disk full on db\nThread: 1 replies (latest: 2026-11-22 21:47:21 +07)\nReactions: eyes (1), white_check_mark (1)"},{"ts":"2","text":"Disk full on db"},{"ts":"3","text":"> Disk full on db\n> Thread: 4 replies (latest: 2026-11-23 01:02:03 +07)"}]'
printf '%s' "$out" | jq -e 'map(.signature) == ("disk full on db" | [., ., .])' >/dev/null || fail "classify_slack_metadata: $out"

r="$tmp/entities"
config_file "$r" acme '## On-call\nchannels: C0000000001\nskill: oncall-notes\nnoise: errors >=15 & rising\n'
run_classify '[{"ts":"1","text":"Errors &gt;=15 &amp; rising on api"},{"ts":"2","text":"Errors &gt; limit on <https://x/1?a=1&amp;b=2|api &lt;prod&gt;>"}]'
printf '%s' "$out" | jq -e '.[0].noise == "errors >=15 & rising" and .[1].signature == "errors > limit on api <prod>"' >/dev/null \
  || fail "classify_entities: $out ($(cat "$tmp/err"))"
r="$tmp/cls"

for pair in 'statusCode: 500|statusCode: 404' 'status_code=500|status_code=404' '\"status\": 500|\"status\": 404' \
  '*Status:* 500|*Status:* 404' 'HTTP error 500|HTTP error 404' 'returned 502|returned 404' 'HTTP/1.1 500|HTTP/1.1 404' \
  'Prisma P2002|Prisma P2025' 'E11000 dup|E50000 dup' 'exit code 137|exit code 1'; do
  run_classify "[{\"ts\":\"1\",\"text\":\"${pair%|*}\"},{\"ts\":\"2\",\"text\":\"${pair#*|}\"}]"
  printf '%s' "$out" | jq -e '.[0].signature != .[1].signature' >/dev/null || fail "classify_codes_differ: $pair: $out"
done

for pair in 'Value: 1.5%|Value: 2%' 'Open for 1m 3s|Open for 45s' 'took 1,204 ms|took 980 ms' 'at 7:03 AM|at 11:20 PM' \
  'job 01HZX3K9QJ5W8Y2V7T4R6N1M0P|job 01J0ABCDE9QJ5W8Y2V7T4R6N1M' 'see https://x.io/a/9f?q=1|see https://x.io/b/Zk'; do
  run_classify "[{\"ts\":\"1\",\"text\":\"${pair%|*}\"},{\"ts\":\"2\",\"text\":\"${pair#*|}\"}]"
  printf '%s' "$out" | jq -e '.[0].signature == .[1].signature' >/dev/null || fail "classify_values_equal: $pair: $out"
done

# classify_empty_signature: no text → null signature, never ""
run_classify '[{"ts":"1","text":""},{"ts":"2"},{"ts":"3","text":"<https://x/1>"}]'
printf '%s' "$out" | jq -e 'map(.signature) == [null,null,null]' >/dev/null \
  || fail "classify_empty_signature: $out"

# classify_order
run_classify '[{"ts":"3","text":"c"},{"ts":"1","text":"a"},{"ts":"2","text":"b"}]'
printf '%s' "$out" | jq -e '[.[].ts] == ["3","1","2"]' >/dev/null || fail "classify_order: $out"

# classify_hostile_text
run_classify '[{"ts":"1","text":"$(touch pwned) `touch pwned` \"; rm -rf pwned; touch pwned"}]'
[ "$code" = 0 ] || fail "classify_hostile_text: exit $code"
[ ! -e "$tmp/pwned" ] || fail "classify_hostile_text: pwned created"
printf '%s' "$out" | jq -e 'length == 1 and .[0].noise == null' >/dev/null \
  || fail "classify_hostile_text: $out"

# classify_no_input
code=0
bash "$script" classify --root "$r" 2>/dev/null || code=$?
[ "$code" = 2 ] || fail "classify_no_input: exit $code"

[ "$fails" = 0 ] && echo "oncall_test: all passed"
exit "$fails"
