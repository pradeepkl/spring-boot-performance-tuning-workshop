# Lab 4: JVM Heap and Garbage Collection

**Duration:** about 90 minutes, working alone
**Works with:** `perf-app` (main instance on port 8080), k6, a terminal
**Builds on:** Labs 1 to 3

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

Read these before Step 1. Each term is used in the steps and in the questions.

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
│   ├── restart-jvm.sh             <- restarts the main instance with JVM options and GC logging
│   ├── summarize-gc.sh            <- summarises a GC log: pauses, mean, max, share of the window
│   ├── starter/
│   │   └── lab4-report.js         <- YOUR file: complete the TODOs
│   ├── solution/
│   │   └── lab4-report.js         <- reference answer (facilitator; do not open first)
│   └── templates/
│       └── results.md             <- copy to ~/lab4-work/results.md
└── src/main/java/com/training/perf/
    └── load/ReportController.java <- /api/report: builds rows of about 1 KB each
```

Work in a copy, and keep all logs in `~/lab4-work/`:

```bash
mkdir -p ~/lab4-work && cp labs/lab4/starter/lab4-report.js ~/lab4-work/
cp labs/lab4/templates/results.md ~/lab4-work/
```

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

---

## 6. Prerequisites

Check each item before you start:

```bash
java -version                     # expect: openjdk version "21..."
k6 version                        # expect: k6 v2.x
lsof -nP -iTCP:8080 -sTCP:LISTEN  # expect no output: port 8080 must be free
```

- **k6** must be installed. The install steps are in the Lab 1 guide, section 5.
- **Port 8080** must be free. Stop any other perf-app before you start.
- The scripts write their logs to `~/lab4-work/`. You do not need port 8081.

Build the app once:

```bash
export PERF=/full/path/to/perf-app       # the folder that holds pom.xml
cd "$PERF" && ./mvnw clean package
```

Expect `BUILD SUCCESS`.

---

## 7. Terminal map

| Terminal | Job | Stays open for |
|---|---|---|
| 1 | Restarts of the main instance (`restart-jvm.sh`) | Each configuration |
| 2 | k6 runs and `summarize-gc.sh` | The whole lab |
| 3 (optional) | Monitor: `$PERF/labs/lab1/monitor.sh ~/lab4-work/monitor.csv` | The whole lab |

Set `PERF` in every terminal you use:

```bash
export PERF=/full/path/to/perf-app
```

Each restart stops the running instance first. The monitor will show `NA` for about 10 seconds during a restart. That is normal.

---

## 8. Step-by-step procedure

### Step 1: Start with a known-good configuration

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
head -3 ~/lab4-work/gc-g1-1g.log
```

The third line should show `Using G1`.

**Run names.** The second argument to `restart-jvm.sh` is a run name. It names the GC log (`gc-<run>.log`), the app log (`app-<run>.log`) and the start marker. Use a different name for every run, so no log is overwritten.

### Step 2: Calculate the memory budget before you test

Each `/api/report?rows=20000` response is built in memory before it is sent. Its size is reported in the response as `approxBytes`.

Run this once in Terminal 2:

```bash
curl -s "localhost:8080/api/report?rows=20000"; echo
```

The `approxBytes` value is about **40 MB**. Note that this figure is **nominal**: the controller computes it as the number of characters × 2, which is the size in UTF-16. The JVM stores these strings more compactly, so the memory they really hold is smaller than this figure. Keep that in mind when you use the number.

Write the budget in `~/lab4-work/results.md` (section 2):

```
memory held at once = concurrent users x memory per response
with 20 users:        20 x 40 MB = 800 MB      (using the nominal figure)
heap in this test:   256 MB, 512 MB, 1024 MB
```

**Predict before you run anything.** Which heap sizes will fail with 20 users, and why? Write the prediction in your results file.

After Step 5 you will test this prediction. Some of you will find that the nominal budget is wrong for one of the heap sizes. That is the point of the step: the budget is a starting estimate to be checked, not a result.

### Step 3: Complete the TODOs

Open `~/lab4-work/lab4-report.js`. Four TODOs:

| TODO | What you write |
|---|---|
| 1 | A scenario named `report`: executor `constant-vus`, `vus: VUS`, `duration: DURATION`. Answer the question in the comment. |
| 2 | Thresholds: `http_req_failed` under 1%, and `p(95)` of the `report` scenario under 1000 ms |
| 3 | Add `p(99)` to `summaryTrendStats` (keep `avg`, `med`, `p(95)` and `max`) |
| 4 | GET `/api/report?rows=ROWS`, and a check that the status is 200. Answer the question in the comment. |

**Do not open `solution/lab4-report.js` until you have tried each TODO.**

### Step 4: Quick check

In Terminal 2:

```bash
cd ~/lab4-work
k6 run -e VUS=5 -e DURATION=10s lab4-report.js
```

Expect `checks_failed` 0% and `http_req_failed` 0%. At 1 GB this run is quick and should not fail. If it does, check your code (TODO 4) and the restart output from Step 1.

### Step 5: Run the heap sweep (G1 collector)

For each heap size, restart the instance in Terminal 1, run the same load in Terminal 2, and summarise the GC log. Use 20 users for 30 seconds each time.

**256 MB** (Terminal 1, then Terminal 2):

```bash
"$PERF/labs/lab4/restart-jvm.sh" "-Xmx256m -XX:+UseG1GC" g1-256m
cd ~/lab4-work && k6 run -e VUS=20 -e DURATION=30s -e ROWS=20000 lab4-report.js | tee g1-256m-k6.txt
"$PERF/labs/lab4/summarize-gc.sh" "$HOME/lab4-work/gc-g1-256m.log"
grep -c OutOfMemoryError "$HOME/lab4-work/app-g1-256m.log"
```

**512 MB:**

```bash
"$PERF/labs/lab4/restart-jvm.sh" "-Xmx512m -XX:+UseG1GC" g1-512m
cd ~/lab4-work && k6 run -e VUS=20 -e DURATION=30s -e ROWS=20000 lab4-report.js | tee g1-512m-k6.txt
"$PERF/labs/lab4/summarize-gc.sh" "$HOME/lab4-work/gc-g1-512m.log"
grep -c OutOfMemoryError "$HOME/lab4-work/app-g1-512m.log"
```

**1024 MB:**

```bash
"$PERF/labs/lab4/restart-jvm.sh" "-Xmx1g -XX:+UseG1GC" g1-1g-r1
cd ~/lab4-work && k6 run -e VUS=20 -e DURATION=30s -e ROWS=20000 lab4-report.js | tee g1-1g-r1-k6.txt
"$PERF/labs/lab4/summarize-gc.sh" "$HOME/lab4-work/gc-g1-1g-r1.log"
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

### Step 6: Compare the collectors at 1 GB

In Terminal 1:

```bash
"$PERF/labs/lab4/restart-jvm.sh" "-Xmx1g -XX:+UseParallelGC" par-1g-r1
```

In Terminal 2:

```bash
cd ~/lab4-work && k6 run -e VUS=20 -e DURATION=30s -e ROWS=20000 lab4-report.js | tee par-1g-r1-k6.txt
"$PERF/labs/lab4/summarize-gc.sh" "$HOME/lab4-work/gc-par-1g-r1.log"
```

Compare with your G1 run at 1 GB from Step 5. Look at:
- the number of pauses, and their mean and maximum length,
- throughput, and p95 and p99.

**Predict first:** which collector has more pauses? Which has longer pauses? Which has the better p95? Write your prediction, then compare.

### Step 7: Repeat the 1 GB runs

One run is not enough to compare collectors. You have one G1 run (`g1-1g-r1`) and one Parallel run (`par-1g-r1`). Run **two more of each**, in this order: G1, Parallel, G1, Parallel.

Terminal 1 and Terminal 2, for each run:

```bash
# G1, run 2
"$PERF/labs/lab4/restart-jvm.sh" "-Xmx1g -XX:+UseG1GC" g1-1g-r2
cd ~/lab4-work && k6 run -e VUS=20 -e DURATION=30s -e ROWS=20000 lab4-report.js | tee g1-1g-r2-k6.txt
"$PERF/labs/lab4/summarize-gc.sh" "$HOME/lab4-work/gc-g1-1g-r2.log"

# Parallel, run 2
"$PERF/labs/lab4/restart-jvm.sh" "-Xmx1g -XX:+UseParallelGC" par-1g-r2
cd ~/lab4-work && k6 run -e VUS=20 -e DURATION=30s -e ROWS=20000 lab4-report.js | tee par-1g-r2-k6.txt
"$PERF/labs/lab4/summarize-gc.sh" "$HOME/lab4-work/gc-par-1g-r2.log"

# G1, run 3
"$PERF/labs/lab4/restart-jvm.sh" "-Xmx1g -XX:+UseG1GC" g1-1g-r3
cd ~/lab4-work && k6 run -e VUS=20 -e DURATION=30s -e ROWS=20000 lab4-report.js | tee g1-1g-r3-k6.txt
"$PERF/labs/lab4/summarize-gc.sh" "$HOME/lab4-work/gc-g1-1g-r3.log"

# Parallel, run 3
"$PERF/labs/lab4/restart-jvm.sh" "-Xmx1g -XX:+UseParallelGC" par-1g-r3
cd ~/lab4-work && k6 run -e VUS=20 -e DURATION=30s -e ROWS=20000 lab4-report.js | tee par-1g-r3-k6.txt
"$PERF/labs/lab4/summarize-gc.sh" "$HOME/lab4-work/gc-par-1g-r3.log"
```

Keep the same settings in every run. Change nothing between them.

Use the **median** of the three runs for each collector in your results table. The results template has a per-run table for this.

### Step 8: Read the GC log by hand

Open the G1 log for one 1 GB run and pick five pause lines from the middle of the run:

```bash
grep "Pause" "$HOME/lab4-work/gc-g1-1g-r1.log" | sed -n '200,204p'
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

### Step 9: Fill in the results table

Copy the table in `~/lab4-work/results.md` (section 3) and fill it in from your GC summaries and k6 output. Use the median row for each 1 GB collector.

### Step 10: Explain what you saw

Write a short explanation in `results.md` for each of these:

1. **256 MB:** why did requests fail? How well did your budget from Step 2 predict it?
2. **512 MB and 1 GB (G1):** the share of time paused falls as the heap grows. Does it reach zero? What is still costing time?
3. **Parallel vs G1:** which had the better p95? Why can fewer, longer pauses lead to a better p95 than many short ones?
4. **Your recommendation:** if this service had a p99 target of 500 ms, which configuration would you pick? What would you still want to measure before putting it in production?

---

## 9. Reflection questions

1. A colleague says "GC is 60% of the time, so the collector is the problem". What would you check before agreeing?
2. Why does `/api/report` cause so much GC work, compared with `/api/slow` in Lab 3? What is different about the objects it creates?
3. The start-up seeding creates GC activity. Why must it be excluded from the test window?
4. If you could change only one thing to reduce GC share without adding heap, what would it be? (Hint: look at `ReportController`.)

---

## 10. Stretch goals (optional)

- **Smaller responses:** run with `-e ROWS=5000` at 512 MB. Does the failure point move? Predict first, then test.
- **More users at 1 GB:** run with `-e VUS=40`. Find the number of users where p95 passes 1000 ms.
- **Fixed heap:** run with `-Xms1g -Xmx1g`. Does start-up or the GC share change? Explain why.
- **Allocation rate:** from the G1 log, estimate MB allocated per second: the "before" value at one pause minus the "after" value at the previous pause, divided by the time between them. Compare with your budget from Step 2.

---

## 11. Done when

- [ ] You wrote the memory budget and your prediction before running (Step 2)
- [ ] You have a GC summary and a k6 result for each of the four configurations
- [ ] The 1 GB comparison has three runs per collector, with the median reported
- [ ] You have read five GC log lines by hand and explained them
- [ ] The results table is complete, and each question in Step 10 is answered
- [ ] You can explain when a failure is a heap problem (OutOfMemoryError) and when it is not

---

## 12. Troubleshooting

| Symptom | Likely cause | What to do |
|---|---|---|
| `did not reach 'Seeded'` | Start-up failed, often because the heap is too small | Check `~/lab4-work/app-<run>.log`. Use `-Xmx1g` and retry. |
| `summarize-gc.sh` prints `No pauses found` | Wrong log file, or the run was too short | Check the file name (`gc-<run>.log`) and that the restart succeeded |
| `run: no such file or directory` from `summarize-gc.sh` | The path was typed without quotes, or the script was called with a `~` inside quotes | Use the full quoted path: `"$HOME/lab4-work/gc-<run>.log"` |
| Share of window paused over 90% | Heap far too small for the load, or the run includes an out-of-memory failure | Check for `OutOfMemoryError`, then compare with Step 2 |
| k6 exits with code 99 | A threshold failed | Expected at 256 MB, where requests fail. At 512 MB or 1 GB, check the `✗` line before continuing |
| k6 reports failures at 1 GB | Another process is using memory, or too many users | Close other apps, repeat the run, and note it in `results.md` |
| Summary window looks odd (starts or ends early) | The restart did not write its start marker | Rerun the restart step and check `~/lab4-work/start-<run>.txt` |
| `restart-jvm.sh` says `Build first` | No jar | Run `./mvnw clean package` from `$PERF` |
| Parallel and G1 look identical | The same flag was used in both runs | Check the restart output line names the collector you meant |
| Monitor shows `NA` for about 10 seconds | The restart stopped the instance | Normal. Wait for `Main instance ready`, then continue |

---

## 13. Next step

Lab 5 asks you to diagnose an application with three planted problems, using the profiling and diagnosis tools. Keep `results.md` open: Lab 5 uses the same method.

---

## 14. Trainer notes

**Timing.** About 90 minutes. Each configuration takes about one minute (restart, 30-second run, summary). The seven 1 GB runs in Step 7 take about seven minutes, so use that time to talk through the GC logs.

**What to expect (verified on a laptop, Java 21, G1 and Parallel).** These are the numbers from a full run of this guide. Participants' numbers will be close on similar hardware, but not identical.

| Configuration | Failed requests | Throughput (req/s) | p95 | p99 | Pauses (young / full) | Mean pause | Max pause | Share paused |
|---|---|---|---|---|---|---|---|---|
| G1, 256 MB | 43% (126 of 294) | 4.9 | 2.66 s | 2.90 s | 521 / 402 | 23.5 ms | 87.5 ms | 90.1% |
| G1, 512 MB | 0% | 85.7 | 407 ms | 506 ms | 1,308 / 180 | 15.1 ms | 84.5 ms | 74.5% |
| G1, 1 GB (median of 3) | 0% | 101.2 | 350 ms | 459 ms | 1,073 / 77 | 16.1 ms | 84.1 ms | 61.1% |
| Parallel, 1 GB (median of 3) | 0% | 112.4 | 308 ms | 384 ms | 511 / 99 | 36.3 ms | 109.3 ms | 70.5% |

The G1 and Parallel rows are medians of three runs each. The G1 runs ranged from 99 to 101 req/s, and the Parallel runs from 111 to 113 req/s. The 256 MB run had 258 `OutOfMemoryError` lines in its app log.

**Point to make about the budget.** With the nominal figure of 40 MB per response, 20 users need 800 MB. That predicts failure at both 256 MB and 512 MB. In the verification run only 256 MB failed. Two things explain this. First, `approxBytes` counts characters × 2, but the JVM stores these strings as one byte per character, so each response holds roughly half that figure. A second possible cause is that not every response is live at the same moment, so the peak is below 20 × the per-response size. I have not measured this. Ask participants to find which assumption is wrong, rather than telling them.

**Points to draw out in discussion.**
- Parallel had the better p95 and throughput, but a larger share of time paused (70% against 61%). G1's pauses are shorter and more frequent, so each request is less likely to wait a long time. Parallel's pauses are longer but fewer. Share of time paused is not the same as latency.
- At 512 MB, GC share is still 74%. The heap is large enough to avoid failures, but the collector is still working hard. More heap reduces the work; it does not remove it.
- For a 500 ms p99 target: G1 at 512 MB narrowly misses (p99 506 ms), while G1 at 1 GB and Parallel at 1 GB both pass. The recommendation should include a margin, and the runs should be repeated before production.
- Discuss reflection question 4 with the `ReportController` code. Reducing the size of each response (fewer rows, smaller strings) reduces allocation, and that is a code fix, not a configuration fix.

**Gaps still open.**
- The Step 2 budget is still a nominal estimate. Asking participants to measure the live size of one response (for example with a heap histogram from `jcmd` during a run) would make the budget more accurate. That is not in the guide yet.
- Heap sizes in this lab were tested on one machine. Results will differ on a machine with more or less memory.
