#!/usr/bin/env bash
# Tests for skills/deliver/scripts/heavy.sh
set -euo pipefail

script="$(cd "$(dirname "$0")/../.." && pwd)/skills/deliver/scripts/heavy.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fails=0
fail() { echo "FAIL: $*"; fails=$((fails + 1)); }
export HEAVY_LOCK="$tmp/lock" HEAVY_POLL_SEC=0.1

# runs and propagates exit code
rc=0
"$script" sh -c 'exit 3' || rc=$?
[ "$rc" = "3" ] || fail "exit code $rc, want 3"
[ -e "$HEAVY_LOCK/info" ] && fail "lock left behind after run"

# serialises
log="$tmp/log"
"$script" sh -c "echo a1 >>'$log'; sleep 1; echo a2 >>'$log'" &
first=$!
sleep 0.3
"$script" sh -c "echo b1 >>'$log'" 2>/dev/null
wait "$first"
[ "$(tr '\n' ' ' <"$log")" = "a1 a2 b1 " ] || fail "order '$(tr '\n' ' ' <"$log")', want 'a1 a2 b1 '"

# stale dead pid
true &
dead=$!
wait "$dead"
mkdir -p "$HEAVY_LOCK"
printf '%s\nwhatever\nold\n' "$dead" >"$HEAVY_LOCK/info"
start=$SECONDS
"$script" true 2>/dev/null || fail "stale dead pid: run failed"
[ $((SECONDS - start)) -le 2 ] || fail "stale dead pid: took too long"

# stale dead pid with no recorded start time (a ps without lstart, Git Bash)
true &
dead=$!
wait "$dead"
mkdir -p "$HEAVY_LOCK"
printf '%s\n\nold\n' "$dead" >"$HEAVY_LOCK/info"
HEAVY_WAIT_MAX=2 "$script" true 2>/dev/null || fail "stale dead pid without start time: run failed"
rm -rf "$HEAVY_LOCK"

# a live holder with no recorded start time keeps the lock
mkdir -p "$HEAVY_LOCK"
printf '%s\n\nold\n' "$$" >"$HEAVY_LOCK/info"
rc=0
HEAVY_WAIT_MAX=1 "$script" true 2>/dev/null || rc=$?
[ "$rc" = "124" ] || fail "live holder without start time: exit $rc, want 124"
rm -rf "$HEAVY_LOCK"

# stale reused pid (alive, different start time)
mkdir -p "$HEAVY_LOCK"
printf '%s\nThu Jan  1 00:00:00 1970\nold\n' "$$" >"$HEAVY_LOCK/info"
start=$SECONDS
HEAVY_WAIT_MAX=5 "$script" true 2>/dev/null || fail "stale reused pid: run failed"
rm -rf "$HEAVY_LOCK"
[ $((SECONDS - start)) -le 2 ] || fail "stale reused pid: took too long"

# releases on signal
"$script" sleep 5 &
holder=$!
sleep 0.3
kill -TERM "$holder"
wait "$holder" 2>/dev/null || true
sleep 0.5
[ -e "$HEAVY_LOCK/info" ] && fail "lock left behind after TERM"

# no_overlap <log>: every "s <id>" is followed directly by "e <id>".
no_overlap() {
  awk '$1 == "s" { if (open != "") bad = 1; open = $2 } $1 == "e" { if (open != $2) bad = 1; open = "" } END { exit bad }' "$1"
}

# A slow ps widens the window between taking the lock and recording the
# holder's start time; waiters must never treat that window as stale.
fakebin="$tmp/fakebin"
mkdir -p "$fakebin"
realps="$(command -v ps)"
printf '#!/usr/bin/env bash\nsleep 0.3\nexec %s "$@"\n' "$realps" >"$fakebin/ps"
chmod +x "$fakebin/ps"

# A mkdir that also succeeds when the directory is already there, as racing
# mkdir calls do under uutils coreutils (Ubuntu 26.04). The lock must not
# rely on mkdir failing for the loser.
realmkdir="$(command -v mkdir)"
printf '#!/usr/bin/env bash\n%s "$@" 2>/dev/null || [ -d "${!#}" ]\n' "$realmkdir" >"$fakebin/mkdir"
chmod +x "$fakebin/mkdir"

# The two races below show up in a fraction of runs only, so each is repeated.
rounds=8

# concurrent waiters with a slow ps
for round in $(seq 1 "$rounds"); do
  log="$tmp/conc.$round.log"
  for i in 1 2 3 4; do
    PATH="$fakebin:$PATH" "$script" sh -c "echo 's $i' >>'$log'; sleep 0.3; echo 'e $i' >>'$log'" 2>/dev/null &
  done
  wait
  [ "$(grep -c '^s ' "$log")" = "4" ] || fail "concurrent (round $round): not all 4 ran"
  no_overlap "$log" || fail "concurrent (round $round): heavy runs overlapped: $(tr '\n' ',' <"$log")"
  [ -e "$HEAVY_LOCK/info" ] && fail "concurrent (round $round): lock left behind"
done

# several waiters taking over the same stale lock
for round in $(seq 1 "$rounds"); do
  true &
  dead=$!
  wait "$dead"
  mkdir -p "$HEAVY_LOCK"
  printf '%s\nwhatever\nold\n' "$dead" >"$HEAVY_LOCK/info"
  log="$tmp/stale.$round.log"
  for i in 1 2 3 4; do
    PATH="$fakebin:$PATH" "$script" sh -c "echo 's $i' >>'$log'; sleep 0.3; echo 'e $i' >>'$log'" 2>/dev/null &
  done
  wait
  [ "$(grep -c '^s ' "$log")" = "4" ] || fail "stale takeover (round $round): not all 4 ran"
  no_overlap "$log" || fail "stale takeover (round $round): heavy runs overlapped: $(tr '\n' ',' <"$log")"
done

# nested call runs straight through instead of deadlocking
rm -rf "$HEAVY_LOCK"
out="$tmp/nested.out"
"$script" bash "$script" echo INNER >"$out" 2>&1 &
holder=$!
for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
  kill -0 "$holder" 2>/dev/null || break
  sleep 0.1
done
if kill -0 "$holder" 2>/dev/null; then
  fail "nested heavy.sh deadlocked"
  pkill -f "heavy.sh echo INNER" || true
  kill "$holder" 2>/dev/null || true
fi
wait "$holder" 2>/dev/null || true
grep -q INNER "$out" || fail "nested heavy.sh did not run the inner command"

# HEAVY_LOCK_HELD inherited from a holder of another lock, or from one that
# is gone, must not skip this lock
log="$tmp/foreign.log"
"$script" sh -c "echo s1 >>'$log'; sleep 1; echo e1 >>'$log'" &
first=$!
sleep 0.3
HEAVY_LOCK_HELD='999999|x' "$script" sh -c "echo s2 >>'$log'; echo e2 >>'$log'" 2>/dev/null
wait "$first"
[ "$(tr '\n' ' ' <"$log")" = "s1 e1 s2 e2 " ] || fail "foreign HEAVY_LOCK_HELD skipped the lock: $(tr '\n' ' ' <"$log")"

# a real holder of another lock: its child still waits for this one
log="$tmp/other.log"
"$script" sh -c "echo s1 >>'$log'; sleep 1; echo e1 >>'$log'" &
first=$!
sleep 0.3
other="$tmp/other"
env HEAVY_LOCK="$other" "$script" env HEAVY_LOCK="$HEAVY_LOCK" "$script" sh -c "echo s2 >>'$log'; echo e2 >>'$log'" 2>/dev/null
wait "$first"
[ "$(tr '\n' ' ' <"$log")" = "s1 e1 s2 e2 " ] || fail "holder of another lock skipped this one: $(tr '\n' ' ' <"$log")"

# this lock, another lock, this lock again: the innermost call must see the
# outer holder past the one in between, not wait for its own ancestor
out="$tmp/sandwich.out"
rc=0
HEAVY_WAIT_MAX=3 "$script" env HEAVY_LOCK="$other" "$script" env HEAVY_LOCK="$HEAVY_LOCK" "$script" echo INNERMOST >"$out" 2>/dev/null || rc=$?
[ "$rc" = "0" ] && grep -q INNERMOST "$out" || fail "nested through another lock: exit $rc, want 0"

# a holder that died without releasing: its children no longer skip the lock
dead=$(sh -c 'echo $$')
mkdir -p "$HEAVY_LOCK"
printf '%s\n%s\n%s\n' "$dead" "x" "gone" >"$HEAVY_LOCK/info"
HEAVY_LOCK_HELD="$dead|x" "$script" true 2>/dev/null
[ -e "$HEAVY_LOCK/info" ] && fail "child of a dead holder ran without taking the lock"
rm -rf "$HEAVY_LOCK"

# a reap dir that cannot be removed must not kill the script; the wait gives
# up after HEAVY_WAIT_MAX with exit 124 instead of hanging or exiting 1
rm -rf "$HEAVY_LOCK"
true &
dead=$!
wait "$dead"
mkdir -p "$HEAVY_LOCK" "$HEAVY_LOCK.reap"
printf '%s\nwhatever\nold\n' "$dead" >"$HEAVY_LOCK/info"
touch "$HEAVY_LOCK.reap/blocker"
touch -t 202001010000 "$HEAVY_LOCK.reap"
rc=0
HEAVY_WAIT_MAX=1 "$script" true 2>/dev/null || rc=$?
[ "$rc" = "124" ] || fail "stuck reap: exit $rc, want 124"
rm -rf "$HEAVY_LOCK" "$HEAVY_LOCK.reap"

[ "$fails" -eq 0 ] && echo "heavy: all pass" || exit 1
