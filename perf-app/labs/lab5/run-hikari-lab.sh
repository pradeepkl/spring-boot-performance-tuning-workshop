#!/usr/bin/env bash
# =============================================================================
# LAB 5 - HikariCP pool sizing: run every case and write results.md
#
# Run this from the labs/lab5 folder, after the jar is built (../../mvnw clean package)
# and the database settings are in ~/.config/perf-lab/mysql.env (LAB5-GUIDE.md, section 6):
#   cd labs/lab5
#   ./run-hikari-lab.sh
#
# Cases (each 30 s; the app is restarted only when the pool size changes):
#   1. baseline   pool 10, 15 requests per second  (the pool keeps up)
#   2. overload   pool 10, 80 requests per second  (the pool is too small)
#   3. fix        pool 40, 80 requests per second  (pool sized from Little's law, with headroom)
#
# While each case runs, the Hikari metrics are sampled every 2 seconds.
#
# Output (perf-app/lab5-work/):
#   results.md          the results record (sections 1 to 4 filled in; section 5 is yours)
#   runs.tsv            the settings and k6 exit code of each run
#   <run>-k6.txt        k6 output for each run
#   metrics-<run>.csv   the Hikari metrics sampled during each run
#   app-<run>.log       the application log for each run
# =============================================================================
set -uo pipefail

LAB="$(cd "$(dirname "$0")" && pwd)"                 # the labs/lab5 folder
HERE="$(cd "$LAB/../.." && pwd)"                     # the perf-app folder
WORK="$HERE/lab5-work"
RUNS="$WORK/runs.tsv"
export BASE_URL="${BASE_URL:-http://localhost:8080}"
SECONDS_HOLD=0.2                                     # what the query asks the database for
DURATION=30s
CONN_TIMEOUT_MS=5000                                 # short, so overload shows as failures within the run
K6="$(command -v k6 || true)"
[ -z "$K6" ] && [ -x "$HOME/bin/k6" ] && K6="$HOME/bin/k6"
RESTART="$LAB/restart-hikari.sh"

say()  { echo "[$(date +%H:%M:%S)] $*"; }
die()  { echo "ERROR: $*" >&2; exit 1; }

# ---- preflight ---------------------------------------------------------------
[ -n "$K6" ] || die "k6 not found. Install it (Lab 1 guide, section 5)."
[ -f "$HERE/target/perf-app-0.0.1-SNAPSHOT.jar" ] || die "no jar yet. Build first: ../../mvnw clean package"
[ -x "$RESTART" ] || die "restart-hikari.sh not found at $RESTART"
[ -f "$LAB/lab5-hikari.js" ] || die "scenario file not found at $LAB/lab5-hikari.js"
[ -f "$HOME/.config/perf-lab/mysql.env" ] || die "database settings missing: $HOME/.config/perf-lab/mysql.env. Create it: mkdir -p ~/.config/perf-lab && cp labs/lab5/mysql.env.example ~/.config/perf-lab/mysql.env && chmod 600 ~/.config/perf-lab/mysql.env, then fill in the values from your trainer (LAB5-GUIDE.md, section 6)"

mkdir -p "$WORK"
: > "$RUNS"

# ---- Hikari metrics sampler ------------------------------------------------------
metric() {   # metric <name>  -> the current value of hikaricp_<name> for pool perf-hikari
  curl -s -m 2 "$BASE_URL/actuator/prometheus" \
    | awk -v m="hikaricp_$1" 'index($0, m"{pool=\"perf-hikari\"}")==1 {print $NF; found=1} END {if (!found) print "blank"}'
}
sample_metrics() {   # sample_metrics <csv> <stop-file>
  echo "time,active,pending,idle,timeout_total,acquire_sum,acquire_count,usage_sum,usage_count" > "$1"
  while [ ! -f "$2" ]; do
    echo "$(date +%H:%M:%S),$(metric connections_active),$(metric connections_pending),$(metric connections_idle),$(metric connections_timeout_total),$(metric connections_acquire_seconds_sum),$(metric connections_acquire_seconds_count),$(metric connections_usage_seconds_sum),$(metric connections_usage_seconds_count)" >> "$1"
    sleep 2
  done
}

# ---- one case ---------------------------------------------------------------------
run_case() {   # run_case <run-name> <pool> <rate>
  local name="$1" pool="$2" rate="$3" start code stop csv
  "$RESTART" "$pool" "$name" "$CONN_TIMEOUT_MS" || die "the app did not start on the mysql profile; see $WORK/app-$name.log"
  stop="$WORK/.stop-$name"; csv="$WORK/metrics-$name.csv"; rm -f "$stop"
  sample_metrics "$csv" "$stop" &
  local sampler=$!
  start=$(date +%s)
  say "k6: $name (pool $pool, $rate req/s, $DURATION)"
  ( cd "$LAB" && "$K6" run --summary-trend-stats "avg,med,p(90),p(95),p(99),max" \
      -e RATE="$rate" -e SECONDS="$SECONDS_HOLD" -e DURATION="$DURATION" -e BASE_URL="$BASE_URL" lab5-hikari.js ) \
    > "$WORK/$name-k6.txt" 2>&1
  code=$?
  touch "$stop"; wait "$sampler" 2>/dev/null
  printf '%s\t%s\t%s\t%s\t%s\n' "$name" "$pool" "$rate" "$start" "$code" >> "$RUNS"
  say "done: $name (k6 exit code $code; 99 means a threshold failed, and the run is still recorded)"
}

# ---- the cases ----------------------------------------------------------------------
run_case baseline 10 15
run_case overload 10 80
run_case fix      40 80

# ---- results.md (guide steps 2 to 6) ----------------------------------------------------
say "writing results.md"
WORK="$WORK" HERE="$HERE" HOLD="$SECONDS_HOLD" DURATION="$DURATION" CTO="$CONN_TIMEOUT_MS" python3 - <<'PY'
import os, re, csv, time, subprocess

WORK, HERE = os.environ['WORK'], os.environ['HERE']
HOLD, DURATION, CTO = float(os.environ['HOLD']), os.environ['DURATION'], int(os.environ['CTO'])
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
        if s.startswith('dropped_iterations'):
            m = re.search(r':\s*([\d,]+)', s)
            if m: d['dropped'] = int(m.group(1).replace(',', ''))
        if s.startswith('http_req_failed'):
            m = re.search(r'([\d.]+)%', s)
            if m: d['failed_pct'] = float(m.group(1))
    if d:
        d.setdefault('dropped', 0); d.setdefault('failed_pct', 0.0)
    return d

def f(v, nd=0):
    if v is None: return '-'
    return f'{v:,.{nd}f}'

def num(x):
    try: return float(x)
    except (TypeError, ValueError): return None

def metrics(name):
    path = os.path.join(WORK, f'metrics-{name}.csv')
    out = dict(max_active=None, max_pending=None, acquire_ms=None, hold_ms=None, timeouts=None)
    if not os.path.exists(path): return out
    rows = list(csv.DictReader(open(path)))
    act = [num(r['active']) for r in rows if num(r['active']) is not None]
    pen = [num(r['pending']) for r in rows if num(r['pending']) is not None]
    if act: out['max_active'] = max(act)
    if pen: out['max_pending'] = max(pen)
    good = [r for r in rows if all(num(r[c]) is not None for c in ('acquire_sum', 'acquire_count', 'usage_sum', 'usage_count'))]
    if len(good) >= 2:
        a, b = good[0], good[-1]
        dc = num(b['acquire_count']) - num(a['acquire_count'])
        du = num(b['usage_count']) - num(a['usage_count'])
        if dc > 0: out['acquire_ms'] = (num(b['acquire_sum']) - num(a['acquire_sum'])) / dc * 1000
        if du > 0: out['hold_ms'] = (num(b['usage_sum']) - num(a['usage_sum'])) / du * 1000
        t0, t1 = num(a['timeout_total']), num(b['timeout_total'])
        if t0 is not None and t1 is not None: out['timeouts'] = t1 - t0
    return out

runs = []
for line in open(os.path.join(WORK, 'runs.tsv')):
    name, pool, rate, start, code = line.rstrip('\n').split('\t')
    runs.append(dict(name=name, pool=int(pool), rate=int(rate), start=int(start), code=int(code)))

out = []
out.append('# Results record: Lab 5 (HikariCP pool sizing)\n')
out.append('Generated by `labs/lab5/run-hikari-lab.sh`. Sections 1 to 4 are filled in from the runs. Section 5 is yours to complete.\n')

out.append('## 1. Setup\n')
out.append('| Field | Value |\n|---|---|')
cpu = sh(['sysctl', '-n', 'machdep.cpu.brand_string']) or os.uname().machine
out.append(f'| Client machine | {cpu} |')
out.append(f'| Database | Amazon RDS MySQL (see the instance details in the lab guide, section 6) |')
out.append(f'| Query hold time requested | {HOLD} s (`SELECT SLEEP({HOLD})` on the database) |')
out.append(f'| Connection timeout | {CTO} ms |')
out.append(f'| Duration per case | {DURATION} |')
out.append(f'| Date and time of first run | {time.strftime("%Y-%m-%d %H:%M", time.localtime(min(r["start"] for r in runs)))} |\n')

out.append('## 2. Prediction from Little\'s law (guide step 2)\n')
out.append('`connections needed` = arrival rate × hold time. `pool capacity` = pool size ÷ hold time. The hold time is measured from the first run that completes, so the numbers use what the database really did, not the 0.2 s requested.\n')
hold_ms = None
for r in runs:
    m = metrics(r['name'])
    if m['hold_ms']: hold_ms = m['hold_ms']; break
hold_s = (hold_ms / 1000) if hold_ms else HOLD
out.append(f'Measured hold time: {f(hold_ms, 0) if hold_ms else "-"} ms (requested {HOLD * 1000:.0f} ms).\n')
out.append('| Run | Pool | Arrival rate (req/s) | Connections needed | Pool capacity (req/s) | Expected outcome |')
out.append('|---|---|---|---|---|---|')
for r in runs:
    need = r['rate'] * hold_s
    cap = r['pool'] / hold_s
    outcome = 'pool keeps up' if need <= r['pool'] else 'requests queue for a connection'
    out.append(f"| {r['name']} | {r['pool']} | {r['rate']} | {f(need, 1)} | {f(cap, 1)} | {outcome} |")
out.append('')

out.append('## 3. Results (guide steps 3 to 5)\n')
out.append('| Run | Pool | Offered (req/s) | Achieved (req/s) | p95 (ms) | p99 (ms) | Dropped | Failed (%) | Max active | Max pending | Acquire avg (ms) | Hold avg (ms) | Timeouts | k6 exit |')
out.append('|---|---|---|---|---|---|---|---|---|---|---|---|---|---|')
for r in runs:
    k = parse_k6(r['name']); m = metrics(r['name'])
    out.append(f"| {r['name']} | {r['pool']} | {r['rate']} | {f(k.get('rps'), 1)} | {f(k.get('p(95)'))} | {f(k.get('p(99)'))} | "
               f"{f(k.get('dropped'))} | {f(k.get('failed_pct'), 1)} | {f(m['max_active'])} | {f(m['max_pending'])} | "
               f"{f(m['acquire_ms'], 1)} | {f(m['hold_ms'], 1)} | {f(m['timeouts'])} | {r['code']} |")
out.append('')

out.append('## 4. Hikari metrics, sampled every 2 seconds\n')
out.append('`Max active` is the most connections in use at once; `Max pending` is the most requests waiting for one. `Timeouts` counts requests that gave up waiting (connection timeout ' + str(CTO) + ' ms).\n')
out.append('Metric source: `/actuator/prometheus`, series `hikaricp_connections_*` for pool `perf-hikari`. Raw samples are in `metrics-<run>.csv`.\n')

out.append('## 5. Your explanations (guide step 6)\n')
for q in [
    '**Baseline.** How many connections were in use at once? How does that compare with the Little\'s law figure?',
    '**Overload.** What happened to the pending count and the acquire time? Why did some requests time out, and why did the p95 look slow before they did?',
    '**Fix.** Why 40 connections? Check the figure against Little\'s law, using the measured hold time. Did pending fall to near zero, and what was the peak active count?',
    '**Beyond the fix.** If the pool were 200, what would move the bottleneck to? Check the database limit with `SHOW VARIABLES LIKE \'max_connections\'`.',
]:
    out.append(f'- {q}\n\n  > \n')

path = os.path.join(WORK, 'results.md')
open(path, 'w', encoding='utf-8').write('\n'.join(out) + '\n')
print(f'results written: {path}')
PY

say "done. Results: $WORK/results.md"
