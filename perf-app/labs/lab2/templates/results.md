# Results record: Lab 2 (Find where the request waits)

Copy this file to `~/lab2-work/results.md` and fill in every blank. Use the steady-state window for all monitor values, not the warm-up or ramp-down.

---

## 1. Setup

| Field | Value |
|---|---|
| Load | 50 virtual users, 30 s (unless you changed it: ____) |
| Main instance | port 8080, `java -jar target/perf-app-0.0.1-SNAPSHOT.jar` |
| Downstream instance | port 8081, `--server.port=8081` |
| `thread_wait` delay (`DELAY_MS`) | ____ ms |
| `io_bound` calls and delay (`IO_CALLS`, `IO_DELAY_MS`) | ____ calls, ____ ms each |
| Machine, Java version | |
| Date and time of runs | |

## 2. Results table

| Measure | thread_wait | io_bound |
|---|---|---|
| Throughput (req/s) from k6 | | |
| Mean response time (ms, k6 `avg`) | | |
| p95 response time (ms) | | |
| Mean steady-state CPU (`process_cpu`, monitor) | | |
| Mean steady-state busy threads (monitor) | | |
| Dump: most common state | | |
| Dump: top frame (JVM location) | | |
| Dump: first application frame | | |
| Downstream dump: state and frame | n/a | |

## 3. Little's law check

For each scenario:

```
predicted throughput = VUS / mean response time (seconds)
```

| Scenario | VUS | Mean response (s) | Predicted (req/s) | Measured (req/s) | Difference (%) |
|---|---|---|---|---|---|
| thread_wait | | | | | |
| io_bound | | | | | |

If the difference is more than about 5%, what do you think is limiting the test?

> 

## 4. Diagnosis: thread_wait

| Part | Your answer |
|---|---|
| **Symptom** (the user's experience, in plain words) | |
| **Evidence** (two or three numbers from the monitor, k6 and dumps) | |
| **Where the time goes** (the application frame and the wait it represents, one sentence) | |
| **Would help** (one fix, with a reason) | |
| **Would not help** (one fix, with a reason) | |

## 5. Diagnosis: io_bound

| Part | Your answer |
|---|---|
| **Symptom** | |
| **Evidence** | |
| **Where the time goes** | |
| **Would help** | |
| **Would not help** | |

## 6. Predict, then test

Write the prediction before you run the change. Use 50 users and 30 s for both.

| Change | Prediction (written before the run) | Result | Explanation if different |
|---|---|---|---|
| thread_wait with `DELAY_MS=400` | Throughput about halves | | |
| io_bound with `IO_CALLS=6` | Throughput about halves; p95 about doubles | | |

## 7. Reflection answers

1. **Low CPU.** Both scenarios show low CPU. Why is that not evidence that the server is idle?

   > 

2. **Two places.** In io_bound, the same kind of wait appears on the main and downstream instances. What would the main instance's dump look like if the downstream were not running?

   > 

3. **Little's law.** Little's law predicted throughput in both scenarios. What would have to be true for it to fail?

   > 

4. **Thread pool.** Which scenario would respond better to a bigger thread pool, and which would not? Use the dump evidence.

   > 

5. **Two kinds of wait.** The dump shows `Unsafe.park` in io_bound and `Thread.sleep` in thread_wait. Both are waits. What is different about what the thread is waiting for?

   > 

## 8. Notes

Anything unusual during the runs (other processes, dumps taken at the wrong moment, k6 errors):

