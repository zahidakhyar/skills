#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat >&2 <<'USAGE'
hits.sh <session cwd> <lastActivityAt> <since YYYY-MM-DD> <term> [page]

Prints the parts of one session's messages around <term>, for every message
that holds all its words, taken from the session's transcript file.
Exit 3: no transcript here that began in that cwd and ended at that time.
USAGE
  exit 2
}
[ $# -ge 4 ] || usage
cwd="$1" last="$2" since="$3" term="$4" page="${5:-1}"

slug="$(jq -rn --arg cwd "$cwd" '$cwd | gsub("[^A-Za-z0-9]"; "-")')"
dir="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects/$slug"
max_drift_seconds=2
page_chars=4000
context_chars=300

began_in() {
  jq -Rrn 'first(inputs | fromjson? | .cwd? // empty | strings)' "$1"
}
drift_from_last() {
  tail -n 200 "$1" | jq -Rrn --arg last "$last" '
    def seconds:
      capture("^(?<whole>[^.Z]+)(?<part>\\.[0-9]+)?Z$")
      | ("\(.whole)Z" | fromdateiso8601) + ((.part // "0") | tonumber);
    [inputs | fromjson? | select(.isSidechain? != true) | .timestamp? | strings | seconds]
    | last // empty | (. - ($last | seconds)) | fabs'
}

file=""
best="$max_drift_seconds"
for candidate in "$dir"/*.jsonl; do
  [ -f "$candidate" ] || continue
  drift="$(drift_from_last "$candidate")"
  [ -n "$drift" ] || continue
  awk -v a="$drift" -v b="$best" 'BEGIN { exit !(a < b) }' || continue
  [ "$(began_in "$candidate")" = "$cwd" ] || continue
  file="$candidate" best="$drift"
done
[ -n "$file" ] || { echo "no transcript for this session in $dir" >&2; exit 3; }

jq -Rrn --arg since "$since" --arg term "$term" --argjson page "$page" \
  --argjson size "$page_chars" --argjson context "$context_chars" '
  def one_line: split("\n") | join(" ");
  def hit_offsets($word):
    split($word) as $parts
    | reduce $parts[:-1][] as $part ({at: 0, kept: []};
        (.at + ($part | length)) as $offset
        | (if (.kept | length) > 0 and $offset - .kept[-1] < $context then . else .kept += [$offset] end)
        | .at = $offset + ($word | length))
    | .kept[];
  ($term | ascii_downcase | [splits("\\s+") | select(length > 0)]) as $words
  | ($words | max_by(length)) as $anchor
  | [ inputs | fromjson?
      | select((.type == "user" or .type == "assistant") and .isSidechain != true and .isMeta != true)
      | select(.timestamp >= $since)
      | "\(.timestamp[0:16]) \(.type):" as $head
      | (.message.content | if type == "string" then . else [.[]? | select(.type == "text") | .text] | join(" ") end)
      | ascii_downcase as $lower
      | select(all($words[]; . as $word | $lower | contains($word)))
      | one_line as $text
      | ($lower | hit_offsets($anchor)) as $offset
      | "\($head) \($text[([0, $offset - $context] | max):($offset + ($anchor | length) + $context)])" ]
  | . as $hits
  | reduce $hits[] as $hit ([[]];
      if (.[-1] | length) > 0 and ((.[-1] | map(length) | add) + ($hit | length)) > $size
      then . + [[$hit]] else .[-1] += [$hit] end)
  | "\($hits | length) hits, page \($page) of \(length)", (.[$page - 1] // [])[]
' "$file"
