# Lab 4: JVM Heap and Garbage Collection

**Duration:** about 90 minutes by hand. With the script, about 15 minutes of waiting (the script does every run, restart and record).
**Works with:** the `labs/lab4` folder, k6, a terminal
**Builds on:** Labs 1 to 3

**Two ways to do this lab. Both give the same results record.**
- **Recommended: the script.** Section 7a runs every case and writes `$PERF/lab4-work/results.md`. You then write the explanations. The script lets you focus on the concepts.
- **By hand.** Section 7b gives each step with its commands. Use it to understand each run, or if you need to run one step again.

**Work from the `labs/lab4` folder.** Every command in this guide runs from there. The scripts find the rest of the project themselves.

---

## 1. Objective

Find out how **heap size** and **garbage collector** choice change the latency and the failure rate of an allocation-heavy endpoint, and learn to read the GC log that explains the change.

The endpoint `GET /api/report` builds a large temporary report for every response. Under concurrent load, the JVM must keep all of that data alive at once. The lab asks: how much heap is enough, what does the collector do when it is not, and what does that cost the user?

You will:

- run the same load at four heap and collector settings,
- read the GC log for each run and measure the pauses,
- compare the results with a memory budget you calculate yourself, then test whether the budget holds.

---

## 2. What you will learn

By the end of this lab you should be able to:

1. Work out a **memory budget** for a concurrent workload: concurrent users × memory held per request must fit in the heap. Then check the budget against what happens.
2. Explain an **OutOfMemoryError** (the heap is too small for the live data) and tell it apart from a process being killed by the operating system. This lab covers only the first.
3. Read a **G1 GC log** line: the pause type and cause, the memory before and after, and the pause time.
4. Measure **GC pause share** (the fraction of time the application is paused), the **mean and maximum pause**, and relate them to p95 and p99.
5. Compare the **G1** and **Parallel** collectors, and explain why the one with fewer, longer pauses can have the better p95.
6. Recognise that a single run is noisy. Repeat runs, and report the median.

---

## 3. Key terms

Read these before you start. Each term is used in the steps and in the questions.

| Term | Definition |
|---|---|
| **Heap** | The memory the JVM uses for objects. `-Xmx` sets its maximum size; `-Xms` sets its starting size. |
| **Live data** | Objects that are still referenced and cannot be freed. The heap must hold all of the live data at once. |
| **Allocation** | Creating an object. `/api/report` allocates a lot of strings on every request. |
| **Garbage collection (GC)** | The JVM's work of finding and freeing objects that are no longer used. |
| **Pause** | A moment when the GC stops the application's threads. Requests that arrive during a pause wait. |
| **Young pause** | A pause that cleans the young generation, where new objects start. Frequent and usually short. |
| **Full pause** | A pause that cleans the whole heap. Rare in a healthy system. If frequent, the heap is too small for the live data. |
| **Mixed / concurrent cycle** | G1 work that frees older regions over several steps. You will see these names in the log. |
| **G1** | The default collector on most server machines. It makes many short pauses. (`-XX:+UseG1GC`) |
| **Parallel** | A collector that makes fewer, longer pauses and uses more CPU per pause. (`-XX:+UseParallelGC`) |
| **GC share** | The fraction of the test window spent in pauses. The summary script reports it as a percentage. |
| **OutOfMemoryError** | The JVM could not find room on the heap for a new object. The request that needed it fails. |
| **Median** | The middle of three runs. You report it to reduce the effect of one noisy run. |
| **`approxBytes`** | A field in the `/api/report` response. It is a nominal figure, not a measured heap size. See Step 2. |

---

## 4. Files you will use

```
perf-app/
├── labs/lab4/
│   ├── LAB4-GUIDE.md              <- this guide
│   ├── lab4-report.js             <- the k6 scenario (closed model, thresholds)
│   ├── run-heap-sweep.sh          <- runs every case and writes results.md (the script route)
│   ├── restart-jvm.sh             <- restarts the main instance with JVM options and GC logging
│   ├── summarize-gc.sh            <- summarises a GC log: pauses, mean, max, share of the window
│   └── templates/
│       └── results.md             <- the results record layout (for the by-hand route)
└── src/main/java/com/training/perf/
    └── load/ReportController.java <- /api/report: builds rows of about 1 KB each
```

The scripts create `$PERF/lab4-work/`, the GC and app logs, and `results.md`. Nothing is copied by hand.

---

## 5. Key classes and settings

| Item | Where | What it does in this lab |
|---|---|---|
| `ReportController.report` | `load/ReportController.java` | Builds `rows` strings of about 1 KB each, then returns a size. The strings are alive until the response is sent. |
| `OrderSeeder` | `domain/OrderSeeder.java` | Seeds 10 000 rows at start-up. This creates GC activity that is **not** part of your test. |
| `restart-jvm.sh` | `labs/lab4/` | Restarts the main instance with the JVM options you pass, and writes a GC log |
| `-Xmx` / `-Xms` | JVM options | Heap maximum and starting size |
| `-XX:+UseG1GC` | JVM option | G1 collector |
| `-XX:+UseParallelGC` | JVM option | Parallel collector |
| `-Xlog:gc` | JVM option (set by the script) | Writes one line per GC event to the GC log |
| `lab4-report.js` | `labs/lab4/` | The k6 scenario: a closed model with a fixed number of users |

**Reading a G1 GC log line:**

```
[12.503s][info][gc] GC(40) Pause Young (Normal) (G1 Evacuation Pause) 311M->47M(512M) 14.812ms
                            ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^  ^^^^^^^^^^^^^  ^^^^^^^^^  ^^^^^^^^^
                            pause type and cause                         before -> after  total   pause time
                                                                                          heap
```

- **Young** pauses are frequent. **Full** pauses are rare in a healthy system.
- The "before -> after" numbers show how much was freed, and how much is still live.
- The `(512M)` at the end is the current heap size. G1 can grow the heap during a run.

**The scenario in one line.** `lab4-report.js` is a **closed model**: each user waits for its response before it sends the next request. Lab 3 used an open model, where requests arrive at a fixed rate whatever the server does. Here, when GC slows the server, the users slow down with it.

---

## 6. Prerequisites

Check each item before you start:

```bash
java -version                     # expect: openjdk version "21..."
k6 version                        # expect: k6 v2.x
lsof -nP -iTCP:8080 -sTCP:LISTEN  # expect no output: port 8080 must be free
```

- **k6** must be installed. The install steps are in the Lab 1 guide, section 5.
- **Port 8080** must be free. Stop any other perf-app before you start. The restart script stops a main instance that it started, but it does not stop other processes on 8080.
- The scripts write their logs to `$PERF/lab4-work/`. You do not need port 8081.

Build the app once:

```bash
export PERF=/full/path/to/perf-app       # the folder that holds pom.xml
cd "$PERF" && ./mvnw clean package
```

Expect `BUILD SUCCESS`.

---

## 7. Procedure

### 7a. Recommended: run the whole lab with the script

**Before you start:** the jar is built (`../../mvnw clean package`), port 8080 is free, and k6 is installed.

**Run it from the `labs/lab4` folder:**

```bash
cd labs/lab4
./run-heap-sweep.sh
```

The script runs every case below, in this order. It restarts the main instance for each heap and collector setting:

| Case | What it covers (by-hand step) | Heap and collector | Users and duration |
|---|---|---|---|
| Quick check | Step 4 | 1 GB, G1 | 5 users, 10 s |
| Heap 256 MB | Step 5 | 256 MB, G1 | 20 users, 30 s |
| Heap 512 MB | Step 5 | 512 MB, G1 | 20 users, 30 s |
| G1 1 GB, run 1 | Steps 5 and 7 | 1 GB, G1 | 20 users, 30 s |
| Parallel 1 GB, run 1 | Step 6 | 1 GB, Parallel | 20 users, 30 s |
| G1 1 GB, run 2 | Step 7 | 1 GB, G1 | 20 users, 30 s |
| Parallel 1 GB, run 2 | Step 7 | 1 GB, Parallel | 20 users, 30 s |
| G1 1 GB, run 3 | Step 7 | 1 GB, G1 | 20 users, 30 s |
| Parallel 1 GB, run 3 | Step 7 | 1 GB, Parallel | 20 users, 30 s |

It takes about 15 minutes. Leave the terminal open. Each line shows the step it is on. A threshold failure (exit code 99) is expected at 256 MB, and the run is still recorded. The script stops only if the main instance does not start or the quick check fails.

**What it saves** (in `$PERF/lab4-work/`, created by the script):
- `results.md`: the results record. Sections 1 to 4 are filled in from the runs, including the medians for the 1 GB collectors. Sections 5 and 6 are yours.
- `gc-<run>.log` and `gc-<run>-summary.txt`: the GC log and its summary for each run.
- `<run>-k6.txt`: the k6 output for each run.
- `app-<run>.log`: the main instance's log for each run.
- `runs.tsv`: the settings, k6 exit code and `OutOfMemoryError` count for each run.
- `approx.json`: one response from `/api/report`, with its `approxBytes` value.

**View the record when the script finishes:**

```bash
cat $PERF/lab4-work/results.md
```

Or use `less $PERF/lab4-work/results.md` (press `q` to quit).

Then work through section 5 of `results.md` and answer the four questions (Step 10, below).

Steps 1 to 9 below show what the script does, one step at a time. You can read them for the reasons behind each run, or use them to run one case by hand.

---

### 7b. By hand: step by step

#### Terminal map

| Terminal | Job | Stays open for |
|---|---|---|
| 1 | Restarts of the main instance (`restart-jvm.sh`) | Each configuration |
| 2 | k6 runs and `summarize-gc.sh` | The whole lab |
| 3 (optional) | Monitor: `$PERF/labs/lab1/monitor.sh $PERF/lab4-work/monitor.csv` | The whole lab |

Set `PERF` in every terminal you use:

```bash
export PERF=/full/path/to/perf-app
```

Each restart stops the running instance first. The monitor will show `NA` for about 10 seconds during a restart. That is normal.

#### Step 1: Start with a known-good configuration

In Terminal 1:

```bash
"$PERF/labs/lab4/restart-jvm.sh" "-Xmx1g -XX:+UseG1GC" g1-1g
```

Expect:

```
Main instance ready with: -Xmx1g -XX:+UseG1GC  (GC log: .../lab4-work/gc-g1-1g.log)
```

Check that G1 is in use:

```bash
head -3 $PERF/lab4-work/gc-g1-1g.log
```

The third line should show `Using G1`.

**Run names.** The second argument to `restart-jvm.sh` is a run name. It names the GC log (`gc-<run>.log`), the app log (`app-<run>.log`) and the start marker. Use a different name for every run, so no log is overwritten.

#### Step 2: Calculate the memory budget before you test

Each `/api/report?rows=20000` response is built in memory before it is sent. Its size is reported in the response as `approxBytes`.

Run this once in Terminal 2:

```bash
curl -s "localhost:8080/api/report?rows=20000"; echo
```

The `approxBytes` value is about **40 MB**. Note that this figure is **nominal**: the controller computes it as the number of characters × 2, which is the size in UTF-16. The JVM stores these strings more compactly, so the memory they really hold is smaller than this figure. Keep that in mind when you use the number.

Write the budget in `$PERF/lab4-work/results.md` (section 2):

```
memory held at once = concurrent users x memory per response
with 20 users:        20 x 40 MB = 800 MB      (using the nominal figure)
heap in this test:   256 MB, 512 MB, 1024 MB
```

**Predict before you run anything.** Which heap sizes will fail with 20 users, and why? Write the prediction in your results file.

After Step 5 you will test this prediction. Some of you will find that the nominal budget is wrong for one of the heap sizes. That is the point of the step: the budget is a starting estimate to be checked, not a result.

#### Step 3: Read the scenario file

Open `labs/lab4/lab4-report.js`. It is complete, so you do not need to write any code. Read it, and check three things:

1. **The scenario** is a closed model: `constant-vus` with `vus: VUS` and `duration: DURATION`. Each user waits for a response before it sends the next one. Ask yourself: when GC slows the server, what happens to the arrival rate?
2. **The thresholds** are `http_req_failed` under 1%, and p95 of the `report` scenario under 1000 ms. The k6 exit code is 99 when either fails.
3. **The request** is `GET /api/report?rows=ROWS`, with a check that the status is 200.

The scenario sets the load. The heap and the collector are set on the server, by `restart-jvm.sh`, and never in this file.

#### Step 4: Quick check

In Terminal 2:

```bash
cd "$PERF/labs/lab4"
k6 run -e VUS=5 -e DURATION=10s lab4-report.js
```

Expect `checks_failed` 0% and `http_req_failed` 0%. At 1 GB this run is quick and should not fail. If it does, check the restart output from Step 1 and the app log (`$PERF/lab4-work/app-g1-1g.log`).

#### Step 5: Run the heap sweep (G1 collector)

For each heap size, restart the instance in Terminal 1, run the same load in Terminal 2, and summarise the GC log. Use 20 users for 30 seconds each time.

**256 MB** (Terminal 1, then Terminal 2):

```bash
"$PERF/labs/lab4/restart-jvm.sh" "-Xmx256m -XX:+UseG1GC" g1-256m
cd "$PERF/labs/lab4" && k6 run -e VUS=20 -e DURATION=30s -e ROWS=20000 lab4-report.js | tee $PERF/lab4-work/g1-256m-k6.txt
"$PERF/labs/lab4/summarize-gc.sh" "$PERF/lab4-work/gc-g1-256m.log"
grep -c OutOfMemoryError "$PERF/lab4-work/app-g1-256m.log"
```

**512 MB:**

```bash
"$PERF/labs/lab4/restart-jvm.sh" "-Xmx512m -XX:+UseG1GC" g1-512m
cd "$PERF/labs/lab4" && k6 run -e VUS=20 -e DURATION=30s -e ROWS=20000 lab4-report.js | tee $PERF/lab4-work/g1-512m-k6.txt
"$PERF/labs/lab4/summarize-gc.sh" "$PERF/lab4-work/gc-g1-512m.log"
grep -c OutOfMemoryError "$PERF/lab4-work/app-g1-512m.log"
```

**1024 MB:**

```bash
"$PERF/labs/lab4/restart-jvm.sh" "-Xmx1g -XX:+UseG1GC" g1-1g-r1
cd "$PERF/labs/lab4" && k6 run -e VUS=20 -e DURATION=30s -e ROWS=20000 lab4-report.js | tee $PERF/lab4-work/g1-1g-r1-k6.txt
"$PERF/labs/lab4/summarize-gc.sh" "$PERF/lab4-work/gc-g1-1g-r1.log"
```

The 1 GB run is named `g1-1g-r1` because the same configuration is repeated in Step 7.

**Quote the paths.** The summary script needs the full path to the GC log. Wrap the path in quotes, as shown.

**What the summary prints.** The number of pauses by type, the mean and maximum pause, the window it used, and the share of the window that was paused. The window starts after start-up seeding, so seeding is excluded.

For each run, record in `results.md`:
- number of young and full pauses,
- mean and maximum pause,
- share of the window paused,
- k6: throughput, p95, p99 and the failed-request rate (`http_req_failed`).

**If the 256 MB run fails:** exit code 99 is expected. It means a threshold failed, and at 256 MB the failure is the result, not a script error. Look for `OutOfMemoryError` in the app log (the `grep -c` line above). Record the failure rate.

#### Step 6: Compare the collectors at 1 GB

In Terminal 1:

```bash
"$PERF/labs/lab4/restart-jvm.sh" "-Xmx1g -XX:+UseParallelGC" par-1g-r1
```

In Terminal 2:

```bash
cd "$PERF/labs/lab4" && k6 run -e VUS=20 -e DURATION=30s -e ROWS=20000 lab4-report.js | tee $PERF/lab4-work/par-1g-r1-k6.txt
"$PERF/labs/lab4/summarize-gc.sh" "$PERF/lab4-work/gc-par-1g-r1.log"
```

Compare with your G1 run at 1 GB from Step 5. Look at:
- the number of pauses, and their mean and maximum length,
- throughput, and p95 and p99.

**Predict first:** which collector has more pauses? Which has longer pauses? Which has the better p95? Write your prediction, then compare.

#### Step 7: Repeat the 1 GB runs

One run is not enough to compare collectors. You have one G1 run (`g1-1g-r1`) and one Parallel run (`par-1g-r1`). Run **two more of each**, in this order: G1, Parallel, G1, Parallel.

Terminal 1 and Terminal 2, for each run:

```bash
# G1, run 2
"$PERF/labs/lab4/restart-jvm.sh" "-Xmx1g -XX:+UseG1GC" g1-1g-r2
cd "$PERF/labs/lab4" && k6 run -e VUS=20 -e DURATION=30s -e ROWS=20000 lab4-report.js | tee $PERF/lab4-work/g1-1g-r2-k6.txt
"$PERF/labs/lab4/summarize-gc.sh" "$PERF/lab4-work/gc-g1-1g-r2.log"

# Parallel, run 2
"$PERF/labs/lab4/restart-jvm.sh" "-Xmx1g -XX:+UseParallelGC" par-1g-r2
cd "$PERF/labs/lab4" && k6 run -e VUS=20 -e DURATION=30s -e ROWS=20000 lab4-report.js | tee $PERF/lab4-work/par-1g-r2-k6.txt
"$PERF/labs/lab4/summarize-gc.sh" "$PERF/lab4-work/gc-par-1g-r2.log"

# G1, run 3
"$PERF/labs/lab4/restart-jvm.sh" "-Xmx1g -XX:+UseG1GC" g1-1g-r3
cd "$PERF/labs/lab4" && k6 run -e VUS=20 -e DURATION=30s -e ROWS=20000 lab4-report.js | tee $PERF/lab4-work/g1-1g-r3-k6.txt
"$PERF/labs/lab4/summarize-gc.sh" "$PERF/lab4-work/gc-g1-1g-r3.log"

# Parallel, run 3
"$PERF/labs/lab4/restart-jvm.sh" "-Xmx1g -XX:+UseParallelGC" par-1g-r3
cd "$PERF/labs/lab4" && k6 run -e VUS=20 -e DURATION=30s -e ROWS=20000 lab4-report.js | tee $PERF/lab4-work/par-1g-r3-k6.txt
"$PERF/labs/lab4/summarize-gc.sh" "$PERF/lab4-work/gc-par-1g-r3.log"
```

Keep the same settings in every run. Change nothing between them.

Use the **median** of the three runs for each collector in your results table. The results template has a per-run table for this.

#### Step 8: Read the GC log by hand

Open the G1 log for one 1 GB run and pick five pause lines from the middle of the run:

```bash
grep "Pause" "$PERF/lab4-work/gc-g1-1g-r1.log" | sed -n '200,204p'
```

For each line, write in `results.md`:
1. The pause type (Young or Full) and its cause, from the text in brackets.
2. The memory before and after the pause, and how much was freed.
3. The pause time at the end of the line.

Then answer: if the pause time is about the same for every line, what does that suggest about the work the collector does at each pause?

Useful things to look for:
- `Pause Young (Normal)` is the usual young collection.
- `Pause Young (Concurrent Start)` and `Pause Young (Mixed)` are G1 steps that free older regions. Both are common in this lab.
- `Pause Full (G1 Compaction Pause)` is the full-pause case. Count how many there are.
