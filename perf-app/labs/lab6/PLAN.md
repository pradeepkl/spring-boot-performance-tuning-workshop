# Lab 6 plan: async processing and executor tuning

**Status:** plan only. Nothing is built yet.
**Branch:** `lab6-async` (from `mysql-profile`, so it has the Day 2 slides and Lab 5 code).
**Format:** the same as Labs 3 and 4: a guide with fixed sections, a k6 scenario, a runner script that writes `results.md`, and a results template.
**Time:** about 25 minutes of participant time (about 12 minutes of runs with the script, then explanations). The app runs on the default H2 profile, so the lab needs no database and no AWS.

---

## 1. Objective

Show what an executor's queue and thread limits do under load. Participants see that a configuration can look healthy (no errors, 100% accepted) while latency grows without limit, and that a bounded queue with a sensible rejection policy fails early and visibly.

Matches the TOC lab: *Diagnose an incorrectly configured async executor.*

## 2. The scenario

`POST /api/async/reports?ms=200` accepts a report job and returns `202 Accepted` at once. The job runs on a `ThreadPoolTaskExecutor` named `reportExecutor`. Each job sleeps `ms` to stand in for a slow report (an I/O-bound task).

The executor settings come from configuration, so the lab changes them by restarting with arguments, not by editing Java:

| Setting | Property | Broken case | Fixed case |
|---|---|---|---|
| Core threads | `app.async.core-pool-size` | 2 | 20 |
| Max threads | `app.async.max-pool-size` | 200 | 20 |
| Queue capacity | `app.async.queue-capacity` | unbounded (`2147483647`) | 50 |
| Rejection policy | `app.async.rejection-policy` | `abort` | `abort` |

Load: 100 requests per second for 30 seconds, each job taking 200 ms.

Sizing for the fix, with Little's law: 100 req/s × 0.2 s = 20 busy threads. Max 20 matches it. The queue of 50 absorbs about 0.5 s of burst at 100 req/s, so a longer backlog is rejected.

## 3. The cases

| Case | Settings | What participants should see |
|---|---|---|
| 1. Broken: unbounded queue | core 2, max 200, queue unbounded | 100% accepted, no errors. The pool stays at **2 threads**, so the queue grows at about 90 tasks per second, and each job's completion lag grows without limit. The max of 200 is never reached. |
| 2. Thread explosion | core 1, max 2000, queue 0 (direct handoff) | Every job that arrives while others run starts a new thread. Thread count climbs toward about 100 (rate × time), and memory and context switching rise with it. |
| 3. Fixed: bounded queue | core 20, max 20, queue 50, abort | Throughput matches the 100 req/s offered. Completion lag stays near 200 ms. Excess load returns `503` quickly, so the failure is visible at the edge. |

Case 1 is the key one. Its numbers are surprising: with core 2 and an unbounded queue, the pool serves 2 ÷ 0.2 = 10 jobs per second, far below the 100 offered.

## 4. What the app gets

Java changes (all small, on the `lab6-async` branch):

- `AsyncConfig`: `@EnableAsync`, and a `ThreadPoolTaskExecutor` bean named `reportExecutor`, built from `app.async.*` properties. Queue capacity, core and max come from the properties. `rejection-policy` maps `abort` to `AbortPolicy` and `caller-runs` to `CallerRunsPolicy`.
- `ReportService`: an `@Async("reportExecutor")` method that sleeps for `ms`, then records completion. It takes the submit time as an argument, so completion lag = queue wait + run time.
- `ReportController`: `POST /api/async/reports?ms=` returns `202`. A `TaskRejectedException` maps to `503` with a short body.
- `GET /api/async/stats`: queued, running, completed, rejected, and the last and maximum completion lag. The runner samples this every 2 s.
- Micrometer executor metrics come from Boot for a `ThreadPoolTaskExecutor` bean. The runner reads them from `/actuator/prometheus`. **To verify:** the exact metric names in this Spring Boot version (expected `executor_queued_tasks`, `executor_active_threads`, `executor_pool_size_threads`, labelled with the bean name).
- A unit test: with a bounded queue and abort, submitting more tasks than the queue and pool hold throws `TaskRejectedException`.

Nothing changes for Labs 1 to 5: the new bean is separate from Boot's default executor, and the endpoint is new.

## 5. Files

```
perf-app/labs/lab6/
  LAB6-GUIDE.md          the guide (section 4 below)
  lab6-async.js          k6 constant-arrival-rate scenario, POST, 202 and 503 counted
  restart-async.sh       restarts the app with the four app.async.* settings
  run-async-lab.sh       runs the three cases, samples metrics, writes results.md
  templates/results.md   the results record (same pattern as Lab 4)
```

The runner writes to `perf-app/lab6-work/` (already covered by `lab*-work/` in `.gitignore`).

## 6. Guide structure (same as Labs 3 and 4)

1. Objective
2. What you will learn (queueing, pool growth order, backpressure)
3. Key terms (core, max, queue, rejection, completion lag, backpressure)
4. Files you will use
5. Key classes and settings (the table in section 2 above)
6. Prerequisites (Java 21, k6, port 8080 free; no database)
7. Procedure
   - 7a. Recommended: the script (about 12 min of runs)
   - 7b. By hand: step 1 start with the broken settings, step 2 predict with Little's law, step 3 run case 1, step 4 read the stats and metrics, step 5 run case 2 and count threads, step 6 apply the fix, step 7 explain
8. Results (what to look for)
9. Reflection questions (why does the pool not grow past core? why is an unbounded queue worse than a short one? when is CallerRuns right?)
10. Done when
11. Troubleshooting (port 8080 in use, 503 not appearing, metric names not found)
12. Next step
13. Trainer notes (the broken case is a teaching choice, not a bug to fix; keep the arithmetic on the slide in step with the lab)

## 7. Results record (`templates/results.md`)

1. Setup: settings per case, date, machine, Java version
2. Prediction: Little's law per case, written before the run (busy threads, queue growth rate)
3. Results table per case: offered and accepted rate, 202 and 503 counts, p95 of the accept call, peak queue size, peak threads, peak and last completion lag
4. Metric samples per case (CSV from the runner)
5. Explanations (the participant's answers)
6. Notes

## 8. Work steps

| # | Step | Done when |
|---|---|---|
| 1 | Create `lab6-async` from `mysql-profile` (done) | branch exists |
| 2 | Add `AsyncConfig`, `ReportService`, `ReportController`, stats endpoint | `./mvnw -q -DskipTests package` passes |
| 3 | Verify the Micrometer executor metric names in Boot 4 | names written into the runner |
| 4 | Add the unit test for the rejection path | `./mvnw test` passes, including the smoke test |
| 5 | Write `lab6-async.js`, `restart-async.sh`, `run-async-lab.sh` | script runs all three cases in about 12 min |
| 6 | Check the results: case 1 shows the queue growing and the pool at 2; case 3 shows 503s and lag near 200 ms | numbers match the prediction |
| 7 | Write `LAB6-GUIDE.md` and `templates/results.md` | guide sections 1 to 13 filled in |
| 8 | Confirm the Day 2 slides on async match the lab numbers | slide and lab agree |
| 9 | Commit on `lab6-async` (push only when you ask) | commit made |

## 9. Decisions for you

1. **Base branch.** I branched from `mysql-profile`. If the PR should target `main`, the Day 2 changes (MySQL profile, Lab 5) will show in the diff. Say if you want the branch rebased onto `main` instead.
2. **Load tool.** k6 as in the other labs.
3. **Case 2 thread count.** About 100 threads at 100 req/s. That is fine on a laptop. If participants' machines are weaker, lower the rate.
4. **Case 3 rejection policy.** `abort` shows 503s, which is the lesson. `caller-runs` is a valid alternative, but then the failure moves onto the Tomcat thread and does not show. I recommend `abort` for the lab, with `caller-runs` as a discussion point.
