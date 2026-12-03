# Lab 7: k6 Scenarios (executors, options and artifacts)

**Duration:** about 25 minutes. The script runs all four scenarios in about 6 minutes. The rest is reading the results.
**Works with:** the `labs/lab7` folder, k6, a running perf-app
**Builds on:** Lab 3 (the Tomcat ceiling formula)

---

## 1. Objective

Run the same application with four k6 executors, pass each one its options, and read the artifacts each run produces. By the end you should be able to choose an executor for a question, and tell from the results whether the server or the load generator is the limit.

---

## 2. What you will learn

1. Explain the difference between a **closed** model (fixed users) and an **open** model (fixed arrival rate).
2. Pass options to k6 with `-e`, and read them back from the results record.
3. Use **stages** to ramp load up and down.
4. Write **thresholds** that turn an SLA into a pass or fail, and read exit code 99.
5. Separate **offered**, **achieved** and **dropped** load.
6. Find the **saturation point** with a stepped rate, and compare it with the Lab 3 formula.

---

## 3. Files

```
perf-app/
├── labs/lab7/
│   ├── LAB7-GUIDE.md          <- this guide
│   ├── lab7-scenarios.js      <- the k6 scenario (complete; one file, four executors)
│   └── run-scenarios.sh       <- runs the scenarios and writes the artifacts
└── lab7-work/                 <- created by the script
    ├── results.md             <- the results record (generated)
    └── results/
        ├── runs.tsv           <- scenario, options, start time, k6 exit code
        ├── <scenario>-summary.json  <- k6 summary export, one per run
        ├── <scenario>-k6.txt        <- k6 console output, one per run
        ├── ramping-arrival-rate.json <- point stream for the saturation table
        └── saturation.csv     <- 10-second windows: offered, achieved, p95, dropped
```

---

## 4. The four executors

| Scenario | Model | Options (`-e`) | Default run | What to look for |
|---|---|---|---|---|
| `constant-vus` | closed | `VUS`, `DURATION`, `THINK_S` | 50 users, 1 s think, 60 s | Achieved rate is set by users and think time |
| `ramping-vus` | closed | `VU_STAGES` (`duration:users,...`) | 5 → 50 → 0 users, about 80 s | Users ramp up and down |
| `constant-arrival-rate` | open | `RATE`, `DURATION`, `PRE_VUS`, `MAX_VUS` | 200 req/s, 60 s | Achieved should match the rate on this server |
| `ramping-arrival-rate` | open | `START_RATE`, `RATE_STAGES` (`duration:req/s,...`), `PRE_VUS`, `MAX_VUS` | 50 → 200 → 500 → 800 → 1,000 → 1,200 → 0 req/s, about 120 s, against `/api/slow` | Where achieved falls behind offered |

The thresholds in every run are the same: p95 under `P95_MS` (500 ms by default) and a failure rate under 0.01.

Two more options apply to all runs:

| Option | Default | Meaning |
|---|---|---|
| `BASE_URL` | `http://localhost:8080` | The app under test |
| `ENDPOINT` | `order` | `order` = `GET /api/orders/{id}`; `slow` = `GET /api/slow?delayMs=DELAY_MS` |

---

## 5. Prerequisites

```bash
k6 version                                          # k6 v2.x (or ~/bin/k6 version)
curl -s -o /dev/null -w "%{http_code}\n" localhost:8080/api/orders/1   # expect 200
```

- The app must be running with the orders endpoint on `BASE_URL`. The script checks this and stops if it is not.
- For the stepped run you need to know the server's `maxThreads`. The default app has 200. Check it with `curl -s localhost:8080/actuator/metrics/tomcat.threads.config.max`. If it is different, set `THREADS` to that number when you run the script, so the expected ceiling is right.
- Port 8080 is used by the app only. Do not run another load test at the same time.

---

## 6. Procedure

### 6a. Recommended: run every scenario with the script

```bash
cd labs/lab7
./run-scenarios.sh
```

The script runs the four scenarios in order, then writes `lab7-work/results.md` and `lab7-work/results/saturation.csv`.

To run one scenario, or to change one option, set it in the environment first:

```bash
./run-scenarios.sh constant-arrival-rate                 # one scenario, default options
RATE=300 ./run-scenarios.sh constant-arrival-rate        # same scenario, 300 req/s
THREADS=50 ./run-scenarios.sh ramping-arrival-rate       # stepped run, server with 50 threads
```

### 6b. By hand: one command per executor

Run these from `labs/lab7`. Each one shows the options that matter for that executor.

```bash
# 1. Closed model, fixed users
k6 run -e SCENARIO=constant-vus -e VUS=50 -e DURATION=60s -e THINK_S=1 lab7-scenarios.js

# 2. Closed model, ramping users
k6 run -e SCENARIO=ramping-vus -e VU_STAGES="20s:10,40s:50,20s:0" lab7-scenarios.js

# 3. Open model, fixed rate
k6 run -e SCENARIO=constant-arrival-rate -e RATE=200 -e DURATION=60s -e PRE_VUS=50 -e MAX_VUS=300 lab7-scenarios.js

# 4. Open model, stepped rate against the slow endpoint (create the output folder first)
mkdir -p ../../lab7-work/results
k6 run -e SCENARIO=ramping-arrival-rate -e ENDPOINT=slow -e DELAY_MS=200 \
  -e START_RATE=50 -e RATE_STAGES="20s:200,20s:500,20s:800,20s:1000,20s:1200,20s:0" \
  -e PRE_VUS=200 -e MAX_VUS=1000 \
  --out json=../../lab7-work/results/ramping-arrival-rate.json lab7-scenarios.js
```

Add `--summary-export <file>.json` to any command to write the summary artifact.

---

## 7. Artifacts

| Artifact | Made by | Use |
|---|---|---|
| `results/<scenario>-summary.json` | `--summary-export` | Machine-readable totals: requests, rate, percentiles, failures, dropped iterations, threshold status |
| `results/<scenario>-k6.txt` | the script | The console summary a person reads |
| `results/ramping-arrival-rate.json` | `--out json=...` | Every data point, used to build the saturation table |
| `results/saturation.csv` | the script | Each 10-second window: offered, achieved, p95 and dropped |
| `results.md` | the script | The record with all tables. Section 4 (the questions) is yours to write |
| `results/runs.tsv` | the script | The exact options and exit code of every run |

**Reading the thresholds in the summary.** In `<scenario>-summary.json`, a threshold has the value `true` when it was **crossed** (failed), and `false` when it passed. The console and the exit code are the authoritative check: exit code 0 means every threshold passed, and 99 means at least one was crossed.

---

## 8. Reading the results

Open `lab7-work/results.md`. Answer the questions in its section 4.

1. Which two runs were closed models? When the server slows down, what happens to their achieved rate? What happens to the open runs?
2. In the stepped run, where does the knee appear? Compare the measured second with the ceiling in section 1 of `results.md` (`THREADS / (DELAY_MS / 1000)`).
3. Which of the three signals showed the knee first: achieved falling behind offered, p95 climbing, or dropped iterations rising?
4. To test a higher rate, what would you change: `MAX_VUS`, the server's `maxThreads`, or the hold time? Which of these tests the server, and which tests the load generator?

---

## 9. Reference run

One full run of `./run-scenarios.sh` on the reference machine (Intel i7, 12 cores, 16 GB, app with `maxThreads=200`). Your numbers will differ, especially latency, which varies between runs.

| Scenario | Achieved (req/s) | p95 (ms) | Dropped | Exit code |
|---|---|---|---|---|
| constant-vus, 50 users, 1 s think | 49.8 | 7.6 | 0 | 0 |
| ramping-vus, 10 → 50 → 0 users | 22.5 | 1.2 | 0 | 0 |
| constant-arrival-rate, 200 req/s | 200.0 | 1.2 | 0 | 0 |
| ramping-arrival-rate, `/api/slow`, stepped to 1,200 | 605.8 overall | 1,006.8 at peak | 1,789 | 99 (p95 threshold crossed) |

In the stepped run, the knee appears at second 80, when the offered rate is 1,050 req/s. Achieved is 990 req/s and p95 has risen from about 206 ms to 459 ms. That is close to the formula's 1,000 req/s. The exit code is 99 because p95 went above 500 ms during the overload. This is the intended result: the threshold reports that the server is past its ceiling.

---

## 10. Common mistakes

| Mistake | What happens | Fix |
|---|---|---|
| `MAX_VUS` too small for an open model | k6 records `dropped_iterations`, and the server looks fine | Raise `MAX_VUS`, and check that dropped is 0 before trusting the rate |
| `THREADS` does not match the server | The printed ceiling is wrong | Check `tomcat.threads.config.max` and pass that value |
| Think time added to an open model | No effect on the rate, because the arrival clock sets it | Use `THINK_S` only with the `-vus` scenarios |
| Reading `true` as a pass in the summary | A crossed threshold is reported as `true` | `true` means crossed. Use the exit code |
| Running a second test on the same app | The two runs share the server and distort each other | Run one scenario at a time |
