# Results record: Lab 6 (async processing and executor tuning)

Copy this file to `$PERF/lab6-work/results.md` and fill in every blank. The script `run-async-lab.sh` writes the same record for you (guide section 7a). Keep your run names, so each row can be traced to its stats and k6 output.

---

## 1. Setup

| Field | Value |
|---|---|
| Machine, CPU cores, memory | |
| Java version (`java -version`) | |
| Load | 100 requests per second (cases 1 and 2) and 150 requests per second (case 3), 30 s each, 200 ms per job |
| Date and time of runs | |

## 2. Prediction (guide step 2, written before any run)

```
threads needed    = 100 × 0.2 = ______
broken throughput = 2 ÷ 0.2 = ______ jobs/s
broken queue growth = 100 − ______ = ______ jobs/s
overload 503s       = (150 − 100) × 30 − 50 = ______
```

Will the broken pool ever reach its max of 20? Why or why not?

> 

## 3. Results (guide steps 3 to 6)

| Case | Core | Max | Queue | Accepted (202) | Rejected (503) | Accept p95 (ms) | Peak queued | Peak pool threads | Jobs completed | Last lag (ms) | Max lag (ms) |
|---|---|---|---|---|---|---|---|---|---|---|---|
| broken | 2 | 20 | unbounded | | | | | | | | |
| fixed | 20 | 20 | 50 | | | | | | | | |
| fixed-150 (overload) | 20 | 20 | 50 | | | | | | | | |

## 4. Notes

Anything unusual during the runs (other processes, restarts, k6 warnings):

> 

## 5. Explanations (guide step 7)

1. **Broken.** How many threads ran? Why did the pool not grow to 20? How many jobs were still queued at the end?

   > 

2. **Broken, lag.** Every request got 202, so what showed the system was failing? How does the max lag compare with the 200 ms of work?

   > 

3. **Fixed.** Why did 20 threads keep up with 100 requests per second? Why did the queue stay short, and what sets the lag?

   > 

   **Overload.** How many requests got 503, and why did the queue stop growing at 50? Compare with your prediction.

   > 

4. **Discussion.** What would you alert on in production: queue length, lag, or the 503 rate?

   > 
