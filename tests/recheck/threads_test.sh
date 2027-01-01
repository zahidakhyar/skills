#!/usr/bin/env bash
# Tests for skills/recheck/scripts/threads.sh, with gh stubbed.
set -euo pipefail

script="$(cd "$(dirname "$0")/../.." && pwd)/skills/recheck/scripts/threads.sh"
tmp="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT
fails=0
fail() { echo "FAIL: $*"; fails=$((fails + 1)); }

bin="$tmp/bin"
mkdir -p "$bin"
export GH_LOG="$tmp/gh.log"
page() { # page <thread json, comma separated>
  printf '{"data":{"repository":{"pullRequest":{"reviewThreads":{"nodes":[%s]}}}}}\n' "$1"
}
thread() { printf '{"id":"%s","isResolved":%s,"path":"src/x.ts"}' "$1" "$2"; }
# Two pages, the way `gh api graphql --paginate` prints them: one document each.
{ page "$(thread T1 false),$(thread T2 true)"; page "$(thread T3 false)"; } >"$tmp/pages.json"
export PAGES="$tmp/pages.json"
cat >"$bin/gh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$GH_LOG"
case "$*" in
  "api repos/{owner}/{repo} -q .full_name") echo "o/r" ;;
  "api graphql "*)
    if [ -n "${GQL_ERROR:-}" ]; then echo "gh: $GQL_ERROR (HTTP 403)" >&2; exit 1; fi
    case "$*" in *--paginate*) cat "$PAGES" ;; *) echo '{"data":{}}' ;; esac ;;
  "api --paginate repos/o/r/pulls/7/comments") cat "$REST" ;;
  "api --paginate repos/o/r/pulls/7/ccr/review_threads")
    [ -n "${CCR:-}" ] || { echo '{"message":"Not Found"}'; echo "gh: Not Found (HTTP 404)" >&2; exit 1; }
    printf '%s\n' "$CCR" ;;
  "api -X POST repos/{owner}/{repo}/pulls/7/ccr/comments/11/resolve") [ -n "${CCR:-}" ] || exit 1 ;;
  "api repos/{owner}/{repo}/pulls/7/comments/11/replies "*) echo "https://example.com/r" ;;
  *) echo "unexpected gh call: $*" >&2; exit 1 ;;
esac
EOF
chmod +x "$bin/gh"
export PATH="$bin:$PATH"

# list: unresolved threads from every page
got=$("$script" list 7 | jq -c 'map(.id)')
[ "$got" = '["T1","T3"]' ] || fail "list: $got, want [\"T1\",\"T3\"]"
grep -q -- '-F pr=7 -f owner=o -f name=r' "$GH_LOG" || fail "list: PR and repo not passed to the query"

# all: resolved threads too
got=$("$script" all 7 | jq -c 'map(.id)')
[ "$got" = '["T1","T2","T3"]' ] || fail "all: $got, want all three"

# resolve: one mutation for that thread id
: >"$GH_LOG"
"$script" resolve T1 >/dev/null
grep -q -- '-f id=T1 .*resolveReviewThread' <(tr '\n' ' ' <"$GH_LOG") || fail "resolve: mutation or id missing"

# reply: id and body both reach the mutation
: >"$GH_LOG"
"$script" reply T3 "still broken at src/x.ts:4" >/dev/null
flat=$(tr '\n' ' ' <"$GH_LOG")
case "$flat" in
  *"-f id=T3 -f body=still broken at src/x.ts:4 "*"addPullRequestReviewThreadReply"*) ;;
  *) fail "reply: id or body missing" ;;
esac

# missing arguments are refused before any gh call
: >"$GH_LOG"
for args in "" "list" "resolve" "reply T1"; do
  rc=0
  # shellcheck disable=SC2086
  "$script" $args >/dev/null 2>&1 || rc=$?
  [ "$rc" != "0" ] || fail "'$args': exit 0, want a usage error"
done
[ -s "$GH_LOG" ] && fail "usage errors still called gh: $(tr '\n' ' ' <"$GH_LOG")"

# GraphQL blocked (cloud session): threads are built from REST, over two pages
export REST="$tmp/rest.json"
comment() { # comment <id> <in_reply_to or null> <created_at>
  printf '{"id":%s,"in_reply_to_id":%s,"path":"src/x.ts","line":4,"user":{"login":"a"},"body":"b%s","created_at":"%s"}' "$1" "$2" "$1" "$3"
}
{ printf '[%s,%s]\n' "$(comment 11 null 2026-01-01T00:00:00Z)" "$(comment 12 null 2026-01-02T00:00:00Z)"
  printf '[%s]\n' "$(comment 13 11 2026-01-03T00:00:00Z)"; } >"$REST"
blocked="GitHub GraphQL is not available from Claude Code sessions"
got=$(GQL_ERROR="$blocked" "$script" list 7 | jq -c 'map([.id, .isResolved, (.comments.nodes | map(.databaseId))])')
[ "$got" = '[["rest:7:11",null,[11,13]],["rest:7:12",null,[12]]]' ] || fail "rest list: $got"
: >"$GH_LOG"
GQL_ERROR="$blocked" "$script" reply rest:7:11 "still broken" >/dev/null
grep -q -- '-f body=still broken' "$GH_LOG" || fail "rest reply: body missing"
rc=0; GQL_ERROR="$blocked" "$script" resolve rest:7:11 2>/dev/null || rc=$?
[ "$rc" = 3 ] || fail "rest resolve: exit $rc, want 3"

# the proxy's own routes: resolved state is known, list drops resolved threads, resolve works
for ccr in '[{"comment_ids":[11,13],"resolved":true},{"comment_ids":[12],"resolved":false}]' \
  '{"review_threads":[{"comment_ids":["11","13"],"resolved":true},{"comment_ids":["12"],"resolved":false}]}'; do
  got=$(CCR="$ccr" GQL_ERROR="$blocked" "$script" list 7 | jq -c 'map([.id, .isResolved])')
  [ "$got" = '[["rest:7:12",false]]' ] || fail "ccr list: $got"
  got=$(CCR="$ccr" GQL_ERROR="$blocked" "$script" all 7 | jq -c 'map([.id, .isResolved])')
  [ "$got" = '[["rest:7:11",true],["rest:7:12",false]]' ] || fail "ccr all: $got"
done
CCR=1 GQL_ERROR="$blocked" "$script" resolve rest:7:11 || fail "ccr resolve: failed"

# any other GraphQL error stays an error
rc=0; GQL_ERROR="Bad credentials" "$script" list 7 >/dev/null 2>&1 || rc=$?
[ "$rc" = 1 ] || fail "other graphql error: exit $rc, want 1"

[ "$fails" -eq 0 ] && echo "threads: all pass" || exit 1
