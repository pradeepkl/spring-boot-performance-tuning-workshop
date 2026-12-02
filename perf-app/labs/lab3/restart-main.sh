#!/usr/bin/env bash
# Lab 3 helper: restart the MAIN instance (port 8080) with a chosen Tomcat pool setup.
# The downstream instance (port 8081) is left running.
#
# Usage: ./labs/lab3/restart-main.sh <maxThreads> [acceptCount] [maxConnections]
# Example: ./labs/lab3/restart-main.sh 10 100 8192
#
# acceptCount is the OS backlog; maxConnections is the real refusal limit.
#
# Writes the application log to perf-app/lab3-work/app-main.log.

THREADS="${1:?usage: restart-main.sh <maxThreads> [acceptCount] [maxConnections]}"
ACCEPT="${2:-100}"
MAXCONN="${3:-8192}"
# Work from the perf-app folder, wherever this script is called from.
cd "$(dirname "$0")/../.." || exit 1
JAR="target/perf-app-0.0.1-SNAPSHOT.jar"
WORK="$PWD/lab3-work"
LOG="$WORK/app-main.log"

if [ ! -f "$JAR" ]; then
  echo "Build first: ./mvnw clean package"; exit 1
fi

PID=$(for p in $(pgrep -f 'perf-app-0.0.1-SNAPSHOT.jar'); do ps -o args= -p $p | grep -q 'server.port=8081' || { echo $p; break; }; done)
if [ -n "$PID" ]; then
  kill "$PID"
  for _ in $(seq 1 30); do kill -0 "$PID" 2>/dev/null || break; sleep 1; done
  echo "Stopped main instance (pid $PID)"
fi

mkdir -p "$WORK"
nohup java -jar "$JAR" --server.tomcat.threads.max="$THREADS" --server.tomcat.accept-count="$ACCEPT" --server.tomcat.max-connections="$MAXCONN" > "$LOG" 2>&1 &

for _ in $(seq 1 120); do
  if grep -q "Seeded" "$LOG" 2>/dev/null; then break; fi
  sleep 1
done

if grep -q "Seeded" "$LOG"; then
  echo "Main instance ready: maxThreads=$THREADS acceptCount=$ACCEPT maxConnections=$MAXCONN (log: $LOG)"
else
  echo "Main instance did not reach 'Seeded'. Check $LOG"; exit 1
fi
