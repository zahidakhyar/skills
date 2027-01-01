#!/usr/bin/env bash
# Review-thread plumbing. GitHub exposes resolve and thread replies only through
# GraphQL, so this wraps the calls that are easy to get subtly wrong.
#
#   threads.sh list <PR>               - unresolved threads as JSON (path, line, isOutdated, comments)
#   threads.sh all <PR>                - every thread, resolved included
#   threads.sh resolve <ID>            - resolve one thread by its node id
#   threads.sh reply <ID> "<body>"     - reply inside one thread (published immediately)
#
# list/all walk every page: GraphQL caps a connection at 100 nodes and a PR that
# has been through a few review rounds gets there.
#
# Claude Code cloud sessions block GraphQL. There, list/all build the threads from
# REST, with an id like rest:<PR>:<first comment id> that reply and resolve accept.
# The thread state and resolving come from the session proxy's own ccr/ routes.
# Without them isResolved and isOutdated are null and resolve exits 3.
set -euo pipefail

cmd="${1:?usage: threads.sh list|all <PR> | resolve <thread-id> | reply <thread-id> <body>}"

rest_threads() { # rest_threads <owner/repo> <PR>
  local states
  if ! states=$(gh api --paginate "repos/$1/pulls/$2/ccr/review_threads" 2>/dev/null \
    | jq -sc '[.. | objects | select(has("comment_ids")) | {resolved, outdated, ids: (.comment_ids | map(tostring))}]'); then
    states='[]'
  fi
  gh api --paginate "repos/$1/pulls/$2/comments" | jq -sc --arg pr "$2" --argjson states "$states" '
    def state($ids): [$states[] | select(any(.ids[]; IN($ids[])))][0];
    add // [] | group_by(.in_reply_to_id // .id)
    | map(sort_by(.created_at) | (map(select(.in_reply_to_id == null))[0] // .[0]) as $first | {
        id: "rest:\($pr):\($first.in_reply_to_id // $first.id)", isResolved: state(map(.id | tostring)).resolved, isOutdated: state(map(.id | tostring)).outdated,
        path: $first.path, line: $first.line, originalLine: $first.original_line, url: $first.html_url,
        comments: {nodes: map({databaseId: .id, author: {login: .user.login}, body, createdAt: .created_at})}})'
}

case "$cmd:${2:-}" in
  resolve:rest:*)
    IFS=: read -r _ pr comment <<<"$2"
    gh api -X POST "repos/{owner}/{repo}/pulls/$pr/ccr/comments/$comment/resolve" && exit 0
    echo "could not resolve this thread without GraphQL: use a GitHub tool or resolve it on github.com" >&2
    exit 3 ;;
  reply:rest:*)
    IFS=: read -r _ pr comment <<<"$2"
    gh api "repos/{owner}/{repo}/pulls/$pr/comments/$comment/replies" -f body="${3:?body required}" -q .html_url
    exit 0 ;;
esac

case "$cmd" in
  resolve)
    gh api graphql -f id="${2:?thread id required}" -f query='
      mutation($id:ID!){ resolveReviewThread(input:{threadId:$id}){ thread{ isResolved } } }'
    exit 0 ;;
  reply)
    gh api graphql -f id="${2:?thread id required}" -f body="${3:?body required}" -f query='
      mutation($id:ID!,$body:String!){
        addPullRequestReviewThreadReply(input:{pullRequestReviewThreadId:$id, body:$body}){
          comment{ url } } }'
    exit 0 ;;
esac

PR="${2:?PR number required}"
repo=$(gh api 'repos/{owner}/{repo}' -q .full_name)
err=$(mktemp)
trap 'rm -f "$err"' EXIT

# --paginate follows pageInfo.endCursor and prints one JSON document per page;
# jq -s merges them back into a single array.
if ! out=$(gh api graphql --paginate -F pr="$PR" \
  -f owner="${repo%%/*}" -f name="${repo##*/}" -f query='
  query($owner:String!,$name:String!,$pr:Int!,$endCursor:String){
    repository(owner:$owner,name:$name){ pullRequest(number:$pr){
      reviewThreads(first:100, after:$endCursor){
        pageInfo{ hasNextPage endCursor }
        nodes{
          id isResolved isOutdated path line originalLine
          comments(first:100){ nodes{ databaseId author{login} body createdAt } } } } } } }' 2>"$err"); then
  if grep -q 'GraphQL is not available' "$err" || [[ "$out" == *"GraphQL is not available"* ]]; then
    filter='.'
    [ "$cmd" = "list" ] && filter='map(select(.isResolved != true))'
    rest_threads "$repo" "$PR" | jq -c "$filter"
    exit 0
  fi
  cat "$err" >&2
  exit 1
fi

filter='[.[].data.repository.pullRequest.reviewThreads.nodes[]]'
[ "$cmd" = "list" ] && filter="$filter | map(select(.isResolved | not))"
echo "$out" | jq -sc "$filter"
