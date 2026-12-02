# Lab 1: Establish a Performance Baseline

**Duration:** about 60 minutes, working alone
**Works with:** `perf-app` (reference Spring Boot application), k6, a terminal

---

## 0. Context: why this lab comes first

Performance work without a measured starting point turns into guesswork. Before you change a thread count, a pool size or a JVM flag, you need to know how the application behaves today, under a known load, and be able to repeat that measurement. This lab builds that starting point.

The lab uses `perf-app`, a small Spring Boot service with a single read endpoint, `GET /api/orders/{id}`, backed by 10 000 seeded rows in an in-memory H2 database. Its simplicity is deliberate: you can see every moving part (Tomcat threads, the Hikari connection pool, the JVM heap) without application logic getting in the way.

The lab teaches you to distinguish a **stable** measurement from a **noisy** one. A single good run proves little. Three runs whose throughput varies by less than 3% give you a baseline you can compare against; a wider spread means the environment, not the code, is still changing the numbers.

---

## 1. Objective

Measure how the reference application behaves under steady load, and record that behaviour as a **baseline**.

By the end you will have one table that holds:

- throughput (requests per second),
- response-time percentiles (p50, p95, p99),
- CPU, heap and busy Tomcat threads at steady state,
- the spread across three repeated runs.

Every later lab compares its results with this table. If the baseline is wrong, every later conclusion is wrong too.

---

## 2. What you will learn

By the end of this lab you should be able to:

1. Explain the difference between **latency**, **throughput** and **concurrency**, and use Little's law (concurrency = throughput x latency) to check your numbers.
2. Shape a load test with **warm-up, ramp-up, steady state and ramp-down**, and say why only the steady state is measured.
3. Read **p50, p95 and p99** from a k6 summary, and explain why the average alone is not enough.
4. Use **thresholds** to turn a result into a pass or fail.
5. Read **CPU, busy threads and heap** from the Prometheus endpoint while a test runs.
6. Decide whether a baseline is **stable** by comparing repeated runs (the spread).
7. Write a baseline record that another person could reproduce.

---

## 3. Files you will use

```
perf-app/
├── labs/lab1/
│   ├── LAB1-GUIDE.md              <- this guide
│   ├── monitor.sh                 <- samples CPU, threads and heap every 2 s into a CSV
│   ├── starter/
│   │   └── lab1-baseline.js       <- YOUR file: complete the TODOs
│   └── solution/
│       └── lab1-baseline.js       <- reference answer (facilitator; do not open first)
├── src/main/java/com/training/perf/
│   ├── domain/   Order.java, OrderRepository.java, OrderService.java, OrderView.java, OrderSeeder.java
│   └── web/      OrderController.java
└── src/main/resources/application.properties
```

Work in a copy so the starter stays untouched:

```bash
mkdir -p lab1-work && cp labs/lab1/starter/lab1-baseline.js lab1-work/
```

Your results and monitor file will live in `lab1-work/`.

**All paths in this guide are relative to the `perf-app` folder.** So `lab1-work/` means `perf-app/lab1-work/`, inside the project. Run every command from `perf-app`, unless a step says otherwise. The `lab1-work/` folder is ignored by git, so your results are not committed.

---

## 4. Key classes and settings

| Item | Where | Why it matters in this lab |
|---|---|---|
| `OrderController.getOrder` | `web/OrderController.java` | The endpoint you test: `GET /api/orders/{id}` |
| `OrderService.findOrder` | `domain/OrderService.java` | Read-only transaction; throws 404 for unknown ids |
| `OrderRepository` | `domain/OrderRepository.java` | Spring Data JPA; each call takes a pooled DB connection |
| `OrderSeeder` | `domain/OrderSeeder.java` | Inserts 10 000 rows at start-up. **Wait for the log line `Seeded 10000 orders` before testing.** |
| `OrderView` | `domain/OrderView.java` | The JSON body. The test checks that `id` matches the request |
| `app.seed.orders` | `application.properties` | Number of seeded rows (10 000) |
| `server.tomcat.threads.max` | `application.properties` | Worker threads (200). Shows up as the busy-thread limit |
| `management.endpoints.web.exposure.include` | `application.properties` | Exposes `/actuator/prometheus` for the monitor |
| Hikari pool (default) | Spring Boot default | 10 connections. Watch this if p95 rises sharply |

**k6 concepts you will use:**

| Concept | What it does |
|---|---|
| `stages` | A list of ramps and holds that define the load shape |
| `thresholds` | Pass or fail rules evaluated at the end of the run |
| `check()` | Records a pass or fail for each request; does not stop the test |
| `summaryTrendStats` | Which statistics appear in the end-of-test summary |

---

## 5. Prerequisites

Check each item before you start:

```bash
java -version          # expect: openjdk version "21..."
k6 version             # expect: k6 v2.x
curl --version | head -1
```

If `k6` is not found, open a new terminal, or run it by its full path (for example `~/bin/k6 version`).

**Install k6 if you do not have it** (official packages from grafana.com/docs/k6):

| System | Command |
|---|---|
| macOS (Homebrew) | `brew install k6` |
| Windows (winget) | `winget install k6 --source winget` |
| Debian / Ubuntu | `sudo gpg -k` then add the repository from the k6 install page, then `sudo apt-get update && sudo apt-get install k6` |
| Fedora / RHEL | `sudo dnf install https://dl.k6.io/rpm/repo.rpm` then `sudo dnf install k6` |

Any k6 v2.x release works. Run `k6 version` again after installing.

**Port 8080 must be free.** The lab expects perf-app on port 8080. Check nothing else is listening:

```bash
lsof -nP -iTCP:8080 -sTCP:LISTEN     # macOS / Linux: expect no output
```

If something is listening, stop that process before you start the app. Do not change the port in the lab commands.

---

## 6. Step-by-step procedure

### Step 1: Build the application

```bash
cd perf-app
./mvnw clean package
```

Expect `BUILD SUCCESS` and three passing tests.

### Step 2: Start the application

Open **Terminal 1** and run:

```bash
java -jar target/perf-app-0.0.1-SNAPSHOT.jar
```

Wait until the log shows both lines:

```
Started PerfAppApplication in ... seconds
Seeded 10000 orders
```

> **Important:** the health endpoint reports UP before seeding finishes. Do not start the load test until you see `Seeded 10000 orders`.

### Step 3: Check the endpoint and the metrics

Open **Terminal 2**:

```bash
curl -s localhost:8080/api/orders/1
curl -s -o /dev/null -w "%{http_code}\n" localhost:8080/api/orders/999999
curl -s localhost:8080/actuator/prometheus | grep -E '^(process_cpu_usage|tomcat_threads_busy_threads|jvm_threads_live_threads )'
```

- The first command returns a JSON order with `"id":1`.
- The second returns `404`. Unknown ids are not errors in the load test; the test only asks for ids 1 to 10 000.
- The third prints three metric lines. If one is missing, stop and ask for help before continuing.

### Step 4: Start the monitor

Open **Terminal 3** and run it from the `perf-app` folder. First make sure your work folder exists. If it does not, the monitor prints `No such file or directory` every two seconds:

```bash
mkdir -p lab1-work                              # create the folder if it is missing (safe to repeat)
cp labs/lab1/starter/lab1-baseline.js lab1-work/   # your starter file for Step 5 (safe to repeat, overwrites the copy)
./labs/lab1/monitor.sh lab1-work/run-monitor.csv
```

If you see `No such file or directory`, press Ctrl+C, run the `mkdir` line, and start the monitor again.

Leave it running for the whole lab. Stop it only at the end (Ctrl+C). The columns are:

| Column | Meaning |
|---|---|
| `process_cpu` | Share of **all** CPU cores used by the JVM, 0 to 1. On a 12-core machine, 0.05 is about half a core. |
| `busy_threads` | Tomcat worker threads in use. An idle app shows 1 (the monitor's own request). |
| `heap_mb` | Heap memory in use, MB. |
| `live_threads` | All live JVM threads. |

### Step 5: Complete the TODOs in your starter file

If `lab1-work/lab1-baseline.js` is missing, run this from the `perf-app` folder and check it exists:

```bash
mkdir -p lab1-work && cp labs/lab1/starter/lab1-baseline.js lab1-work/
ls -l lab1-work/lab1-baseline.js
```

Open `lab1-work/lab1-baseline.js`. It contains five TODOs. Complete them in order:

| TODO | What you write | Check your answer |
|---|---|---|
| 1 | `stages`: four stages (warm-up 20 s to 5 users, ramp-up 30 s to `STEADY_VUS`, steady state for `STEADY_DURATION`, ramp-down 15 s to 0) | Does the steady stage use `STEADY_DURATION`? Does the test end at 0 users? |
| 2 | `thresholds`: `http_req_failed` under 1% and `http_req_duration` p(95) under 500 ms | Use the exact keys `http_req_failed` and `http_req_duration` |
| 3 | `summaryTrendStats`: add `p(90)`, `p(99)` and `max` to the list | The summary should show p99 |
| 4 | `id`: a random integer from 1 to `MAX_ORDER_ID` | `Math.floor(Math.random() * MAX_ORDER_ID) + 1` |
| 5 | `check(res, {...})`: status is 200, and the body `id` equals the requested id | Use `res.json('id')` |

Then answer the two questions written in the file (TODO 2 and TODO 5) in a comment.

### Shortcut: run steps 3 to 9 with the script

Once your TODOs are done and the app is running (steps 1, 2 and 5), you can run steps 3, 4, 6, 7 and 9 in one command, and it saves everything for you. Steps 6 to 9 below describe the same work step by step, so you can read them to understand what the script does.

**Before you start, check these:**
- The app is running on port 8080, and `app.log` shows `Seeded 10000 orders`.
- Your TODOs are complete in `lab1-work/lab1-baseline.js`. The script copies the starter file only if that file is missing, so it never overwrites your work.
- No other load is running on this machine.

**Run it from the `perf-app` folder:**

```bash
./labs/lab1/run-baseline.sh
```

It takes about 11 minutes: a 1.5-minute quick check, then three runs of about 3 minutes each. Leave the terminal open. You'll see a line for each step.

**What it saves:**
- `lab1-work/results/`: the output from each k6 run, the quick check, the monitor CSV, and `summary.txt`.
- `lab1-work/baseline.md`: the filled-in baseline record, with the table, the spread and the verdict. The reflection answers are left blank for you to complete (step 10).

**View the summary when the script finishes:**

```bash
cat lab1-work/baseline.md
```

Or open it in a scrollable view with `less lab1-work/baseline.md` (press `q` to quit).

The file has these sections, in this order:

1. **Environment**: the endpoint, the application commit, Java, k6 and the machine. Copy this into your report so someone else can repeat your run.
2. **Results**: one row per measure, with the three runs and the mean. Throughput is in requests per second, and response times are in milliseconds. The last three rows are the monitor's averages for the steady-state window of each run.
3. **Spread of throughput**: the percentage gap between the highest and lowest run, relative to the mean.
4. **Verdict**: one of Stable, Borderline or Unstable, based on the spread.
5. **Reflection answers**: left blank for you to complete.

Here is the structure, from a real run (your numbers will differ):

```
## Results
| Measure                        | Run 1    | Run 2    | Run 3    | Mean     |
|--------------------------------|----------|----------|----------|----------|
| Throughput (req/s)            | 15334.58 | 20708.72 | 22138.54 | 19393.94 |
| p50 response time (ms)        | 0.46     | 0.48     | 0.47     | 0.47     |
| p95 response time (ms)        | 1.22     | 1.22     | 1.09     | 1.18     |
| p99 response time (ms)        | 2.28     | 2.30     | 2.04     | 2.21     |
| Max response time (ms)        | 74000.00 | 131.06   | 121.68   | 24750.91 |
| Error rate (%)                | 0.00     | 0.00     | 0.00     | 0.00     |
| Steady-state CPU (process_cpu)| 0.39     | 0.38     | 0.43     | 0.40     |
| Steady-state busy threads     | 4.56     | 4.89     | 5.32     | 4.92     |
| Steady-state heap (MB)        | 88.82    | 93.36    | 89.59    | 90.59    |

**Spread of throughput:** (max − min) / mean × 100 = 35.1%

## Verdict
Unstable: do not compare runs yet
```

**Reading the example.** Run 1 has a max response time of 74 seconds, while the other runs have about 130 ms. A single stall like that means the system paused the test for about a minute. Likely causes are other work on the machine or the laptop sleeping. In this example, the stalled run has the lowest throughput, and that is what pushes the spread up to 35%.

**What to do with an unstable result:**
1. Close other applications, and keep the laptop on mains power.
2. Check the monitor CSV (`lab1-work/results/monitor.csv`) for the moment of the stall.
3. Run the script again. It overwrites the previous results.

Don't use an unstable baseline for comparisons. Fix the noise first.

**If it stops early:**
- `k6 not found`: install k6 (section 6 above), then run the script again.
- `the app is not reachable`: start the app with `nohup` (step 2), wait for `Seeded`, then run the script again.
- `the quick check failed`: a TODO is wrong. Open `results/quick-check.txt` to see which check failed, fix the file, and run the script again.
- A run exits with code 99: a threshold failed. The script still saves the run. Check the `✗` line in `results/run1-k6.txt` (or run2, run3), and the exit codes in `results/runs-exit-codes.txt`.

Running the script again is safe. It overwrites the results from the previous run.

### Step 6: Run a quick check

Before the real run, check that your file works with a short steady state:

```bash
cd lab1-work
k6 run -e STEADY_DURATION=20s -e STEADY_VUS=10 lab1-baseline.js
```

Expected result: the run completes, checks pass, and both thresholds show a tick. If a check fails, fix the file and repeat this step.

### Step 7: Run the baseline (run 1 of 3)

```bash
k6 run lab1-baseline.js | tee run1.txt
```

This takes about 3 minutes (20 s warm-up, 30 s ramp-up, 2 min steady state, 15 s ramp-down). A verification run took 3 min 5 s. Do not use the computer for heavy work during the run.

Record the results from `run1.txt` in the table in Step 9.

### Step 8: Repeat twice more

Let the machine rest for one minute, then repeat:

```bash
k6 run lab1-baseline.js | tee run2.txt
k6 run lab1-baseline.js | tee run3.txt
```

Keep the same settings in all three runs. Change nothing between them.

### Step 9: Fill in the baseline record

Copy the template into your work folder, then fill in the table below from the k6 summaries:

```bash
cp labs/lab1/templates/baseline.md lab1-work/baseline.md
```

| Measure | Run 1 | Run 2 | Run 3 | Mean |
|---|---|---|---|---|
| Throughput (req/s) | | | | |
| p50 response time (ms) | | | | |
| p95 response time (ms) | | | | |
| p99 response time (ms) | | | | |
| Max response time (ms) | | | | |
| Error rate (%) | | | | |
| Steady-state CPU (`process_cpu`, from monitor) | | | | |
| Steady-state busy threads (from monitor) | | | | |
| Steady-state heap (MB, from monitor) | | | | |

**Read the steady-state values from the monitor CSV** only for the steady-state window (the middle 2 minutes). Ignore the first and last minute.

Then calculate the **spread** of throughput across the three runs:

```
spread (%) = (max - min) / mean x 100
```

### Step 10: Judge the baseline

Use this rule:

| Spread of throughput | Verdict |
|---|---|
| under 3% | Stable: the baseline can be used for comparison |
| 3% to 7% | Borderline: find the noise (other apps, power mode, warm-up) before trusting small changes |
| over 7% | Unstable: do not compare runs yet |

Write one sentence stating your verdict and the reason for it.

### Step 11: Write the baseline record

Add these fields to `baseline.md`. Another person must be able to reproduce the run from this record alone:

- Endpoint and workload (users, durations, id range)
- Environment: machine (CPU cores, memory), Java version, JVM flags, Spring Boot version (4.1.3), database (H2 in memory)
- Code version: the output of `git rev-parse --short HEAD`, or the file date if the folder is not in git
- Your table from Step 9, and your verdict from Step 10

---

## 7. Reflection questions

Answer these in `baseline.md`. There is no single right answer for some of them, but each needs a reason.

1. Use Little's law. With 20 users and a mean response time of your measured value, what throughput would you expect? How close is the measured throughput?
2. Compare p50 and p99. How many users in a 1000-request test would wait longer than p99? What might cause the difference?
3. During the steady state, is CPU high or low? Are busy threads close to the number of users? What does that tell you about where the time is spent?
4. Does the heap grow during the steady state, or does it stay flat? What would a steadily growing heap mean in a soak test?
5. Why did you discard the warm-up and ramp-down from your numbers?

---

## 8. Stretch goals (optional)

Finish these only after the baseline is complete and stable.

- **Think time:** run with `THINK_MS=100`. How does throughput change? Use Little's law to explain it.
- **Id range:** run with `MAX_ORDER_ID=100`. The same few rows are read again. Does p95 change? Why?
- **Tighter target:** set the p95 threshold to 50 ms. Does the test still pass? What would you need to change to pass?
- **Larger load:** run with `STEADY_VUS=50`. Find the point where the p95 threshold fails.

---

## 9. Done when

- [ ] `baseline.md` contains the table from Step 9 with three runs and a mean
- [ ] The spread is calculated and you have written a verdict
- [ ] The baseline record has the environment and code version
- [ ] The monitor CSV covers all three runs
- [ ] You can explain each TODO in your own words
- [ ] You have answered the reflection questions

---

## 10. Troubleshooting

| Symptom | Likely cause | What to do |
|---|---|---|
| `connection refused` on port 8080 | App not running, or still starting | Check Terminal 1; wait for `Started` and `Seeded` |
| Errors in the first seconds of the run | Seeding not finished | Wait for `Seeded 10000 orders`, then rerun |
| `k6: command not found` | k6 not on the PATH | Open a new terminal, or use the full path to k6 |
| Monitor shows `NA` | Metric names differ or endpoint not exposed | Check `management.endpoints.web.exposure.include` in `application.properties` |
| `busy_threads` stays at 1 | Idle app. The monitor's own request counts as one busy thread | Normal when idle; during the test it should rise |
| Threshold fails, p95 about 500 ms or more | Laptop busy, or Hikari pool contention | Close other apps, repeat the run, and note it in the record |
| Spread over 7% | Noisy machine | Close other apps, keep the laptop on mains power, run again |
| Check failures on the body | The id in the URL and the body do not match | Check your TODO 4 and TODO 5 code |

---

## 11. Next step

Lab 2 looks inside the request path. Keep `baseline.md` open: Lab 2 compares against it.

---

## 12. Trainer notes

**Timing.** Plan about 60 minutes for the lab itself. The three full runs take about 9 minutes of waiting, so use that time to check participants' TODO answers or discuss the reflection questions.

**What to expect on a current laptop.** A verification run on Java 21 with the reference script (20 virtual users, default settings) gave: 19,400 req/s, p50 0.53 ms, p95 1.29 ms, p99 2.43 ms, 0% errors, and all thresholds passing. Steady-state busy threads were 3 to 8, not 20. The worked example in `baseline.md` uses illustrative numbers (240 req/s, p95 22 ms) and should not be treated as the expected result. Participants' numbers will differ by machine.

**Consequence for the thresholds.** At these latencies the p95 < 500 ms threshold never fails. If participants need to see a threshold fail, use stretch goal "Tighter target" (p95 at 50 ms) or "Larger load" in section 8.

**Little's law may not match.** On the same run, 20 users divided by the mean response time predicts about 31,000 req/s, but the measured average was about 19,400 req/s over the whole run, including ramp-up and ramp-down. The gap comes from the load generator sharing the laptop's CPU and from k6 overhead at sub-millisecond latencies. Expect a gap of this size and ask participants to explain it, rather than treating a mismatch as an error.

**Before the lab.** Ask each participant to confirm `java -version` reports 21, and that `k6 version` works in a fresh terminal. Most setup problems come from these two checks.

**Common traps.**
- Starting the load test before `Seeded 10000 orders` appears. The health endpoint reports UP earlier.
- Running a laptop under battery power or with other heavy apps open. This is the usual cause of a spread over 7%.
- Participants opening `solution/lab1-baseline.js` before they have tried the TODOs. Ask them to finish the starter first.
- Comparing runs before the verdict is in. A borderline or unstable baseline should be repaired, not compared.

**Points to draw out in discussion.**
- Little's law: with 20 users and a p50 of a few milliseconds, the throughput should be high. Ask participants to check their own numbers against it. A large mismatch usually means the test is not in steady state.
- Average versus tail: a healthy average can hide a p99 that is many times larger. Ask who the slow requests belong to.
- Warm-up: the first seconds of a run are slower because the JIT compiler and connection pools are still settling. Discarding them is a measurement decision, not a cosmetic one.
- Busy threads close to the user count means requests are not queueing. If busy threads sit at the Tomcat limit of 200 while users stay at 20, something is wrong with the test setup.

**Expected outcome.** Each participant ends with a `baseline.md` containing three runs, a mean, a spread, a verdict and an environment record. The exact numbers will differ between machines. The structure and the reasoning are what the lab assesses.
