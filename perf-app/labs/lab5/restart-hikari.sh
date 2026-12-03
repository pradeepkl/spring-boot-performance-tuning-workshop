#!/usr/bin/env bash
# =============================================================================
# LAB 5 helper: restart the MAIN instance (port 8080) on the mysql profile with a chosen
# HikariCP pool size. The downstream instance (port 8081) is not used in this lab.
#
# Usage: ./labs/lab5/restart-hikari.sh <maximumPoolSize> <run-name> [connectionTimeoutMs]
# Example: ./labs/lab5/restart-hikari.sh 10 pool10-r40 5000
#
# Needs the database settings in ~/.config/perf-lab/mysql.env (see LAB5-GUIDE.md, section 6).
# Writes the application log to perf-app/lab5-work/app-<run-name>.log.
# =============================================================================
POOL="${1:?usage: restart-hikari.sh <maximumPoolSize> <run-name> [connectionTimeoutMs]}"
RUN="${2:?usage: restart-hikari.sh <maximumPoolSize> <run-name> [connectionTimeoutMs]}"
CTO="${3:-5000}"

cd "$(dirname "$0")/../.." || exit 1          # the perf-app folder, wherever this is called from
JAR="target/perf-app-0.0.1-SNAPSHOT.jar"
[ -f "$JAR" ] || { echo "Build first: ./mvnw clean package"; exit 1; }

ENVFILE="$HOME/.config/perf-lab/mysql.env"
[ -f "$ENVFILE" ] || { echo "Missing $ENVFILE. Create it: mkdir -p ~/.config/perf-lab && cp labs/lab5/mysql.env.example $ENVFILE && chmod 600 $ENVFILE, then fill in the values from your trainer (LAB5-GUIDE.md, section 6)"; exit 1; }
set -a; . "$ENVFILE" || { echo "Could not read $ENVFILE. Check it for a missing quote around a value that has special characters"; exit 1; }; set +a
[ -n "${MYSQL_HOST:-}" ] && [ -n "${MYSQL_PASSWORD:-}" ] || { echo "MYSQL_HOST or MYSQL_PASSWORD is empty in $ENVFILE (still a <...> placeholder?)"; exit 1; }
case "$MYSQL_HOST$MYSQL_PASSWORD" in *'<'*'>'*) echo "$ENVFILE still has a <...> placeholder. Replace it with the value from your trainer"; exit 1;; esac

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
