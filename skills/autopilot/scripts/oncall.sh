#!/usr/bin/env bash
# On-call helpers for the autopilot coordinator.
#
#   oncall.sh config [--root <dir>]
#   oncall.sh classify --input <file> [--root <dir>]
#
# --root  where the clones live (default: $AUTOPILOT_ROOT, then $REVIEW_QUEUE_ROOT;
#         one of the three is required).
#
# config: finds the one "## On-call" section in a .claude/autopilot.md at the
# root or up to two folders below it. On-call belongs to the user, not to a
# clone, so there is no per-clone override: two sections are an error.
#   channels: C1, C2          alert channel ids, comma separated
#   noise: <text>             repeatable; plain text, one pattern per line
#   skill: <name>             the user's private on-call skill
# Lines inside <!-- --> and " # ..." trailing comments are skipped.
set -euo pipefail

usage() {
  cat >&2 <<'USAGE'
usage: oncall.sh config [--root <dir>]
         prints {config, channels, noise, skill}
         exit 3: no section, channels or skill; 4: two sections; 5: file tracked by git
       oncall.sh classify --input <file with [{ts, text}]> [--root <dir>]
         prints [{ts, noise, signature}] in input order
         noise: first config pattern found in the text, case-insensitive, else null
         signature: the text without links, ids and numbers (error codes such as HTTP 500 or P2002 stay),
         equal for two firings of one error; null when no text is left
USAGE
  exit 2
}

cmd="${1:-}"
[ $# -gt 0 ] && shift
root="${AUTOPILOT_ROOT:-${REVIEW_QUEUE_ROOT:-}}"
input=""
while [ $# -gt 0 ]; do
  case "$1" in
    --root) root="${2:?--root needs a directory}"; shift 2 ;;
    --input) input="${2:?--input needs a file}"; shift 2 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done
if [ -z "$root" ]; then
  echo "no clone root: pass --root <dir> or set AUTOPILOT_ROOT" >&2; exit 2
fi
if [ ! -d "$root" ]; then
  echo "clone root is not a directory: $root" >&2; exit 2
fi
root="$(cd "$root" && pwd -P)"

# section_lines <file>: "heading" for each live ## On-call heading, then
# "<key>\t<value>" for each key line inside one. Commented lines never count.
section_lines() {
  awk '
    in_comment { if ($0 ~ /-->/) in_comment = 0; next }
    /^[[:space:]]*<!--/ { if ($0 !~ /-->/) in_comment = 1; next }
    /^## / { in_section = ($0 ~ /^## On-call[[:space:]]*$/); if (in_section) print "heading"; next }
    !in_section { next }
    match($0, /^[[:space:]]*(channels|noise|skill):/) {
      key = $0; sub(/^[[:space:]]*/, "", key); sub(/:.*/, "", key)
      val = substr($0, RLENGTH + 1)
      sub(/[[:space:]]+#([[:space:]].*)?$/, "", val)
      sub(/^[[:space:]]+/, "", val); sub(/[[:space:]]+$/, "", val)
      if (val != "") print key "\t" val
    }' "$1"
}

config() {
  local found=() f n i
  for f in "$root"/.claude/autopilot.md "$root"/*/.claude/autopilot.md "$root"/*/*/.claude/autopilot.md; do
    [ -f "$f" ] || continue
    n="$(section_lines "$f" | grep -c '^heading$' || true)"
    for ((i = 0; i < n; i++)); do found+=("$f"); done
  done
  if [ "${#found[@]}" -eq 0 ]; then
    echo "no ## On-call section under $root" >&2; exit 3
  fi
  if [ "${#found[@]}" -gt 1 ]; then
    echo "more than one ## On-call section under $root; keep one:" >&2
    printf '  %s\n' "${found[@]}" >&2
    exit 4
  fi
  f="${found[0]}"
  local json
  json="$(section_lines "$f" | { grep -v '^heading$' || true; } | jq -R -s -c --arg config "$f" '
    [split("\n")[] | select(length > 0) | split("\t") | {key: .[0], val: (.[1:] | join("\t"))}] as $kv
    | {config: $config,
       channels: [$kv[] | select(.key == "channels") | .val | split(",")[]
                  | gsub("^\\s+|\\s+$"; "") | select(length > 0)],
       noise: [$kv[] | select(.key == "noise") | .val],
       skill: ([$kv[] | select(.key == "skill") | .val] | first)}')"
  if jq -e '.channels | length == 0' <<<"$json" >/dev/null; then
    echo "## On-call in $f has no channels" >&2; exit 3
  fi
  if jq -e '.skill == null' <<<"$json" >/dev/null; then
    echo "## On-call in $f has no skill" >&2; exit 3
  fi
  if git -C "$(dirname "$f")" ls-files --error-unmatch "$(basename "$f")" >/dev/null 2>&1; then
    echo "$f is tracked by git, so ## On-call would be shared; move the section to a .claude/autopilot.md outside any clone" >&2
    exit 5
  fi
  printf '%s\n' "$json"
}

classify() {
  if [ -z "$input" ]; then
    echo "classify needs --input <file>" >&2; exit 2
  fi
  if [ ! -f "$input" ]; then
    echo "input is not a file: $input" >&2; exit 2
  fi
  local noise
  noise="$(config | jq -c '.noise')"
  jq -c --argjson noise "$noise" '
    def unescape: gsub("&lt;"; "<") | gsub("&gt;"; ">") | gsub("&amp;"; "&");
    def shift_digits($by): explode | map(if . >= 48 + $by and . <= 57 + $by then . - $by else . end) | implode;
    def protect_digits: explode | map(if . >= 48 and . <= 57 then . + 65248 else . end) | implode;
    def sign: [split("\n")[] | sub("^> ?"; "")
               | select(test("^(Thread: [0-9]+ repl|Reactions: )") | not)] | join("\n")
      | gsub("<[^>|]*\\|(?<l>[^>]*)>"; "\(.l)") | gsub("<[^>]*>"; "") | unescape
      | ascii_downcase
      | gsub("https?://(?<h>[^/\\s]+)\\S*"; .h)
      | gsub("(?<k>(http(/[0-9.]+)?|status|returned)[^0-9\\n]{0,10})(?<c>[45][0-9]{2})\\b"; .k + (.c | protect_digits))
      | gsub("(?<k>code[^0-9a-z\\n]{0,5})(?<c>[0-9]{1,5})\\b"; .k + (.c | protect_digits))
      | gsub("\\b(?<c>[a-z]{1,2}[0-9]{4,5})\\b"; .c | protect_digits)
      | gsub("\\b[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}\\b"; "#")
      | gsub("\\b(?=[a-f]*[0-9])[0-9a-f]{8,}\\b"; "#")
      | gsub("\\b(?=[a-z]*[0-9])[0-9a-z]{20,}\\b"; "#")
      | gsub("[0-9]+([.,:][0-9]+)*"; "#")
      | gsub("#(ms|[smhd])( #(ms|[smhd]))*\\b"; "#") | gsub("# ?(am|pm)\\b"; "#")
      | shift_digits(65248) | gsub("\\s+"; " ")
      | gsub("^ | $"; "") | .[:300] | if . == "" then null else . end;
    [.[] | (.text // "") as $t | ($t | unescape | ascii_downcase) as $low
     | {ts, noise: (first($noise[] | select(. as $p | $low | index($p | ascii_downcase))) // null),
        signature: ($t | sign)}]' "$input"
}

case "$cmd" in
  config) config ;;
  classify) classify ;;
  *) usage ;;
esac
