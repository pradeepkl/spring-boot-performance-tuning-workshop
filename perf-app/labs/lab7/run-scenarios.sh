#!/usr/bin/env bash
# =============================================================================
# LAB 7 - k6 scenarios: run each executor and write the results record
#
# Run this from the labs/lab7 folder, with the app running on BASE_URL
# (default http://localhost:8080):
#   cd labs/lab7
#   ./run-scenarios.sh                 # all four scenarios, about 6 minutes
#   ./run-scenarios.sh constant-vus    # one scenario only
#
# Options are passed to k6 with -e, so every run shows its settings in runs.tsv.
# Change a value by exporting it first, for example:
#   RATE=300 ./run-scenarios.sh constant-arrival-rate
#
# Output (perf-app/lab7-work/, created by this script):
#   results.md                              the results record (generated)
#   results/runs.tsv                        scenario, options, start time, k6 exit code
#   results/<scenario>-summary.json         k6 summary export (one per run)
#   results/<scenario>-k6.txt               k6 console output (one per run)
#   results/ramping-arrival-rate.json       k6 point stream, used for the saturation table
#   results/saturation.csv                  10-second buckets: offered, achieved, p95, dropped
# =============================================================================
set -o pipefail   # no -u: macOS bash 3.2 treats an empty array expansion as an error

LAB="$(cd "$(dirname "$0")" && pwd)"                 # labs/lab7, where the k6 scenario lives
HERE="$(cd "$LAB/../.." && pwd)"                     # the perf-app folder
WORK="${WORK:-$HERE/lab7-work}"
RES="$WORK/results"
RUNS="$RES/runs.tsv"
export BASE_URL="${BASE_URL:-http://localhost:8080}"
P95_MS="${P95_MS:-500}"
# Stepped run: /api/slow has a known ceiling (THREADS / (DELAY_MS / 1000)), so the
# measured knee can be checked against it. THREADS must match the server's maxThreads.
THREADS_CFG="${THREADS:-200}"
DELAY_CFG="${DELAY_MS:-200}"
STEP_ENDPOINT="${STEP_ENDPOINT:-slow}"
STEP_START="${START_RATE:-50}"
STEP_STAGES="${RATE_STAGES:-20s:200,20s:500,20s:800,20s:1000,20s:1200,20s:0}"
STEP_MAX_VUS="${STEP_MAX_VUS:-1000}"
K6="$(command -v k6 || true)"
[ -z "$K6" ] && [ -x "$HOME/bin/k6" ] && K6="$HOME/bin/k6"

say() { echo "[$(date +%H:%M:%S)] $*"; }
die() { echo "ERROR: $*" >&2; exit 1; }

# ---- preflight ---------------------------------------------------------------
[ -n "$K6" ] || die "k6 not found. Install it (Lab 1 guide, section 5)."
[ -f "$LAB/lab7-scenarios.js" ] || die "scenario file not found at $LAB/lab7-scenarios.js"
code=$(curl -s -m 5 -o /dev/null -w '%{http_code}' "$BASE_URL/api/orders/1" || true)
[ "$code" = "200" ] || die "the app is not answering at $BASE_URL/api/orders/1 (got '$code'). Start it first."

mkdir -p "$RES"
: > "$RUNS"

# ---- one k6 run --------------------------------------------------------------
# run_case <scenario> [extra k6 -e options...]
# The scenario's own defaults are in lab7-scenarios.js. Environment variables set
# by the caller (for example RATE=300) are passed through to k6 as well.
run_case() {
  local name="$1"; shift
  local extra=() start code opts
  if [ "$name" = "ramping-arrival-rate" ]; then
    extra=(--out "json=$RES/$name.json")          # point stream for the saturation table
  fi
  opts="$*"
  say "run: $name $opts"
  start=$(date +%s)
  ( cd "$LAB" && "$K6" run --summary-export "$RES/$name-summary.json" "${extra[@]}" \
      -e SCENARIO="$name" -e BASE_URL="$BASE_URL" -e P95_MS="$P95_MS" "$@" lab7-scenarios.js ) \
    > "$RES/$name-k6.txt" 2>&1
  code=$?
  printf '%s\t%s\t%s\t%s\n' "$name" "$start" "$code" "$opts" >> "$RUNS"
  say "done: $name (k6 exit code $code; 99 means a threshold was crossed, and the run is still recorded)"
}

# ---- the four cases ----------------------------------------------------------
# Defaults match lab7-scenarios.js. Each line shows the one idea it demonstrates.
want() { [ -z "${ONLY:-}" ] || [ "$ONLY" = "$1" ]; }
ONLY="${1:-}"

# 1. Closed model: 50 users, each thinks 1 s between requests. Rate follows the users.
want constant-vus && run_case constant-vus \
  -e VUS="${VUS:-50}" -e DURATION="${DURATION:-60s}" -e THINK_S="${THINK_S:-1}"

# 2. Closed model with stages: users ramp up, hold, and ramp down.
want ramping-vus && run_case ramping-vus \
  -e VU_STAGES="${VU_STAGES:-20s:10,40s:50,20s:0}"

# 3. Open model: 200 requests per second, whatever the server does.
want constant-arrival-rate && run_case constant-arrival-rate \
  -e RATE="${RATE:-200}" -e DURATION="${DURATION:-60s}" -e PRE_VUS="${PRE_VUS:-50}" -e MAX_VUS="${MAX_VUS:-300}"

# 4. Open model with stages: step the rate up until the server cannot keep it.
want ramping-arrival-rate && run_case ramping-arrival-rate \
  -e ENDPOINT="$STEP_ENDPOINT" -e DELAY_MS="$DELAY_CFG" \
  -e START_RATE="$STEP_START" -e RATE_STAGES="$STEP_STAGES" \
  -e PRE_VUS=200 -e MAX_VUS="$STEP_MAX_VUS"

# ---- results.md and saturation.csv --------------------------------------------
say "writing results.md"
RES="$RES" WORK="$WORK" P95_MS="$P95_MS" RATE_STAGES="$STEP_STAGES" START_RATE="$STEP_START" \
THREADS_CFG="$THREADS_CFG" DELAY_CFG="$DELAY_CFG" STEP_ENDPOINT="$STEP_ENDPOINT" \
python3 -I - <<'PY' || die "could not write results.md (see the error above)"
import os, re, json, time, datetime, subprocess

RES, WORK = os.environ['RES'], os.environ['WORK']
P95_MS = float(os.environ['P95_MS'])
START_RATE = int(os.environ['START_RATE'])
THREADS = int(os.environ['THREADS_CFG'])
DELAY = int(os.environ['DELAY_CFG'])
STEP_ENDPOINT = os.environ['STEP_ENDPOINT']
CEILING = THREADS / (DELAY / 1000)   # req/s, the formula from Lab 3; only meaningful for the slow endpoint
STAGES = [(s.split(':')[0], int(s.split(':')[1])) for s in os.environ['RATE_STAGES'].split(',')]
BUCKET = 10  # seconds

def dur_s(t):
    t = t.strip()
    return float(t[:-1]) if t.endswith('s') else float(t)

def offered_at(t):
    """Target rate at second t for ramping-arrival-rate: linear between stage targets."""
    prev, start = START_RATE, 0.0
    for d, target in STAGES:
        length = dur_s(d)
        if t < start + length:
            frac = (t - start) / length if length else 1
            return prev + (target - prev) * frac
        prev, start = target, start + length
    return prev

def sh(cmd):
    try: return subprocess.run(cmd, capture_output=True, text=True).stdout.strip()
    except OSError: return ''

def machine():
    cpu = sh(['sysctl', '-n', 'machdep.cpu.brand_string']) or os.uname().machine
    cores = sh(['sysctl', '-n', 'hw.ncpu']) or '?'
    mem = sh(['sysctl', '-n', 'hw.memsize'])
    mem = f'{int(mem) / 2**30:.0f} GB' if mem.isdigit() else '?'
    return f'{cpu}, {cores} cores, {mem} memory'

def f(v, nd=0):
    if v is None: return '-'
    return f'{v:,.{nd}f}'

runs = []
for line in open(os.path.join(RES, 'runs.tsv')):
    name, start, code, opts = line.rstrip('\n').split('\t')
    runs.append(dict(name=name, start=int(start), code=int(code), opts=opts))

def summary(name):
    path = os.path.join(RES, f'{name}-summary.json')
    if not os.path.exists(path): return None
    m = json.load(open(path))['metrics']
    dur = m.get('http_req_duration', {})
    crossed = sorted(k for v in m.values() for k, ok in v.get('thresholds', {}).items() if ok)
    return dict(
        reqs=m.get('http_reqs', {}).get('count', 0),
        rps=m.get('http_reqs', {}).get('rate'),
        p95=dur.get('p(95)'), p99=dur.get('p(99)'), avg=dur.get('avg'),
        failed=m.get('http_req_failed', {}).get('value'),
        dropped=m.get('dropped_iterations', {}).get('count', 0),
        vus_max=m.get('vus_max', {}).get('value'),
        crossed=crossed,
    )

labels = {
    'constant-vus': 'constant-vus (closed)',
    'ramping-vus': 'ramping-vus (closed)',
    'constant-arrival-rate': 'constant-arrival-rate (open)',
    'ramping-arrival-rate': 'ramping-arrival-rate (open, stepped)',
}

# ---- saturation table from the point stream -----------------------------------
sat_rows = []
pts = os.path.join(RES, 'ramping-arrival-rate.json')
if os.path.exists(pts):
    t0 = None
    buckets = {}
    def parse_time(s):
        # k6 writes nanosecond-style fractions (five or more digits); Python wants 0 or 6.
        m = re.match(r'(.*?)(?:\.(\d+))?([+-]\d\d:\d\d|Z)$', s)
        base, frac, tz = m.group(1), (m.group(2) or '0')[:6].ljust(6, '0'), m.group(3).replace('Z', '+00:00')
        return datetime.datetime.fromisoformat(f'{base}.{frac}{tz}').timestamp()
    rows = []
    for line in open(pts, encoding='utf-8', errors='replace'):
        try: o = json.loads(line)
        except ValueError: continue
        if o.get('type') != 'Point': continue
        metric = o.get('metric')
        if metric not in ('http_reqs', 'http_req_duration', 'dropped_iterations'): continue
        rows.append((parse_time(o['data']['time']), metric, o['data']['value']))
    if rows:
        t0 = min(t for t, m, _ in rows if m == 'http_reqs') if any(m == 'http_reqs' for _, m, _ in rows) else min(t for t, _, _ in rows)
        for t, metric, value in rows:
            b = int((t - t0) // BUCKET)
            entry = buckets.setdefault(b, dict(reqs=0, durs=[], dropped=0))
            if metric == 'http_reqs': entry['reqs'] += 1
            elif metric == 'http_req_duration': entry['durs'].append(value)
            elif metric == 'dropped_iterations': entry['dropped'] += int(value)
        for b in sorted(buckets):
            e = buckets[b]
            # Average the target over the whole bucket; a single midpoint misreads a ramp.
            samples = [offered_at(b * BUCKET + i * 0.1) for i in range(BUCKET * 10)]
            off = sum(samples) / len(samples)
            achieved = e['reqs'] / BUCKET
            p95 = None
            if e['durs']:
                ds = sorted(e['durs']); p95 = ds[min(len(ds) - 1, int(0.95 * len(ds)))]
            sat_rows.append(dict(t=b * BUCKET, offered=off, achieved=achieved, p95=p95, dropped=e['dropped']))

with open(os.path.join(RES, 'saturation.csv'), 'w') as fh:
    fh.write('second,offered_rps,achieved_rps,p95_ms,dropped_iterations\n')
    for r in sat_rows:
        fh.write(f"{r['t']},{r['offered']:.1f},{r['achieved']:.1f},{'' if r['p95'] is None else round(r['p95'], 1)},{r['dropped']}\n")

# First bucket where the server stops keeping up (measured, not assumed).
# Baseline p95 is the first bucket with latency data. The knee is the first bucket where
# achieved falls below 95% of offered, or p95 is more than twice the baseline. A few dropped
# requests on their own are noise, so they are reported but do not set the knee.
baseline = next((r['p95'] for r in sat_rows if r['p95'] is not None), None)
knee = None
for r in sat_rows:
    if r['offered'] < 20: continue
    behind = r['achieved'] < 0.95 * r['offered']
    slow = baseline is not None and r['p95'] is not None and r['p95'] > 2 * baseline
    if behind or slow:
        knee = r
        break

out = []
out.append('# Results record: Lab 7 (k6 scenarios)\n')
out.append('Generated by `labs/lab7/run-scenarios.sh`. Every number comes from the k6 summary files in `results/`.\n')

out.append('## 1. Setup\n')
out.append('| Field | Value |\n|---|---|')
out.append(f'| Machine | {machine()} |')
out.append(f'| Date and time of the first run | {time.strftime("%Y-%m-%d %H:%M", time.localtime(min(r["start"] for r in runs)))} |')
out.append(f'| p95 threshold (`P95_MS`) | {f(P95_MS)} ms |')
out.append('| Failure threshold (`FAIL_RATE`) | rate below 0.01 |')
out.append(f'| Stepped run endpoint | `{STEP_ENDPOINT}` |')
out.append(f'| Server `maxThreads` (`THREADS`) | {THREADS} |')
out.append(f'| Hold time per request (`DELAY_MS`) | {DELAY} ms |')
out.append(f'| Expected ceiling for `/api/slow` (`THREADS / (DELAY_MS / 1000)`) | {f(CEILING)} req/s |\n')

out.append('## 2. The four executors, with the options used\n')
out.append('| Scenario | Model | Options passed (`-e`) | Requests | Achieved (req/s) | p95 (ms) | p99 (ms) | Failed (%) | Dropped | Max VUs | Thresholds crossed | k6 exit code |')
out.append('|---|---|---|---|---|---|---|---|---|---|---|---|')
for r in runs:
    s = summary(r['name']) or {}
    model = 'open' if 'arrival' in r['name'] else 'closed'
    crossed = ', '.join(s.get('crossed', [])) or 'none'
    failed = None if s.get('failed') is None else s['failed'] * 100
    out.append(f"| {labels.get(r['name'], r['name'])} | {model} | `{r['opts'].strip()}` | {f(s.get('reqs'))} | "
               f"{f(s.get('rps'), 1)} | {f(s.get('p95'), 1)} | {f(s.get('p99'), 1)} | {f(failed, 2)} | "
               f"{f(s.get('dropped'))} | {f(s.get('vus_max'))} | {crossed} | {r['code']} |")
out.append('\n`Dropped` counts requests k6 wanted to send but could not, because no virtual user was free. '
           'For an open model, that is the first sign the server is behind.\n')

out.append('## 3. Stepped rate: where the server stops keeping up\n')
if sat_rows:
    out.append(f"Expected ceiling from the formula: **{f(CEILING)} req/s**. "
           f"Measured: first 10-second bucket where achieved falls below 95% of offered, or p95 is more than "
           f"twice its first-window value ({f(baseline, 1)} ms): " +
           (f"**second {knee['t']}**, offered {knee['offered']:.0f} req/s, achieved {knee['achieved']:.1f} req/s, "
            f"p95 {f(knee['p95'], 1)} ms, dropped {knee['dropped']}." if knee else "**none in this run**; raise the stages to find it.") + '\n')
    out.append('| Second | Offered (req/s) | Achieved (req/s) | p95 (ms) | Dropped |')
    out.append('|---|---|---|---|---|')
    for r in sat_rows:
        out.append(f"| {r['t']} | {f(r['offered'])} | {f(r['achieved'], 1)} | {f(r['p95'], 1)} | {f(r['dropped'])} |")
    out.append('\nThe full table is in `results/saturation.csv`.\n')
else:
    out.append('The ramping-arrival-rate run did not produce a point stream.\n')

out.append('## 4. Your explanations\n')
out.append('Write these yourself.\n')
for q in [
    'Which two runs were closed models? Why did their achieved rate change when the server slowed down, while the open runs did not?',
    'In the stepped run, at what offered rate did the knee appear? Which of the three signals (achieved rate, p95, dropped iterations) showed it first?',
    'What would you change to test a higher rate: more VUs, a larger MAX_VUS, or a faster server? Say which one tests the server and which one tests the load generator.',
]:
    out.append(f'- {q}\n\n  > \n')

path = os.path.join(WORK, 'results.md')
open(path, 'w', encoding='utf-8').write('\n'.join(out))
print(f'results written: {path}')
PY

say "done. Results: $WORK/results.md"
say "Raw output: $RES"
