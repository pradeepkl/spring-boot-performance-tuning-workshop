# Baseline record: Lab 1

Copy this file to `~/lab1-work/baseline.md` and fill in every blank. Another person must be able to reproduce your run from this record alone.

---

## 1. Workload

| Field | Value |
|---|---|
| Endpoint | `GET /api/orders/{id}` |
| Ids requested | random 1 to `MAX_ORDER_ID` (your value: ____) |
| Virtual users (steady state) | `STEADY_VUS` = ____ |
| Stages | 20 s warm-up to 5 users, 30 s ramp-up, `STEADY_DURATION` = ____ steady, 15 s ramp-down |
| Think time | `THINK_MS` = ____ |

## 2. Environment

| Field | Value |
|---|---|
| Machine (model, CPU cores, memory) | |
| Operating system | |
| Java version (`java -version`) | |
| Spring Boot version | 4.1.3 |
| JVM flags | (default unless you changed them) |
| Database | H2 in memory |
| k6 version (`k6 version`) | |
| Power source and other apps open | |

## 3. Code version

Output of `git rev-parse --short HEAD`, or the file date if the folder is not in git:

```
```

## 4. Results

| Measure | Run 1 | Run 2 | Run 3 | Mean |
|---|---|---|---|---|
| Throughput (req/s) | | | | |
| p50 response time (ms) | | | | |
| p95 response time (ms) | | | | |
| p99 response time (ms) | | | | |
| Max response time (ms) | | | | |
| Error rate (%) | | | | |
| Steady-state CPU (`process_cpu`, from monitor) | | | | |
| Steady-state busy threads (from monitor) | | | | |
| Steady-state heap (MB, from monitor) | | | | |

Steady-state monitor values: use only the middle two minutes of each run.

**Spread of throughput:** `(max − min) / mean × 100` = ____ %

## 5. Verdict

- [ ] Stable (spread under 3%): the baseline can be used for comparison
- [ ] Borderline (3% to 7%): find the noise before trusting small changes
- [ ] Unstable (over 7%): do not compare runs yet

One sentence stating the verdict and the reason:

> 

## 6. Reflection answers

1. **Little's law.** With `STEADY_VUS` users and your mean response time, what throughput did you expect? How close was the measured value, and what could explain the difference?

2. **p50 and p99.** How many requests in a 1000-request test would be slower than p99? What might cause the gap between p50 and p99?

3. **CPU and threads.** Was CPU high or low in steady state? Were busy threads close to the number of users? What does that say about where the time is spent?

4. **Heap.** Did the heap grow or stay flat during steady state? What would a steadily growing heap mean in a soak test?

5. **Warm-up.** Why did you discard the warm-up and ramp-down from your numbers?

Answers:

1. 
2. 
3. 
4. 
5. 

## 7. Notes

Anything unusual during the runs (other apps, sleep, battery, errors):

