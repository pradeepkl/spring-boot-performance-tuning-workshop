# Results record: Lab 3 (Tomcat thread saturation)

The restart script copies this file to `lab3-work/results.md` the first time it runs. Fill in every blank. Keep the commit, the machine and the run times, so someone else can repeat the runs.

---

## 1. Setup

| Field | Value |
|---|---|
| Machine, CPU cores, memory | |
| Java version (`java -version`) | |
| Date and time of runs | |
| `DELAY_MS` (time each request holds a thread) | 200 |
| Ceiling formula used | `THREADS / (DELAY_MS / 1000)` |

## 2. Ceiling for each pool size (Step 7 table)

`Expected achieved` = `min(offered rate, ceiling)`. `Ceiling` = `maxThreads / 0.2 s`.

| Run | maxThreads | Ceiling (req/s) | Offered (req/s) | Achieved (req/s) | Expected achieved | p95 (ms) | p99 (ms) | Dropped iterations |
|---|---|---|---|---|---|---|---|---|
| Baseline | 200 | 1000 | 300 | | 300 | | | |
| Pool 50 | 50 | 250 | 300 | | 250 | | | |
| Pool 10 | 10 | 50 | 300 | | 50 | | | |
| Knee: 100 | 50 | 250 | 100 | | 100 | | | |
| Knee: 200 | 50 | 250 | 200 | | 200 | | | |
| Knee: 250 | 50 | 250 | 250 | | 250 | | | |
| Knee: 300 | 50 | 250 | 300 | | 250 | | | |

Gap between achieved and expected, and what you think causes it:

> 

## 3. The knee

For the four knee runs, which offered rate is the knee? Give the reason from your p95 numbers, not the table alone.

> 

## 4. acceptCount (Step 8, 10 threads, 300 req/s)

| Run | acceptCount | Achieved (req/s) | p95 (ms) | Dropped iterations | Failed requests |
|---|---|---|---|---|---|
| accept0 | 0 | | | | |
| accept500 | 500 | | | | |

What changed between the two runs? If nothing did, say so, and say why.

> 

## 5. maxConnections (Step 9, 10 threads, 300 req/s, maxConnections 50)

| Measure | Value |
|---|---|
| Failed requests (`http_req_failed`) | |
| Checks passed | |
| Connections reached (`tomcat_connections_current_connections`, sampled during the run) | |
| Did the metrics request itself get through during the run? | |
| Failure type seen from k6 (status 0, timeout, reset) | |

> 

## 6. Explanations (Step 10)

1. **Latency at 10 threads.** Why is latency about 20 s with no failed requests?

   > 

2. **acceptCount.** Why did changing it have no visible effect?

   > 

3. **The refusal setting.** Which setting turned requests into refusals? Which one would you change in production, and what would you check first?

   > 

## 7. Notes

Anything unusual during the runs (other processes, restarts that did not reach `Seeded`, k6 warnings):

