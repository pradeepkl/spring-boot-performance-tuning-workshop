# Lab 2: Find Where the Request Waits

**Duration:** about 75 minutes, working alone
**Works with:** `perf-app` (main instance on port 8080 and downstream instance on port 8081), k6, `jcmd`, a terminal
**Builds on:** Lab 1 (your baseline table)

---

## 1. Objective

Given two slow endpoints, find **where the time goes** and **which resource is waiting**, using evidence from the monitor, k6 and thread dumps, not guesses.

You will run two scenarios with the same load:

- **Scenario A, thread wait:** the server thread sleeps for each request (`/api/slow`).
- **Scenario B, I/O bound:** the server thread calls a downstream service three times, one after another (`/api/io`).

Both are slow. Both show low CPU. The fix for each is different, and you will see why.

---

## 2. What you will learn

By the end of this lab you should be able to:

1. Take **thread dumps** during a load test with `jcmd` and read a thread's **state**, its **top frame** and its **first application frame**.
2. Tell a thread that is **waiting on I/O** from one that is **sleeping** or **blocked on a lock**, and say which one the dump shows.
3. Recognise the **low CPU, high latency, busy threads** pattern, and explain why it is not an idle system.
4. Check your measurements with **Little's law** (concurrency = throughput x latency).
5. Predict the effect of changing one parameter (wait time, number of downstream calls) and test the prediction.
6. Write a **diagnosis** in four parts: symptom, evidence, where the time goes, and what would and would not help.

---

## 3. Files you will use

```
perf-app/
├── labs/lab1/monitor.sh                 <- from Lab 1: CPU, busy threads, heap every 2 s
├── labs/lab2/
│   ├── LAB2-GUIDE.md                    <- this guide
│   ├── capture-dumps.sh                 <- takes N thread dumps from one instance
│   ├── summarize-dumps.sh               <- counts state, top frame and app frame per dump
│   └── starter/
│       └── lab2-scenarios.js            <- YOUR file: complete the TODOs
├── load/
│   └── lab1-scenarios.js                <- reference answer (the complete scenario file)
└── src/main/java/com/training/perf/
    ├── load/SlowController.java         <- /api/slow: Thread.sleep
    ├── io/IoController.java             <- /api/io: sequential calls to the downstream
    └── io/DownstreamConfig.java         <- the HTTP client, with timeouts
```

Work in a copy:

```bash
mkdir -p ~/lab2-work && cp labs/lab2/starter/lab2-scenarios.js ~/lab2-work/
```

Your dumps, CSV and results go in `~/lab2-work/`.

---

## 4. Key classes and settings

| Item | Where | What it does in this lab |
|---|---|---|
| `SlowController.slow` | `load/SlowController.java` | Sleeps for `delayMs` on the worker thread. The thread is held and does nothing else. |
| `IoController.io` | `io/IoController.java` | Loops `calls` times. Each loop calls the downstream and waits for the reply. Returns the total time slept downstream. |
| `DownstreamConfig` | `io/DownstreamConfig.java` | Builds the HTTP client used by `IoController`, with explicit connect and read timeouts. |
| `app.downstream.url` | `application.properties` | Points the main instance at the downstream on port 8081 |
| `app.downstream.read-timeout` | `application.properties` | 5 s. A slow downstream call longer than this fails with an error. |
| `server.tomcat.threads.max` | `application.properties` | 200 worker threads. The busy-thread gauge is measured against this. |
| `jcmd <pid> Thread.print` | JDK tool | Prints every thread's state and stack. This is your main evidence in this lab. |

**Reading a thread dump line by line:**

```
"http-nio-8080-exec-1" #43 ... waiting on condition
   java.lang.Thread.State: WAITING (parking)        <- the state
	at jdk.internal.misc.Unsafe.park(...)           <- the top frame: where the JVM is
	at java.util.concurrent.CompletableFuture...    <- JDK frames
	at com.training.perf.io.IoController.io(...)    <- the first application frame: our code
```

---

## 5. Prerequisites

Check each item before you start:

```bash
java -version                     # openjdk 21
k6 version                        # k6 v2.x (or ~/bin/k6 version)
jcmd -h | head -1                 # the JDK tool must be on the PATH
curl -s localhost:8080/actuator/health | head -c 60; echo
curl -s localhost:8081/actuator/health | head -c 60; echo
```

Both health checks must print `{"status":"UP"...`. If the port-8081 check fails, the downstream instance is not running. Start it first (see Step 1).

**Ports 8080 and 8081 must be free before you start.** Check nothing else is listening:

```bash
lsof -nP -iTCP:8080 -iTCP:8081 -sTCP:LISTEN     # macOS / Linux: expect no output
```

If a process from an earlier lab is still running, stop it first. Two perf-app instances on the same ports will make the results meaningless.

**k6** must be installed. Install steps are in the Lab 1 guide, section 5.

**Free up the terminals.** This lab uses up to five terminals. The map is in section 6.

---

## 6. Step-by-step procedure

### Terminal map

Use the same terminal for the same job every time. Changing terminals is the most common cause of a lost monitor or a dump taken at the wrong moment.

| Terminal | Job | Stays open for |
|---|---|---|
| 1 | Main instance (port 8080) | The whole lab |
| 2 | Downstream instance (port 8081) | The whole lab |
| 3 | Monitor (`monitor.sh`) | The whole lab |
| 4 | Checks, k6 runs, summaries | Each step |
| 5 | Thread dumps (`capture-dumps.sh`) | Only while a dump is being taken |

### Shortcut: run the scenarios with the script

Once both instances are running (Step 1), your TODOs are complete (Step 4) and Lab 1 is done, one script runs the checks, the quick check, the control, both scenarios, the thread dumps and the monitor. It then writes the comparison against your Lab 1 baseline. Steps 6 to 9 below describe the same work step by step, so read them to understand what the script does. Step 10 (the diagnosis) is still yours to write.

**Before you start, check these:**
- Both instances are running: port 8080 (main) and port 8081 (downstream), and both logs show `Seeded 10000 orders`.
- Your TODOs are complete in `lab2-work/lab2-scenarios.js`. The script copies the starter file only if that file is missing, so it never overwrites your work.
- `lab1-work/baseline.md` exists. The comparison reads its mean column.
- No other load is running on this machine.

**Run it from the `perf-app` folder:**

```bash
cd perf-app
./labs/lab2/run-scenarios.sh
```

It takes about 3 minutes. Leave the terminal open. You'll see a line for each step. If a check fails, the script stops and names the file to look at, for example `results/quick-io_bound.txt`. Fix the file and run the script again.

**What it saves:**
- `lab2-work/comparison.md`: the comparison table (Lab 1 baseline, control at 50 users, thread_wait and io_bound), with the reflection questions for you to answer.
- `lab2-work/results/`: the k6 output for each run, the quick checks, the monitor CSV for each run (`monitor-<name>.csv`), the thread dumps in `dumps-thread_wait/` and `dumps-io_bound/` (with `main/` and `downstream/` folders), and `exit-codes.txt`.

**View the comparison when the script finishes:**

```bash
cat lab2-work/comparison.md
```

Or use `less lab2-work/comparison.md` (press `q` to quit).

### Step 1: Start both instances

Build once:

```bash
cd perf-app
./mvnw clean package
```

Open **Terminal 1** for the main instance:

```bash
java -jar target/perf-app-0.0.1-SNAPSHOT.jar
```

Open **Terminal 2** for the downstream instance:

```bash
java -jar target/perf-app-0.0.1-SNAPSHOT.jar --server.port=8081
```

Wait for `Seeded 10000 orders` in **both** terminals.

### Step 2: Check the endpoints

In **Terminal 4**:

```bash
curl -s "localhost:8080/api/slow?delayMs=200"
curl -s "localhost:8080/api/io?calls=3&delayMs=100"
```

Expected: `{"sleptMs":200}` and `{"calls":3,"downstreamSleptMs":300}`.

### Step 3: Start the monitor

In **Terminal 3**, from the `perf-app` folder:

```bash
./labs/lab1/monitor.sh ~/lab2-work/monitor.csv
```

Leave it running. It writes one row every two seconds for the whole lab. Each row gives CPU, busy threads and heap.

### Step 4: Complete the TODOs

Open `~/lab2-work/lab2-scenarios.js`. The file's header points to a reference answer at `load/lab1-scenarios.js`. **Do not open it until you have tried each TODO yourself.** It is the complete answer, and opening it first removes the reasoning this lab is for.

There are five TODOs:

| TODO | What you write |
|---|---|
| 1 | `scenarios`: one entry for the chosen `SCENARIO`, with executor `constant-vus`, the right `exec` name, `VUS` and `DURATION` |
| 2 | `thresholds` for the same scenario name: error rate under 1% and p(95) under 1000 ms |
| 3 | `threadWait`: GET `/api/slow`, check the status is 200 |
| 4 | `ioBound`: GET `/api/io`, check the status is 200 |
| 5 | `ioBound`: a second check that `downstreamSleptMs` equals `IO_CALLS * IO_DELAY_MS` |

**TODO 1 example (shape only).** This shows the structure of a `scenarios` entry for a different, imaginary scenario called `health_probe`. Do not copy it: your entry must use `thread_wait` or `io_bound`, with the exec name from the table above.

```js
scenarios: {
  health_probe: {            // the key is the scenario name; TODO 2 uses the same name
    executor: 'constant-vus', // fixed number of virtual users for a fixed time
    exec: 'healthProbe',      // the exported function k6 calls for each iteration
    vus: 5,
    duration: '10s',
  },
},
```

If you use `SCENARIO` to pick the key, the key is a variable, so write `[SCENARIO]: { ... }`. Use a lookup object for `exec`, for example `const EXEC = { thread_wait: 'threadWait', io_bound: 'ioBound' };`.

Answer the questions written in the comments as you go.

### Step 5: Quick check

Before the real runs, check that both scenarios work with a short duration. Use Terminal 4:

```bash
cd ~/lab2-work
k6 run -e SCENARIO=thread_wait -e DURATION=5s -e VUS=2 lab2-scenarios.js
k6 run -e SCENARIO=io_bound    -e DURATION=5s -e VUS=2 lab2-scenarios.js
```

Both must finish with the checks passing. Fix the file and repeat if they do not.

### Step 6: Scenario A, thread wait

Run the scenario with 50 users for 30 seconds. Start k6 in Terminal 4:

```bash
cd ~/lab2-work
k6 run -e SCENARIO=thread_wait -e VUS=50 -e DURATION=30s lab2-scenarios.js | tee thread_wait-k6.txt
```

**While it runs** (about 8 seconds after you start k6), take three dumps from the main instance, six seconds apart. Use Terminal 5:

```bash
cd perf-app
./labs/lab2/capture-dumps.sh main 3 6 ~/lab2-work/thread_wait
```

Summarise each dump:

```bash
for f in ~/lab2-work/thread_wait/dump-*.txt; do
  echo "== $f"; ./labs/lab2/summarize-dumps.sh "$f" | head -3
done
```

Each line of the summary is: **count | state | top frame | first application frame**. The most common line is the one you report.

Record the three dumps in your results table (Step 8).

### Step 7: Scenario B, I/O bound

Same load, different scenario:

```bash
k6 run -e SCENARIO=io_bound -e VUS=50 -e DURATION=30s lab2-scenarios.js | tee io_bound-k6.txt
```

Capture **both** instances during the run, about 8 seconds after you start k6:

```bash
./labs/lab2/capture-dumps.sh main       3 6 ~/lab2-work/io_bound/main
./labs/lab2/capture-dumps.sh downstream 1 1 ~/lab2-work/io_bound/downstream
```

Summarise:

```bash
./labs/lab2/summarize-dumps.sh ~/lab2-work/io_bound/main/dump-2.txt | head -3
./labs/lab2/summarize-dumps.sh ~/lab2-work/io_bound/downstream/dump-1.txt | head -3
```

**Compare the two.** The main instance's worker threads should be waiting on something inside `IoController`. The downstream instance's threads should be sleeping inside `SlowController`. Both are the same kind of wait, one step apart.

### Step 8: Fill in the results table

Copy the results template into your work folder:

```bash
cp labs/lab2/templates/results.md ~/lab2-work/results.md
```

Then fill in the table below from your k6 summaries, your monitor CSV (steady-state window only) and your dump summaries:

| Measure | thread_wait | io_bound |
|---|---|---|
| Throughput (req/s) from k6 | | |
| p95 response time (ms) | | |
| Mean steady-state CPU (`process_cpu` from monitor) | | |
| Mean steady-state busy threads (from monitor) | | |
| Dump: most common state | | |
| Dump: top frame (JVM location) | | |
| Dump: first application frame | | |
| Downstream dump: state and frame | n/a | |

### Step 9: Check with Little's law

For each scenario, compute:

```
predicted throughput = VUS / mean response time (seconds)
```

Use the **mean** response time from k6 (`http_req_duration avg`). Compare with the measured throughput. The two should agree within about 5%. If they do not, something else is limiting the test. Write down what you think it is.

### Step 10: Write a diagnosis for each scenario

Use the four-part template in `results.md`:

| Part | What to write |
|---|---|
| Symptom | The user's experience in plain words (for example, "p95 is about 300 ms at 50 users") |
| Evidence | Two or three numbers from the monitor, k6 and the dumps |
| Where the time goes | The application frame and the wait it represents, in one sentence |
| Would help / would not help | One fix that should help, one that would not, each with a reason |

For example, "Adding CPU cores would not help thread wait, because the threads are sleeping, not computing" is a valid "would not help" line.

### Step 11: Predict, then test one change

Predict first, then run and compare. Use the same load (50 users, 30 s) each time.

| Change | Prediction (write it down first) | Command |
|---|---|---|
| thread_wait with a 400 ms delay | Throughput about halves | `k6 run -e SCENARIO=thread_wait -e DELAY_MS=400 -e VUS=50 -e DURATION=30s lab2-scenarios.js` |
| io_bound with 6 downstream calls | Throughput about halves; p95 about doubles | `k6 run -e SCENARIO=io_bound -e IO_CALLS=6 -e VUS=50 -e DURATION=30s lab2-scenarios.js` |

Write the actual result beside each prediction. If it differs, explain why.

---

## 7. Reflection questions

Answer these in `results.md`:

1. Both scenarios show low CPU. Why is that **not** evidence that the server is idle?
2. In io_bound, why do you see the same kind of wait in two places (main and downstream)? What would the main instance's dump look like if the downstream were not running?
3. Little's law predicted the throughput in both scenarios. What would have to be true for it to fail?
4. Which of your two scenarios would respond better to a bigger thread pool? Which would not? Use the dump evidence.
5. The thread dump shows `Unsafe.park` in io_bound but `Thread.sleep` in thread_wait. Both are waits. What is different about what the thread is waiting for?

---

## 8. Stretch goals (optional)

- **Thread pool limit:** stop Terminal 1 (Ctrl+C), restart it with `--server.tomcat.threads.max=20`, and run both scenarios at 100 users. Predict the throughput ceiling first (threads divided by response time). This is the start of Lab 3.
- **Slow downstream:** raise `IO_DELAY_MS` to 300 and compare the io_bound p95 with your prediction.
- **Read timeout:** run `io_bound` with `IO_DELAY_MS=6000`. The downstream call is longer than the 5 s read timeout. What do the k6 checks and the dumps show?

---

## 9. Done when

- [ ] Both scenarios ran with the same load, and the results table is filled in
- [ ] You have three dumps for thread_wait and at least one per instance for io_bound
- [ ] You have checked throughput with Little's law for both scenarios
- [ ] You have written a diagnosis for each scenario, with a "would not help" fix
- [ ] You predicted and tested one change, and recorded the result
- [ ] You have answered the reflection questions

---

## 10. Troubleshooting

| Symptom | Likely cause | What to do |
|---|---|---|
| `No perf-app process found for 'downstream'` | Terminal 2 is not running | Start the downstream instance, wait for `Seeded`, then retry |
| io_bound checks fail, status 500 | Downstream not running, or down | Check Terminal 2; the main instance cannot reach port 8081 |
| k6 error `executor default: function 'default' not found` | TODO 1 not complete, or the `exec` name is wrong | Check the `scenarios` object and the exec names (`threadWait`, `ioBound`) |
| k6 error about the scenario name in a threshold | The threshold key does not match the scenario name | Use the same name for both keys |
| The summary shows `(none)` for the application frame | The dump was taken when the threads were idle | Capture during the steady state, about 8 s after k6 starts |
| Dumps look identical to each other | Normal: steady state is steady | Compare the counts and frames, not the line order |
| Monitor shows `NA` | Metric names differ or endpoint not exposed | Check the Lab 1 troubleshooting section |
| Throughput far below Little's law prediction | Laptop busy, or another bottleneck | Close other apps and repeat; note the difference |

---

## 11. Next step

Lab 3 applies the same method to the Tomcat thread pool. You will set `maxThreads` low, watch the queue grow, and find the point where more threads stop helping. Keep `results.md` open: Lab 3 compares against it.
