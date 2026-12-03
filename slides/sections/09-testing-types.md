---
layout: section
---

# Day 3 · Types of performance testing

Five test types answer five different questions. Each one has its own load shape, its own tools and its own outputs.

<div class="topics">
  <div>1 Load testing</div><div>2 Stress testing</div><div>3 Spike testing</div>
  <div>4 Endurance / soak testing</div><div>5 Capacity testing</div>
</div>

---

# 1 · Load testing: definition and need

**Definition:** running the expected, realistic peak workload against the system and measuring whether it meets its SLA.

**Why we need it**

- It proves the service meets its latency and throughput targets at normal peak demand.
- It gives a repeatable baseline, so later changes can be compared against it.
- It catches regressions before a release reaches production.

<div class="note-box mt-4">

Load testing answers: **"Does it work at the load we expect?"**

</div>

---

# 1 · Load testing: tools and artifacts

<div class="two-col">
<div>

**Tools**

- **k6**: scripted scenarios, thresholds, `constant-arrival-rate` executor
- **Gatling**: Scala/Java DSL, detailed HTML reports
- **JMeter**: GUI-driven plans, widely used
- **Micrometer, Prometheus, Grafana**: server-side view of the same run

</div>
<div>

**Artifacts**

- Load profile used (users or arrival rate, duration)
- Throughput (req/s) and p50, p95, p99 latency
- Pass/fail against SLA thresholds
- Server metrics: CPU, Tomcat threads, Hikari pool
- Comparison with the baseline run

</div>
</div>

---

# 2 · Stress testing: definition and need

**Definition:** increasing the load step by step beyond the expected capacity until the system degrades or fails, to find its breaking point.

**Why we need it**

- It shows where the limit is, and which resource hits it first (threads, pool, CPU, memory).
- It shows how the system fails: does it shed load cleanly, or does it collapse into timeouts and errors?
- It tells us whether recovery is automatic once the load drops.

<div class="note-box mt-4">

Stress testing answers: **"Where does it break, and how does it fail?"**

</div>

---

# 2 · Stress testing: tools and artifacts

<div class="two-col">
<div>

**Tools**

- **k6**: `ramping-arrival-rate` executor with stepped targets
- **Gatling**: stepped `rampUsersPerSec` injection
- **JFR and thread dumps**: capture state at the point of saturation
- **Grafana**: live view of the breaking point

</div>
<div>

**Artifacts**

- Load-vs-latency and load-vs-error-rate curves
- The breaking-point load (where SLA is first missed)
- The first bottleneck identified, with evidence
- Failure mode: timeouts, 5xx, queue growth
- Recovery time after the load is removed

</div>
</div>

---

# 3 · Spike testing: definition and need

**Definition:** a sudden, large jump in load over a short time, held briefly, then removed. It checks the reaction, not the steady state.

**Why we need it**

- Real traffic arrives in bursts: a campaign, a price drop, a retry storm.
- It shows whether queues, pools and thread pools absorb the burst or overflow.
- It tests whether autoscaling reacts fast enough to matter, since new pods take time to start.

<div class="note-box mt-4">

Spike testing answers: **"What happens when traffic jumps suddenly?"**

</div>

---

# 3 · Spike testing: tools and artifacts

<div class="two-col">
<div>

**Tools**

- **k6**: a stage that jumps straight to the spike target
- **Gatling**: `atOnceUsers` injection for an instant burst
- **Kubernetes**: `kubectl get hpa -w` and pod events
- **Grafana**: latency and pod count on one timeline

</div>
<div>

**Artifacts**

- Timeline of the spike: load, latency, errors, pod count
- Error count and latency during the burst
- Time from spike start to scale-out (HPA reaction time)
- Time for p99 to return to baseline afterwards
- Any rejected or dropped requests and where they were rejected

</div>
</div>

---

# 4 · Endurance / soak testing: definition and need

**Definition:** running a realistic, sustained load for hours or days, to observe how the system behaves over time.

**Why we need it**

- Memory leaks, slow connection leaks and log growth only show after long runs.
- GC behaviour can drift: pauses that look fine in 10 minutes may grow over 8 hours.
- A short test cannot reveal a slow degradation that a real release would hit overnight.

<div class="note-box mt-4">

Soak testing answers: **"Does it stay healthy over time?"**

</div>

---

# 4 · Endurance / soak testing: tools and artifacts

<div class="two-col">
<div>

**Tools**

- **k6** or **Gatling**: constant-rate scenario for a long duration
- **Prometheus**: retention long enough for the full run
- **GC logs and JFR** (continuous recording): heap and GC trends
- **`jcmd` and class histograms**: check what grows between samples

</div>
<div>

**Artifacts**

- Trend charts over the full run: heap after GC, GC pause time, threads, Hikari active connections
- p95 and p99 over time, to detect drift
- Error and timeout counts over time
- Evidence of a leak or no leak, with the growth rate
- Disk and log-volume growth

</div>
</div>

---

# 5 · Capacity testing: definition and need

**Definition:** finding the maximum load one instance, or a set of instances, can handle while still meeting the SLA, and how that limit scales with resources.

**Why we need it**

- It gives a sizing number: how many requests per second one pod or VM can serve.
- It sets the replica count and autoscaling thresholds from data, not guesses.
- It gives the cost per unit of throughput, so the team can plan budget and headroom.

<div class="note-box mt-4">

Capacity testing answers: **"How much can this deployment serve, and what do we need to serve more?"**

</div>

---

# 5 · Capacity testing: tools and artifacts

<div class="two-col">
<div>

**Tools**

- **k6** or **Gatling**: stepped load tests per instance size or replica count
- **Kubernetes**: `kubectl top pods` and HPA metrics
- **Prometheus and Grafana**: throughput, CPU and memory per replica
- **Load generators on separate hosts**, so the client is not the limit

</div>
<div>

**Artifacts**

- Maximum sustainable TPS per instance or pod, at the SLA
- Scaling curve: replicas versus total TPS
- Sizing table: CPU and memory request per pod for a target load
- HPA threshold recommendation based on the saturation point
- Cost per 1,000 requests for each configuration

</div>
</div>

---

# Testing types at a glance

<table class="res-table">
<thead><tr><th>Type</th><th>Load shape</th><th>Question it answers</th><th>Main artifact</th></tr></thead>
<tbody>
<tr><td>Load</td><td>Expected peak, steady</td><td>Does it meet the SLA?</td><td>SLA pass/fail report</td></tr>
<tr><td>Stress</td><td>Steps past capacity</td><td>Where does it break?</td><td>Breaking-point curve</td></tr>
<tr><td>Spike</td><td>Sudden jump, then drop</td><td>Does it absorb a burst?</td><td>Burst timeline and recovery time</td></tr>
<tr><td>Endurance / soak</td><td>Sustained for hours</td><td>Does it stay healthy?</td><td>Long-run trend charts</td></tr>
<tr><td>Capacity</td><td>Stepped, per instance size</td><td>How much can one unit serve?</td><td>Max TPS per pod and sizing table</td></tr>
</tbody>
</table>

---
