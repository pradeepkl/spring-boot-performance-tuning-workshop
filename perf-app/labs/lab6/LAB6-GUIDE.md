# Lab 6: Async Processing and Executor Tuning

**Duration:** about 20 minutes by hand. With the script, about 3 minutes of waiting, then your explanations.
**Works with:** the `labs/lab6` folder, k6, a terminal. No database is needed (the app runs on the default H2 profile).
**Builds on:** Labs 1 to 4, and the async slides (Part 7).

**Two ways to do this lab. Both give the same results record.**
- **Recommended: the script.** Section 7a runs both cases and writes `$PERF/lab6-work/results.md`. You then write the explanations.
- **By hand.** Section 7b gives each step with its commands.

**Work from the `labs/lab6` folder.** Every command in this guide runs from there. The scripts find the rest of the project themselves.

---

## 1. Objective

Find out what an executor's **queue** and **thread limits** do under load. A configuration can look healthy (every request is accepted, no errors) while the work falls further behind with every second. Then see that a bounded queue fails early and visibly, which is easier to fix.

The endpoint `POST /api/async/reports?ms=200` returns `202 Accepted` at once and runs the job on a background executor. Each job takes 200 ms.

You will:

- predict the thread count and queue growth with Little's law,
- run the same load against a broken and a fixed executor,
- read the stats that show the queue, the threads and the completion lag.

---

## 2. What you will learn

- **Pool growth order:** a `ThreadPoolTaskExecutor` starts threads up to **core**, then queues tasks, and only starts threads beyond core when the queue is full. An unbounded queue means the pool never grows past core.
- **Queueing:** if arrivals are faster than the pool's throughput, the queue grows without limit.
- **Completion lag:** the time from submit to finish. It is what a user waits for, even when the request got `202`.
- **Backpressure:** a bounded queue turns overload into a fast `503`, which the caller can see and retry.

---

## 3. Key terms

| Term | Meaning in this lab |
|---|---|
| Core threads | Threads the executor keeps running (`app.async.core-pool-size`). |
| Max threads | The most threads the executor may start (`app.async.max-pool-size`). |
| Queue capacity | How many jobs may wait for a thread (`app.async.queue-capacity`). |
| Queued | Jobs waiting in the queue right now. |
| Pool threads | Threads the executor has started. |
| Completion lag | Time from submit to finish: queue wait plus the 200 ms of work. |
| `202` | The job was accepted and queued. |
| `503` | The queue was full, so the job was rejected. |

---

## 4. Files you will use

| File | What it is |
|---|---|
| `LAB6-GUIDE.md` | This guide. |
| `run-async-lab.sh` | Runs both cases and writes `results.md`. |
| `restart-async.sh` | Restarts the app with a chosen executor setting. Used by the runner, and by hand. |
| `lab6-async.js` | The k6 scenario: a constant arrival rate of POST requests. |
| `templates/results.md` | The results record. The script writes it for you. |
| `$PERF/lab6-work/` | Created by the scripts. Holds the results and logs. |

The code is in `perf-app/src/main/java/com/training/perf/async/`:
`AsyncConfig.java` (the executor and its settings), `AsyncReportController.java` (the endpoints), `AsyncReportService.java` (the job), and `AsyncReportStats.java` (the counters).

---

## 5. Key classes and settings

| Setting | Broken case | Fixed case | Where |
|---|---|---|---|
| `app.async.core-pool-size` | 2 | 20 | set by `restart-async.sh` |
| `app.async.max-pool-size` | 20 | 20 | set by `restart-async.sh` |
| `app.async.queue-capacity` | 2147483647 (unbounded) | 50 | set by `restart-async.sh` |
| Offered load | 100 req/s for 30 s | 100 req/s for 30 s (case 3: 150 req/s) | `lab6-async.js` |
| Work per job | 200 ms | 200 ms | `WORK_MS` in the scenario |

The settings are passed on the command line when the app starts, so you never edit a Java file in this lab.

Live metrics: the executor is named `reportExecutor` in Micrometer. Its metrics are `executor_queued_tasks`, `executor_active_threads` and `executor_pool_size_threads`, each with `name="reportExecutor"`.

---

## 6. Prerequisites

Check each item before you start:

```bash
java -version                     # expect: openjdk version "21..."
k6 version                        # expect: k6 v2.x
lsof -nP -iTCP:8080 -sTCP:LISTEN  # expect no output: port 8080 must be free
```

- **k6** must be installed. The install steps are in the Lab 1 guide, section 5.
- **Port 8080** must be free. The restart script stops the running app before each case, but it does not stop other programs on port 8080.

Build the app once:

```bash
export PERF=/full/path/to/perf-app       # the folder that holds pom.xml
cd "$PERF" && ./mvnw clean package
```

Expect `BUILD SUCCESS`.

---

## 7. Procedure

### 7a. Recommended: run the whole lab with the script

**Before you start:** the jar is built, port 8080 is free, and k6 is installed.

**Run it from the `labs/lab6` folder:**

```bash
cd labs/lab6
./run-async-lab.sh
```

The script runs three cases. It restarts the app before each case:

| Case | Core | Max | Queue | What to expect |
|---|---|---|---|---|
| Broken | 2 | 20 | unbounded | Every request gets 202. The pool stays at 2 threads. The queue and the lag keep growing. |
| Fixed | 20 | 20 | 50 | 20 threads keep up with 100 req/s. No 503s. The queue peaks at about 40 and lag stays under a second. |
| Overload (fixed settings, 150 req/s) | 20 | 20 | 50 | The queue fills in about 1 s. After that about 50 requests per second get 503. |

It takes about 4 minutes. Leave the terminal open. A threshold failure (exit code 99) means the accept call was slow. The run is still recorded.

**What it saves** (in `$PERF/lab6-work/`):
- `results.md`: the results record, with the prediction and results filled in. Section 5 is yours.
- `stats-<run>.csv`: the executor stats, sampled every 2 seconds.
- `final-<run>.json`: the stats at the end of each case.
- `<run>-k6.txt`: the k6 output for each case.
- `app-<run>.log`: the app's log for each case.

**View the record when the script finishes:**

```bash
cat $PERF/lab6-work/results.md
```

Then answer the four questions in section 5 of `results.md`.

Steps 1 to 8 below show what the script does, one step at a time.

---

### 7b. By hand: step by step

Use one terminal for the app and one for k6. Run the commands from `labs/lab6`.

#### Step 1: start the broken executor

```bash
./restart-async.sh 2 20 2147483647 manual-broken
curl -s localhost:8080/api/async/stats
```

Expect `"poolThreads": 0` or `1` before any load, and `"maxPoolThreads": 20`.

#### Step 2: predict with Little's law

Write the prediction before you run the load:

```
threads needed    = arrival rate × job time = 100 × 0.2 = ______
throughput        = core threads ÷ job time = 2 ÷ 0.2 = ______ jobs/s
queue growth      = arrival rate − throughput = ______ jobs/s
```

How many threads do you expect the pool to start? Will it ever reach its max of 20?

> 

#### Step 3: run the broken case

```bash
k6 run -e RATE=100 -e DURATION=30s lab6-async.js
```

k6 reports the accept call's p95 and how many requests got 202.

#### Step 4: read the stats

Right after the run, and again 30 seconds later:

```bash
curl -s localhost:8080/api/async/stats
```

Compare `queued`, `poolThreads` and `completed`. Check `lastLagMs` and `maxLagMs`.

#### Step 5: start the fixed executor

```bash
./restart-async.sh 20 20 50 manual-fixed
```

#### Step 6: run the fixed case

```bash
k6 run -e RATE=100 -e DURATION=30s lab6-async.js
curl -s localhost:8080/api/async/stats
```

Note the queue peak and the lag. Did `poolThreads` reach 20, and did any request get 503?

#### Step 7: overload with the fixed settings

```bash
./restart-async.sh 20 20 50 manual-fixed-150
k6 run -e RATE=150 -e DURATION=30s lab6-async.js
curl -s localhost:8080/api/async/stats
```

The queue fills at 50 jobs, and the extra requests get 503. Count them: the queue fills in about 1 second, and after that the 50 extra requests per second get 503. Over 30 seconds that is about 50 × 30 − 50 = 1,450 rejections.

#### Step 8: explain the results

Answer these in section 5 of `results.md`, or in your own notes:

1. **Broken.** How many threads ran? Why did the pool not grow to 20? How many jobs were still queued at the end?
2. **Broken, lag.** Every request got 202, so what showed the system was failing? How does the max lag compare with the 200 ms of work?
3. **Fixed.** Why did 20 threads keep up with 100 requests per second? Why did the queue never reach 50, and what sets the lag?
4. **Discussion.** What would you alert on in production: queue length, lag, or the 503 rate?
5. **Overload.** How many requests got 503, and why did the queue stop growing at 50? Compare your count with the 1,450 prediction.

---

## 8. Results

Your `results.md` should show:

- the Little's law prediction for each case next to the measured numbers,
- the broken case: all requests accepted, the pool at 2 threads, the queue and lag growing,
- the fixed case: pool at 20 threads, no 503s, a small queue, and lag under a second.
- the overload case: 503s, a queue that stops at 50, and about 50 rejections per second once the queue is full.

---

## 9. Reflection questions

1. Why does a bigger max not help the broken case? (The pool only grows when the queue is full.)
2. An unbounded queue never shows an error. Why is that worse than a short queue that rejects?
3. When would `caller-runs` be the right policy instead of rejecting? What does it do to the Tomcat thread?
4. How long would the broken queue take to drain after the load stops, at 10 jobs per second?

---

## 10. Done when

- Both cases have run, and `results.md` has sections 1 to 4 filled in.
- Your prediction was written before the broken run, and you can say how close it was.
- You can say why the broken pool stayed at 2 threads, and why the fixed pool stopped the lag from growing.

---

## 11. Troubleshooting

| Symptom | Fix |
|---|---|
| `Build first: ./mvnw clean package` | Run `./mvnw clean package` in `$PERF`. |
| `App did not come up` | Read `lab6-work/app-<run>.log`. Usually port 8080 is taken: run `lsof -nP -iTCP:8080 -sTCP:LISTEN` and stop that process. |
| No 503 at 100 req/s | This is expected: 20 threads keep up, so the queue never fills. 503s appear in the overload case, where the offered rate (150 req/s) is above the fixed capacity (20 ÷ 0.2 = 100 req/s). |
| The broken run looks healthy | Check `poolThreads` and `queued`. Those show the problem even when every request gets 202. |
| `k6 not found` | Install k6 (Lab 1 guide, section 5). |

---

## 12. Next step

Keep the fixed settings in mind for production. Before you ship any executor, write down its core, max and queue, and the rate it must handle, using Little's law.

---

## 13. Trainer notes

- **The broken case is a teaching choice.** It is not a bug to fix before the lab. Do not change the broken settings in the script.
- **Expect the broken run to be unfinished.** After 30 seconds it still has about 2,700 queued jobs, which take several minutes to drain at 10 per second. The settle time is for the first few jobs only.
- **No 503s at 100 req/s.** The fixed case is sized to just keep up, so the queue stays short and no 503s appear. Case 3 (150 req/s) is the one that shows 503s. Expect about 1,450 rejections.
