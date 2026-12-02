#!/usr/bin/env bash
# Lab 1 monitor: samples perf-app every 2 seconds into a CSV file.
# The value is always the last field of a metric line (labels can contain spaces).
#
# Usage:   ./labs/lab1/monitor.sh [output.csv]
# Stop:    Ctrl+C
#
# Columns:
#   process_cpu  share of all CPU cores used by the JVM (0 to 1)
#   busy_threads Tomcat worker threads currently busy
#   heap_mb      heap memory used, MB (sum of all heap pools)
#   live_threads all live JVM threads

OUT="${1:-lab1-monitor.csv}"
BASE="${BASE_URL:-http://localhost:8080}"

echo "time,process_cpu,busy_threads,heap_mb,live_threads" > "$OUT"
echo "Writing samples to $OUT every 2 s. Press Ctrl+C to stop."

while true; do
  metrics=$(curl -s "$BASE/actuator/prometheus")
  cpu=$(echo "$metrics"   | awk '/^process_cpu_usage /{print $NF}')
  busy=$(echo "$metrics"  | awk '/^tomcat_threads_busy_threads\{/{print $NF}')
  heap=$(echo "$metrics"  | awk '/^jvm_memory_used_bytes\{area="heap"/{s+=$NF} END{printf "%.1f", s/1048576}')
  live=$(echo "$metrics"  | awk '/^jvm_threads_live_threads /{print $NF}')
  echo "$(date +%H:%M:%S),${cpu:-NA},${busy:-NA},${heap:-NA},${live:-NA}" >> "$OUT"
  sleep 2
done
