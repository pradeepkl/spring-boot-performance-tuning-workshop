# Lab 3: Tomcat Thread Saturation

**Duration:** about 75 minutes by hand. With the script, about 10 minutes of waiting (the script does every run, restart and record).
**Works with:** the `labs/lab3` folder, k6, a terminal
**Builds on:** Lab 1 (baseline) and Lab 2 (where requests wait)

**Two ways to do this lab. Both give the same results record.**
- **Recommended: the script.** Section 6a runs every case and writes `lab3-work/results.md`. You then write the explanations.
- **By hand.** Section 6b gives each step with its commands. Use it to understand each run, or if you need to run one step again.

**Work from the `labs/lab3` folder.** Every command in this guide runs from there. The scripts find the rest of the project themselves.

---

## 1. Objective

Set the size of the Tomcat thread pool, drive a fixed request rate at the server, and find the **ceiling**: the highest rate the server can sustain before latency climbs and requests are lost.

You will:

- measure the ceiling for three pool sizes and compare it with the theoretical value,
- find the **knee**, the point where latency starts to climb,
- find the **refusal point**, where Tomcat starts turning clients away.

---

## 2. What you will learn

By the end of this lab you should be able to:

1. Calculate the **theoretical ceiling** of a thread pool: `maxThreads / time each thread is held`.
2. Explain why an **open** load test (fixed arrival rate) shows a ceiling and a **closed** test (fixed users) hides it.
3. Read the **knee** on a latency-versus-load curve, and say why latency rises sharply just before the ceiling.
4. Tell apart the two Tomcat connection limits: **`maxConnections`** (the refusal point) and **`acceptCount`** (the OS backlog, rarely reached).
5. Explain why the **executor queue** does not refuse requests, and what it does instead.
6. Predict throughput, latency and dropped load for a given pool size, and test the prediction.

---

## 3. Files you will use

```
perf-app/
├── labs/lab3/                           <- you work here
│   ├── LAB3-GUIDE.md                    <- this guide
│   ├── run-saturation.sh                <- runs every case and writes lab3-work/results.md
│   ├── restart-main.sh                  <- restarts the main instance with the pool settings you pass
│   ├── lab3-saturation.js               <- the k6 scenario (complete; you do not edit it)
│   └── templates/results.md             <- the results record layout (the scripts use it)
├── lab3-work/                           <- created by the scripts
│   ├── results.md                       <- the results record
│   ├── app-main.log                     <- the main instance's log
│   └── results/                         <- k6 output, connection samples, runs.tsv
└── src/main/java/com/training/perf/
    └── load/SlowController.java         <- /api/slow: holds a worker thread for delayMs
```

The Tomcat settings are in `src/main/resources/application.properties`. The restart script overrides the pool settings on the command line.

Nothing is copied by hand. The scripts create `lab3-work/`, its `results/` folder and `results.md` the first time they run. The k6 scenario runs from `labs/lab3`, where it already is.

---

## 4. Key classes and settings

| Item | Where | What it does in this lab |
|---|---|---|
| `SlowController.slow` | `load/SlowController.java` | Sleeps for `delayMs` on a worker thread. Each request holds one thread for the whole delay. |
| `server.tomcat.threads.max` | set by `restart-main.sh` | The worker pool size. This is the number you change. |
| `server.tomcat.max-connections` | set by `restart-main.sh` | The most connections Tomcat keeps open at once. Its refusal point is the one you will find. |
| `server.tomcat.accept-count` | set by `restart-main.sh` | The OS backlog for connections not yet accepted. You will test it and find it has no effect here. |
| `tomcat_connections_current_connections` | `/actuator/prometheus` | Connections open now. You will see this rise past the thread count. |
| `restart-main.sh` | `labs/lab3/` | Restarts the main instance with the pool settings you pass in, and waits for `Seeded` |

**k6 settings you will use:**

| Setting | What it does |
|---|---|
| `constant-arrival-rate` | Starts a fixed number of requests per second, whether or not the server keeps up |
| `preAllocatedVUs` / `maxVUs` | Virtual users available to send requests. If k6 runs out, it records `dropped_iterations`. |
| `dropped_iterations` | Requests k6 could not send on time. A rising count means the server is not keeping up. |

**The ceiling formula:**

```
ceiling (requests/s) = maxThreads / (time a thread is held, in seconds)
```

For `/api/slow?delayMs=200` each thread is held for 0.2 s. With 50 threads the ceiling is 50 / 0.2 = **250 requests per second**.

---

## 4a. Key terms

Read these before you start. Each term is used in the steps.

| Term | Definition |
|---|---|
| **Worker thread** | A Tomcat thread that runs one request from start to finish. The pool has `maxThreads` of them. |
| **maxThreads** | The size of the worker pool. The lab sets it with `restart-main.sh`. |
| **Hold time** | How long one request keeps one worker thread busy. For `/api/slow?delayMs=200`, it is 0.2 s. |
| **Ceiling** | The highest rate the pool can serve in a steady state: `maxThreads / hold time`. Above it, work queues up. For 50 threads and 0.2 s, the ceiling is 250 req/s. |
| **Knee** | The offered rate at which latency starts to climb steeply. It sits just below the ceiling. Below the knee, p95 is flat. Above it, p95 rises quickly. |
| **Refusal point** | The offered load at which Tomcat starts turning clients away, with failed requests. Here it is set by `maxConnections`, not by the thread pool. |
| **Open model** | Requests arrive at a fixed rate, whether or not the server keeps up. k6 uses `constant-arrival-rate` for this. The server cannot slow the arrivals down. |
| **Closed model** | A fixed number of virtual users, each waiting for a response before sending the next request. When the server slows, the arrival rate falls with it. This hides the ceiling. |
| **Dropped iterations** | Requests k6 wanted to send but could not, because no virtual user was free. A rising count means the server is not keeping up. |
| **Executor queue** | Requests that Tomcat has accepted but that are waiting for a free worker thread. They wait; they are not refused. |
| **acceptCount** | The operating-system backlog for connections that Tomcat has not accepted yet. While the connection count is below `maxConnections`, Tomcat accepts connections quickly, so this backlog rarely fills. |
| **maxConnections** | The most connections Tomcat keeps open at once. At this limit, Tomcat stops accepting new connections. They wait in the `acceptCount` backlog, and if that is full too, they are refused. |
| **Achieved rate** | The requests per second that actually completed (`http_reqs` rate in the k6 summary). |
| **p95 / p99** | The response time that 95% (or 99%) of requests beat. |
| **Little's law** | Requests in the system = arrival rate × time in the system. Use it to check the other numbers. |
| **Exit code 99** | k6 exits with 99 when a threshold fails. In this lab it means the pool was too small for the load. It is not a script error. |

---

## 5. Prerequisites

Check each item before you start:

```bash
java -version                     # openjdk 21
k6 version                        # k6 v2.x (or ~/bin/k6 version)
curl -s localhost:8080/actuator/health | grep -o '"status":"[A-Z]*"' | head -1
```

The health check prints `"status":"UP"` once the main instance is running. Before Step 1 it may print nothing, which is fine.

**k6 on the PATH.** The commands below run `k6`. If `k6 version` says `command not found`, k6 is probably in `~/bin`. Run this once in each terminal before you start:

```bash
export PATH="$HOME/bin:$PATH"
```

**Ports and tools.**
- Port 8080 must be free before you start. Check it with `lsof -nP -iTCP:8080 -sTCP:LISTEN` (macOS or Linux). Expect no output. The restart script stops a main instance that it started, but it does not stop other processes on 8080.
- You do not need port 8081 for this lab.
- k6 must be installed. Install steps are in the Lab 1 guide, section 5.
- The jar must be built once from the `perf-app` folder: `../../mvnw clean package` (run from `labs/lab3`).
- The restart script writes its log to `lab3-work/app-main.log`. Check that file if a restart fails.

---

## 6. Procedure

### 6a. Recommended: run the whole lab with the script

**Before you start:** the jar is built (`../../mvnw clean package`), port 8080 is free, and k6 is installed.

**Run it from the `labs/lab3` folder:**

```bash
cd labs/lab3
./run-saturation.sh
```

The script runs every case below, in this order, and restarts the main instance only when the pool settings change:

| Case | What it covers (by-hand step) | Pool settings | Offered req/s | Duration |
|---|---|---|---|---|
| Quick check | Step 2 | 200 threads | 50 | 10 s |
| Baseline | Step 3 | 200 threads | 300 | 30 s |
| Pool 50 | Step 4 | 50 threads | 300 | 30 s |
| Knee 100, 200, 250, 300 | Step 6 | 50 threads | 100 to 300 | 20 s each |
| Pool 10 | Step 4 | 10 threads | 300 | 30 s |
| acceptCount 0 | Step 8 | 10 threads, acceptCount 0 | 300 | 20 s |
| acceptCount 500 | Step 8 | 10 threads, acceptCount 500 | 300 | 20 s |
| maxConnections 50 | Step 9 | 10 threads, maxConnections 50 | 300 | 20 s, with a connection sampler |

It takes about 10 minutes. Leave the terminal open. Each line shows the step it is on. A threshold failure (exit code 99) is expected at the small pools and the high rates, and the run is still recorded. The script stops only if the main instance does not start or the quick check fails.

**What it saves** (in `perf-app/lab3-work/`, created by the script):
- `results.md`: the results record. Sections 2 to 5 are filled in from the runs. Section 6 is yours.
- `results/`: the k6 output for each run (`<name>-k6.txt`), the JSON output (`<name>.json`), the connection samples (`connections-maxconn50.csv`), and `runs.tsv` (the settings and exit code of each run).
- `app-main.log`: the main instance's log.

**View the record when the script finishes:**

```bash
cat ../../lab3-work/results.md
```

Or use `less ../../lab3-work/results.md` (press `q` to quit).

Then work through section 6 of `results.md` and answer the three questions (Step 10, below).

Steps 1 to 9 below show what the script does, one step at a time. You can read them for the reasons behind each run, or use them to run one case by hand.

---

### 6b. By hand: step by step

#### Terminal map

| Terminal | Job | Stays open for |
|---|---|---|
| 1 | Restarts of the main instance (`restart-main.sh`) and k6 runs | The whole lab |
| 2 | Connection checks (Step 9), if you run that step by hand | Step 9 |

The main instance runs in the background, started by the restart script. Each restart stops the running instance first and waits for `Seeded` again. That is normal.

#### Step 1: Build and start the main instance

From the `labs/lab3` folder, build the jar once and start the main instance:

```bash
cd labs/lab3
../../mvnw clean package
./restart-main.sh 200 100 8192
```

The script stops any running main instance, starts a new one with `maxThreads=200`, `acceptCount=100` and `maxConnections=8192`, creates `lab3-work/` and its `results/` folder, and waits for `Seeded`. Expect:

```
Main instance ready: maxThreads=200 acceptCount=100 maxConnections=8192 (log: ...)
```

You do not need the downstream instance (port 8081) for this lab.

#### Step 2: Quick check

```bash
k6 run -e RATE=50 -e THREADS=200 -e DURATION=10s lab3-saturation.js
```

At 50 requests per second, 200 threads have plenty of headroom. The run should finish with no failed requests and p95 about 200 ms. If not, check the app log (`../../lab3-work/app-main.log`) before you continue.

#### Step 3: Baseline at 200 threads

Offer 300 requests per second. That is above the 250 req/s ceiling you will see at 50 threads, and far below the 1000 req/s ceiling at 200 threads.

```bash
k6 run -e RATE=300 -e THREADS=200 -e DURATION=30s lab3-saturation.js | tee ../../lab3-work/results/baseline-k6.txt
```

**Predict first.** With 200 threads the ceiling is 200 / 0.2 = 1000 req/s, far above the 300 offered. So you should see achieved close to 300, p95 near 200 ms and no dropped iterations.

Record achieved throughput (`http_reqs` rate), p95, p99 and dropped iterations in the table in Step 7.

#### Step 4: Shrink the pool: 50 threads, then 10 threads

Restart the main instance with a smaller pool, then run the same load:

```bash
./restart-main.sh 50 100 8192
k6 run -e RATE=300 -e THREADS=50 -e DURATION=30s lab3-saturation.js | tee ../../lab3-work/results/pool50-k6.txt

./restart-main.sh 10 100 8192
k6 run -e RATE=300 -e THREADS=10 -e DURATION=30s lab3-saturation.js | tee ../../lab3-work/results/pool10-k6.txt
```

Keep everything else the same. `THREADS` must match the pool size you started the server with, because the expected ceiling uses it.

Predict before you run: for each pool size, what is the ceiling? What throughput would you expect at 300 requests per second offered?

**Exit code 99 is expected here.** At 50 and 10 threads, the p95 threshold fails, and k6 exits with code 99. That is the result you are looking for, not a script error. Check the `✗` lines and the numbers, and record them.

#### Step 5: Compare with the ceiling

Fill in the table in Step 7. For each pool size compare:

```
expected achieved = min(offered rate, ceiling)
```

Your measured achieved rate should be close to this. If it is not, the difference is overhead or another bottleneck. Write down what you think it is.

#### Step 6: Find the knee at 50 threads

The server is at 10 threads after Step 4, so restart it at 50 first. Then run the same test at four offered rates: 100, 200, 250 and 300 requests per second.

```bash
./restart-main.sh 50 100 8192
for r in 100 200 250 300; do
  k6 run -e RATE=$r -e THREADS=50 -e DURATION=20s lab3-saturation.js | tee ../../lab3-work/results/knee-$r-k6.txt
done
```

For each run, record the offered rate, achieved rate, p95 and dropped iterations. Exit code 99 at 250 or 300 req/s is expected: the p95 threshold fails there. Tabulate them. Find the rate where:

- achieved stops following offered, and
- p95 climbs quickly.

That point is the **knee**. It should sit just below the ceiling.

#### Step 7: Record your results

The results record is `../../lab3-work/results.md`. The restart script creates it from the template the first time it runs, so there is nothing to copy. Fill in the table below in that file, or in your notes:

| Run | maxThreads | Offered (req/s) | Achieved (req/s) | Expected achieved | p95 (ms) | p99 (ms) | Dropped iterations |
|---|---|---|---|---|---|---|---|
| Baseline | 200 | 300 | | | | | |
| Pool 50 | 50 | 300 | | | | | |
| Pool 10 | 10 | 300 | | | | | |
| Knee: 100 | 50 | 100 | | | | | |
| Knee: 200 | 50 | 200 | | | | | |
| Knee: 250 | 50 | 250 | | | | | |
| Knee: 300 | 50 | 300 | | | | | |

The script writes the same record for you (section 6a).

#### Step 8: Find out what acceptCount does

Keep the load fixed at 10 threads and 300 requests per second. Change only `acceptCount`:

```bash
./restart-main.sh 10 0 8192
k6 run -e RATE=300 -e THREADS=10 -e DURATION=20s lab3-saturation.js | tee ../../lab3-work/results/accept0-k6.txt

./restart-main.sh 10 500 8192
k6 run -e RATE=300 -e THREADS=10 -e DURATION=20s lab3-saturation.js | tee ../../lab3-work/results/accept500-k6.txt
```

Compare p95, achieved rate and dropped iterations. **Write down what changed.** Before you conclude, try Step 9.

#### Step 9: Find the refusal point with maxConnections

Set a small connection limit, and keep the same load. Start k6 in the background, then sample the connection count in the foreground while it runs:

```bash
./restart-main.sh 10 100 50
k6 run --out json=../../lab3-work/results/maxconn50.json -e RATE=300 -e THREADS=10 -e DURATION=20s lab3-saturation.js > ../../lab3-work/results/maxconn50-k6.txt 2>&1 &

for i in $(seq 1 12); do
  echo "t+$((i*2))s connections=$(curl -s -m 2 localhost:8080/actuator/prometheus | grep '^tomcat_connections_current_connections' | awk '{print $NF}')"
  sleep 2
done | tee ../../lab3-work/results/connections.txt
wait
```

`tomcat_connections_current_connections` should rise to the limit (50) and stop there.

**What you may see.** Once the limit is reached, the metrics request itself can fail, so the output goes blank. Blank output is evidence, not a fault in the command. Record when it starts and what you think is happening.

Look at `http_req_failed` in `../../lab3-work/results/maxconn50-k6.txt`. For the failure type, count the HTTP status codes in the JSON output (status 0 means k6 got no response):

```bash
grep '"metric":"http_reqs"' ../../lab3-work/results/maxconn50.json | grep -o '"status":"[0-9]*"' | sort | uniq -c
```

#### Step 10: Explain what you saw

Write a short explanation in `lab3-work/results.md` (section 6) for each of these:

1. At 10 threads, why does latency grow to about 20 s without any failed requests? (Look at `http_req_failed` in the default run, and at the connection count.)
2. Why did changing `acceptCount` have no visible effect?
3. What single setting turned requests into refusals? Which one would you change in production, and what would you check first?

---

## 7. Done when

- [ ] `lab3-work/results.md` has the table in section 2 filled in for all seven runs
- [ ] You have calculated the expected achieved rate and compared it with the measurement
- [ ] You can point to the knee on your own data
- [ ] You have the acceptCount result and the maxConnections result, with an explanation of each
- [ ] You can say which setting caused refusals, and why acceptCount did not
- [ ] You have answered the three questions in section 6 of `results.md`

---

## 8. Troubleshooting

| Symptom | Likely cause | What to do |
|---|---|---|
| `restart-main.sh` reports `did not reach 'Seeded'` | Port 8080 in use, or a build error | Check `lab3-work/app-main.log`. Stop any other process on 8080 and rerun. |
| `Build first` message from the script or the restart script | No jar file | Run `../../mvnw clean package` from `labs/lab3` |
| `the quick check failed` from the script | The main instance is not answering, or k6 is missing | Read `lab3-work/results/quick-check.txt`. Check the health check in Section 5. |
| `dropped_iterations` very high | Expected at saturation: k6 cannot send requests fast enough | This is the signal you are looking for. Note it, do not treat it as a k6 bug. |
| Achieved rate much lower than expected at 200 threads | Laptop busy, or another process using CPU | Close other apps and rerun. |
| Every request fails at the start of a run | The server restarted during the run | Wait for `Seeded` after each restart before starting k6 |
| `http_req_failed` is 0% at maxConnections 50 | The restart did not use the third argument | Rerun `./restart-main.sh 10 100 50` and check the output shows `maxConnections=50` |
| k6 exits with code 99 | A threshold failed | Expected at 50 and 10 threads, and at 250 and 300 req/s. Read the `✗` line; it is not a script error |
| Connection count blank during the maxConnections run | The server is refusing the metrics request too | Expected under saturation. Note the time it starts |

---

## 9. Next step

Lab 4 looks at the JVM: heap size, garbage collection and what a GC pause does to the latency tail. Keep `lab3-work/results.md` open: Lab 4 uses the same load.

---

## 10. Trainer notes

**Timing.** About 75 minutes by hand. With the script, about 10 minutes of waiting, plus the time for Section 6 of `results.md`.

**What to expect (verified on a laptop, Java 21, 200 to 10 threads).** These numbers come from a full run of this guide. Participants' numbers will be close on the same kind of machine, but not identical. The script's `results.md` gives the same numbers, with an extra column for the k6 exit code.

| Run | Offered | Achieved | Expected (min of offered and ceiling) | p95 | Dropped |
|---|---|---|---|---|---|
| 200 threads | 300 | 298 | 300 | 206 ms | 0 |
| 50 threads | 300 | 243 | 250 | 3.69 s | 766 |
| 10 threads | 300 | 49 | 50 | 20.4 s | 6,544 |
| Knee, 50 threads | 100 | 99 | 100 | 207 ms | 0 |
| Knee, 50 threads | 200 | 198 | 200 | 206 ms | 0 |
| Knee, 50 threads | 250 | 243 | 250 | 524 ms | 0 |
| Knee, 50 threads | 300 | 244 | 250 | 2.55 s | 460 |
| acceptCount 0, 10 threads | 300 | 49 | 50 | 20.3 s | 4,024 |
| acceptCount 500, 10 threads | 300 | 49 | 50 | 20.5 s | 4,031 |
| maxConnections 50, 10 threads | 300 | 66 (67% of requests failed) | 50 | 1.01 s (p99 41 s) | 2,671 |

**What the numbers show.**
- The ceiling is visible. At 50 threads, achieved stops at about 243 to 244 req/s, close to the formula's 250. At 10 threads, it stops at about 49 req/s, close to 50.
- The knee sits between 200 and 250 req/s. At 200 req/s p95 is 206 ms. At 250 req/s it is 524 ms, and achieved is already 2.6% below offered. Participants will place the knee differently; ask them to justify the rate they chose from the p95 numbers.
- acceptCount changed nothing. Both runs gave the same throughput and the same dropped count within noise.
- maxConnections is the refusal point. With the limit at 50, two thirds of requests failed. k6 reports every failure as status 0 with the error `dial: i/o timeout`: the connection was never made, so there is no HTTP response to read. In the same run the connection-count sampling returned blank from about 4 s into the run, so the server was refusing even the metrics request.
- Latency at 10 threads reaches about 20 s with no failed requests. Requests wait in the queue and are served later. They are not refused.

**Points to draw out in discussion.**
- Why a closed model (fixed VUs) would report about 50 req/s at 10 threads and never show a ceiling of 250.
- Why changing acceptCount does not change the outcome: while connections are below the limit, Tomcat accepts them at once, so the backlog never fills. The refusal comes from maxConnections.
- Why raising maxThreads is not free: each extra thread is memory and a context to switch, and it only helps while requests wait on something other than the CPU.
- When a colleague asks for a bigger accept queue to stop timeouts, ask what the backlog is for, and what the connection count was when the timeouts happened.
