# Lab 3: Tomcat Thread Saturation

**Duration:** about 75 minutes, working alone
**Works with:** `perf-app` (main instance on port 8080), k6, a terminal
**Builds on:** Lab 1 (baseline) and Lab 2 (where requests wait)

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
├── labs/lab1/monitor.sh                  <- from Lab 1: CPU, busy threads, heap every 2 s
├── labs/lab3/
│   ├── LAB3-GUIDE.md                     <- this guide
│   ├── restart-main.sh                   <- restarts the main instance with the pool settings you choose
│   ├── starter/
│   │   └── lab3-saturation.js            <- YOUR file: complete the TODOs
│   └── solution/
│       └── lab3-saturation.js            <- reference answer (facilitator; do not open first)
└── src/main/java/com/training/perf/
    └── load/SlowController.java          <- /api/slow: holds a worker thread for delayMs

The Tomcat settings are in `src/main/resources/application.properties`. The restart script overrides the pool settings on the command line.
```

Work in a copy:

```bash
mkdir -p ~/lab3-work && cp labs/lab3/starter/lab3-saturation.js ~/lab3-work/
```

Your results and monitor file go in `~/lab3-work/`.

---

## 4. Key classes and settings

| Item | Where | What it does in this lab |
|---|---|---|
| `SlowController.slow` | `load/SlowController.java` | Sleeps for `delayMs` on a worker thread. Each request holds one thread for the whole delay. |
| `server.tomcat.threads.max` | `application.properties` (set by `restart-main.sh`) | The worker pool size. This is the number you change. |
| `server.tomcat.max-connections` | set by `restart-main.sh` | The most connections Tomcat keeps open at once. Its refusal point is the one you will find. |
| `server.tomcat.accept-count` | set by `restart-main.sh` | The OS backlog for connections not yet accepted. You will test it and find it has no effect here. |
| `tomcat_threads_busy_threads` | `/actuator/prometheus` | Worker threads in use |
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

Read these before Step 1. Each term is used in the steps and in the reflection questions.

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

```bash
java -version                     # openjdk 21
k6 version                        # k6 v2.x (or ~/bin/k6 version)
curl -s localhost:8080/actuator/health | head -c 60; echo
```

The health check should print `"status":"UP"` somewhere in its output. Use this check, which prints only the status:

```bash
curl -s localhost:8080/actuator/health | grep -o '"status":"[A-Z]*"' | head -1
```

If the health check fails, start the main instance (Step 1).

**Ports and tools.**
- Port 8080 must be free before you start. Check it with `lsof -nP -iTCP:8080 -sTCP:LISTEN` (macOS or Linux). Expect no output before Step 1. The restart script stops a main instance that it started, but it does not stop other processes on 8080.
- You do not need port 8081 for this lab.
- k6 must be installed. Install steps are in the Lab 1 guide, section 5.
- The restart script writes its log to `~/lab3-work/app-main.log`. Check that file if a restart fails.

---

## 6. Step-by-step procedure

### Terminal map

| Terminal | Job | Stays open for |
|---|---|---|
| 1 | Restarts of the main instance (`restart-main.sh`) | The whole lab |
| 2 | Monitor (`monitor.sh`) | The whole lab |
| 3 | k6 runs and checks | Each step |

The main instance runs in the background, started by the restart script, so Terminal 1 is only used for restarts. Each restart stops the running instance first, so the monitor will show `NA` for a few seconds. That is normal.

### Step 1: Build and start the main instance

Set one variable to your `perf-app` folder. Every command below uses it.

```bash
export PERF=/full/path/to/perf-app        # e.g. ~/spring-boot-performance-tuning/perf-app
cd "$PERF"
./mvnw clean package
"$PERF/labs/lab3/restart-main.sh" 200 100 8192
```

The script stops any running main instance, starts a new one with `maxThreads=200`, `acceptCount=100` and `maxConnections=8192`, and waits for `Seeded`. Expect:

```
Main instance ready: maxThreads=200 acceptCount=100 maxConnections=8192 (log: ...)
```

You do not need the downstream instance (port 8081) for this lab.

### Step 2: Start the monitor

In a second terminal, from `perf-app`:

```bash
"$PERF/labs/lab1/monitor.sh" ~/lab3-work/monitor.csv
```

Leave it running. It samples CPU, busy threads and heap every two seconds for the whole lab.

**The monitor does not record connections.** For `tomcat_connections_current_connections`, use the sampling command in Step 11. The monitor's `busy_threads` column is the one to watch for the pool experiments.

### Step 3: Complete the TODOs

Open `~/lab3-work/lab3-saturation.js`. The file's header points to a reference answer at `solution/lab3-saturation.js`. **Do not open it until you have tried each TODO.**

Complete five TODOs:

| TODO | What you write |
|---|---|
| 1 | A scenario named `saturate`: executor `constant-arrival-rate`, rate `RATE`, timeUnit `1s`, duration `DURATION`, `preAllocatedVUs` 200, `maxVUs` 1000 |
| 2 | Thresholds: error rate under 1%, and p(95) under 500 ms for the `saturate` scenario |
| 3 | Add `p(99)` to `summaryTrendStats` |
| 4 | The request: GET `/api/slow?delayMs=DELAY_MS`, and a check that the status is 200 |
| 5 | `expectedCeiling()`: return `THREADS / (DELAY_MS / 1000)` |

Answer the questions in the comments as you go.

### Step 4: Quick check

```bash
cd ~/lab3-work
k6 run -e RATE=50 -e THREADS=200 -e DURATION=10s lab3-saturation.js
```

At 50 requests per second, 200 threads have plenty of headroom. The run should finish with no failed requests and p95 about 200 ms. If not, fix the file before you continue.

### Step 5: Baseline at 200 threads

Offer 300 requests per second. That is above the 250 req/s ceiling you will see at 50 threads, and far below the 1000 req/s ceiling at 200 threads.

```bash
k6 run -e RATE=300 -e THREADS=200 -e DURATION=30s lab3-saturation.js | tee threads200.txt
```

**Predict first.** With 200 threads the ceiling is 200 / 0.2 = 1000 req/s, far above the 300 offered. So you should see achieved close to 300, p95 near 200 ms and no dropped iterations. If your numbers differ much, check the monitor's `busy_threads` before going on.

Record achieved throughput (`http_reqs` rate), p95, p99 and dropped iterations in the table in Step 9.

### Step 6: Shrink the pool: 50 threads, then 10 threads

Restart the main instance from the `perf-app` folder with a smaller pool, then run the same load from `~/lab3-work`:

```bash
"$PERF/labs/lab3/restart-main.sh" 50 100 8192
cd ~/lab3-work
k6 run -e RATE=300 -e THREADS=50 -e DURATION=30s lab3-saturation.js | tee threads50.txt

"$PERF/labs/lab3/restart-main.sh" 10 100 8192
cd ~/lab3-work
k6 run -e RATE=300 -e THREADS=10 -e DURATION=30s lab3-saturation.js | tee threads10.txt
```

Keep everything else the same. Note: `THREADS` must match the pool size you started the server with, because the expected ceiling uses it.

Predict before you run: for each pool size, what is the ceiling? What throughput would you expect at 300 requests per second offered?

**Exit code 99 is expected here.** At 50 and 10 threads, the p95 threshold fails, and k6 exits with code 99. That is the result you are looking for, not a script error. Check the `✗` lines and the numbers, and record them.

### Step 7: Compare with the ceiling

Fill in the table in Step 9. For each pool size compare:

```
expected achieved = min(offered rate, ceiling)
```

Your measured achieved rate should be close to this. If it is not, the difference is overhead or another bottleneck. Write down what you think it is.

### Step 8: Find the knee at 50 threads

Keep 50 threads. Run the same test at four offered rates: 100, 200, 250 and 300 requests per second.

```bash
for r in 100 200 250 300; do   # run from ~/lab3-work
  k6 run -e RATE=$r -e THREADS=50 -e DURATION=20s lab3-saturation.js > knee-$r.txt
done
```

For each run, record the offered rate, achieved rate, p95 and dropped iterations. Exit code 99 at 250 or 300 req/s is expected: the p95 threshold fails there. Plot or tabulate them. Find the rate where:

- achieved stops following offered, and
- p95 climbs quickly.

That point is the **knee**. It should sit just below the ceiling.

### Step 9: Record your results

Copy the results template into your work folder, then fill in the table below:

```bash
cp labs/lab3/templates/results.md ~/lab3-work/results.md
```

| Run | maxThreads | Offered (req/s) | Achieved (req/s) | Expected achieved | p95 (ms) | p99 (ms) | Dropped iterations | Busy threads (monitor) |
|---|---|---|---|---|---|---|---|---|
| Baseline | 200 | 300 | | | | | | |
| Pool 50 | 50 | 300 | | | | | | |
| Pool 10 | 10 | 300 | | | | | | |
| Knee: 100 | 50 | 100 | | | | | | |
| Knee: 200 | 50 | 200 | | | | | | |
| Knee: 250 | 50 | 250 | | | | | | |
| Knee: 300 | 50 | 300 | | | | | | |

### Step 10: Find out what acceptCount does

Keep the load fixed at 10 threads and 300 requests per second. Change only `acceptCount`:

```bash
"$PERF/labs/lab3/restart-main.sh" 10 0 8192
k6 run -e RATE=300 -e THREADS=10 -e DURATION=20s lab3-saturation.js | tee accept0.txt

"$PERF/labs/lab3/restart-main.sh" 10 500 8192
k6 run -e RATE=300 -e THREADS=10 -e DURATION=20s lab3-saturation.js | tee accept500.txt
```

Compare p95, achieved rate and dropped iterations. **Write down what changed.** Before you conclude, try the next step.

### Step 11: Find the refusal point with maxConnections

Set a small connection limit, and keep the same load:

```bash
"$PERF/labs/lab3/restart-main.sh" 10 100 50
k6 run -e RATE=300 -e THREADS=10 -e DURATION=20s lab3-saturation.js | tee maxconn50.txt
```

Look at `http_req_failed` and the failed-check rate. Then check the connection count. Run this in Terminal 3 while the test is running (start the k6 command in the background with `&` first, or in a second Terminal 3 window):

```bash
for i in $(seq 1 12); do
  echo "t+$((i*2))s connections=$(curl -s -m 2 localhost:8080/actuator/prometheus | grep '^tomcat_connections_current_connections' | awk '{print $NF}')"
  sleep 2
done
```

`tomcat_connections_current_connections` should rise to the limit (50) and stop there.

**What you may see.** Once the limit is reached, the metrics request itself can fail, so the output goes blank. Blank output is evidence, not a fault in the command. Record when it starts and what you think is happening.

Record what fraction of requests failed, and what the failure looks like from k6's side (status 0 means no response).

### Step 12: Explain what you saw

Write a short explanation in `results.md` for each of these:

1. At 10 threads, why does latency grow to about 20 s without any failed requests? (Look at `http_req_failed` in the default run, and at the connection count on the monitor.)
2. Why did changing `acceptCount` have no visible effect?
3. What single setting turned requests into refusals? Which one would you change in production, and what would you check first?

---

## 7. Reflection questions

Answer these in `results.md`:

1. Little's law says requests in the system = arrival rate x time in the system. At 10 threads and 300 req/s, roughly how many requests are in the system after 20 s? Compare with `tomcat_connections_current_connections`.
2. An open model (`constant-arrival-rate`) and a closed model (fixed VUs) both show latency rising under load. What differs in the throughput they report near the ceiling?
3. Why does the p95 at 250 req/s (near the knee) differ so much from the p95 at 200 req/s, even though both are below the ceiling?
4. If you doubled maxThreads at 50 threads to 100, what would you predict for the ceiling and for p95 at 300 req/s? Test it.
5. A colleague says "we need a bigger accept queue to stop timeouts". What would you ask before agreeing?

---

## 8. Stretch goals (optional)

- **Does more threads help CPU work?** Use `/api/cpu?iterations=20000` (CPU-bound, no waiting). Run it with `maxThreads` of 200, 50 and 12 at the same rate. Predict first: which pool size gives the highest throughput? Why does the answer differ from `/api/slow`?
- **Find the real connection limit:** with `maxConnections` at 50, increase `RATE` until dropped iterations and failures both start. At what rate does the failure rate first exceed 1%?
- **Keep-alive:** set `server.tomcat.keep-alive-timeout` to 1s (in `application.properties`, then rebuild). Does the connection count change under the same load?

---

## 9. Done when

- [ ] Results table in Step 9 is filled in, for all seven runs
- [ ] You have calculated the expected achieved rate and compared it with the measurement
- [ ] You can point to the knee on your own data
- [ ] You have the acceptCount result and the maxConnections result, with an explanation of each
- [ ] You can say which setting caused refusals, and why acceptCount did not
- [ ] You have answered the reflection questions

---

## 10. Troubleshooting

| Symptom | Likely cause | What to do |
|---|---|---|
| `restart-main.sh` reports `did not reach 'Seeded'` | Port 8080 in use, or a build error | Check `~/lab3-work/app-main.log`. Stop any other process on 8080 and rerun. |
| `Build first` message from the script | No jar file | Run `./mvnw clean package` from `perf-app` |
| k6 error about `expectedCeiling` or scenarios | TODO 1 or TODO 5 not complete | Check the `scenarios` object and the return value |
| `dropped_iterations` very high | Expected at saturation: k6 cannot send requests fast enough | This is the signal you are looking for. Note it, do not treat it as a k6 bug. |
| Achieved rate much lower than expected at 200 threads | Laptop busy, or another process using CPU | Close other apps and rerun. Check the monitor for `process_cpu`. |
| Every request fails at the start of a run | The server restarted during the run | Wait for `Seeded` after each restart before starting k6 |
| `http_req_failed` is 0% at maxConnections 50 | Did the restart use the third argument? | Rerun `restart-main.sh 10 100 50` and check the script output shows `maxConnections=50` |
| k6 exits with code 99 | A threshold failed | Expected at 50 and 10 threads, and at 250 and 300 req/s. Read the `✗` line; it is not a script error |
| Monitor shows `NA` for a few seconds | The restart stopped the instance | Normal. Wait for the `Main instance ready` line, then continue |
| Connection count blank during the maxConnections run | The server is refusing the metrics request too | Expected under saturation. Note the time it starts |
| `connections` in the monitor stays at 1 or 2 | The monitor does not record connections | Use the sampling command in Step 11 |
| Restart script says `Build first` | No jar file | Run `./mvnw clean package` from `perf-app` |

---

## 11. Next step

Lab 4 looks at the JVM: heap size, garbage collection and what a GC pause does to the latency tail. Keep `results.md` open: Lab 4 uses the same load.

---

## 12. Trainer notes

**Timing.** About 75 minutes. The knee runs (Step 8) take about 80 seconds of k6 time, and the restarts add about 20 seconds each. Use the waiting time to discuss the knee and the ceiling.

**What to expect (verified on a laptop, Java 21, 200 to 10 threads).** These are the numbers from a full run of this guide. Participants' numbers will be close on the same kind of machine, but not identical.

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
- maxConnections is the refusal point. With the limit at 50, two thirds of requests failed. In one run, the connection-count sampling returned blank from about 4 s into the run, so the server was refusing even the metrics request.
- Latency at 10 threads reaches about 20 s with no failed requests. Requests wait in the queue and are served later. They are not refused.

**Gaps I could not close.**
- The failure type with `maxConnections` 50 (status 0, timeout, or reset) is not confirmed. The guide asks participants to record it, so look at the k6 output in a live run to say which one it is.
- The monitor's steady-state busy-thread values were not extracted for the table. The monitor does not separate the runs by time, so participants will need to read the CSV for their own run windows.

**Points to draw out in discussion.**
- Why a closed model (fixed VUs) would report about 50 req/s at 10 threads and never show a ceiling of 250.
- Why changing acceptCount does not change the outcome: while connections are below the limit, Tomcat accepts them at once, so the backlog never fills. The refusal comes from maxConnections.
- Why raising maxThreads is not free: each extra thread is memory and a context to switch, and it only helps while requests wait on something other than the CPU. Lab 3's stretch goal on CPU work makes this point.
- The colleague in reflection question 5 usually asks for the wrong knob. Ask what the backlog is for, and what the connection count was when the timeouts happened.
