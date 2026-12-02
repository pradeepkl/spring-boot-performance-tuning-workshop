# Results record: Lab 4 (JVM heap and garbage collection)

Copy this file to `$PERF/lab4-work/results.md` and fill in every blank. The script `run-heap-sweep.sh` writes the same record for you (guide section 7a). Keep your run names, so each row can be traced to its GC log and k6 output.

---

## 1. Setup

| Field | Value |
|---|---|
| Machine, CPU cores, memory | |
| Java version (`java -version`) | |
| Load | VUS = 20, DURATION = 30 s, ROWS = 20000 |
| Date and time of runs | |

## 2. Memory budget (guide step 2, written before any run)

```
memory held at once = concurrent users x memory per response
with 20 users:        20 x ______ MB = ______ MB
```

Which heap sizes did you predict would fail, and why?

> 

Note what `approxBytes` in the response measures. Is it the same as the memory the JVM holds?

> 

## 3. Results (guide steps 5 to 7 and 9)

| Configuration | Run name | Pauses (young / full) | Mean pause (ms) | Max pause (ms) | Share paused (%) | Failed requests (%) | Throughput (req/s) | p95 (ms) | p99 (ms) | OOM lines |
|---|---|---|---|---|---|---|---|---|---|---|
| G1, 256 MB | g1-256m | | | | | | | | | |
| G1, 512 MB | g1-512m | | | | | | | | | |
| G1, 1 GB | g1-1g-r1 | | | | | | | | | |
| G1, 1 GB | g1-1g-r2 | | | | | | | | | |
| G1, 1 GB | g1-1g-r3 | | | | | | | | | |
| Parallel, 1 GB | par-1g-r1 | | | | | | | | | |
| Parallel, 1 GB | par-1g-r2 | | | | | | | | | |
| Parallel, 1 GB | par-1g-r3 | | | | | | | | | |

For the 1 GB rows, take the median of the three runs for each collector:

| Collector | Median throughput | Median p95 (ms) | Median p99 (ms) | Median share paused (%) |
|---|---|---|---|---|
| G1, 1 GB (median of 3) | | | | |
| Parallel, 1 GB (median of 3) | | | | |

## 4. Five GC log lines (guide step 8)

| Line | Pause type and cause | Memory before -> after (total heap) | Freed | Pause time |
|---|---|---|---|---|
| 1 | | | | |
| 2 | | | | |
| 3 | | | | |
| 4 | | | | |
| 5 | | | | |

Pause time about the same on every line? What does that suggest about the work at each pause?

> 

## 5. Explanations (guide step 10)

1. **256 MB.** Why did requests fail? How well did your budget from step 2 predict it?

   > 

2. **512 MB and 1 GB (G1).** The share of time paused falls as the heap grows. Does it reach zero? What is still costing time? Would you accept "GC is 60% of the time, so the collector is the problem"? What would you check first?

   > 

3. **Parallel vs G1.** Which had the better p95? Why can fewer, longer pauses give a better p95 than many short ones?

   > 

4. **Recommendation for a p99 target of 500 ms.** Which configuration would you pick? What would you still measure before production? Which single code change would reduce GC work without adding heap? (Hint: `ReportController`.)

   > 

## 6. Notes

Anything unusual during the runs (other processes, restarts that did not reach `Seeded`, k6 warnings):

> 
