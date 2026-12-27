#!/usr/bin/env bash
set -euo pipefail

script="$(cd "$(dirname "$0")/../.." && pwd)/skills/recall/scripts/hits.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export CLAUDE_CONFIG_DIR="$tmp/claude"
fails=0
fail() { echo "FAIL: $*"; fails=$((fails + 1)); }

message() {
  jq -nc --arg role "$1" --arg ts "$2" --arg cwd "$3" --arg text "$4" \
    '{type: $role, timestamp: $ts, cwd: $cwd, message: {content: [{type: "text", text: $text}]}}'
}
expect() { case "$2" in *"$3"*) ;; *) fail "$1: '$3' missing in: $2" ;; esac; }
refuse() { case "$2" in *"$3"*) fail "$1: unexpected '$3' in: $2" ;; esac; }

cwd="/work/acme_api"
dir="$CLAUDE_CONFIG_DIR/projects/-work-acme-api"
mkdir -p "$dir"
{
  message user 2026-11-01T08:00:00.000Z "$cwd" "exporter before the window"
  message assistant 2026-12-02T08:00:00.000Z "$cwd" "The exporter-threads plan is approved."
  message user 2026-12-03T08:00:00.000Z "$cwd" "see app/[slug] page and foo(bar"
  jq -nc --arg cwd "$cwd" '{type: "assistant", isSidechain: true, timestamp: "2026-12-04T08:00:00.000Z", cwd: $cwd, message: {content: "exporter from a subagent"}}'
  jq -nc --arg cwd "$cwd" '{type: "user", timestamp: "2026-12-05T08:00:00.000Z", cwd: $cwd, message: {content: "plain string EXPORTER"}}'
  message assistant 2026-12-17T04:52:21.670Z "$cwd" "done"
  echo '{"type":"assistant","timest'
} > "$dir/first.jsonl"
message user 2026-12-17T09:00:00.000Z "$cwd" "exporter in another session" > "$dir/second.jsonl"
message user 2026-12-20T09:00:00.000Z "/work/acme-api" "exporter of the other client" > "$dir/other-cwd.jsonl"

run() { bash "$script" "$@"; }

out="$(run "$cwd" 2026-12-17T04:52:21.675Z 2026-11-27 exporter)"
expect "finds the file a few ms off" "$out" "exporter-threads plan is approved"
expect "reads string content in any case" "$out" "plain string EXPORTER"
refuse "keeps to the window" "$out" "before the window"
refuse "skips subagent messages" "$out" "from a subagent"
refuse "keeps to one session" "$out" "another session"

out="$(run "$cwd" 2026-12-17T04:52:21.675Z 2026-11-27 'threads exporter')"
expect "matches words in any order" "$out" "exporter-threads plan is approved"
refuse "needs every word" "$out" "plain string EXPORTER"

out="$(run "$cwd" 2026-12-17T04:52:21.675Z 2026-11-27 'app/[slug]')"
expect "takes brackets literally" "$out" "see app/[slug] page"
out="$(run "$cwd" 2026-12-17T04:52:21.675Z 2026-11-27 'foo(bar')"
expect "takes an open parenthesis literally" "$out" "foo(bar"

out="$(run "$cwd" 2026-12-17T04:52:21.675Z 2026-11-27 nothing-here)"
expect "says so when there is no hit" "$out" "0 hits"

code=0; run "$cwd" 2026-12-20T09:00:00.000Z 2026-11-27 exporter >"$tmp/out" 2>&1 || code=$?
[ "$code" = 3 ] || fail "file of another cwd: exit $code, want 3"
refuse "never prints another cwd" "$(cat "$tmp/out")" "other client"
code=0; run /work/elsewhere 2026-12-17T04:52:21.675Z 2026-11-27 exporter >/dev/null 2>&1 || code=$?
[ "$code" = 3 ] || fail "no transcript folder: exit $code, want 3"

shop="$CLAUDE_CONFIG_DIR/projects/-work-acme-shop"
mkdir -p "$shop"
{
  message user 2026-12-10T08:00:00.000Z /work/acme-shop "exporter of the shop client"
  message user 2026-12-10T08:00:01.000Z /work/acme/shop "exporter after a cd"
  jq -nc '{type: "user", timestamp: "2026-12-10T08:00:02.000Z", cwd: "/work/acme-shop", toolUseResult: {cwd: "/work/acme/shop"}, message: {content: "exporter tool result"}}'
} > "$shop/shop.jsonl"
code=0; run /work/acme/shop 2026-12-10T08:00:02.000Z 2026-11-27 exporter >"$tmp/out" 2>&1 || code=$?
[ "$code" = 3 ] || fail "session that began in another cwd: exit $code, want 3"
refuse "never prints a project with the same folder name" "$(cat "$tmp/out")" "exporter"

jq -nc --arg cwd "$cwd" '{type: "assistant", isSidechain: true, timestamp: "2026-12-17T04:52:21.674Z", cwd: $cwd, message: {content: "exporter side"}}' > "$dir/agent-1.jsonl"
jq -nc --arg cwd "$cwd" '{type: "user", timestamp: 1766000000, cwd: $cwd}' > "$dir/odd-number.jsonl"
jq -nc --arg cwd "$cwd" '{type: "user", timestamp: "2026-12-17T04:52:21+00:00", cwd: $cwd}' > "$dir/odd-zone.jsonl"
out="$(run "$cwd" 2026-12-17T04:52:21.675Z 2026-11-27 exporter 2>&1)" || true
expect "ignores subagent and odd files" "$out" "exporter-threads plan is approved"

{
  head -c 400000 /dev/zero | tr '\0' 'a ' | jq -Rsc --arg cwd "$cwd" '{type: "user", timestamp: "2026-12-19T08:00:00.000Z", cwd: $cwd, message: {content: .}}'
  { head -c 200000 /dev/zero | tr '\0' 'b'; printf ' first exporter\nsame exporter '; head -c 200000 /dev/zero | tr '\0' 'c'; printf ' last exporter'; } |
    jq -Rsc --arg cwd "$cwd" '{type: "user", timestamp: "2026-12-19T08:00:01.000Z", cwd: $cwd, message: {content: .}}'
} > "$dir/large.jsonl"
SECONDS=0
out="$(run "$cwd" 2026-12-19T08:00:01.000Z 2026-11-27 exporter)"
[ "$SECONDS" -le 5 ] || fail "large messages took $SECONDS s"
expect "shows a hit deep in a large message" "$out" "first exporter same exporter"
expect "shows the last hit of a large message" "$out" "last exporter"
expect "shows neighbouring hits once" "$out" "2 hits"

for i in $(seq 100 139); do
  message user "2026-12-18T08:00:00.$i"Z "$cwd" "hit $i $(printf 'x%.0s' $(seq 1 350)) exporter $(printf 'y%.0s' $(seq 1 350))"
done > "$dir/long.jsonl"
out="$(run "$cwd" 2026-12-18T08:00:00.139Z 2026-11-27 exporter)"
[ "${#out}" -le 4500 ] || fail "page is ${#out} characters"
pages="$(printf '%s\n' "$out" | sed -n 's/.*page 1 of \([0-9]*\).*/\1/p')"
[ "${pages:-0}" -gt 1 ] || fail "long output is not paged: $(printf '%s' "$out" | head -1)"
total=0
for p in $(seq 1 "${pages:-1}"); do
  n="$(run "$cwd" 2026-12-18T08:00:00.139Z 2026-11-27 exporter "$p" | grep -c '^2026-' || true)"
  total=$((total + n))
done
[ "$total" = 40 ] || fail "pages hold $total hits, want 40"

[ "$fails" = 0 ] && echo "hits_test: all passed" || exit 1
