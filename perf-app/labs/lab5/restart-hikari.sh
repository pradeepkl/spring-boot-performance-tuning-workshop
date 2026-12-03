#!/usr/bin/env bash
# =============================================================================
# LAB 5 helper: restart the MAIN instance (port 8080) on the mysql profile with a chosen
# HikariCP pool size. The downstream instance (port 8081) is not used in this lab.
#
# Usage: ./labs/lab5/restart-hikari.sh <maximumPoolSize> <run-name> [connectionTimeoutMs]
# Example: ./labs/lab5/restart-hikari.sh 10 pool10-r40 5000
#
# Needs the database password set in src/main/resources/application-mysql.properties (LAB5-GUIDE.md, section 6).
# Writes the application log to perf-app/lab5-work/app-<run-name>.log.
# =============================================================================
POOL="${1:?usage: restart-hikari.sh <maximumPoolSize> <run-name> [connectionTimeoutMs]}"
RUN="${2:?usage: restart-hikari.sh <maximumPoolSize> <run-name> [connectionTimeoutMs]}"
CTO="${3:-5000}"

cd "$(dirname "$0")/../.." || exit 1          # the perf-app folder, wherever this is called from
JAR="target/perf-app-0.0.1-SNAPSHOT.jar"
[ -f "$JAR" ] || { echo "Build first: ./mvnw clean package"; exit 1; }

# The password comes from the MYSQL_PASSWORD environment variable (set on the lab machine) or,
# if that is not set, from src/main/resources/application-mysql.properties (LAB5-GUIDE.md, section 6).
PROPS="src/main/resources/application-mysql.properties"
if [ -z "${MYSQL_PASSWORD:-}" ] && grep -q 'CHANGE_ME_ASK_TRAINER' "$PROPS"; then
  echo "No database password. Set MYSQL_PASSWORD in this shell, or put the trainer's password in $PROPS and run: ./mvnw clean package"; exit 1
fi

WORK="$(pwd)/lab5-work"
mkdir -p "$WORK"
APPLOG="$WORK/app-$RUN.log"

PID=$(for p in $(pgrep -f 'perf-app-0.0.1-SNAPSHOT.jar'); do ps -o args= -p $p | grep -q 'server.port=8081' || { echo $p; break; }; done)
if [ -n "$PID" ]; then
  kill "$PID"
  for _ in $(seq 1 30); do kill -0 "$PID" 2>/dev/null || break; sleep 1; done
  echo "Stopped main instance (pid $PID)"
fi

# shellcheck disable=SC2086
nohup java -jar "$JAR" --spring.profiles.active=mysql \
  --spring.datasource.hikari.maximum-pool-size="$POOL" \
  --spring.datasource.hikari.minimum-idle="$POOL" \
  --spring.datasource.hikari.connection-timeout="$CTO" \
  > "$APPLOG" 2>&1 &

for _ in $(seq 1 180); do
  grep -q "APPLICATION FAILED" "$APPLOG" 2>/dev/null && break
  curl -s -m 2 localhost:8080/actuator/health 2>/dev/null | grep -q '"database":"MySQL"' && break
  sleep 1
done

if curl -s -m 2 localhost:8080/actuator/health 2>/dev/null | grep -q '"database":"MySQL"'; then
  echo "Main instance ready: mysql profile, maximumPoolSize=$POOL, connectionTimeout=${CTO}ms (log: $APPLOG)"
else
  echo "Main instance did not come up on MySQL. Check $APPLOG"; exit 1
fi
