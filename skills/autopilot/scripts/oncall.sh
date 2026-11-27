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
# Prints {config, channels, noise, skill}. Exit 3: no section, or no channels.
# Exit 4: more than one section (every path is listed on stderr).
#
# classify: <file> holds [{ts, text}] alerts (written with the Write tool, so
# Slack text never reaches a command line). Prints [{ts, noise, signature}] in
# input order. noise: the first config pattern found in text as a
# case-insensitive fixed string, else null. signature: the first non-empty
# line with Slack links reduced to their label, lowercased, digit runs as "#",
# whitespace collapsed, at most 120 chars; equal for two firings of one error.
# No text left → null, which never matches another alert.
set -euo pipefail

usage() { echo "usage: oncall.sh config|classify [--input <file>] [--root <dir>]" >&2; exit 2; }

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
    [split("\n")[] | select(length > 0) | split("\t") | {key: .[0], val: .[1]}] as $kv
    | {config: $config,
       channels: [$kv[] | select(.key == "channels") | .val | split(",")[]
                  | gsub("^\\s+|\\s+$"; "") | select(length > 0)],
       noise: [$kv[] | select(.key == "noise") | .val],
       skill: ([$kv[] | select(.key == "skill") | .val] | first)}')"
  if jq -e '.channels | length == 0' <<<"$json" >/dev/null; then
    echo "## On-call in $f has no channels" >&2; exit 3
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
    def sign: ([split("\n")[] | select(test("\\S"))] | first // "")
      | gsub("<[^>|]*\\|(?<l>[^>]*)>"; "\(.l)") | gsub("<[^>]*>"; "")
      | ascii_downcase | gsub("[0-9]+"; "#") | gsub("\\s+"; " ")
      | gsub("^ | $"; "") | .[:120] | if . == "" then null else . end;
    [.[] | (.text // "") as $t | ($t | ascii_downcase) as $low
     | {ts, noise: (first($noise[] | select(. as $p | $low | index($p | ascii_downcase))) // null),
        signature: ($t | sign)}]' "$input"
}

case "$cmd" in
  config) config ;;
  classify) classify ;;
  *) usage ;;
esac
