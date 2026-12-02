#!/usr/bin/env bash
# =============================================================================
# LAB 3 - Tomcat thread saturation: run every case and write results.md
#
# Run this from the perf-app folder, after ./mvnw clean package:
#   cd perf-app
#   ./labs/lab3/run-saturation.sh
#
# It restarts the main instance (restart-main.sh) only when the pool settings
# change. Port 8080 must be free. Port 8081 is not used in this lab.
#
# What it does (guide steps 1, 2 and 4 to 11; step 12 is yours):
#   - quick check at 200 threads
#   - baseline at 200 threads, 300 req/s
#   - pool 50 and pool 10 at 300 req/s
#   - knee at 50 threads: 100, 200, 250 and 300 req/s
#   - acceptCount 0 and 500 at 10 threads, 300 req/s
#   - maxConnections 50 at 10 threads, 300 req/s, with a connection sampler
#   - a monitor CSV for each run (busy threads, CPU, heap)
#
# Output (perf-app/lab3-work/):
#   results.md          the results record (sections 1 to 5 filled in; section 6 is yours)
#   lab3-saturation.js  the scenario file (copied from labs/lab3)
#   app-main.log        the main instance's log
#   results/            k6 output, JSON output, monitor CSVs, connection samples, runs.tsv
# =============================================================================
set -uo pipefail

HERE="$(cd "$(dirname "$0")/../.." && pwd)"          # the perf-app folder
WORK="${WORK:-$HERE/lab3-work}"
RES="$WORK/results"
RUNS="$RES/runs.tsv"
export BASE_URL="${BASE_URL:-http://localhost:8080}"
DELAY_MS=200                                         # must match the scenario file default
K6="$(command -v k6 || true)"
[ -z "$K6" ] && [ -x "$HOME/bin/k6" ] && K6="$HOME/bin/k6"
RESTART="$HERE/labs/lab3/restart-main.sh"
MONITOR="$HERE/labs/lab1/monitor.sh"
CUR=""                                               # the pool settings the server runs with now

say()  { echo "[$(date +%H:%M:%S)] $*"; }
die()  { echo "ERROR: $*" >&2; exit 1; }

# ---- preflight ---------------------------------------------------------------
[ -n "$K6" ] || die "k6 not found. Install it (Lab 1 guide, section 5)."
[ -f "$HERE/target/perf-app-0.0.1-SNAPSHOT.jar" ] || die "no jar yet. Build first: ./mvnw clean package"
[ -x "$RESTART" ] || die "restart-main.sh not found at $RESTART"

mkdir -p "$RES"
cp -f "$HERE/labs/lab3/lab3-saturation.js" "$WORK/" || die "could not copy lab3-saturation.js into $WORK"
: > "$RUNS"

# ---- instance control -----------------------------------------------------------
restart_to() {   # restart_to <maxThreads> <acceptCount> <maxConnections>
  local cfg="$1 $2 $3"
  [ "$cfg" = "$CUR" ] && return 0
  say "restart main instance: maxThreads=$1 acceptCount=$2 maxConnections=$3"
  "$RESTART" "$1" "$2" "$3" || die "the main instance did not start; see $WORK/app-main.log"
  CUR="$cfg"
}

# ---- connection sampler (used for the maxConnections run) -----------------------
sample_connections() {   # sample_connections <csv> <seconds>
  echo "time,connections" > "$1"
  local end=$(( $(date +%s) + $2 + 4 )) c
  while [ "$(date +%s)" -lt "$end" ]; do
    c=$(curl -s -m 2 "$BASE_URL/actuator/prometheus" | awk '/^tomcat_connections_current_connections/{print $NF}')
    echo "$(date +%H:%M:%S),${c:-blank}" >> "$1"
    sleep 2
  done
}

# ---- one k6 run ------------------------------------------------------------------
run_case() {   # run_case <name> <maxThreads> <acceptCount> <maxConnections> <rate> <duration> [sample]
  local name="$1" T="$2" A="$3" M="$4" R="$5" D="$6" extra="${7:-}" samp="" start code mon
  restart_to "$T" "$A" "$M"
  say "run: $name (maxThreads=$T, acceptCount=$A, maxConnections=$M, offered=$R req/s, $D)"
  "$MONITOR" "$RES/monitor-$name.csv" > /dev/null 2>&1 &
  mon=$!
  if [ "$extra" = "sample" ]; then
    sample_connections "$RES/connections-$name.csv" "${D%s}" &
    samp=$!
  fi
  start=$(date +%s)
  ( cd "$WORK" && "$K6" run --summary-trend-stats "avg,med,p(90),p(95),p(99),max" \
      --out "json=$RES/$name.json" \
      -e RATE="$R" -e THREADS="$T" -e DURATION="$D" -e DELAY_MS="$DELAY_MS" lab3-saturation.js ) \
    > "$RES/$name-k6.txt" 2>&1
  code=$?
  [ -n "$samp" ] && wait "$samp"
  kill "$mon" 2>/dev/null; wait "$mon" 2>/dev/null
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$name" "$T" "$A" "$M" "$R" "$D" "$start" "$code" >> "$RUNS"
  say "done: $name (k6 exit code $code; 99 means a threshold failed, and the run is still recorded)"
}

# ---- the cases, in the order that needs the fewest restarts ----------------------
restart_to 200 100 8192
say "quick check: 50 req/s, 200 threads"
( cd "$WORK" && "$K6" run -e RATE=50 -e THREADS=200 -e DURATION=10s lab3-saturation.js ) > "$RES/quick-check.txt" 2>&1 \
  || die "the quick check failed. See $RES/quick-check.txt"
say "quick check passed"

run_case baseline  200 100 8192 300 30s
run_case pool50    50  100 8192 300 30s
run_case knee-100  50  100 8192 100 20s
run_case knee-200  50  100 8192 200 20s
run_case knee-250  50  100 8192 250 20s
run_case knee-300  50  100 8192 300 20s
run_case pool10    10  100 8192 300 30s
run_case accept0   10  0   8192 300 20s
run_case accept500 10  500 8192 300 20s
run_case maxconn50 10  100 50   300 20s sample

# ---- results.md (guide steps 9, 11 and 12) ------------------------------------
say "writing results.md"
RES="$RES" WORK="$WORK" HERE="$HERE" DELAY_MS="$DELAY_MS" K6="$K6" python3 - <<'PY'
import os, re, json, time, collections, subprocess

RES, WORK, HERE, DELAY = os.environ['RES'], os.environ['WORK'], os.environ['HERE'], int(os.environ['DELAY_MS'])
DUR = r'(\d+m\d+(?:\.\d+)?s|[\d.]+(?:µs|ms|s))'

def to_ms(t):
    m = re.fullmatch(r'(\d+)m([\d.]+)s', t)
    if m: return int(m.group(1)) * 60000 + float(m.group(2)) * 1000
    m = re.fullmatch(r'([\d.]+)(µs|ms|s)', t)
    v, u = float(m.group(1)), m.group(2)
    return v / 1000 if u == 'µs' else v * 1000 if u == 's' else v

def sh(cmd):
    try: return subprocess.run(cmd, capture_output=True, text=True).stdout.strip()
    except OSError: return ''

def parse_k6(name):
    d = {}
    path = os.path.join(RES, f'{name}-k6.txt')
    if not os.path.exists(path): return d
    for line in open(path, encoding='utf-8', errors='replace'):
        s = line.strip()
        if s.startswith('http_req_duration') and 'avg=' in s and 'dur' not in d:
            for key in ['p(95)', 'p(99)']:
                m = re.search(re.escape(key) + '=' + DUR, s)
                if m: d[key] = to_ms(m.group(1))
            d['dur'] = True
        if s.startswith('http_reqs'):
            m = re.search(r'([\d.]+)/s', s)
            if m: d['rps'] = float(m.group(1))
        if s.startswith('dropped_iterations'):
            m = re.search(r':\s*([\d,]+)', s)
            if m: d['dropped'] = int(m.group(1).replace(',', ''))
        if s.startswith('http_req_failed'):
            m = re.search(r'([\d.]+)%\s+(\d+)\s+out of\s+(\d+)', s)
            if m: d['failed_pct'] = float(m.group(1))
        if s.startswith('checks_succeeded'):
            m = re.search(r'([\d.]+)%', s)
            if m: d['checks_pct'] = float(m.group(1))
    if d:                                          # k6 leaves a line out when the count is zero
        d.setdefault('dropped', 0)
        d.setdefault('failed_pct', 0.0)
    return d

def json_stats(name):
    status, errors = collections.Counter(), collections.Counter()
    path = os.path.join(RES, f'{name}.json')
    if not os.path.exists(path): return status, errors
    for line in open(path, encoding='utf-8', errors='replace'):
        try: o = json.loads(line)
        except ValueError: continue
        if o.get('type') != 'Point': continue
        d = o.get('data', {}); tags = d.get('tags', {}); metric = o.get('metric')
        if metric == 'http_reqs': status[str(tags.get('status', '?'))] += 1
        if metric == 'http_req_failed' and d.get('value') == 1:
            errors[tags.get('error') or 'no error text from k6'] += 1
    return status, errors

def busy_mean(name, start, dur):
    path = os.path.join(RES, f'monitor-{name}.csv')
    if not os.path.exists(path): return None
    t0 = time.localtime(start + 5)                  # skip the first 5 s of the run
    lo = t0.tm_hour * 3600 + t0.tm_min * 60 + t0.tm_sec
    hi = lo + dur - 7                              # stop 2 s before the run ends
    vals = []
    for line in open(path):
        p = line.strip().split(',')
        if len(p) < 3 or p[0] == 'time': continue
        try:
            h, m, s = map(int, p[0].split(':')); t = h * 3600 + m * 60 + s
        except ValueError: continue
        if lo <= t <= hi and p[2] != 'NA': vals.append(float(p[2]))
    return sum(vals) / len(vals) if vals else None

def conn_stats(name):
    path = os.path.join(RES, f'connections-{name}.csv')
    if not os.path.exists(path): return None, 0, None, 0
    rows = [l.strip().split(',') for l in open(path)][1:]
    vals = [float(r[1]) for r in rows if len(r) > 1 and r[1] not in ('blank', '')]
    blanks = [r[0] for r in rows if len(r) > 1 and r[1] == 'blank']
    return (max(vals) if vals else None), len(blanks), (blanks[0] if blanks else None), len(rows)

def f(v, nd=0):
    if v is None: return '-'
    return f'{v:,.{nd}f}'

runs = {}
for line in open(os.path.join(RES, 'runs.tsv')):
    name, T, A, M, R, D, start, code = line.rstrip('\n').split('\t')
    runs[name] = dict(T=int(T), A=int(A), M=int(M), R=int(R), D=int(D[:-1]), start=int(start), code=int(code))

def machine():
    cpu = sh(['sysctl', '-n', 'machdep.cpu.brand_string']) or os.uname().machine
    cores = sh(['sysctl', '-n', 'hw.ncpu']) or '?'
    mem = sh(['sysctl', '-n', 'hw.memsize'])
    mem = f'{int(mem) / 2**30:.0f} GB' if mem.isdigit() else '?'
    return f'{cpu}, {cores} cores, {mem} memory'

try: java = subprocess.run(['java', '-version'], capture_output=True, text=True).stderr.splitlines()[0]
except (OSError, IndexError): java = 'not found'

out = []
out.append('# Results record: Lab 3 (Tomcat thread saturation)\n')
out.append('Generated by `labs/lab3/run-saturation.sh`. Sections 1 to 5 are filled in from the runs. Section 6 is yours to complete.\n')

out.append('## 1. Setup\n')
out.append('| Field | Value |\n|---|---|')
out.append(f'| Machine, CPU cores, memory | {machine()} |')
out.append(f'| Java version | {java} |')
out.append(f'| Date and time of the runs | {time.strftime("%Y-%m-%d %H:%M", time.localtime(min(r["start"] for r in runs.values())))} |')
out.append(f'| `DELAY_MS` (time each request holds a thread) | {DELAY} |')
out.append(f'| Ceiling formula | `THREADS / (DELAY_MS / 1000)` |\n')

out.append('## 2. Ceiling for each pool size (guide step 9)\n')
out.append('`Expected achieved` = `min(offered rate, ceiling)`. `Ceiling` = `maxThreads / 0.2 s`.\n')
out.append('| Run | maxThreads | Ceiling (req/s) | Offered (req/s) | Achieved (req/s) | Expected achieved | p95 (ms) | p99 (ms) | Dropped iterations | Busy threads (monitor, steady state) | k6 exit code |')
out.append('|---|---|---|---|---|---|---|---|---|---|---|')
labels = [('baseline', 'Baseline'), ('pool50', 'Pool 50'), ('pool10', 'Pool 10'),
          ('knee-100', 'Knee: 100'), ('knee-200', 'Knee: 200'), ('knee-250', 'Knee: 250'), ('knee-300', 'Knee: 300')]
for name, label in labels:
    if name not in runs: continue
    r = runs[name]; k = parse_k6(name)
    ceiling = r['T'] / (DELAY / 1000)
    expected = min(r['R'], ceiling)
    busy = busy_mean(name, r['start'], r['D'])
    out.append(f"| {label} | {r['T']} | {f(ceiling)} | {r['R']} | {f(k.get('rps'), 1)} | {f(expected)} | "
               f"{f(k.get('p(95)'), 1)} | {f(k.get('p(99)'), 1)} | {f(k.get('dropped'))} | {f(busy, 1)} | {r['code']} |")
out.append('\nGap between achieved and expected, and what you think causes it:\n\n> \n')

out.append('## 3. The knee (guide step 8)\n')
out.append('| Offered (req/s) | Achieved (req/s) | p95 (ms) | Dropped iterations |')
out.append('|---|---|---|---|')
for name in ['knee-100', 'knee-200', 'knee-250', 'knee-300']:
    if name not in runs: continue
    r = runs[name]; k = parse_k6(name)
    out.append(f"| {r['R']} | {f(k.get('rps'), 1)} | {f(k.get('p(95)'), 1)} | {f(k.get('dropped'))} |")
out.append('\nWhich offered rate is the knee? Give the reason from your p95 numbers, not the table alone.\n\n> \n')

out.append('## 4. acceptCount (guide step 10, 10 threads, 300 req/s)\n')
out.append('| Run | acceptCount | Achieved (req/s) | p95 (ms) | Dropped iterations | Failed requests (%) |')
out.append('|---|---|---|---|---|---|')
for name in ['accept0', 'accept500']:
    if name not in runs: continue
    r = runs[name]; k = parse_k6(name)
    out.append(f"| {name} | {r['A']} | {f(k.get('rps'), 1)} | {f(k.get('p(95)'), 1)} | {f(k.get('dropped'))} | {f(k.get('failed_pct'), 2)} |")
out.append('\nWhat changed between the two runs? If nothing did, say so, and say why.\n\n> \n')

out.append('## 5. maxConnections (guide step 11, 10 threads, 300 req/s, maxConnections 50)\n')
if 'maxconn50' in runs:
    r = runs['maxconn50']; k = parse_k6('maxconn50')
    status, errors = json_stats('maxconn50')
    peak, nblank, first_blank, nsamp = conn_stats('maxconn50')
    total = sum(status.values())
    codes = ', '.join(f'{c}: {n} ({n / total * 100:.1f}%)' for c, n in sorted(status.items())) or '-'
    err = ', '.join(f'{e}: {n}' for e, n in errors.most_common()) or 'none reported'
    out.append('| Measure | Value |\n|---|---|')
    out.append(f"| Failed requests (`http_req_failed`) | {f(k.get('failed_pct'), 2)}% |")
    out.append(f"| Checks passed | {f(k.get('checks_pct'), 2)}% |")
    out.append(f"| Highest connection count sampled | {f(peak)} |")
    out.append(f"| Samples with no answer from the metrics endpoint | {nblank} of {nsamp} (first at {first_blank or '-'}) |")
    out.append(f"| HTTP status codes seen by k6 (0 = no response) | {codes} |")
    out.append(f"| Failure type seen by k6 | {err} |")
    out.append(f"| k6 exit code | {r['code']} |\n")
else:
    out.append('The maxConnections run did not complete.\n')

out.append('## 6. Your explanations (guide step 12 and the reflection questions)\n')
out.append('Write these yourself.\n')
for q in [
    'At 10 threads, why does latency grow to about 20 s without any failed requests? (Look at `http_req_failed` in the default run, and at the connection count.)',
    'Why did changing `acceptCount` have no visible effect?',
    'What single setting turned requests into refusals? Which one would you change in production, and what would you check first?',
]:
    out.append(f'- {q}\n\n  > \n')

path = os.path.join(WORK, 'results.md')
open(path, 'w', encoding='utf-8').write('\n'.join(out))
print(f'results written: {path}')
PY

say "done. Results: $WORK/results.md"
say "Raw output and monitor CSVs: $RES"
