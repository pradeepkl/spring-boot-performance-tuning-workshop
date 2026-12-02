# Results record: Lab 4 (JVM heap and garbage collection)

Copy this file to `~/lab4-work/results.md` and fill in every blank. Keep your run names, so each row can be traced to its GC log and k6 output.

---

## 1. Setup

| Field | Value |
|---|---|
| Machine, CPU cores, memory | |
| Java version (`java -version`) | |
| Load | VUS = 20, DURATION = 30 s, ROWS = 20000 |
| Date and time of runs | |

## 2. Memory budget (Step 2, written before any run)

```
memory held at once = concurrent users x memory per response
with 20 users:        20 x ______ MB = ______ MB
```

Which heap sizes did you predict would fail, and why?

> 

Note what `approxBytes` in the response measures. Is it the same as the memory the JVM holds?

> 

## 3. Results table (Step 9)

| Configuration | Run name | Pauses (young / full) | Mean pause (ms) | Max pause (ms) | Share of window paused | Failed requests | Throughput (req/s) | p95 (ms) | p99 (ms) |
|---|---|---|---|---|---|---|---|---|---|
| G1, 256 MB | g1-256m | | | | | | | | |
| G1, 512 MB | g1-512m | | | | | | | | |
| G1, 1 GB (median of 3) | g1-1g-r1, -r2, -r3 | | | | | | | | |
| Parallel, 1 GB (median of 3) | par-1g-r1, -r2, -r3 | | | | | | | | |

For the two 1 GB rows, record each run in the table below and take the median.

| Collector | Run | Throughput | p95 | p99 | Mean pause | Max pause | Pauses | Share paused |
|---|---|---|---|---|---|---|---|---|
| G1 | 1 | | | | | | | |
| G1 | 2 | | | | | | | |
| G1 | 3 | | | | | | | |
| Parallel | 1 | | | | | | | |
| Parallel | 2 | | | | | | | |
| Parallel | 3 | | | | | | | |

## 4. Five GC log lines (Step 8)

| Line | Pause type and cause | Memory before -> after (total heap) | Freed | Pause time |
|---|---|---|---|---|
| 1 | | | | |
| 2 | | | | |
| 3 | | | | |
| 4 | | | | |
| 5 | | | | |

Pause time about the same on every line? What does that suggest about the work at each pause?

> 

## 5. Explanations (Step 10)

1. **256 MB.** Why did requests fail? How well did your budget from Step 2 predict it?

   > 

2. **512 MB and 1 GB (G1).** The share of time paused falls as the heap grows. Does it reach zero? What is still costing time?

   > 

3. **Parallel vs G1.** Which had the better p95? Why can fewer, longer pauses give a better p95 than many short ones?

   > 

4. **Recommendation for a p99 target of 500 ms.** Which configuration would you pick? What would you still measure before production?

   > 

## 6. Reflection answers

1. **"GC is 60% of the time."** What would you check before agreeing that the collector is the problem?

   > 

2. **Why `/api/report` and not `/api/slow`.** What do the objects do differently, and why does that cause GC work?

   > 

3. **Start-up seeding.** Why must the seeding pauses be excluded from the test window?

   > 

4. **One change without more heap.** Which single change would reduce GC share? Hint: look at `ReportController`.

   > 

## 7. Notes

Anything unusual during the runs (other processes, restarts that did not reach `Seeded`, k6 warnings):

