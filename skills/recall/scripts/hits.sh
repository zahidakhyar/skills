#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat >&2 <<'USAGE'
hits.sh <session cwd> <lastActivityAt> <since YYYY-MM-DD> <term> [page]

Prints the messages of one session that hold every word of <term>, taken from
its transcript file. Exit 3: this machine has no transcript of that session.
USAGE
  exit 2
}
[ $# -ge 4 ] || usage
cwd="$1" last="$2" since="$3" term="$4" page="${5:-1}"

dir="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects/$(printf '%s' "$cwd" | sed 's/[^A-Za-z0-9]/-/g')"
max_drift_seconds=2
page_chars=4000

file=""
best="$max_drift_seconds"
for candidate in "$dir"/*.jsonl; do
  [ -f "$candidate" ] || continue
  drift="$(tail -n 50 "$candidate" | jq -Rrn --arg last "$last" '
    def seconds: (sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601) + ((capture("(?<f>\\.[0-9]+)Z$").f // "0") | tonumber);
    [inputs | fromjson? | .timestamp? // empty] | last // empty
    | (seconds - ($last | seconds)) | fabs')"
  [ -n "$drift" ] || continue
  if awk -v a="$drift" -v b="$best" 'BEGIN { exit !(a < b) }' &&
    grep -qF "\"cwd\":$(jq -nc --arg c "$cwd" '$c')" "$candidate"; then
    file="$candidate" best="$drift"
  fi
done
[ -n "$file" ] || { echo "no transcript for this session in $dir" >&2; exit 3; }

jq -Rrn --arg since "$since" --arg term "$term" --argjson page "$page" --argjson size "$page_chars" '
  def literal: gsub("(?<c>[\\\\.^$*+?(){}|\\[\\]])"; "\\" + .c);
  ($term | ascii_downcase | [splits("\\s+") | select(length > 0)]) as $words
  | ($words | max_by(length) | literal) as $anchor
  | [ inputs | fromjson?
      | select((.type == "user" or .type == "assistant") and .isSidechain != true and .isMeta != true)
      | select(.timestamp >= $since)
      | "\(.timestamp[0:16]) \(.type):" as $head
      | (.message.content | if type == "string" then . else [.[]? | select(.type == "text") | .text] | join(" ") end)
      | gsub("\\s+"; " ")
      | (ascii_downcase) as $lower
      | select(all($words[]; . as $w | $lower | contains($w)))
      | match(".{0,300}" + $anchor + ".{0,300}"; "gi").string
      | "\($head) \(.)" ]
  | . as $hits
  | reduce $hits[] as $hit ([[]];
      if (.[-1] | length) > 0 and ((.[-1] | map(length) | add) + ($hit | length)) > $size
      then . + [[$hit]] else .[-1] += [$hit] end)
  | "\($hits | length) hits, page \($page) of \(length)", (.[$page - 1] // [])[]
' "$file"
