#!/usr/bin/env bash
# Lab 4 helper: summarise a GC log written by restart-jvm.sh (-Xlog:gc, JDK 21 unified format).
#
# Usage: ./labs/lab4/summarize-gc.sh <gc-log-file> [start-uptime-seconds]
# If the start uptime is not given, it is read from perf-app/lab4-work/start-<run>.txt written by restart-jvm.sh.
# Only pauses after that point are counted, so start-up seeding is excluded.
# Output: number of pauses by type, mean and max pause, total pause time, and the share of run time paused.

LOG="${1:?usage: summarize-gc.sh <gc-log-file> [start-uptime]}"
WORK_DIR="$(cd "$(dirname "$0")/../.." && pwd)/lab4-work"
RUN=$(basename "$LOG" .log | sed 's/^gc-//')
START="${2:-}"
if [ -z "$START" ] && [ -f "$WORK_DIR/start-$RUN.txt" ]; then START=$(cat "$WORK_DIR/start-$RUN.txt"); fi
START="${START:-0}"

grep -E "Pause" "$LOG" | awk -v start="$START" '
{
  # uptime is the second [..] field, e.g. [0.336s]
  match($0, /\[[0-9.]+s\]/); up = substr($0, RSTART + 1, RLENGTH - 3) + 0
  if (up < start) next
  if (first == "") first = up
  last = up
  # pause time is the last field, e.g. 4.812ms
  t = $NF; sub(/ms$/, "", t); t = t + 0
  if (t > max) max = t
  total += t; n++
  if ($0 ~ /Full/) full++; else if ($0 ~ /Young/) young++; else mixed++
}
END {
  span = last - first
  span = span + 0
  if (n == 0) { print "No pauses found"; exit }
  printf "pauses: %d (young %d, full %d, other %d)\n", n, young, full, mixed
  printf "mean pause: %.2f ms   max pause: %.2f ms   total paused: %.1f ms\n", total / n, max, total
  printf "window: from %.1f s to %.1f s after JVM start\n", first, last
  if (span > 0) printf "share of the window paused: %.2f %%\n", 100 * (total / 1000) / span
}' 
