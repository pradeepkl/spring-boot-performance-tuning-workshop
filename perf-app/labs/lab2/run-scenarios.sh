#!/usr/bin/env bash
# =============================================================================
# LAB 2 - run the scenarios and compare them with the Lab 1 baseline
#
# Run this AFTER:
#   1. the app is running on port 8080 (main) and port 8081 (downstream), started with nohup
#      (wait for 'Seeded 10000 orders' in both logs)
#   2. Lab 1 is done: perf-app/lab1-work/baseline.md exists (used for the comparison)
#
#   cd perf-app
#   ./labs/lab2/run-scenarios.sh
#
# What it does (guide steps 2, 5, 6, 7, 8 and 9; step 10 is yours):
#   - checks both instances and the endpoints
#   - copies the scenario file (labs/lab2/lab2-scenarios.js) into lab2-work
#   - runs a quick check of both scenarios
#   - runs a control: the Lab 1 endpoint at the same 50 users (comparison.js)
#   - runs thread_wait and io_bound, 50 users for 30 s each
#   - captures thread dumps during each run (main, and downstream for io_bound)
#   - saves the monitor CSV for each run
#   - writes the comparison against the Lab 1 baseline
#
# Output (perf-app/lab2-work/):
#   comparison.md        the comparison against the Lab 1 baseline (markdown)
#   results/             k6 output, monitor CSVs and thread dumps for each run
#   results/summary.md   the same comparison, in the results folder (markdown)
# =============================================================================
set -uo pipefail

HERE="$(cd "$(dirname "$0")/../.." && pwd)"          # the perf-app folder
WORK="${WORK:-$HERE/lab2-work}"
LAB1="${LAB1:-$HERE/lab1-work}"
export BASE_URL="${BASE_URL:-http://localhost:8080}"
DOWN="${DOWN_URL:-http://localhost:8081}"
RES="$WORK/results"
K6="$(command -v k6 || true)"
[ -z "$K6" ] && [ -x "$HOME/bin/k6" ] && K6="$HOME/bin/k6"
VUS=50
DURATION=30s

say()  { echo "[$(date +%H:%M:%S)] $*"; }
die()  { echo "ERROR: $*" >&2; exit 1; }

# ---- preflight ---------------------------------------------------------------
[ -n "$K6" ] || die "k6 not found. Install it (Lab 1 guide, section 6)."
command -v jcmd >/dev/null || die "jcmd not found. Install a JDK 21 (jcmd is part of it)."
curl -sf "$BASE_URL/actuator/health" >/dev/null || die "the main instance is not reachable at $BASE_URL (port 8080). Start it with nohup (step 1)."
curl -sf "$DOWN/actuator/health" >/dev/null || die "the downstream instance is not reachable at $DOWN (port 8081). Start it with nohup (step 1)."
curl -s "$BASE_URL/api/orders/1" | grep -q '"id":1' || die "order 1 not found on the main instance. Wait for 'Seeded 10000 orders'."

MAIN_PID=$(lsof -t -nP -iTCP:8080 -sTCP:LISTEN | head -1)
DOWN_PID=$(lsof -t -nP -iTCP:8081 -sTCP:LISTEN | head -1)
[ -n "$MAIN_PID" ] && [ -n "$DOWN_PID" ] || die "could not find the process IDs for ports 8080 and 8081"

mkdir -p "$RES"
cp -f "$HERE/labs/lab2/lab2-scenarios.js" "$WORK/" \
  || die "could not copy lab2-scenarios.js into $WORK"

# ---- quick check of both scenarios (guide step 5) -----------------------------
for s in thread_wait io_bound; do
  say "quick check: $s"
  ( cd "$WORK" && "$K6" run --summary-trend-stats "avg,med,p(90),p(95),p(99),max" -e SCENARIO=$s -e DURATION=5s -e VUS=2 lab2-scenarios.js ) > "$RES/quick-$s.txt" 2>&1
  [ $? -eq 0 ] || die "the quick check for $s failed. See $RES/quick-$s.txt"
done
say "quick checks passed"

# ---- dumps helper --------------------------------------------------------------
take_dumps() {   # take_dumps <pid> <count> <interval> <outdir>
  mkdir -p "$4"
  for i in $(seq 1 "$2"); do
    jcmd "$1" Thread.print > "$4/dump-$i.txt" 2>/dev/null
    [ "$i" -lt "$2" ] && sleep "$3"
  done
}

# ---- runs (guide steps 6 and 7) ------------------------------------------------
run_one() {   # run_one <name> <k6 command...> ; dumps are taken 8 s into the run
  local name="$1"; shift
  say "run: $name ($VUS users, $DURATION)"
  nohup "$HERE/labs/lab1/monitor.sh" "$RES/monitor-$name.csv" > /dev/null 2>&1 &
  local mon=$!
  case "$name" in
    thread_wait) ( sleep 8; take_dumps "$MAIN_PID" 3 6 "$RES/dumps-$name" ) & local dpid=$! ;;
    io_bound)    ( sleep 8; take_dumps "$MAIN_PID" 3 6 "$RES/dumps-$name/main"; take_dumps "$DOWN_PID" 1 1 "$RES/dumps-$name/downstream" ) & local dpid=$! ;;
    *)           local dpid="" ;;
  esac
  ( cd "$WORK" && "$@" ) > "$RES/$name-k6.txt" 2>&1
  echo "$name exit code: $?" >> "$RES/exit-codes.txt"
  [ -n "$dpid" ] && wait "$dpid"
  kill "$mon" 2>/dev/null; wait "$mon" 2>/dev/null
  say "done: $name"
}

rm -f "$RES/exit-codes.txt"
run_one control   env BASE_URL="$BASE_URL" "$K6" run --summary-trend-stats "avg,med,p(90),p(95),p(99),max" -e VUS=$VUS -e DURATION=$DURATION "$HERE/labs/lab2/comparison.js"
run_one thread_wait "$K6" run --summary-trend-stats "avg,med,p(90),p(95),p(99),max" -e SCENARIO=thread_wait -e VUS=$VUS -e DURATION=$DURATION lab2-scenarios.js
run_one io_bound    "$K6" run --summary-trend-stats "avg,med,p(90),p(95),p(99),max" -e SCENARIO=io_bound    -e VUS=$VUS -e DURATION=$DURATION lab2-scenarios.js

# ---- summary (guide steps 8 to 10) -----------------------------------------------
say "writing the comparison"
python3 - "$RES" "$WORK" "$LAB1" "$HERE" "$K6" "$VUS" <<'PY'
import re, os, sys, glob, subprocess

res, work, lab1, here, k6bin, vus = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5], int(sys.argv[6])

DUR = r'(\d+m\d+(?:\.\d+)?s|[\d.]+(?:µs|ms|s))'
def to_ms(t):
    m = re.fullmatch(r'(\d+)m([\d.]+)s', t)
    if m: return int(m.group(1)) * 60000 + float(m.group(2)) * 1000
    m = re.fullmatch(r'([\d.]+)(µs|ms|s)', t)
    v = float(m.group(1)); u = m.group(2)
    return v / 1000 if u == 'µs' else v * 1000 if u == 's' else v

def parse_k6(path):
    d = {}
    if not os.path.exists(path): return d
    for line in open(path, encoding='utf-8', errors='replace'):
        s = line.strip()
        if s.startswith('http_req_duration') and 'avg=' in s and 'dur' not in d:
            for key in ['avg', 'med', 'p(90)', 'p(95)', 'p(99)', 'max']:
                m = re.search(re.escape(key) + '=' + DUR, s)
                if m: d[key] = to_ms(m.group(1))
            d['dur'] = True
        if s.startswith('http_reqs'):
            m = re.search(r'([\d.]+)/s', s)
            if m: d['rps'] = float(m.group(1))
        if s.startswith('http_req_failed'):
            m = re.search(r'([\d.]+)%', s)
            if m: d['failed'] = float(m.group(1))
    return d

def monitor_avg(path):
    if not os.path.exists(path): return None
    cpu, busy, heap = [], [], []
    for line in open(path):
        p = line.strip().split(',')
        if len(p) < 5 or p[0] == 'time' or 'NA' in p[1:4]: continue
        try:
            cpu.append(float(p[1])); busy.append(float(p[2])); heap.append(float(p[3]))
        except ValueError:
            pass
    avg = lambda xs: sum(xs) / len(xs) if xs else None
    return avg(cpu), avg(busy), avg(heap)

def dump_summary(folder):
    """Most common state | top frame | app frame across the dumps in a folder."""
    out = []
    for f in sorted(glob.glob(os.path.join(folder, 'dump-*.txt'))):
        r = subprocess.run([os.path.join(here, 'labs/lab2/summarize-dumps.sh'), f], capture_output=True, text=True)
        first = r.stdout.strip().splitlines()[:1]
        if first:
            out.append(first[0].strip())
    return out

# Lab 1 baseline record (mean column)
baseline = {}
bpath = os.path.join(lab1, 'baseline.md')
if os.path.exists(bpath):
    for line in open(bpath, encoding='utf-8'):
        if not line.startswith('|'): continue
        cols = [c.strip() for c in line.strip().strip('|').split('|')]
        if len(cols) >= 5:
            name, mean = cols[0], cols[-1]
            try:
                baseline[name] = float(mean)
            except ValueError:
                pass
def bl(prefix):
    for k, v in baseline.items():
        if k.startswith(prefix): return v
    return None

runs = {
    'control': parse_k6(os.path.join(res, 'control-k6.txt')),
    'thread_wait': parse_k6(os.path.join(res, 'thread_wait-k6.txt')),
    'io_bound': parse_k6(os.path.join(res, 'io_bound-k6.txt')),
}
mon = {n: monitor_avg(os.path.join(res, f'monitor-{n}.csv')) for n in runs}
dumps = {
    'thread_wait': dump_summary(os.path.join(res, 'dumps-thread_wait')),
    'io_bound': dump_summary(os.path.join(res, 'dumps-io_bound', 'main')),
    'io_bound_down': dump_summary(os.path.join(res, 'dumps-io_bound', 'downstream')),
}

def f(v, nd=2):
    return '-' if v is None else f'{v:.{nd}f}'

ctl = runs['control']; tw = runs['thread_wait']; io = runs['io_bound']
cpu = {n: (mon[n][0] if mon[n] else None) for n in runs}
busy = {n: (mon[n][1] if mon[n] else None) for n in runs}
heap = {n: (mon[n][2] if mon[n] else None) for n in runs}

L = []
L.append('# Lab 2 comparison: waiting scenarios against the Lab 1 baseline\n')
L.append(f'Generated by labs/lab2/run-scenarios.sh. Load: {vus} users, {"30 s"} each. Fill in the reflection answers yourself.\n')
L.append('## Results\n')
L.append('| Measure | Lab 1 baseline (20 users) | Control: orders at 50 users | thread_wait (50 users) | io_bound (50 users) |')
L.append('|---|---|---|---|---|')
L.append(f"| Throughput (req/s) | {f(bl('Throughput'))} | {f(ctl.get('rps'))} | {f(tw.get('rps'))} | {f(io.get('rps'))} |")
L.append(f"| Mean response (ms) | {f(bl('Mean response')) if bl('Mean response') else '-'} | {f(ctl.get('avg'))} | {f(tw.get('avg'))} | {f(io.get('avg'))} |")
L.append(f"| p95 response (ms) | {f(bl('p95 response'))} | {f(ctl.get('p(95)'))} | {f(tw.get('p(95)'))} | {f(io.get('p(95)'))} |")
L.append(f"| p99 response (ms) | {f(bl('p99 response'))} | {f(ctl.get('p(99)'))} | {f(tw.get('p(99)'))} | {f(io.get('p(99)'))} |")
L.append(f"| Steady CPU (process_cpu) | {f(bl('Steady-state CPU'))} | {f(cpu['control'])} | {f(cpu['thread_wait'])} | {f(cpu['io_bound'])} |")
L.append(f"| Busy threads (of {vus} users) | {f(bl('Steady-state busy'))} | {f(busy['control'])} | {f(busy['thread_wait'])} | {f(busy['io_bound'])} |")
L.append(f"| Heap (MB) | {f(bl('Steady-state heap'))} | {f(heap['control'])} | {f(heap['thread_wait'])} | {f(heap['io_bound'])} |")
L.append('')
L.append('The Lab 1 column is the 20-user baseline. The control column runs the same endpoint at 50 users, so it is the fair comparison for the two Lab 2 scenarios.\n')

L.append('## Little\'s law check\n')
L.append('Predicted throughput = users ÷ mean response time (s). Measured is from k6.\n')
L.append('| Scenario | Predicted (req/s) | Measured (req/s) | Difference |')
L.append('|---|---|---|---|')
for n in ['control', 'thread_wait', 'io_bound']:
    r = runs[n]
    if 'avg' in r and 'rps' in r and r['avg'] > 0:
        pred = vus / (r['avg'] / 1000)
        diff = (r['rps'] - pred) / pred * 100
        L.append(f'| {n} | {pred:.0f} | {r["rps"]:.0f} | {diff:+.1f}% |')
    else:
        L.append(f'| {n} | - | - | - |')
L.append('')

L.append('## Thread dumps\n')
for key, label in [('thread_wait', 'thread_wait, main instance'), ('io_bound', 'io_bound, main instance'), ('io_bound_down', 'io_bound, downstream instance')]:
    L.append(f'**{label}**\n')
    if dumps[key]:
        L.append('```')
        L.extend(dumps[key][:3])
        L.append('```\n')
    else:
        L.append('No dump was captured. Check the dumps folder.\n')

L.append('## What the numbers show (automatic reading)\n')
def read(n):
    cu = cpu[n]; b = busy[n]; ctl_cpu = cpu['control']
    if cu is None or b is None or ctl_cpu is None or ctl_cpu == 0:
        return 'not enough data to read the result'
    low_cpu = cu < ctl_cpu * 0.5
    many_threads = b >= vus * 0.5
    if low_cpu and many_threads:
        return f'CPU is {cu / ctl_cpu * 100:.0f}% of the control and {b:.0f} of {vus} threads are busy: the threads are occupied but not computing, so they are waiting.'
    if not low_cpu:
        return f'CPU is {cu / ctl_cpu * 100:.0f}% of the control: the scenario uses CPU, so waiting is not the only limit.'
    return f'CPU is low but only {b:.0f} of {vus} threads are busy: check the monitor and the k6 output for another limit.'
for n in ['thread_wait', 'io_bound']:
    L.append(f'- **{n}:** {read(n)}')
L.append('')
if ctl.get('rps') and tw.get('rps'):
    L.append(f'- thread_wait throughput is {tw["rps"] / ctl["rps"] * 100:.0f}% of the control at the same load.')
if ctl.get('rps') and io.get('rps'):
    L.append(f'- io_bound throughput is {io["rps"] / ctl["rps"] * 100:.0f}% of the control at the same load.')
L.append('')

L.append('## Reflection answers (to be completed by you)\n')
for i, q in enumerate([
    'Both scenarios show low CPU. Why is that not evidence that the server is idle?',
    'Compare each scenario with the control. Which one is limited by the thread pool, and what evidence shows it?',
    'In io_bound the same kind of wait appears on the main and downstream instances. What would the main dump look like if the downstream were down?',
    'Which numbers from the Lab 1 baseline would you expect to change if the endpoint waited on a downstream call? Why?',
    'Which change would help thread_wait, and which would not? Use the dump and the CPU numbers.'], 1):
    L.append(f'{i}. {q}\n\n   > \n')

body = '\n'.join(L)
os.makedirs(res, exist_ok=True)
open(os.path.join(work, 'comparison.md'), 'w', encoding='utf-8').write(body)
open(os.path.join(res, 'summary.md'), 'w', encoding='utf-8').write(body)
print(body)
PY
[ $? -eq 0 ] || die "the comparison step failed. The raw results are in $RES"

say "done. Comparison: $WORK/comparison.md"
