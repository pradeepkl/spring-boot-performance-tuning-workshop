#!/usr/bin/env bash
# Lab 2 helper: capture thread dumps from one perf-app instance.
#
# Usage:  ./labs/lab2/capture-dumps.sh <main|downstream> <count> <interval_seconds> <out_dir>
# Example: ./labs/lab2/capture-dumps.sh main 3 5 ~/lab2-work/thread_wait
#
#   main        the application on port 8080 (the one under test)
#   downstream  the second instance on port 8081 (used by /api/io)

TARGET="${1:?usage: capture-dumps.sh <main|downstream> <count> <interval> <out_dir>}"
COUNT="${2:-3}"
INTERVAL="${3:-5}"
OUT="${4:-./dumps}"

case "$TARGET" in
  main)       PID=$(for p in $(pgrep -f 'perf-app-0.0.1-SNAPSHOT.jar'); do ps -o args= -p $p | grep -q 'server.port=8081' || { echo $p; break; }; done) ;;
  downstream) PID=$(pgrep -f 'server.port=8081' | head -1) ;;
  *) echo "target must be main or downstream"; exit 1 ;;
esac

if [ -z "$PID" ]; then
  echo "No perf-app process found for '$TARGET'. Is it running?"
  exit 1
fi

mkdir -p "$OUT"
echo "Capturing $COUNT thread dump(s) from pid $PID every ${INTERVAL}s into $OUT"
for i in $(seq 1 "$COUNT"); do
  FILE="$OUT/dump-$i.txt"
  jcmd "$PID" Thread.print > "$FILE"
  echo "  wrote $FILE ($(grep -c '^"' "$FILE") threads)"
  if [ "$i" -lt "$COUNT" ]; then sleep "$INTERVAL"; fi
done
exit 0
