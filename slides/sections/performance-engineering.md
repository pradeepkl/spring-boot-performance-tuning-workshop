---
layout: section
---

# Performance Engineering for Spring Boot

Nine topics. Each one is explained on its own, then linked to the others. Interactive models let you change a parameter and watch what moves with it.

<div class="topics">
  <div>1 What performance means</div><div>2 Latency, throughput, concurrency</div><div>3 TPS, RPS and percentiles</div>
  <div>4 p50, p95, p99 and tail latency</div><div>5 CPU, memory, threads and I/O</div><div>6 Saturation and bottlenecks</div>
  <div>7 Why resources don't always add TPS</div><div>8 Test methodology</div><div>9 Establishing a baseline</div>
</div>

---

# 1 · What application performance means

<div class="two-col">
<div>

Performance is how well a system meets its targets **under a given load**.

A single fast request tells you little. What matters is how the system behaves when many users arrive, mixed with the rest of the workload.

**Three views of the same system**

</div>
<div>

| View | Question it answers | Example measure |
|---|---|---|
| User | Does the page feel fast? | p95 response time |
| Business | Can we serve the demand? | orders per hour |
| Operations | Do we have headroom? | CPU and thread use at peak |

</div>
</div>

---

# One endpoint, three views

**Endpoint:** `GET /api/orders/{id}` in perf-app, under 50 concurrent users.

<div class="three-cards mt-4">
  <div class="card c1">
    <h3>User view</h3>
    <p>p95 = 180 ms, p99 = 420 ms</p>
    <small>Pages feel instant. Good.</small>
  </div>
  <div class="card c3">
    <h3>Business view</h3>
    <p>Peak demand = 300 lookups per second</p>
    <small>Throughput is 250 req/s, so the target is missed.</small>
  </div>
  <div class="card c2">
    <h3>Ops view</h3>
    <p>CPU 35%, threads 40 of 200</p>
    <small>Plenty of headroom. Look elsewhere first.</small>
  </div>
</div>

<div class="note-box mt-6">

The same endpoint can be healthy for one view and failing for another. Always state which view and which load you are testing for.

</div>

---

<Quiz
  question="Which statement best describes application performance?"
  :options="['CPU use stays below 50 percent', 'A single request returns in under 100 ms', 'The system meets its response-time and throughput targets under a defined load', 'The code has the fewest lines per method']"
  :answer="2"
  explain="Performance only has meaning against targets and a load. A low CPU number or one fast request does not show that the system meets its targets at peak."
/>

---

# 2 · Three words, three meanings

<div class="three-cards">
  <div class="card c1">
    <h3>Latency</h3>
    <p>Time for <b>one</b> request, from send to last byte.</p>
    <small>Unit: milliseconds. Users feel it directly.</small>
  </div>
  <div class="card c2">
    <h3>Throughput</h3>
    <p>Completed requests <b>per second</b>.</p>
    <small>Unit: req/s or TPS. The system capacity in practice.</small>
  </div>
  <div class="card c3">
    <h3>Concurrency</h3>
    <p>Requests <b>in progress at the same moment</b>.</p>
    <small>Unit: users or in-flight requests.</small>
  </div>
</div>

<div class="note-box mt-6">

Each word describes a different thing. Latency is about one request, throughput about the system, concurrency about the load in progress.

</div>

---

# Example: a checkout counter

<div class="two-col">
<div>

- One cashier serves **1 customer every 2 minutes**
- **Throughput:** 30 customers per hour
- **Latency:** how long you wait, including the queue
- **Concurrency:** people in the shop at the same time

Five people in front of you means a wait of about 10 minutes plus your own service time.

</div>
<div class="note-box">

Adding a second cashier does not make one customer's service faster. It changes throughput and the queue length, so waits drop.

</div>
</div>

---

<Quiz
  question="Latency stays at 200 ms. A change lets concurrency rise from 50 to 100 users. What happens to throughput, if nothing else is a bottleneck?"
  :options="['It stays at 250 req/s', 'It doubles to 500 req/s', 'It halves to 125 req/s', 'It drops because of the extra users']"
  :answer="1"
  explain="Throughput = concurrency / latency. 100 / 0.2 s = 500 req/s, double the 250 req/s of 50 users. This only holds while no other resource saturates."
/>

---

# Little's law: the definition and an example

**Definition:** in a stable system, the number of requests in progress equals the arrival rate times the time each request spends in the system.

```
concurrency = throughput × latency
```

**Example:** an API has 50 users, each with one request in flight. Each request takes 200 ms.

```
throughput = concurrency / latency = 50 / 0.2 s = 250 req/s
```

If latency doubles to 400 ms with the same 50 users, throughput halves to 125 req/s. If you know any two of the three values, you can calculate the third.

<div class="note-box mt-4">

Little's law holds for any stable system. It does not say which resource is slow. It only ties the three numbers together, so use it to check a measurement.

</div>

---

# Interactive: Little's law

Move the sliders. The chart shows throughput for the current latency (green) and for twice that latency (orange).

<LittleLab />

---

# How the three influence each other

| If you change... | Throughput | Latency | Concurrency | Why |
|---|---|---|---|---|
| More users (same latency) | rises | same | rises | more requests in flight |
| Slower database (latency x2) | halves | doubles | same | requests take longer to finish |
| More threads, no other change | may rise | may rise | rises | more work runs, but queues move |
| Faster code (latency /2) | doubles | halves | same | the same users finish faster |

<div class="note-box mt-4">

Little's law ties the three together: **concurrency = throughput x latency**. If you know two, you can compute the third.

</div>

---

# RPS and TPS: definitions and when they match

<div class="two-col">
<div>

**RPS (requests per second):** HTTP requests the server handles each second. Counted at the server.

**TPS (transactions per second):** business actions completed each second, such as a checkout or a login. One transaction can make several requests.

</div>
<div>

**Same value when** each transaction is exactly one request, for example `GET /api/orders/{id}`. Then TPS = RPS.

**Different value when** a transaction makes several calls, or when some requests are not transactions, such as health checks, retries and polling.

</div>
</div>

<div class="note-box mt-6">

Example: a checkout makes 4 HTTP calls. At 25 checkouts per second, the load is **25 TPS = 100 RPS**. Always state which unit a target uses.

</div>

---

# 3 · TPS and RPS are not the same

<div class="two-col">
<div>

**RPS**: HTTP requests per second, counted at the server.

**TPS**: business transactions per second. One transaction can make several requests.

**Example:** a checkout makes 4 HTTP calls.

- 25 checkouts per second = **100 RPS**
- Load tests must state which unit they use

</div>
<div class="note-box">

Compare like with like. A target of 100 TPS for checkouts is not the same as 100 RPS for the API.

</div>
</div>

---

<Quiz
  question="A checkout flow makes 5 HTTP calls. The system completes 100 checkouts per second. What is the request rate in RPS?"
  :options="['20 RPS', '100 RPS', '500 RPS', '1000 RPS']"
  :answer="2"
  explain="Each checkout is 5 requests, so 100 checkouts per second x 5 = 500 RPS. Mixing TPS and RPS is a common mistake in capacity planning."
/>


---

# Interactive: how the slow group changes the numbers

The fast group stays at 100 to 250 ms. Change the share of slow requests and their size, then watch which number moves.

<PercentileDist />

---

# p50, p95, p99 by rank

Take 100 requests, sort them from fastest to slowest. The percentile is the value at that rank.

<PercentileMarbles />

---

# 4 · Reading the percentiles

<div class="three-cards">
  <div class="card c1">
    <h3>p50 (median)</h3>
    <p>Half the requests are faster. A typical user.</p>
  </div>
  <div class="card c3">
    <h3>p95</h3>
    <p>95% are faster. One user in twenty is slower.</p>
  </div>
  <div class="card c4">
    <h3>p99</h3>
    <p>99% are faster. One in a hundred is slower.</p>
  </div>
</div>

<div class="note-box mt-6">

For targets, p95 and p99 usually matter more than p50. The users in the tail are the ones who complain.

</div>

---

<Quiz
  question="p95 latency for an endpoint is 800 ms. Which statement is correct?"
  :options="['95% of requests take exactly 800 ms', '95% of requests finish within 800 ms', '5% of requests finish within 800 ms', 'The average latency is 800 ms']"
  :answer="1"
  explain="p95 = 800 ms means 95% of requests finished within 800 ms, and the slowest 5% took longer. It says nothing about the average and does not mean every request took the same time."
/>

---

# Tail latency and fan-out

A user request that calls several services waits for the **slowest** call. The more calls, the more likely one is slow.

<FanOut />

---

# Tail latency in a Spring Boot service

| Source of a slow tail | Example in perf-app | What it looks like |
|---|---|---|
| Garbage collection pause | `/api/report` under a small heap | Short bursts of high latency |
| Connection pool wait | Hikari pool of 10 under many users | Waiting before the query starts |
| Slow downstream call | `/api/io` with a 500 ms call | Latency follows the downstream |
| Lock contention | `/api/locked` | Requests queue on one lock |

<div class="note-box mt-4">

Each source adds its own tail. Two sources together make the p99 worse than either alone.

</div>

---

<Quiz
  question="Average latency is 200 ms but p99 is 4 s. What should you investigate first?"
  :options="['Raise the average target', 'Increase the JVM heap by default', 'The slow 1 percent: which requests are slow and why', 'Add more servers before anything else']"
  :answer="2"
  explain="The average is fine and the problem is in the tail. Find which requests are slow and their common cause, such as GC pauses, a pool wait or a downstream call. Adding servers may not touch the cause."
/>

---

# 5 · Four resources in isolation

<table class="res-table">
<thead><tr><th>Resource</th><th>What a request uses it for</th><th>Saturated when</th></tr></thead>
<tbody>
<tr><td><b>CPU</b></td><td>Running code, JSON, hashing, GC and JIT threads</td><td>Near 100% of cores; every request slows down</td></tr>
<tr><td><b>Memory</b></td><td>Objects, heap, thread stacks, native buffers</td><td>Heap nearly full; GC runs often or the app fails</td></tr>
<tr><td><b>Threads</b></td><td>One worker thread held for the whole request</td><td>All worker threads busy; requests wait in a queue</td></tr>
<tr><td><b>I/O</b></td><td>Database, HTTP calls, disk and network</td><td>Waits are long; CPU stays low</td></tr>
</tbody>
</table>

<div class="note-box mt-4">

A resource can be full without the CPU being busy. The CPU number alone does not show the threads or I/O.

</div>

---

# Mapping perf-app endpoints to resources

| Endpoint | Main resource | Why |
|---|---|---|
| `/api/cpu?iterations=` | CPU | SHA-256 in a loop, the CPU is the limit |
| `/api/report?rows=` | Memory | About 1 KB of strings per row, GC works hard |
| `/api/slow?delayMs=` | Threads | The thread sleeps and is still counted as busy |
| `/api/io?calls=&delayMs=` | I/O | Waits on three downstream calls, CPU idle |
| `/api/locked?holdMs=` | Threads and locks | All requests queue on one monitor |

---

# Interactive: match the symptom to the resource

Pick a scenario. Each bar is one resource's use. Read the symptom and the first check.

<ResourceSelector />

---

<Quiz
  question="CPU is at 35 percent, p95 latency is rising, and all 200 Tomcat worker threads are busy. What is the most likely cause?"
  :options="['A CPU bottleneck', 'Threads are waiting on I/O or locks', 'The heap has a memory leak', 'The network card is too slow']"
  :answer="1"
  explain="Busy threads with low CPU means the threads are waiting, not computing. Check a thread dump to see whether they are waiting for a downstream response or blocked on a monitor."
/>

---

# How resources influence each other

```
Allocation rate  -->  GC runs often  -->  less CPU for requests
Thread count     -->  more stacks in memory
Slow I/O         -->  threads stay busy  -->  queue grows  -->  latency rises
```

<div class="note-box mt-4">

A change in one resource often shows up in another. A heap that is too small adds GC work, which takes CPU, which slows the threads, which fills the queue.

</div>

---

# 6 · Saturation: the knee in the curve

Response time stays flat while a resource has headroom. Near full use it climbs steeply. That point is called the knee.

<div class="two-col mt-4">
<div>

- **Below the knee:** small load changes give small latency changes
- **Above the knee:** queues grow and latency rises fast
- **Rule of thumb:** plan for work to finish before about 70 to 80 percent utilisation

</div>
<div class="note-box">

Average utilisation can look fine while peaks sit above the knee. Watch peaks, not only averages.

</div>
</div>

---

# The knee: a worked example

**Definition:** the knee is the load at which latency stops rising slowly and starts rising fast. It sits just below the capacity of the limiting resource.

**Example:** a database pool of 10 connections. Each query holds a connection for 20 ms, so the pool can serve 10 / 0.02 s = **500 queries per second**.

| Offered load | Pool busy | What users see (illustrative) |
|---|---|---|
| 100 queries/s | 20% | p95 about 22 ms. Little queueing |
| 250 queries/s | 50% | p95 about 30 ms. Small queues |
| 400 queries/s | 80% | p95 about 80 ms. Queues grow |
| 480 queries/s | 96% | p95 several hundred ms. Past the knee |

The knee here is between 80% and 90% busy, at about 400 to 450 queries per second. The rule of thumb to plan below 70 to 80 percent leaves room for peaks.

<div class="note-box mt-4">

The numbers in this example are illustrative. Measure your own knee with a stepped load test, as in Lab 3.

</div>

---

# Interactive: where the knee is

Move the load and the service time. Turn on doubled capacity to see the same load spread across two servers.

<QueueCurve />

---

# A bottleneck is the smallest capacity

Each stage of the request path has a capacity in requests per second. The system can go no faster than the smallest one.

<div class="three-cards mt-4">
  <div class="card c1">
    <h3>CPU</h3>
    <p>cores / CPU seconds per request</p>
  </div>
  <div class="card c2">
    <h3>DB pool</h3>
    <p>pool size / DB seconds per request</p>
  </div>
  <div class="card c3">
    <h3>Threads</h3>
    <p>maxThreads / request seconds</p>
  </div>
</div>

<div class="note-box mt-6">

Notice that the thread capacity depends on the database time. A slow database lowers the thread capacity too.

</div>

---

# Interactive: find the bottleneck

Change the parameters and use the buttons. The orange bar is the bottleneck.

<BottleneckSim />

---

<Quiz
  question="CPU is at 40 percent and the database pool is fully used. You add four CPU cores. What happens to throughput?"
  :options="['It rises by about 10 percent', 'Little or no change, because the pool is the bottleneck', 'Latency halves', 'The pool size increases automatically']"
  :answer="1"
  explain="The smallest capacity sets throughput. The pool is full, so more CPU does not help. Doubling the pool would move the limit instead."
/>

---

# 7 · Amdahl's law: the serial part limits scaling

If part of the work must run one step at a time, no number of cores can remove that part.

**Formula:** `speed-up(n) = 1 / ((1 − p) + p / n)`

- **p** = the parallel fraction of the work (0 to 1)
- **n** = the number of cores, threads or instances
- **(1 − p)** = the serial fraction, which never gets faster

As n grows, the speed-up approaches a ceiling of **1 / (1 − p)**.

<div class="two-col mt-4">
<div>

**Example:** 90% of the work is parallel, 10% is serial.

- With 8 cores: speed-up is 1 / (0.1 + 0.9 / 8) ≈ **4.7x**, not 8x
- With unlimited cores: the ceiling is 1 / 0.1 = **10x**

</div>
<div class="note-box">

Serial parts in a Spring Boot service include a single lock, one database row, a shared cache write, or a single queue.

</div>
</div>

---

# Amdahl's law: a checkout example

One checkout request takes **100 ms**:

- **80 ms** runs in parallel: price, tax and discount calculation, and waits on the payment gateway
- **20 ms** runs one at a time: decrementing stock on a single inventory row, inside a lock

So p = 0.8, and the ceiling is 1 / 0.2 = **5x**.

| Cores (n) | Speed-up | Time per request |
|---|---|---|
| 1 | 1.0x | 100 ms |
| 2 | 1.67x | 60 ms |
| 4 | 2.5x | 40 ms |
| 8 | 3.3x | 30 ms |
| 16 | 4.0x | 25 ms |
| ∞ | **5.0x** | 20 ms (the serial part) |

<div class="two-col mt-4">
<div>

**What this means**

- Going from 8 to 16 cores doubles the hardware for about 20% more speed
- Infinite cores still cannot go below 20 ms
- The only way past the ceiling is to shorten or remove the serial 20 ms

</div>
<div class="note-box">

Measure the serial share before you buy hardware. If it is large, adding instances barely helps.

</div>
</div>

---

# Interactive: Amdahl's ceiling

Change the parallel share and the core count. The dashed line is ideal linear scaling.

<Amdahl />

---

# Adding resources can make things worse

Adding threads or instances changes how shared resources are used.

<div class="flow">
  <div class="flow-box">More threads</div>
  <div class="flow-arrow">→</div>
  <div class="flow-box slow">More waiting for the DB pool</div>
  <div class="flow-arrow">→</div>
  <div class="flow-box">More objects held in memory</div>
  <div class="flow-arrow">→</div>
  <div class="flow-box slow">More GC work</div>
  <div class="flow-arrow">→</div>
  <div class="flow-box">Lower throughput</div>
</div>

<div class="note-box mt-6">

This is why Lab 3 has you raise maxThreads and measure. The result can go up, flat, or down.

</div>

---

<Quiz
  question="You add four application instances, but TPS does not rise. The instances share one database with a fixed connection limit. Why?"
  :options="['The instances all share the same bottleneck', 'The JVM does not use more cores', 'The load balancer always fails', 'Tomcat ignores extra threads']"
  :answer="0"
  explain="Shared resources set the ceiling. If every instance waits on the same database limit, more instances queue at the same place. Find the shared bottleneck first."
/>

---

# 8 · Types of test and workload models

<table class="res-table">
<thead><tr><th>Test</th><th>Question it answers</th></tr></thead>
<tbody>
<tr><td>Load</td><td>Does it meet targets at expected load?</td></tr>
<tr><td>Stress</td><td>Where does it break?</td></tr>
<tr><td>Spike</td><td>How does it recover from a sudden burst?</td></tr>
<tr><td>Soak</td><td>Does it stay healthy over hours (leaks, GC drift)?</td></tr>
</tbody>
</table>

<div class="two-col mt-4">
<div>

**Closed model:** a fixed number of users, each waits for a response before the next request. Throughput falls when the system slows.

</div>
<div>

**Open model:** requests arrive at a fixed rate, whatever the system does. Queues can grow without limit.

</div>
</div>

---

# The method, step by step

<Stepper />

---

# Test design checklist

<div class="two-col">
<div>

- **Warm-up:** discard the first minute, so the JIT and pools settle
- **Think time:** real users pause between actions
- **Realistic mix:** the same share of endpoints as production
- **Test data:** enough rows, varied ids, no cache cheating

</div>
<div>

- **Environment:** note CPU, memory, JVM flags, database version
- **Isolation:** no other heavy process on the same machine
- **Duration:** long enough to see the steady state
- **Log:** record every change alongside the result

</div>
</div>

---

<Quiz
  question="The same test on a laptop varies by 30 percent between runs. What should you do next?"
  :options="['Report the best run', 'Report the average and move on', 'Control the noise: close other apps, warm up, repeat the runs and report the spread', 'Switch to a different load tool']"
  :answer="2"
  explain="A large spread means the environment or the test is noisy. Fix that first, then repeat runs and report the spread. Choosing the best run hides the real behaviour."
/>

---

# The load tool: k6

Open-source load testing from Grafana. You write the scenario in JavaScript and k6 runs it with many virtual users.

<div class="two-col mt-4">
<div>

**What it gives you**

- Throughput (req/s) and error rate
- Response-time percentiles: p50, p95, p99
- Stages: warm-up, ramp-up, steady state, ramp-down
- Thresholds that fail the run when a target is missed

</div>
<div>

**How it fits this course**

- Scripts live in `perf-app/load/` and `perf-app/labs/`
- Run with `k6 run <script>.js`
- Override settings with environment variables
- Thresholds turn the lab targets into a pass or fail result

</div>
</div>

---

# k6: a staged script with thresholds

```js
export const options = {
  stages: [
    { duration: '20s', target: 5 },    // warm-up: JIT compiles, pools fill
    { duration: '30s', target: 20 },   // ramp-up
    { duration: '2m',  target: 20 },   // steady state: the measurement window
    { duration: '15s', target: 0 },    // ramp-down
  ],
  thresholds: {
    http_req_failed:   ['rate<0.01'],  // less than 1% errors
    http_req_duration: ['p(95)<500'],  // p95 under 500 ms
  },
};
```

<div class="note-box mt-4">

Only the steady-state window is the measurement. Warm-up and ramp-down numbers are not part of the baseline.

</div>

---

# 9 · Is your baseline stable?

Five runs of the same test, with and without warm-up and a quiet machine. Watch the spread.

<BaselineStability />

---

# Steps to establish a baseline

1. **Fix the environment:** same machine, same JVM flags, same data
2. **Warm up:** run the load for a minute and discard it
3. **Run the agreed test three to five times**
4. **Check the spread:** if the runs vary a lot, find the noise first
5. **Record the result** in the baseline table, including the commit id

<div class="note-box mt-6">

A baseline is only useful if you can reproduce it. Without the recorded setup, the next team cannot compare against it.

</div>

---

# Worked example: a baseline record

| Field | Value |
|---|---|
| Endpoint | `GET /api/orders/{id}` |
| Workload | 50 virtual users, 2 min steady state, random ids 1 to 10 000 |
| Environment | perf-app, Java 21, H2 in memory, laptop with 12 cores |
| Throughput | illustrative: 240 req/s |
| p50 / p95 / p99 | illustrative: 9 ms / 22 ms / 48 ms |
| CPU and busy threads | illustrative: CPU 35%, 50 of 200 threads busy |
| Commit | record the hash |

<div class="note-box mt-4">

Replace the illustrative values with your own run. The point is the structure: a baseline needs the workload, the environment and the commit as well as the numbers.

</div>

---
layout: section
---

# Lab 1 · Hands-on
## Establish your baseline

Work at your own pace. The full guide is `perf-app/labs/lab1/LAB1-GUIDE.md`.

- Build and start perf-app, and wait for `Seeded 10000 orders`
- Start the monitor and check the metrics
- Complete the five TODOs in your starter file
- Run three times and record the baseline in `baseline.md`

Done when the baseline table is filled in and the verdict is written.

---

# Lab 1 · Key objective

<div class="note-box">

**Measure how perf-app behaves under steady load, and record that behaviour as a baseline.** Every later lab compares against this table. If the baseline is wrong, every later conclusion is wrong too.

</div>

<div class="two-col mt-6">
<div>

**The baseline table holds**

- Throughput (req/s)
- Response time: p50, p95, p99
- CPU, heap and busy Tomcat threads at steady state
- The spread across three repeated runs

</div>
<div>

**The endpoint under test**

- `GET /api/orders/{id}`, random ids 1 to 10 000
- Data seeded at start-up, 10 000 rows
- Tomcat max threads 200, Hikari pool 10
- Measured with k6 and Prometheus metrics

</div>
</div>

---

# Lab 1 · What you will learn

<div class="two-col">
<div>

1. **Little's law:** concurrency = throughput × latency
2. **Test shape:** warm-up, ramp-up, steady state, ramp-down
3. **Percentiles:** why p95 and p99 matter more than the average

</div>
<div>

4. **Thresholds:** turn a result into pass or fail
5. **Live metrics:** CPU, busy threads and heap during a run
6. **Stability:** judge a baseline by the spread of repeated runs
7. **Reproducibility:** a record another person can rerun

</div>
</div>
