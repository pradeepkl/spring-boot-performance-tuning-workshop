#!/usr/bin/env bash
# Lab 4 helper: restart the MAIN instance (port 8080) with chosen JVM options and GC logging.
# The downstream instance (port 8081) is not used in this lab and is left as it is.
#
# Usage: ./labs/lab4/restart-jvm.sh "<jvm options>" <run-name>
# Example: "$PERF/labs/lab4/restart-jvm.sh '-Xmx256m -XX:+UseG1GC' heap256-g1"
#
# Writes the GC log to perf-app/lab4-work/gc-<run-name>.log and the app log to perf-app/lab4-work/app-<run-name>.log

OPTS="${1:?usage: restart-jvm.sh \"<jvm options>\" <run-name>}"
RUN="${2:?usage: restart-jvm.sh \"<jvm options>\" <run-name>}"

cd "$(dirname "$0")/../.." || exit 1
JAR="target/perf-app-0.0.1-SNAPSHOT.jar"
[ -f "$JAR" ] || { echo "Build first: ./mvnw clean package"; exit 1; }

WORK="$(pwd)/lab4-work"   # perf-app/lab4-work, as lab2-work and lab3-work
mkdir -p "$WORK"
GCLOG="$WORK/gc-$RUN.log"
APPLOG="$WORK/app-$RUN.log"

PID=$(for p in $(pgrep -f 'perf-app-0.0.1-SNAPSHOT.jar'); do ps -o args= -p $p | grep -q 'server.port=8081' || { echo $p; break; }; done)
if [ -n "$PID" ]; then
  kill "$PID"
  for _ in $(seq 1 30); do kill -0 "$PID" 2>/dev/null || break; sleep 1; done
  echo "Stopped main instance (pid $PID)"
fi

rm -f "$GCLOG"
# shellcheck disable=SC2086
nohup java $OPTS -Xlog:gc:file="$GCLOG":time,uptime,level,tags -jar "$JAR" > "$APPLOG" 2>&1 &

for _ in $(seq 1 120); do
  grep -q "Seeded" "$APPLOG" 2>/dev/null && break
  sleep 1
done

if grep -q "Seeded" "$APPLOG"; then
  # Record the JVM uptime at the end of start-up, so the summary can skip seeding.
  grep -o '\[[0-9.]*s\]' "$GCLOG" | tail -1 | tr -d '[]s' > "$WORK/start-$RUN.txt"
  echo "Main instance ready with: $OPTS  (GC log: $GCLOG)"
else
  echo "Main instance did not reach 'Seeded'. Check $APPLOG"; exit 1
fi
