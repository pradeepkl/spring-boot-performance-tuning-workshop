#!/usr/bin/env bash
# =============================================================================
# LAB 4 - JVM heap and garbage collection: run every case and write results.md
#
# Run this from the labs/lab4 folder, after the jar is built (../../mvnw clean package):
#   cd labs/lab4
#   ./run-heap-sweep.sh
#
# It restarts the main instance (restart-jvm.sh) for each heap and collector setting.
# Port 8080 must be free. Port 8081 is not used in this lab.
#
# What it does (guide steps 1 to 9; step 10 is yours):
#   - quick check: 1 GB with G1, 5 users for 10 s, and the nominal approxBytes of one response
#   - heap sweep with G1: 256 MB, 512 MB and 1 GB (20 users, 30 s each)
#   - 1 GB with Parallel, and two more runs of each 1 GB collector (median of three)
#   - a GC summary for every run, and the five GC lines from the middle of one run
#
# Output (perf-app/lab4-work/, created by this script):
#   results.md              the results record (sections 1 to 4 filled in; sections 5 and 6 are yours)
#   gc-<run>.log            the GC log for each run
#   gc-<run>-summary.txt    the summarize-gc.sh output for each run
#   app-<run>.log           the main instance's log for each run
#   <run>-k6.txt            the k6 output for each run
#   runs.tsv                settings, k6 exit code and OutOfMemoryError count for each run
#   approx.json             the response of one /api/report call (approxBytes)
# =============================================================================
set -uo pipefail

LAB="$(cd "$(dirname "$0")" && pwd)"                 # the labs/lab4 folder (where the k6 scenario lives)
HERE="$(cd "$LAB/../.." && pwd)"                     # the perf-app folder
WORK="$HERE/lab4-work"
RUNS="$WORK/runs.tsv"
export BASE_URL="${BASE_URL:-http://localhost:8080}"
VUS=20
DURATION=30s
ROWS=20000
K6="$(command -v k6 || true)"
[ -z "$K6" ] && [ -x "$HOME/bin/k6" ] && K6="$HOME/bin/k6"
RESTART="$LAB/restart-jvm.sh"
SUMMARY="$LAB/summarize-gc.sh"

say()  { echo "[$(date +%H:%M:%S)] $*"; }
die()  { echo "ERROR: $*" >&2; exit 1; }

# ---- preflight ---------------------------------------------------------------
[ -n "$K6" ] || die "k6 not found. Install it (Lab 1 guide, section 5)."
[ -f "$HERE/target/perf-app-0.0.1-SNAPSHOT.jar" ] || die "no jar yet. Build first: ../../mvnw clean package"
[ -x "$RESTART" ] || die "restart-jvm.sh not found at $RESTART"
[ -x "$SUMMARY" ] || die "summarize-gc.sh not found at $SUMMARY"
[ -f "$LAB/lab4-report.js" ] || die "scenario file not found at $LAB/lab4-report.js"

mkdir -p "$WORK"
: > "$RUNS"

# ---- one run: restart, k6, GC summary -----------------------------------------
run_case() {   # run_case <run-name> "<jvm options>"
  local name="$1" opts="$2" start code oom
  say "restart: $name ($opts)"
  "$RESTART" "$opts" "$name" || die "the main instance did not start; see $WORK/app-$name.log"
  start=$(date +%s)
  say "k6: $name (VUS=$VUS, DURATION=$DURATION, ROWS=$ROWS)"
  ( cd "$LAB" && "$K6" run --summary-trend-stats "avg,med,p(90),p(95),p(99),max" \
      -e VUS="$VUS" -e DURATION="$DURATION" -e ROWS="$ROWS" lab4-report.js ) \
    > "$WORK/$name-k6.txt" 2>&1
  code=$?
  "$SUMMARY" "$WORK/gc-$name.log" > "$WORK/gc-$name-summary.txt" 2>&1
  oom=$(grep -c OutOfMemoryError "$WORK/app-$name.log" 2>/dev/null); oom=${oom:-0}
  printf '%s\t%s\t%s\t%s\t%s\n' "$name" "$opts" "$start" "$code" "$oom" >> "$RUNS"
  say "done: $name (k6 exit code $code; 99 means a threshold failed, and the run is still recorded; OutOfMemoryError lines: $oom)"
}

# ---- quick check and the nominal budget figure ----------------------------------
say "quick check: 1 GB, G1, 5 users for 10 s"
"$RESTART" "-Xmx1g -XX:+UseG1GC" g1-1g-check || die "the main instance did not start; see $WORK/app-g1-1g-check.log"
( cd "$LAB" && "$K6" run -e VUS=5 -e DURATION=10s -e ROWS="$ROWS" lab4-report.js ) > "$WORK/quick-check.txt" 2>&1 \
  || die "the quick check failed. See $WORK/quick-check.txt"
curl -s "$BASE_URL/api/report?rows=$ROWS" > "$WORK/approx.json" || true
say "quick check passed; one response: $(cat "$WORK/approx.json")"

# ---- the cases, in the order of the guide ----------------------------------------
run_case g1-256m    "-Xmx256m -XX:+UseG1GC"
run_case g1-512m    "-Xmx512m -XX:+UseG1GC"
run_case g1-1g-r1   "-Xmx1g -XX:+UseG1GC"
run_case par-1g-r1  "-Xmx1g -XX:+UseParallelGC"
run_case g1-1g-r2   "-Xmx1g -XX:+UseG1GC"
run_case par-1g-r2  "-Xmx1g -XX:+UseParallelGC"
run_case g1-1g-r3   "-Xmx1g -XX:+UseG1GC"
run_case par-1g-r3  "-Xmx1g -XX:+UseParallelGC"

# ---- results.md (guide steps 2, 5 to 9) -----------------------------------------
say "writing results.md"
WORK="$WORK" HERE="$HERE" ROWS="$ROWS" VUS="$VUS" DURATION="$DURATION" python3 - <<'PY'
import os, re, json, time, statistics, subprocess

WORK, HERE = os.environ['WORK'], os.environ['HERE']
ROWS, VUS, DURATION = int(os.environ['ROWS']), int(os.environ['VUS']), os.environ['DURATION']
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
    path = os.path.join(WORK, f'{name}-k6.txt')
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
        if s.startswith('http_req_failed'):
            m = re.search(r'([\d.]+)%\s+(\d+)\s+out of\s+(\d+)', s)
            if m: d['failed_pct'] = float(m.group(1)); d['failed_n'] = int(m.group(2)); d['total'] = int(m.group(3))
    if d: d.setdefault('failed_pct', 0.0)
    return d

def parse_gc(name):
    d = {}
    path = os.path.join(WORK, f'gc-{name}-summary.txt')
    if not os.path.exists(path): return d
    txt = open(path, encoding='utf-8', errors='replace').read()
    m = re.search(r'pauses: (\d+) \(young (\d+), full (\d+), other (\d+)\)', txt)
    if m: d.update(pauses=int(m.group(1)), young=int(m.group(2)), full=int(m.group(3)), other=int(m.group(4)))
    m = re.search(r'mean pause: ([\d.]+) ms\s+max pause: ([\d.]+) ms', txt)
    if m: d.update(mean=float(m.group(1)), max=float(m.group(2)))
    m = re.search(r'share of the window paused: ([\d.]+) %', txt)
    if m: d['share'] = float(m.group(1))
    return d

def f(v, nd=0):
    if v is None: return '-'
    return f'{v:,.{nd}f}'

def med(vals):
    vals = [v for v in vals if v is not None]
    return statistics.median(vals) if vals else None

runs = {}
for line in open(os.path.join(WORK, 'runs.tsv')):
    name, opts, start, code, oom = line.rstrip('\n').split('\t')
    runs[name] = dict(opts=opts, start=int(start), code=int(code), oom=int(oom))

def machine():
    cpu = sh(['sysctl', '-n', 'machdep.cpu.brand_string']) or os.uname().machine
    cores = sh(['sysctl', '-n', 'hw.ncpu']) or '?'
    mem = sh(['sysctl', '-n', 'hw.memsize'])
    mem = f'{int(mem) / 2**30:.0f} GB' if mem.isdigit() else '?'
    return f'{cpu}, {cores} cores, {mem} memory'

try: java = subprocess.run(['java', '-version'], capture_output=True, text=True).stderr.splitlines()[0]
except (OSError, IndexError): java = 'not found'

approx = None
try: approx = json.load(open(os.path.join(WORK, 'approx.json')))['approxBytes']
except (OSError, ValueError, KeyError): pass

out = []
out.append('# Results record: Lab 4 (JVM heap and garbage collection)\n')
out.append('Generated by `labs/lab4/run-heap-sweep.sh`. Sections 1 to 4 are filled in from the runs. Sections 5 and 6 are yours to complete.\n')

out.append('## 1. Setup\n')
out.append('| Field | Value |\n|---|---|')
out.append(f'| Machine, CPU cores, memory | {machine()} |')
out.append(f'| Java version | {java} |')
out.append(f'| Date and time of the first run | {time.strftime("%Y-%m-%d %H:%M", time.localtime(min(r["start"] for r in runs.values())))} |')
out.append(f'| Load | VUS = {VUS}, DURATION = {DURATION}, ROWS = {ROWS} |\n')

out.append('## 2. Memory budget (guide step 2, written before the runs)\n')
if approx:
    mb = approx / 1_000_000
    out.append(f'One response: `approxBytes` = {approx:,} (nominal, characters x 2, about {mb:.0f} MB).\n')
    out.append('```')
    out.append('memory held at once = concurrent users x memory per response')
    out.append(f'with {VUS} users:        {VUS} x {mb:.0f} MB = {VUS * mb:,.0f} MB   (nominal figure)')
    out.append('heap in this test:   256 MB, 512 MB, 1024 MB')
    out.append('```\n')
else:
    out.append('The `approxBytes` value was not recorded (the quick check did not write `approx.json`).\n')
out.append('Which heap sizes did you predict would fail, and why?\n\n> \n')
out.append('Note what `approxBytes` measures. Is it the same as the memory the JVM holds?\n\n> \n')

out.append('## 3. Results\n')
out.append('`Share paused` is the share of the test window spent in GC pauses. `OOM lines` is the number of `OutOfMemoryError` lines in the app log.\n')
out.append('| Configuration | Run | Pauses (young / full) | Mean pause (ms) | Max pause (ms) | Share paused (%) | Failed requests (%) | Throughput (req/s) | p95 (ms) | p99 (ms) | OOM lines | k6 exit code |')
out.append('|---|---|---|---|---|---|---|---|---|---|---|---|')
single = [('g1-256m', 'G1, 256 MB'), ('g1-512m', 'G1, 512 MB')]
for name, label in single:
    if name not in runs: continue
    k = parse_k6(name); g = parse_gc(name); r = runs[name]
    out.append(f"| {label} | {name} | {f(g.get('young'))} / {f(g.get('full'))} | {f(g.get('mean'), 1)} | {f(g.get('max'), 1)} | "
               f"{f(g.get('share'), 1)} | {f(k.get('failed_pct'), 1)} | {f(k.get('rps'), 1)} | {f(k.get('p(95)'))} | {f(k.get('p(99)'))} | {r['oom']} | {r['code']} |")

def collector_rows(prefix):
    rows = []
    for i in (1, 2, 3):
        name = f'{prefix}-r{i}'
        if name not in runs: continue
        k = parse_k6(name); g = parse_gc(name); r = runs[name]
        rows.append((name, k, g, r))
    return rows

g1 = collector_rows('g1-1g')
pa = collector_rows('par-1g')

def median_row(label, rows):
    if not rows: return
    ks = [k for _, k, _, _ in rows]; gs = [g for _, _, g, _ in rows]
    runs_txt = ', '.join(n for n, _, _, _ in rows)
    out.append(f"| {label} (median of {len(rows)}) | {runs_txt} | "
               f"{f(med([g.get('young') for g in gs]))} / {f(med([g.get('full') for g in gs]))} | "
               f"{f(med([g.get('mean') for g in gs]), 1)} | {f(med([g.get('max') for g in gs]), 1)} | "
               f"{f(med([g.get('share') for g in gs]), 1)} | {f(med([k.get('failed_pct') for k in ks]), 1)} | "
               f"{f(med([k.get('rps') for k in ks]), 1)} | {f(med([k.get('p(95)') for k in ks]))} | "
               f"{f(med([k.get('p(99)') for k in ks]))} | {sum(r['oom'] for _, _, _, r in rows)} | "
               f"{'/'.join(str(r['code']) for _, _, _, r in rows)} |")

median_row('G1, 1 GB', g1)
median_row('Parallel, 1 GB', pa)

out.append('\nEach 1 GB run, one row per collector run (the medians above come from these):\n')
out.append('| Collector | Run | Throughput (req/s) | p95 (ms) | p99 (ms) | Mean pause (ms) | Max pause (ms) | Pauses (young / full) | Share paused (%) |')
out.append('|---|---|---|---|---|---|---|---|---|')
for label, rows in [('G1', g1), ('Parallel', pa)]:
    for name, k, g, r in rows:
        out.append(f"| {label} | {name} | {f(k.get('rps'), 1)} | {f(k.get('p(95)'))} | {f(k.get('p(99)'))} | "
                   f"{f(g.get('mean'), 1)} | {f(g.get('max'), 1)} | {f(g.get('young'))} / {f(g.get('full'))} | {f(g.get('share'), 1)} |")
out.append('')

out.append('## 4. Five GC log lines (guide step 8)\n')
gc1 = os.path.join(WORK, 'gc-g1-1g-r1.log')
if os.path.exists(gc1):
    pauses = [l.rstrip() for l in open(gc1, encoding='utf-8', errors='replace') if 'Pause' in l]
    picked = pauses[199:204]
    out.append('Lines 200 to 204 of the G1 log at 1 GB (run g1-1g-r1), copied from the log:\n')
    out.append('```')
    out.extend(picked if picked else ['(fewer than 200 pauses were logged)'])
    out.append('```\n')
out.append('| Line | Pause type and cause | Memory before -> after (total heap) | Freed | Pause time |')
out.append('|---|---|---|---|---|')
for i in range(1, 6):
    out.append(f'| {i} | | | | |')
out.append('\nPause time about the same on every line? What does that suggest about the work at each pause?\n\n> \n')

out.append('## 5. Explanations (guide step 10)\n')
for q in [
    '**256 MB.** Why did requests fail? How well did your budget from step 2 predict it?',
    '**512 MB and 1 GB (G1).** The share of time paused falls as the heap grows. Does it reach zero? What is still costing time? Would you accept "GC is 60% of the time, so the collector is the problem"? What would you check first?',
    '**Parallel vs G1.** Which had the better p95? Why can fewer, longer pauses give a better p95 than many short ones?',
    '**Recommendation for a p99 target of 500 ms.** Which configuration would you pick? What would you still measure before production? Which single code change would reduce GC work without adding heap? (Hint: `ReportController`.)',
]:
    out.append(f'- {q}\n\n  > \n')

out.append('## 6. Notes\n')
out.append('Anything unusual during the runs (other processes, restarts that did not reach `Seeded`, k6 warnings):\n\n> \n')

path = os.path.join(WORK, 'results.md')
open(path, 'w', encoding='utf-8').write('\n'.join(out) + '\n')
print(f'results written: {path}')
PY

say "done. Results: $WORK/results.md"
say "Raw output: $WORK (gc-<run>.log, gc-<run>-summary.txt, <run>-k6.txt, runs.tsv)"
