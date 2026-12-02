#!/usr/bin/env bash
# =============================================================================
# LAB 1 - run the baseline (guide steps 3 to 9)
#
# Run this AFTER you have built the app and started it with nohup (steps 1 and 2):
#   cd perf-app
#   ./mvnw clean package
#   nohup java -jar target/perf-app-0.0.1-SNAPSHOT.jar > app.log 2>&1 &
#   # wait until app.log shows: Seeded 10000 orders
#   ./labs/lab1/run-baseline.sh
#
# Before the baseline runs, complete the five TODOs in perf-app/lab1-work/lab1-baseline.js.
# The script runs a quick check first, and stops if the TODOs are not done.
#
# What it does:
#   step 3  checks the endpoint and the metrics
#   step 4  starts the monitor in the background (stopped automatically at the end)
#   step 6  runs the quick check (20 s steady state)
#   step 7  runs the baseline three times (about 3 minutes each)
#   step 8  (the three runs above are the repeats)
#   step 9  writes the baseline record and the verdict
#
# Output:
#   perf-app/lab1-work/results/   k6 output for each run, the quick check, the monitor CSV, summary.txt
#   perf-app/lab1-work/baseline.md  the filled-in baseline record (reflection questions are left for you)
#
# Environment overrides: BASE_URL (default http://localhost:8080), WORK (default perf-app/lab1-work)
# =============================================================================
set -uo pipefail

HERE="$(cd "$(dirname "$0")/../.." && pwd)"          # the perf-app folder
WORK="${WORK:-$HERE/lab1-work}"
export BASE_URL="${BASE_URL:-http://localhost:8080}"
RES="$WORK/results"
K6="$(command -v k6 || true)"
[ -z "$K6" ] && [ -x "$HOME/bin/k6" ] && K6="$HOME/bin/k6"

say()  { echo "[$(date +%H:%M:%S)] $*"; }
die()  { echo "ERROR: $*" >&2; exit 1; }

# ---- preflight ---------------------------------------------------------------
[ -n "$K6" ] || die "k6 not found. Install it (Lab 1 guide, section 6), then run this again."
command -v java >/dev/null || die "java not found. Install Java 21."
curl -sf "$BASE_URL/actuator/health" >/dev/null \
  || die "the app is not reachable at $BASE_URL. Start it with nohup first (steps 1 and 2)."
curl -s "$BASE_URL/api/orders/1" | grep -q '"id":1' \
  || die "order 1 not found. Wait for 'Seeded 10000 orders' in app.log, then run this again."

mkdir -p "$RES"
[ -f "$WORK/lab1-baseline.js" ] || cp "$HERE/labs/lab1/starter/lab1-baseline.js" "$WORK/" \
  || die "could not copy the starter file into $WORK"

# ---- step 3: endpoint and metrics --------------------------------------------
say "step 3: endpoint and metrics"
curl -s "$BASE_URL/api/orders/1" | cut -c1-80 | tee "$RES/step3-order.txt"; echo
NOTFOUND=$(curl -s -o /dev/null -w "%{http_code}" "$BASE_URL/api/orders/999999")
echo "unknown id returns: $NOTFOUND (expected 404)" | tee -a "$RES/step3-order.txt"
curl -s "$BASE_URL/actuator/prometheus" | grep -E '^(process_cpu_usage|tomcat_threads_busy_threads|jvm_threads_live_threads )' \
  | tee "$RES/step3-metrics.txt"
[ "$(grep -c . "$RES/step3-metrics.txt")" -ge 3 ] || die "one or more metric lines are missing (see the guide, step 3)"

# ---- step 4: monitor in the background ---------------------------------------
say "step 4: starting the monitor"
nohup "$HERE/labs/lab1/monitor.sh" "$RES/monitor.csv" > /dev/null 2>&1 &
MON=$!
trap 'kill $MON 2>/dev/null; say "monitor stopped"' EXIT

# ---- step 6: quick check -----------------------------------------------------
say "step 6: quick check (20 s steady state)"
( cd "$WORK" && "$K6" run -e STEADY_DURATION=20s -e STEADY_VUS=10 lab1-baseline.js ) > "$RES/quick-check.txt" 2>&1
[ $? -eq 0 ] || die "the quick check failed. Check your TODOs; see $RES/quick-check.txt"
say "quick check passed"

# ---- step 7: three full runs --------------------------------------------------
for r in 1 2 3; do
  say "step 7: full run $r of 3 (about 3 minutes)"
  date +%s > "$RES/run$r.start"
  ( cd "$WORK" && "$K6" run lab1-baseline.js ) > "$RES/run$r-k6.txt" 2>&1
  echo "run $r exit code: $? (99 means a threshold failed; the run is still recorded)" | tee -a "$RES/runs-exit-codes.txt"
  say "run $r finished"
done

# ---- step 9: summary and baseline record --------------------------------------
say "step 9: writing the summary"
python3 - "$RES" "$WORK" "$BASE_URL" "$HERE" "$K6" <<'PY'
import re, sys, os, time, subprocess

res, work, base, here, k6bin = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5]

DUR = r'(\d+m\d+(?:\.\d+)?s|[\d.]+(?:µs|ms|s))'   # k6 prints e.g. 1.22ms, 74ms, 2.5s, 1m14s

def to_ms(text):
    m = re.fullmatch(r'(\d+)m([\d.]+)s', text)
    if m:                                  # minutes and seconds, e.g. 1m14s
        return int(m.group(1)) * 60000 + float(m.group(2)) * 1000
    m = re.fullmatch(r'([\d.]+)(µs|ms|s)', text)
    v = float(m.group(1)); u = m.group(2)
    return v / 1000 if u == 'µs' else v * 1000 if u == 's' else v

def parse_run(path):
    d = {}
    for line in open(path, encoding='utf-8', errors='replace'):
        if line.lstrip().startswith('http_req_duration') and 'avg=' in line and 'duration' not in d:
            for key in ['avg', 'med', 'p(90)', 'p(95)', 'p(99)', 'max']:
                m = re.search(re.escape(key) + r'=' + DUR, line)
                if m: d[key] = to_ms(m.group(1))
            d['duration'] = True
        if line.lstrip().startswith('http_reqs'):
            m = re.search(r'([\d.]+)/s', line)
            if m: d['rps'] = float(m.group(1))
        if line.lstrip().startswith('http_req_failed'):
            m = re.search(r'([\d.]+)%', line)
            if m: d['failed'] = float(m.group(1))
    return d

runs = []
for r in (1, 2, 3):
    p = os.path.join(res, f'run{r}-k6.txt')
    d = parse_run(p) if os.path.exists(p) else {}
    start = None
    sp = os.path.join(res, f'run{r}.start')
    if os.path.exists(sp): start = int(open(sp).read().strip())
    d['start'] = start
    runs.append(d)

# steady-state monitor window: after 50 s (20 s warm-up + 30 s ramp-up), for 120 s
def secs(hms):
    h, m, s = map(int, hms.split(':')); return h * 3600 + m * 60 + s
def steady(run):
    if run.get('start') is None: return None
    t0 = time.localtime(run['start'])
    lo = t0.tm_hour * 3600 + t0.tm_min * 60 + t0.tm_sec + 50
    hi = lo + 120
    cpu, busy, heap = [], [], []
    for line in open(os.path.join(res, 'monitor.csv')):
        parts = line.strip().split(',')
        if len(parts) < 5 or parts[0] == 'time': continue
        try: t = secs(parts[0])
        except ValueError: continue
        if lo <= t <= hi and 'NA' not in parts[1:4]:
            cpu.append(float(parts[1])); busy.append(float(parts[2])); heap.append(float(parts[3]))
    avg = lambda xs: sum(xs) / len(xs) if xs else None
    return avg(cpu), avg(busy), avg(heap), len(cpu)

rps = [r['rps'] for r in runs if 'rps' in r]
mean = sum(rps) / len(rps) if rps else 0
spread = (max(rps) - min(rps)) / mean * 100 if rps and mean else 0
if spread < 3: verdict = 'Stable: the baseline can be used for comparison'
elif spread <= 7: verdict = 'Borderline: find the noise (other apps, power mode, warm-up) before trusting small changes'
else: verdict = 'Unstable: do not compare runs yet'

def mean_of(key):
    vals = [r[key] for r in runs if key in r]
    return sum(vals) / len(vals) if vals else None
def fmt(v, nd=2):
    return '-' if v is None else f'{v:.{nd}f}'

java = subprocess.run(['java', '-version'], capture_output=True, text=True).stderr.splitlines()[0:1]
k6v = subprocess.run([k6bin, 'version'], capture_output=True, text=True).stdout.strip() or 'k6 not found'
commit = subprocess.run(['git', '-C', here, 'rev-parse', '--short', 'HEAD'], capture_output=True, text=True).stdout.strip() or 'not a git checkout'

rows = [
    ('Throughput (req/s)', [r.get('rps') for r in runs], mean),
    ('p50 response time (ms)', [r.get('med') for r in runs], mean_of('med')),
    ('p95 response time (ms)', [r.get('p(95)') for r in runs], mean_of('p(95)')),
    ('p99 response time (ms)', [r.get('p(99)') for r in runs], mean_of('p(99)')),
    ('Max response time (ms)', [r.get('max') for r in runs], mean_of('max')),
    ('Error rate (%)', [r.get('failed') for r in runs], mean_of('failed')),
]
st = [steady(r) for r in runs]
mon_rows = [
    ('Steady-state CPU (process_cpu)', [s[0] if s else None for s in st]),
    ('Steady-state busy threads', [s[1] if s else None for s in st]),
    ('Steady-state heap (MB)', [s[2] if s else None for s in st]),
]

out = []
out.append('# Baseline record: Lab 1\n')
out.append('Generated by labs/lab1/run-baseline.sh. Fill in the reflection answers yourself (guide, step 10 / template section 7).\n')
out.append('## Environment\n')
out.append(f'- Endpoint: GET /api/orders/{{id}}, random ids 1 to 10000, 20 virtual users, 2 min steady state')
out.append(f'- Application: {base}, perf-app commit {commit}')
out.append(f'- Java: {java[0] if java else "unknown"}')
out.append(f'- k6: {k6v}')
out.append(f'- Machine: {subprocess.run(["sysctl", "-n", "machdep.cpu.brand_string"], capture_output=True, text=True).stdout.strip() or os.uname().machine}\n')
out.append('## Results\n')
out.append('| Measure | Run 1 | Run 2 | Run 3 | Mean |')
out.append('|---|---|---|---|---|')
for name, vals, mn in rows:
    out.append(f'| {name} | ' + ' | '.join(fmt(v) for v in vals) + f' | {fmt(mn)} |')
for name, vals in mon_rows:
    out.append(f'| {name} | ' + ' | '.join(fmt(v, 2) for v in vals) + ' | ' + fmt(sum(v for v in vals if v is not None) / max(1, sum(1 for v in vals if v is not None)) if any(v is not None for v in vals) else None, 2) + ' |')
out.append('')
out.append(f'**Spread of throughput:** (max − min) / mean × 100 = {spread:.1f}%\n')
out.append(f'## Verdict\n\n{verdict}\n')
out.append('## Reflection answers (to be completed by you)\n')
for i, q in enumerate([
    'Little\'s law: with 20 users and your mean response time, what throughput did you expect? How close was the measured value?',
    'p50 and p99: how many requests in a 1000-request test would be slower than p99? What might cause the gap?',
    'CPU and threads: was CPU high or low in steady state? Were busy threads close to the number of users?',
    'Heap: did the heap grow or stay flat? What would a steadily growing heap mean in a soak test?',
    'Why did you discard the warm-up and ramp-down from your numbers?'], 1):
    out.append(f'{i}. {q}\n\n   > \n')
body = '\n'.join(out)
open(os.path.join(work, 'baseline.md'), 'w').write(body)
open(os.path.join(res, 'summary.txt'), 'w').write(body)
print(body)
PY
[ $? -eq 0 ] || die "the summary step failed. The raw results are in $RES"

say "done. Results: $RES"
say "Baseline record: $WORK/baseline.md"
