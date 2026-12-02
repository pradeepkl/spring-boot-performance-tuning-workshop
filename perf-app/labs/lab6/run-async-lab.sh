#!/usr/bin/env bash
# =============================================================================
# LAB 6 - async processing and executor tuning: run both cases and write results.md
#
# Run from the labs/lab6 folder, after the jar is built (../../mvnw clean package):
#   cd labs/lab6
#   ./run-async-lab.sh
#
# Cases (each 30 s at 100 requests per second, 200 ms per job):
#   1. broken     core 2,  max 20, unbounded queue, 100 req/s  (the pool never grows past 2 threads)
#   2. fixed      core 20, max 20, queue 50,        100 req/s  (the pool matches Little's law)
#   3. fixed-150  core 20, max 20, queue 50,        150 req/s  (overload: the queue fills and 503s appear)
#
# Output (perf-app/lab6-work/):
#   results.md          the results record
#   runs.tsv            the settings, rate and k6 exit code of each case
#   <run>-k6.txt        k6 output for each case
#   stats-<run>.csv     the executor stats, sampled every 2 seconds
#   app-<run>.log       the application log for each case
# =============================================================================
set -uo pipefail

LAB="$(cd "$(dirname "$0")" && pwd)"                 # the labs/lab6 folder
HERE="$(cd "$LAB/../.." && pwd)"                     # the perf-app folder
WORK="$HERE/lab6-work"
RUNS="$WORK/runs.tsv"
export BASE_URL="${BASE_URL:-http://localhost:8080}"
DURATION=30s
WORK_MS=200
SETTLE_S=10                                          # time after k6 ends, so the last jobs can finish
K6="$(command -v k6 || true)"
[ -z "$K6" ] && [ -x "$HOME/bin/k6" ] && K6="$HOME/bin/k6"
RESTART="$LAB/restart-async.sh"

say() { echo "[$(date +%H:%M:%S)] $*"; }
die() { echo "ERROR: $*" >&2; exit 1; }

# ---- preflight ---------------------------------------------------------------
[ -n "$K6" ] || die "k6 not found. Install it (Lab 1 guide, section 5)."
[ -f "$HERE/target/perf-app-0.0.1-SNAPSHOT.jar" ] || die "no jar yet. Build first: ../../mvnw clean package"
[ -x "$RESTART" ] || die "restart-async.sh not found at $RESTART"
[ -f "$LAB/lab6-async.js" ] || die "scenario file not found at $LAB/lab6-async.js"

mkdir -p "$WORK"
: > "$RUNS"

# ---- stats sampler ------------------------------------------------------------
sample_stats() {   # sample_stats <csv> <stop-file>
  echo "time,queued,running,poolThreads,accepted,rejected,completed,lastLagMs,maxLagMs" > "$1"
  while [ ! -f "$2" ]; do
    curl -s -m 2 "$BASE_URL/api/async/stats" | python3 -c '
import json, sys, time
try:
    d = json.load(sys.stdin)
    print(",".join(str(x) for x in [time.strftime("%H:%M:%S"), d["queued"], d["running"], d["poolThreads"],
          d["accepted"], d["rejected"], d["completed"], d["lastLagMs"], d["maxLagMs"]]))
except Exception:
    pass' >> "$1"
    sleep 2
  done
}

# ---- one case ---------------------------------------------------------------------
run_case() {   # run_case <run-name> <core> <max> <queue> <rate>
  local name="$1" core="$2" max="$3" queue="$4" rate="$5" start code stop csv
  "$RESTART" "$core" "$max" "$queue" "$name" || die "the app did not start; see $WORK/app-$name.log"
  stop="$WORK/.stop-$name"; csv="$WORK/stats-$name.csv"; rm -f "$stop"
  sample_stats "$csv" "$stop" &
  local sampler=$!
  start=$(date +%s)
  say "k6: $name (core $core, max $max, queue $queue, $rate req/s, $DURATION)"
  ( cd "$LAB" && "$K6" run --summary-trend-stats "avg,med,p(90),p(95),p(99),max" \
      -e RATE="$rate" -e DURATION="$DURATION" -e WORK_MS="$WORK_MS" -e BASE_URL="$BASE_URL" lab6-async.js ) \
    > "$WORK/$name-k6.txt" 2>&1
  code=$?
  say "letting the queue run for $SETTLE_S s more"
  sleep "$SETTLE_S"
  touch "$stop"; wait "$sampler" 2>/dev/null
  curl -s -m 2 "$BASE_URL/api/async/stats" > "$WORK/final-$name.json"
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$name" "$core" "$max" "$queue" "$rate" "$start" "$code" >> "$RUNS"
  say "done: $name (k6 exit code $code; 99 means the p95 threshold failed, and the run is still recorded)"
}

# ---- the cases ----------------------------------------------------------------------
run_case broken     2 20 2147483647 100
run_case fixed      20 20 50 100
run_case fixed-150  20 20 50 150

# ---- results.md ------------------------------------------------------------------------
say "writing results.md"
WORK="$WORK" HERE="$HERE" DURATION="$DURATION" WORK_MS="$WORK_MS" python3 - <<'PY'
import os, re, csv, json, time

WORK = os.environ['WORK']
DURATION, WORK_MS = os.environ['DURATION'], int(os.environ['WORK_MS'])
HOLD = WORK_MS / 1000

def k6_p95(name):
    path = os.path.join(WORK, f'{name}-k6.txt')
    if not os.path.exists(path): return None
    for line in open(path, encoding='utf-8', errors='replace'):
        s = line.strip()
        if s.startswith('http_req_duration') and 'avg=' in s:
            m = re.search(r'p\(95\)=([\d.]+)(µs|ms|s)', s)
            if m:
                v, u = float(m.group(1)), m.group(2)
                return v / 1000 if u == 'µs' else v * 1000 if u == 's' else v
    return None

def samples(name):
    path = os.path.join(WORK, f'stats-{name}.csv')
    if not os.path.exists(path): return []
    return list(csv.DictReader(open(path)))

def peak(rows, col):
    vals = [float(r[col]) for r in rows if r.get(col, '') not in ('', None)]
    return max(vals) if vals else None

def final(name):
    path = os.path.join(WORK, f'final-{name}.json')
    return json.load(open(path)) if os.path.exists(path) and os.path.getsize(path) else {}

def f(v, nd=0):
    if v is None: return '-'
    return f'{v:,.{nd}f}'

runs = []
for line in open(os.path.join(WORK, 'runs.tsv')):
    name, core, mx, queue, rate, start, code = line.rstrip('\n').split('\t')
    runs.append(dict(name=name, core=int(core), max=int(mx), queue=int(queue), rate=int(rate), start=int(start), code=int(code)))

out = []
out.append('# Results record: Lab 6 (async processing and executor tuning)\n')
out.append('Generated by `labs/lab6/run-async-lab.sh`. Sections 1 to 4 are filled in from the runs. Section 5 is yours to complete.\n')

out.append('## 1. Setup\n')
out.append('| Field | Value |\n|---|---|')
out.append(f'| Offered load | 100 and 150 requests per second, {DURATION} each |')
out.append(f'| Work per job | {WORK_MS} ms |')
out.append(f'| Date and time of first run | {time.strftime("%Y-%m-%d %H:%M", time.localtime(min(r["start"] for r in runs)))} |\n')

out.append('## 2. Prediction (Little\'s law, written before the run)\n')
out.append('`threads needed` = arrival rate × job time. `throughput` = core threads ÷ job time, while the pool cannot grow past core. `queue growth` = arrival rate − throughput.\n')
out.append('| Case | Rate (req/s) | Core | Max | Queue | Threads needed | Throughput (jobs/s) | Queue growth (jobs/s) | Expected 503s |')
out.append('|---|---|---|---|---|---|---|---|---|')
for r in runs:
    need = r['rate'] * HOLD
    thr = r['core'] / HOLD
    growth = max(0, r['rate'] - thr)
    queue_label = 'unbounded' if r['queue'] >= 2147483647 else str(r['queue'])
    secs = int(DURATION.rstrip('s'))
    expected_503 = max(0, growth * secs - r['queue']) if r['queue'] < 2147483647 else 0
    out.append(f"| {r['name']} | {r['rate']} | {r['core']} | {r['max']} | {queue_label} | {f(need)} | {f(thr)} | {f(growth)} | {f(expected_503)} |")
out.append('')

out.append('## 3. Results\n')
out.append('| Case | Rate (req/s) | Core | Max | Queue | Accepted (202) | Rejected (503) | Accept p95 (ms) | Peak queued | Peak pool threads | Jobs completed | Last lag (ms) | Max lag (ms) | k6 exit |')
out.append('|---|---|---|---|---|---|---|---|---|---|---|---|---|---|')
for r in runs:
    rows = samples(r['name']); fin = final(r['name'])
    queue_label = 'unbounded' if r['queue'] >= 2147483647 else str(r['queue'])
    out.append(f"| {r['name']} | {r['rate']} | {r['core']} | {r['max']} | {queue_label} | {f(fin.get('accepted'))} | {f(fin.get('rejected'))} | "
               f"{f(k6_p95(r['name']))} | {f(peak(rows, 'queued'))} | {f(peak(rows, 'poolThreads'))} | {f(fin.get('completed'))} | "
               f"{f(fin.get('lastLagMs'))} | {f(fin.get('maxLagMs'))} | {r['code']} |")
out.append('')

out.append('Sampled every 2 seconds in `stats-<run>.csv`. The "Accepted" and "Rejected" columns come from the server at the end of the settle time.\n')

out.append('## 4. Notes\n')
out.append('Anything unusual during the runs (other processes, restarts, k6 warnings):\n\n> \n')

out.append('## 5. Explanations\n')
for q in [
    '**Broken.** How many threads ran during the 30 s? Why did the pool not grow to 20 even though max is 20? How many jobs were still queued when k6 finished?',
    '**Broken, lag.** Every request got 202, so what told you the system was failing? How does the max lag compare with the 200 ms of work?',
    '**Fixed.** Why did 20 threads keep up with 100 requests per second? Why did the queue stay short, and what sets the lag?',
    '**Discussion.** Which would you rather be paged for: a queue that grows quietly, or a 503 rate that goes up? What would you alert on in production?',
]:
    out.append(f'- {q}\n\n  > \n')

path = os.path.join(WORK, 'results.md')
open(path, 'w', encoding='utf-8').write('\n'.join(out) + '\n')
print(f'results written: {path}')
PY

say "done. Results: $WORK/results.md"
