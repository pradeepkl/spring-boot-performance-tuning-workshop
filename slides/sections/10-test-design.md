---
layout: section
---

# Day 3 · Designing a performance test

A test is only as good as its design. These six choices decide whether the numbers mean anything.

<div class="topics">
  <div>1 Warm-up</div><div>2 Think time</div><div>3 Realistic workload</div>
  <div>4 Test data</div><div>5 Performance SLAs</div><div>6 Building the test</div>
</div>

---

# 1 · Warm-up

**Definition:** a period at the start of a test where load ramps up, and its results are excluded from the measurements.

**Why we need it**

- The JVM compiles hot code (JIT) during the first minutes. Early requests are slower than steady state.
- Connection pools (Hikari, HTTP) and caches fill during warm-up.
- Including it skews p95 and p99 upward and makes the first run look worse than the rest.

<div class="note-box mt-4">

Measure only the steady-state window. Report the warm-up length you chose.

</div>

---

# 2 · Think time

**Definition:** the pause a virtual user takes between actions, to imitate a person reading a page before the next click.

**Why we need it**

- Without think time, each virtual user sends requests back to back. That is a stress pattern, not a user pattern.
- Think time sets the real arrival rate: fewer users with pauses can produce the same load as many without.
- Wrong think time changes the throughput the test reports, so it must match the production behaviour.

**Tools:** `sleep()` in a k6 script, `pause` in a Gatling scenario.

---

# 3 · Realistic workload modelling

**Definition:** shaping the test so the mix of requests, their rate and their data match what production actually sees.

**Why we need it**

- Hitting one endpoint hard tells little about a system where ten endpoints share the same pool.
- Traffic mix changes which resource is the bottleneck: reads hit the DB pool, writes hit locks and logs.
- Peak hour, not average hour, sets the target.

<table class="res-table mt-4">
<thead><tr><th>Endpoint</th><th>Share of traffic</th><th>Source</th></tr></thead>
<tbody>
<tr><td>GET /api/orders/{id}</td><td>60%</td><td>Access logs, peak hour</td></tr>
<tr><td>POST /api/orders</td><td>25%</td><td>Access logs, peak hour</td></tr>
<tr><td>GET /api/catalog</td><td>15%</td><td>Access logs, peak hour</td></tr>
</tbody>
</table>

---

# 4 · Test-data considerations

**Definition:** planning what data the test uses, how much of it exists, and how it is reset between runs.

**Why we need it**

- Repeating one ID lets caches answer every request, so the result looks faster than production.
- Data volume matters: a table with 10,000 rows and one with 10 million behave differently.
- Shared test accounts can lock each other out, and a run that changes data changes the next run.

**Checklist**

- Use unique or varied IDs drawn from a realistic data set.
- Match row counts and data sizes to production, or scale them and say so.
- Reset or reseed the database before each comparable run.
- Keep personal data out of the test set.

---

# 5 · Establishing performance SLAs

**Definition:** the agreed targets a test must meet, written as measurable numbers over a defined load and window.

**Why we need it**

- Without a target, "fast enough" is an opinion. A test cannot pass or fail.
- An SLA ties the test to a business need, such as checkout p95 under 500 ms.
- It defines the saturation point: the first load level where a target is missed.

<table class="res-table mt-4">
<thead><tr><th>Measure</th><th>Target</th><th>Example</th></tr></thead>
<tbody>
<tr><td>Throughput</td><td>At least X req/s at a stated load</td><td>Capstone starts at 180 TPS; the target is set by the team</td></tr>
<tr><td>p95 latency</td><td>Under X ms</td><td>Under 500 ms</td></tr>
<tr><td>p99 latency</td><td>Under X ms</td><td>Under 1 s</td></tr>
<tr><td>Error rate</td><td>Under X %</td><td>Under 1 %</td></tr>
</tbody>
</table>

---

# 6 · Building performance tests

**Definition:** writing the test as versioned code, with the load profile, checks and thresholds in one place, so it can be run again and compared.

**Why we need it**

- A test that can only be run by one person on one laptop cannot prove a regression.
- Thresholds turn the SLA into an automatic pass or fail.
- Versioned scripts show exactly what changed between two runs.

**Good practice**

- Keep the script in the same repository as the application.
- Parameterize hosts, users and data, so the same script runs in several environments.
- Set thresholds in the script (`p(95)<500`, `http_req_failed<0.01` in k6).
- Run from a machine that is not the bottleneck, and record its size.

**Tools:** k6 scripts, Gatling simulations, both run from CI.

---
