---
layout: section
---

# Day 3 · Using k6

k6 can run a load test in four ways. The choice of executor decides what the server is asked to do.

<div class="topics">
  <div>12 Users vs arrival rate</div><div>13 Ramp-up and ramp-down</div><div>14 Constant-load tests</div>
  <div>15 Thresholds</div><div>16 Throughput</div><div>17 p95 and p99</div><div>18 Saturation point</div>
</div>

---

# 12 · Concurrent users vs arrival rate

Two load models, and they answer different questions.

<table class="res-table">
<thead><tr><th></th><th>Closed: fixed users</th><th>Open: fixed arrival rate</th></tr></thead>
<tbody>
<tr><td>k6 executor</td><td><code>constant-vus</code>, <code>ramping-vus</code></td><td><code>constant-arrival-rate</code>, <code>ramping-arrival-rate</code></td></tr>
<tr><td>What is fixed</td><td>Number of users, each waiting for a reply</td><td>Requests per second, whatever the server does</td></tr>
<tr><td>When the server slows</td><td>Users wait longer, so the rate falls</td><td>Requests keep arriving; the queue grows</td></tr>
<tr><td>Hides saturation?</td><td>Yes, the server's slowdown reduces the load</td><td>No, the ceiling shows up as dropped requests and latency</td></tr>
</tbody>
</table>

<div class="note-box mt-4">

Little's law links them: **concurrent requests = arrival rate × time in system**. 200 req/s at 0.2 s each means about 40 requests in flight.

</div>

---

# 13 · Ramp-up and ramp-down

**Why ramp:** a sudden start puts the JVM, connection pools and caches under a cold burst, and the first seconds look worse than the steady state.

**Stages** describe the shape: each stage is a duration and a target.

```js
stages: [
  { duration: '20s', target: 10 },   // ramp up
  { duration: '40s', target: 50 },   // hold
  { duration: '20s', target: 0 },    // ramp down
]
```

- For `ramping-vus`, the target is the number of users.
- For `ramping-arrival-rate`, the target is requests per second.
- `gracefulRampDown` lets in-flight requests finish, so the tail is not cut off.

---

# 14 · Constant-load tests

**Definition:** hold one load level for a measured window, after warm-up, and record what happens.

- Closed model: `constant-vus` with `vus` and `duration`. Add `sleep()` for think time.
- Open model: `constant-arrival-rate` with `rate`, `timeUnit`, `duration`, `preAllocatedVUs` and `maxVUs`.

```js
scenarios: {
  steady: {
    executor: 'constant-arrival-rate',
    rate: 200, timeUnit: '1s', duration: '5m',
    preAllocatedVUs: 50, maxVUs: 300,
  },
},
```

**Use it for:** the SLA check at the expected load, and repeatable before-and-after comparisons.

---

# 15 · Thresholds

Thresholds turn an SLA into a pass or fail. They are checked during the run and at the end.

```js
thresholds: {
  http_req_duration: ['p(95)<500'],
  http_req_failed: ['rate<0.01'],
  'http_req_duration{scenario:steady}': ['p(99)<1000'],
},
```

- A threshold is a metric, an aggregate and a comparison.
- Tag a threshold with `{scenario:name}` to test one scenario in a multi-scenario file.
- `abortOnFail: true` stops the run as soon as the threshold fails.
- k6 exits with code **99** when a threshold is crossed. The results are still written.

---

# 16 · Throughput measurement

Three numbers look alike and mean different things.

| Measure | What it counts | Where to read it |
|---|---|---|
| Offered rate | Requests k6 tried to send | Scenario configuration |
| Achieved rate | Requests that completed | `http_reqs` rate |
| Dropped iterations | Requests k6 could not start, as no virtual user was free | `dropped_iterations` |

**Rule:** an open model is behind when achieved falls below offered and dropped iterations rise. A closed model can look healthy while it slows down, so check its achieved rate.

---

# 17 · p95 and p99 analysis

- Averages hide the slow users. Report **p50, p95 and p99** for each stage.
- Set the percentiles you need with `summaryTrendStats: ['avg', 'med', 'p(95)', 'p(99)', 'max']`.
- p99 moves first when a queue starts to form. A flat p95 with a rising p99 is an early warning.
- Compare percentiles at the **same offered rate**. Comparing a p95 at 100 req/s with one at 300 req/s tells you nothing.

<div class="note-box mt-4">

A test that reports only the average can pass its threshold while one user in a hundred waits five seconds.

</div>

---

# 18 · Identifying the saturation point

Step the rate up in stages, and watch three signals at each step.

<div class="takeaways">
  <div class="tk"><b>1 Achieved falls behind offered</b> The server cannot take more requests per second.</div>
  <div class="tk"><b>2 p95 starts to climb</b> The knee: latency rises steeply just before the ceiling.</div>
  <div class="tk"><b>3 Dropped iterations rise</b> Requests are waiting for a free virtual user, so the server is behind.</div>
</div>

**Check against the formula.** For `/api/slow?delayMs=200` with 200 Tomcat threads, the ceiling is 200 / 0.2 s = **1,000 req/s**. A stepped test should show the knee near that number. If it does not, the bottleneck is something other than the threads.

---

# k6 executors at a glance

<table class="res-table">
<thead><tr><th>Executor</th><th>Model</th><th>Main options</th><th>Use it for</th></tr></thead>
<tbody>
<tr><td><code>constant-vus</code></td><td>Closed</td><td><code>vus</code>, <code>duration</code></td><td>Steady user load with think time</td></tr>
<tr><td><code>ramping-vus</code></td><td>Closed</td><td><code>stages</code>, <code>startVUs</code>, <code>gracefulRampDown</code></td><td>Users ramping up and down</td></tr>
<tr><td><code>constant-arrival-rate</code></td><td>Open</td><td><code>rate</code>, <code>timeUnit</code>, <code>duration</code>, <code>preAllocatedVUs</code>, <code>maxVUs</code></td><td>Fixed requests per second, SLA check</td></tr>
<tr><td><code>ramping-arrival-rate</code></td><td>Open</td><td><code>startRate</code>, <code>stages</code>, <code>preAllocatedVUs</code>, <code>maxVUs</code></td><td>Stepped load to find the saturation point</td></tr>
</tbody>
</table>

---

# Lab 7 · Four scenarios, one k6 file

Each run passes its options with `-e`, so every result records the settings that produced it.

<table class="res-table">
<thead><tr><th>Scenario</th><th>Options passed</th><th>What it shows</th></tr></thead>
<tbody>
<tr><td>constant-vus</td><td><code>VUS</code>, <code>DURATION</code>, <code>THINK_S</code></td><td>Rate follows users and think time</td></tr>
<tr><td>ramping-vus</td><td><code>VU_STAGES</code></td><td>Ramp-up and ramp-down with users</td></tr>
<tr><td>constant-arrival-rate</td><td><code>RATE</code>, <code>PRE_VUS</code>, <code>MAX_VUS</code></td><td>Fixed rate, whatever the server does</td></tr>
<tr><td>ramping-arrival-rate</td><td><code>START_RATE</code>, <code>RATE_STAGES</code></td><td>Stepped rate, the knee and the ceiling</td></tr>
</tbody>
</table>

**Artifacts from each run:** a summary JSON saved with `--summary-export`, and the k6 console output. Participants type each command, explain its arguments, and record achieved rate, p95, dropped iterations and exit code in a results table.

---

# Self-check 4: saturation

<Quiz
  question="In a stepped test against a fixed-rate server, the offered rate goes from 800 to 1,200 req/s. Achieved stays near 1,000, p95 jumps from 250 ms to 3 s, and dropped iterations climb. What does this show?"
  :options="['The load generator is too slow, so the server is fine', 'The server has reached its saturation point near 1,000 req/s', 'The test needs a closed model to be accurate', 'The thresholds are too strict to be useful']"
  :answer="1"
  explain="Achieved stops rising at the same point where p95 climbs and requests are dropped. All three signals point to the saturation point. A fix must raise the ceiling, for example more threads or a shorter hold time, and then the same test must be run again."
/>

---
