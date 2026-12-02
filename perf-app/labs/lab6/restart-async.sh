#!/usr/bin/env bash
# =============================================================================
# LAB 6 helper: restart the app with one executor setting set. The app runs on the default
# H2 profile, so no database is needed.
#
# Usage: ./restart-async.sh <corePoolSize> <maxPoolSize> <queueCapacity> <run-name>
# Example: ./restart-async.sh 2 20 2147483647 broken
#
# Writes the application log to perf-app/lab6-work/app-<run-name>.log.
# =============================================================================
CORE="${1:?usage: restart-async.sh <core> <max> <queue> <run-name>}"
MAX="${2:?usage: restart-async.sh <core> <max> <queue> <run-name>}"
QUEUE="${3:?usage: restart-async.sh <core> <max> <queue> <run-name>}"
RUN="${4:?usage: restart-async.sh <core> <max> <queue> <run-name>}"

cd "$(dirname "$0")/../.." || exit 1          # the perf-app folder, wherever this is called from
JAR="target/perf-app-0.0.1-SNAPSHOT.jar"
[ -f "$JAR" ] || { echo "Build first: ./mvnw clean package"; exit 1; }

WORK="$(pwd)/lab6-work"
mkdir -p "$WORK"
APPLOG="$WORK/app-$RUN.log"

for PID in $(pgrep -f 'perf-app-0.0.1-SNAPSHOT.jar'); do
  kill "$PID"
  for _ in $(seq 1 30); do kill -0 "$PID" 2>/dev/null || break; sleep 1; done
  echo "Stopped the running app (pid $PID)"
done

nohup java -jar "$JAR" \
  --app.async.core-pool-size="$CORE" \
  --app.async.max-pool-size="$MAX" \
  --app.async.queue-capacity="$QUEUE" \
  > "$APPLOG" 2>&1 &

for _ in $(seq 1 120); do
  grep -q "APPLICATION FAILED" "$APPLOG" 2>/dev/null && break
  curl -s -m 2 localhost:8080/api/async/stats >/dev/null 2>&1 && break
  sleep 1
done

if curl -s -m 2 localhost:8080/api/async/stats >/dev/null 2>&1; then
  echo "App ready: core=$CORE max=$MAX queue=$QUEUE (log: $APPLOG)"
else
  echo "App did not come up. Check $APPLOG"; exit 1
fi
