# Lab 6 plan: async processing and executor tuning

**Status:** plan only. Nothing is built yet.
**Branch:** `lab6-async` (from `mysql-profile`).
**Format:** same as Labs 3 and 4: guide, k6 script, runner script, results template.
**Time:** about 20 minutes. The app runs on the default H2 profile, so no database is needed.

---

## 1. Goal

Show that an executor with an unbounded queue looks healthy but falls behind, and that a bounded queue fails early and visibly.

## 2. The app

`POST /api/async/reports?ms=200` returns `202 Accepted` at once. The job runs on one executor, and sleeps `ms` to stand in for a slow report.

Three settings, read from properties, so the lab changes them by restarting, not by editing code:

| Property | Broken | Fixed |
|---|---|---|
| `app.async.core-pool-size` | 2 | 20 |
| `app.async.max-pool-size` | 20 | 20 |
| `app.async.queue-capacity` | unbounded | 50 |

`GET /api/async/stats` returns the queue length, jobs completed and the latest completion lag. A queue that is full returns `503`.

## 3. The two cases

Load: 100 requests per second for 30 seconds, each job takes 200 ms.

1. **Broken (unbounded queue).** Only 2 threads run, so the pool serves about 2 ÷ 0.2 = 10 jobs per second. The queue grows by about 90 per second. Every request gets `202`, so no error appears, but the lag keeps growing.
2. **Fixed (bounded queue).** 20 threads serve 100 per second, matching the 100 × 0.2 = 20 threads Little's law needs. The queue holds 50 jobs. Lag stays near 200 ms, and overload gets `503` at once.

Participants predict each case with Little's law before running it.

## 4. Files

```
perf-app/labs/lab6/
  LAB6-GUIDE.md          the guide, same sections as Labs 3 and 4
  lab6-async.js          k6 scenario: POST at a fixed rate
  run-async-lab.sh       restarts with each setting, runs both cases, writes results.md
  templates/results.md   the results record
```

Outputs go to `perf-app/lab6-work/`, which `.gitignore` already covers.

## 5. Guide outline

1. Objective
2. What you will learn
3. Key terms: thread, queue, lag, `503`
4. Files
5. Settings (the table above)
6. Prerequisites: Java 21, k6, port 8080 free
7. Procedure: script (7a) and by hand (7b)
8. Results: what to look for
9. Reflection: why the pool stays at 2 threads, why the queue hides the problem
10. Done when
11. Troubleshooting
12. Next step
13. Trainer notes

## 6. Work steps

| # | Step |
|---|---|
| 1 | Add the executor config, the async service, the controller and the stats endpoint |
| 2 | Write `lab6-async.js`, `run-async-lab.sh` and `templates/results.md` |
| 3 | Run both cases and check the numbers match the prediction |
| 4 | Write the guide |
| 5 | Commit on `lab6-async` (push when you ask) |

## 7. Open question

Base branch: I branched from `mysql-profile`. Say if the PR should target `main` instead.
