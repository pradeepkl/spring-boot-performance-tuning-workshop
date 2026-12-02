---
layout: section
---

# Part 2
## The Spring Boot request path and Tomcat

---

# Where does a request go?

<div class="path">
  <div class="path-box">Tomcat<small>accepts the connection, assigns a worker thread</small></div>
  <div class="path-arrow">↓</div>
  <div class="path-box">DispatcherServlet<small>Spring MVC routes the request</small></div>
  <div class="path-arrow">↓</div>
  <div class="path-box">Controller<small>your @RestController method</small></div>
  <div class="path-arrow">↓</div>
  <div class="path-box">Service<small>business logic</small></div>
  <div class="path-arrow">↓</div>
  <div class="path-box">Repository (JPA)<small>builds SQL</small></div>
  <div class="path-arrow">↓</div>
  <div class="path-box db">Database<small>through a pooled JDBC connection</small></div>
</div>

---

# The lifecycle, in order, with perf-app classes

<table class="res-table">
<thead><tr><th>Step</th><th>Where</th><th>Can it wait?</th></tr></thead>
<tbody>
<tr><td>1. Connection accepted</td><td>Tomcat connector</td><td>Yes, if maxConnections is reached (refused)</td></tr>
<tr><td>2. Worker thread assigned</td><td>Tomcat thread pool</td><td>Yes, if all threads are busy</td></tr>
<tr><td>3. Routing and argument binding</td><td>DispatcherServlet</td><td>Rarely</td></tr>
<tr><td>4. Business logic</td><td>OrderService</td><td>Only through what it calls</td></tr>
<tr><td>5. Connection from the pool</td><td>HikariCP</td><td>Yes, if the pool is exhausted</td></tr>
<tr><td>6. Query execution</td><td>Database</td><td>Yes, always: this is I/O</td></tr>
<tr><td>7. Response written</td><td>Tomcat, back to the client</td><td>Depends on the client</td></tr>
</tbody>
</table>

---

# Diagram: one request as a sequence

<svg viewBox="0 0 900 330" class="seq">
  <defs><marker id="ah1" markerWidth="8" markerHeight="8" refX="7" refY="4" orient="auto"><path d="M0,0 L8,4 L0,8 z" fill="#6db33f"/></marker></defs>
  <g class="actor"><rect x="10" y="10" width="110" height="36" rx="6"/><text x="65" y="33">Client</text></g>
  <g class="actor"><rect x="150" y="10" width="110" height="36" rx="6"/><text x="205" y="33">Tomcat</text></g>
  <g class="actor"><rect x="290" y="10" width="130" height="36" rx="6"/><text x="355" y="33">Controller</text></g>
  <g class="actor"><rect x="450" y="10" width="110" height="36" rx="6"/><text x="505" y="33">Service</text></g>
  <g class="actor"><rect x="590" y="10" width="120" height="36" rx="6"/><text x="650" y="33">Hikari</text></g>
  <g class="actor"><rect x="740" y="10" width="130" height="36" rx="6"/><text x="805" y="33">Database</text></g>
  <line x1="65" y1="46" x2="65" y2="320" class="life"/><line x1="205" y1="46" x2="205" y2="320" class="life"/><line x1="355" y1="46" x2="355" y2="320" class="life"/><line x1="505" y1="46" x2="505" y2="320" class="life"/><line x1="650" y1="46" x2="650" y2="320" class="life"/><line x1="805" y1="46" x2="805" y2="320" class="life"/>
  <line x1="65" y1="80" x2="200" y2="80" class="msg"/><text x="95" y="74">GET /api/orders/1</text>
  <line x1="205" y1="110" x2="350" y2="110" class="msg"/><text x="225" y="104">route</text>
  <line x1="355" y1="140" x2="500" y2="140" class="msg"/><text x="380" y="134">findOrder</text>
  <line x1="505" y1="170" x2="645" y2="170" class="msg"/><text x="535" y="164">get connection</text>
  <line x1="650" y1="200" x2="800" y2="200" class="msg"/><text x="665" y="194">SELECT</text>
  <line x1="800" y1="230" x2="650" y2="230" class="ret"/><text x="665" y="248">rows</text>
  <line x1="650" y1="260" x2="505" y2="260" class="ret"/><text x="540" y="278">return to pool</text>
  <line x1="205" y1="300" x2="70" y2="300" class="ret"/><text x="95" y="318">200 OK JSON</text>
</svg>
<div class="note-small">Read it top to bottom. Each arrow is a call. A wide gap between two arrows is where the request waited.</div>

<style>
.seq .actor rect { fill: rgba(109,179,63,0.15); stroke: #6db33f; stroke-width: 2; }
.seq .actor text { font-size: 15px; text-anchor: middle; dominant-baseline: middle; fill: currentColor; }
.seq .life { stroke: #9aa0a6; stroke-dasharray: 4 4; }
.seq .msg { stroke: #6db33f; stroke-width: 2; marker-end: url(#ah1); }
.seq .ret { stroke: #4aa3ff; stroke-width: 2; stroke-dasharray: 5 4; marker-end: url(#ah1); }
.seq text { font-size: 13px; fill: currentColor; }
</style>

---

# Quiz: where is the time spent?

<Quiz
  question="A request takes 400 ms. A trace shows 360 ms between the Hikari getConnection call and the first byte of the query result. Where is the time spent?"
  :options="['In the controller code', 'In the JSON serialisation', 'Waiting for a pooled connection or executing the query', 'In the Tomcat accept queue']"
  :answer="2"
  explain="The gap sits between getConnection and the result, which covers the pool wait and the query execution. The controller and JSON steps are short, and the accept queue comes before the request reaches Hikari."
/>

---

# Blocking: the thread waits

<div class="two-col">
<div>

**Blocking** means the thread stops until the answer arrives.

Examples:

- Waiting for a database query
- Waiting for an HTTP response from another service
- Waiting for a lock held by another thread

</div>
<div class="note-box">

A blocked thread uses **no CPU**, but it still counts against the thread pool.

</div>
</div>

---

# Blocking work versus CPU work

<table class="res-table">
<thead><tr><th>Example in perf-app</th><th>Thread is doing</th><th>CPU</th><th>Pool slot</th></tr></thead>
<tbody>
<tr><td><code>/api/cpu</code>: SHA-256 loop</td><td>Computing</td><td>High</td><td>Held</td></tr>
<tr><td><code>/api/slow</code>: sleep</td><td>Waiting</td><td>Near zero</td><td>Held</td></tr>
<tr><td><code>/api/io</code>: downstream calls</td><td>Waiting on the network</td><td>Low</td><td>Held</td></tr>
<tr><td><code>/api/locked</code>: monitor</td><td>Waiting for a lock</td><td>Near zero</td><td>Held</td></tr>
</tbody>
</table>

<div class="note-box mt-4">

Two requests can look identical from the outside (both slow) and need opposite fixes: one needs less work, the other needs less waiting.

</div>

---

# Quiz: what does a blocked thread cost?

<Quiz
  question="Requests in a service are slow, CPU is at 15 percent, and all worker threads are busy. What does this usually mean?"
  :options="['The CPU is the bottleneck, so add cores', 'The threads are blocked on I/O or locks, so the wait is the problem', 'The heap is full', 'The network is down']"
  :answer="1"
  explain="Busy threads with low CPU are waiting, not working. Adding cores will not help. Find what the threads wait on with a thread dump."
/>

---

# Where requests wait

<table class="res-table">
<thead><tr><th>Where</th><th>Symptom</th><th>What to check</th></tr></thead>
<tbody>
<tr><td>Tomcat wait queue</td><td>Latency rises before the controller runs</td><td>tomcat_threads_busy_threads, tomcat_connections_current_connections</td></tr>
<tr><td>Blocked I/O call</td><td>CPU low, threads busy</td><td>Thread dump: threads waiting for a downstream response (parked or in a socket read, depending on the client)</td></tr>
<tr><td>Hikari connection pool</td><td>Requests wait for a database connection</td><td>hikaricp_connections_pending</td></tr>
<tr><td>Shared lock</td><td>Many threads in BLOCKED state</td><td>Thread dump: the same monitor in many threads</td></tr>
<tr><td>Downstream service</td><td>Latency follows the downstream</td><td>Latency of the outbound call</td></tr>
</tbody>
</table>

---

# Interactive: break down one request

Each slider is one stage of a request. Move a stage and watch the bar change. Then press the button that halves the pool wait.

<WaitBreakdown />

---

# Quiz: the largest segment

<Quiz
  question="In a request breakdown, the pool wait is 300 ms and the query takes 40 ms. The first fix to try is:"
  :options="['Make the query faster by rewriting it', 'Find out why requests wait for connections: pool size, long transactions, or leaks', 'Raise the heap size', 'Add a CDN']"
  :answer="1"
  explain="The largest segment is the pool wait, so a faster query will not help much. Ask why connections are not returned: a pool that is too small, transactions that stay open too long, or a connection leak."
/>

---

# Thread-per-request

Spring MVC on Tomcat uses **one thread per request** for the whole time the request is in progress.

<div class="three-cards mt-6">
  <div class="card c1">
    <h3>Simple to write</h3>
    <p>Code reads top to bottom, like normal Java.</p>
  </div>
  <div class="card c2">
    <h3>Easy to debug</h3>
    <p>A thread dump shows where each request is.</p>
  </div>
  <div class="card c3">
    <h3>Limited by threads</h3>
    <p>Only as many requests as there are threads can run at once.</p>
  </div>
</div>

---

# Diagram: threads over time

<svg viewBox="0 0 900 260" class="thr">
  <g class="lane"><text x="10" y="50">Thread 1</text><rect x="110" y="32" width="250" height="26" rx="4" class="work"/><text x="235" y="50" class="in">request A: work 20 ms, wait 230 ms</text><rect x="440" y="32" width="90" height="26" rx="4" class="work"/><text x="485" y="50" class="in">request D</text></g>
  <g class="lane"><text x="10" y="110">Thread 2</text><rect x="110" y="92" width="60" height="26" rx="4" class="work"/><text x="140" y="110" class="in">B</text><rect x="180" y="92" width="300" height="26" rx="4" class="wait"/><text x="330" y="110" class="in">B waiting on the database</text></g>
  <g class="lane"><text x="10" y="170">Thread 3</text><rect x="110" y="152" width="40" height="26" rx="4" class="work"/><text x="130" y="170" class="in">C</text><rect x="160" y="152" width="200" height="26" rx="4" class="wait"/><text x="260" y="170" class="in">C waiting</text><rect x="370" y="152" width="120" height="26" rx="4" class="work"/><text x="430" y="170" class="in">C done</text></g>
  <line x1="110" y1="210" x2="890" y2="210" class="axis"/><text x="110" y="232">time</text>
</svg>
<div class="note-small">Each lane is one worker thread. Green is work, orange is waiting. A thread that waits still blocks the next request from using it.</div>

<style>
.thr .work { fill: #6db33f; }
.thr .wait { fill: #f5b83d; }
.thr .in { fill: #101010; font-size: 13px; }
.thr .axis { stroke: #9aa0a6; stroke-width: 2; }
.thr text { font-size: 14px; fill: currentColor; }
</style>

---

# Diagram: Tomcat's three queues

<svg viewBox="0 0 900 230" class="tc">
  <defs><marker id="ah2" markerWidth="8" markerHeight="8" refX="7" refY="4" orient="auto"><path d="M0,0 L8,4 L0,8 z" fill="#6db33f"/></marker></defs>
  <rect x="10" y="80" width="150" height="70" rx="8" class="box"/><text x="85" y="112">Clients</text>
  <path d="M165 115 L205 115" class="arr" marker-end="url(#ah2)"/>
  <rect x="210" y="70" width="180" height="90" rx="8" class="box cn"/><text x="300" y="104">Connector</text><text x="300" y="126" class="sm">maxConnections</text>
  <path d="M395 115 L435 115" class="arr" marker-end="url(#ah2)"/>
  <rect x="440" y="70" width="150" height="90" rx="8" class="box q"/><text x="515" y="104">Executor queue</text><text x="515" y="126" class="sm">unbounded</text>
  <path d="M595 115 L635 115" class="arr" marker-end="url(#ah2)"/>
  <rect x="640" y="70" width="170" height="90" rx="8" class="box th"/><text x="725" y="104">Worker threads</text><text x="725" y="126" class="sm">maxThreads</text>
  <text x="450" y="200" class="sm">maxConnections reached: new connections are refused. All threads busy: requests wait in the queue.</text>
</svg>
<div class="note-small">Three limits in a row. The first one that fills up decides what the client sees.</div>

<style>
.tc .box { fill: rgba(0,0,0,0.03); stroke: #9aa0a6; stroke-width: 2; }
.tc .cn { stroke: #4aa3ff; } .tc .q { stroke: #f5b83d; } .tc .th { stroke: #6db33f; }
.tc .arr { stroke: #6db33f; stroke-width: 3; fill: none; marker-end: url(#ah1); }
.tc text { font-size: 16px; text-anchor: middle; fill: currentColor; }
.tc .sm { font-size: 12px; opacity: 0.75; }
</style>

---

# Tomcat: threads, connections and the queue

<table class="res-table">
<thead><tr><th>Setting</th><th>Meaning</th><th>Default in perf-app</th></tr></thead>
<tbody>
<tr><td><code>maxThreads</code></td><td>Requests running at the same time</td><td>200</td></tr>
<tr><td><code>acceptCount</code></td><td>OS backlog for connections not yet accepted; rarely the limit</td><td>100</td></tr>
<tr><td><code>maxConnections</code></td><td>Open connections the server accepts</td><td>8192</td></tr>
</tbody>
</table>

---

# Setting 1: maxThreads

**What it is:** the number of worker threads, so the number of requests that can run at the same moment. Default in perf-app: **200**.

**Example.** Each `/api/slow?delayMs=200` request keeps its thread for 0.2 s.

- 50 threads: ceiling = 50 ÷ 0.2 = **250 req/s**
- 10 threads: ceiling = 10 ÷ 0.2 = **50 req/s**

In Lab 3, 10 threads offered 300 req/s and achieved 49 req/s. Requests queued, and latency reached about 20 s.

<div class="two-col mt-4">
<div>

**Too low:** requests queue for a thread. Latency grows, but nothing is refused.

</div>
<div>

**Too high:** more threads share CPU and memory, and more objects stay alive, so GC work grows. Waiting moves to the database pool.

</div>
</div>

<div class="note-box mt-4">

Change it with `restart-main.sh 50 100 8192` (Lab 3). Predict the ceiling first, then measure.

</div>

---

# Setting 2: acceptCount

**What it is:** the operating-system backlog for connections Tomcat has not accepted yet. Default in perf-app: **100**.

**Analogy.** A full room (maxConnections) with a waiting room in front of it (acceptCount). The waiting room only fills after the room is full.

**Example.** With maxConnections = 50 and acceptCount = 100:

- Connections 1 to 50 are served at once.
- Connections 51 to 150 wait in the backlog.
- Connection 151 is refused.

In Lab 3, acceptCount = 0 and acceptCount = 500 gave the same result at 300 req/s on 10 threads: 49 req/s and about 20 s latency. The connection count never reached the backlog, because the limit was 8192.

<div class="two-col mt-4">
<div>

**Too low:** clients are refused as soon as maxConnections is reached, even during short bursts.

</div>
<div>

**Too high:** clients wait longer before they are refused. Timeouts hide the problem, and latency rises.

</div>
</div>

<div class="note-box mt-4">

acceptCount changes nothing until connections reach maxConnections. Check that first.

</div>

---

# Setting 3: maxConnections

**What it is:** the most connections Tomcat keeps open at once. Default in perf-app: **8192**.

**Example.** `restart-main.sh 10 100 50` sets maxConnections to 50. At 300 req/s on 10 threads, about **67% of requests failed** in the lab. With the default of 8192, the same load had 0% failures, but latency rose to about 20 s instead.

<div class="two-col mt-4">
<div>

**Too low:** refusals start under load, even when threads are idle, because new clients cannot get a connection.

</div>
<div>

**Too high:** no refusals, but connections use memory and the queue grows, so latency rises instead of errors.

</div>
</div>

<div class="note-box mt-4">

Watch `tomcat_connections_current_connections` on `/actuator/prometheus` during the test. If it sits at the limit, the limit is the bottleneck.

</div>

---

# Interactive: Tomcat under load

Set the arrival rate, how long each request holds a thread, and the pool limits. Watch the queue grow, and what happens when the connection limit is reached.

<TomcatSim />

---

# Quiz: the queue is full

<Quiz
  question="All worker threads are busy and the connection limit maxConnections has been reached. What does a new client see?"
  :options="['A slower response with the same latency', 'A refused connection or an error, because no connection slot is left', 'The server automatically adds threads', 'Nothing, the request is silently dropped and retried by Tomcat']"
  :answer="1"
  explain="maxConnections limits the connections Tomcat keeps open. When it is reached, new connections are refused. Requests already accepted wait in the executor queue, which has no fixed size, so their latency grows instead. Tomcat does not add threads beyond maxThreads."
/>

---

# Queueing: how a request waits

<div class="flow">
  <div class="flow-box">Request arrives</div>
  <div class="flow-arrow">→</div>
  <div class="flow-box slow">Executor queue<small>unbounded</small></div>
  <div class="flow-arrow">→</div>
  <div class="flow-box">Worker thread<small>maxThreads</small></div>
  <div class="flow-arrow">→</div>
  <div class="flow-box">Response</div>
</div>

<div class="two-col mt-8">
<div>

- Queue time is part of latency. The user feels it.
- A short queue with busy threads is an early sign of **saturation**.
- Refusal happens only when maxConnections is reached; the queue itself never refuses.

</div>
<div class="note-box">

When the queue grows, latency grows with it, even if each request does the same work.

</div>
</div>

---

# Keep-alive and timeouts

<table class="res-table">
<thead><tr><th>Setting</th><th>What it controls</th><th>Too short</th><th>Too long</th></tr></thead>
<tbody>
<tr><td>Keep-alive timeout</td><td>How long an idle connection stays open</td><td>Clients reconnect often, extra cost</td><td>Idle connections hold resources</td></tr>
<tr><td>Connection timeout</td><td>How long to wait to open a connection</td><td>Healthy calls fail under load</td><td>Callers wait too long to fail</td></tr>
<tr><td>Read timeout</td><td>How long to wait for a response</td><td>Slow but valid responses fail</td><td>Threads stay blocked for a long time</td></tr>
</tbody>
</table>

---

# Interactive: when is a connection reused?

A connection is reused when the next request arrives before the keep-alive timeout ends. Change the gap and the timeout, and watch the cost.

<KeepAlive />

---

# Timeouts in Spring Boot configuration

```properties
# Tomcat: how long an idle keep-alive connection stays open
server.tomcat.keep-alive-timeout=20s

# Outbound HTTP client (perf-app: app.downstream.*)
app.downstream.connect-timeout=2s
app.downstream.read-timeout=5s

# Database pool: how long a request waits for a connection
spring.datasource.hikari.connection-timeout=30000
```

<div class="note-box mt-4">

A timeout turns an unbounded wait into a bounded one. Pick values from your SLO, not from the defaults.

</div>

---

# Quiz: timeouts

<Quiz
  question="The read timeout for a downstream call is 60 seconds and the user gives up after 2 seconds. What is the main risk?"
  :options="['No risk, the user does not wait', 'Threads stay blocked on the downstream for up to 60 seconds per call', 'The JVM heap fills up immediately', 'The connection pool is always too large']"
  :answer="1"
  explain="The user has left, but the server thread keeps waiting on the downstream call until the read timeout expires. Under load these blocked threads exhaust the pool. Set timeouts close to the caller's own deadline."
/>

---

# Why more threads can hurt

<div class="three-cards">
  <div class="card c3">
    <h3>Context switching</h3>
    <p>The CPU switches between threads. Too many threads wastes time switching.</p>
  </div>
  <div class="card c3">
    <h3>Memory for stacks</h3>
    <p>Every thread has its own stack. Thousands of threads use a lot of memory.</p>
  </div>
  <div class="card c3">
    <h3>Shared resources</h3>
    <p>More threads means more requests competing for the same database pool.</p>
  </div>
</div>

<div class="note-box mt-8">

Doubling maxThreads often moves the bottleneck, not the limit. Measure before and after.

</div>

---
layout: section
---

# Lab 2 · Hands-on
## Find where the request waits

Work at your own pace. The full guide is `perf-app/labs/lab2/LAB2-GUIDE.md`.

- Start both instances: port 8080 and port 8081 (the downstream)
- Run `thread_wait` and `io_bound` with the same load
- Take thread dumps during each run and summarise them
- Write a diagnosis for each scenario, with one fix that would not help

Done when the results table and both diagnoses are written.

---
layout: section
---

# Lab 3 · Hands-on
## Find the Tomcat ceiling

Work at your own pace. The full guide is `perf-app/labs/lab3/LAB3-GUIDE.md`.

- Restart the main instance with a smaller thread pool, using `restart-main.sh`
- Drive a fixed request rate and find the knee and the ceiling
- Compare the measured ceiling with the formula: threads divided by hold time
- Find what `acceptCount` does, and what `maxConnections` does

Done when the results table is filled in and each question is answered.

---

# Lab 3 · Key objective

<div class="note-box">

**Set the Tomcat thread pool, drive a fixed request rate, and find the ceiling: the highest rate the server sustains before latency climbs and requests are lost.**

</div>

<div class="two-col mt-6">
<div>

**You will measure**

- The ceiling for three pool sizes: 200, 50 and 10 threads
- The knee, where latency starts to climb
- The refusal point, where Tomcat turns clients away

</div>
<div>

**You will compare**

- Measured ceiling with the formula
- `acceptCount` with `maxConnections`
- What a thread pool does with work it cannot serve yet

</div>
</div>

---

# Lab 3 · Key terms: the pool

<table class="res-table">
<thead><tr><th>Term</th><th>Meaning</th></tr></thead>
<tbody>
<tr><td><b>Worker thread</b></td><td>A Tomcat thread that runs one request from start to finish</td></tr>
<tr><td><b>maxThreads</b></td><td>The size of the worker pool</td></tr>
<tr><td><b>Hold time</b></td><td>How long one request keeps one thread busy. <code>/api/slow?delayMs=200</code> holds for 0.2 s</td></tr>
<tr><td><b>Ceiling</b></td><td><code>maxThreads / hold time</code>. The highest sustained rate the pool can serve. 50 threads at 0.2 s gives 250 req/s</td></tr>
<tr><td><b>Knee</b></td><td>The offered rate where latency starts to climb steeply, just below the ceiling. Below it p95 is flat; above it p95 rises fast</td></tr>
</tbody>
</table>

<div class="note-box mt-4">

**Example.** 50 threads, each request held for 0.2 s: ceiling = 50 / 0.2 = **250 req/s**. Offer 300 req/s and about 250 are served; the rest wait or are dropped. In the lab, 50 threads achieved 243 req/s against that 250.

</div>

---

# Lab 3 · Key terms: the limits

<table class="res-table">
<thead><tr><th>Term</th><th>Meaning</th></tr></thead>
<tbody>
<tr><td><b>Executor queue</b></td><td>Requests Tomcat has accepted but that wait for a free thread. They wait; they are not refused</td></tr>
<tr><td><b>acceptCount</b></td><td>The OS backlog for connections Tomcat has not accepted yet. Rarely filled while connections stay below maxConnections</td></tr>
<tr><td><b>maxConnections</b></td><td>The most connections Tomcat keeps open at once. At this limit it stops accepting; new clients wait in the backlog, then are refused</td></tr>
<tr><td><b>Refusal point</b></td><td>The offered load where clients start getting failed requests. Here it is set by maxConnections</td></tr>
<tr><td><b>Dropped iterations</b></td><td>Requests k6 wanted to send but could not, because no virtual user was free</td></tr>
</tbody>
</table>

<div class="note-box mt-4">

**Example.** With maxConnections = 50 and acceptCount = 100: connections 1 to 50 are served at once, connections 51 to 150 wait in the backlog, and connection 151 is refused. In the lab, acceptCount = 0 and acceptCount = 500 gave the same result, because the connection count never reached the backlog. Dropped iterations are k6's count of requests it could not send: at 300 req/s offered to 50 threads, 766 were dropped over 30 s.

</div>

---

# Lab 3 · Where a request waits

<div class="two-col mt-4">
<div>

**Path of one request**

1. The client connects. The OS queues it in the **acceptCount** backlog
2. Tomcat accepts it, if below **maxConnections**
3. It waits in the **executor queue** for a free thread
4. A worker thread holds it for the hold time (0.2 s)

</div>
<div>

**What each limit does when full**

- **Thread pool full:** requests queue and latency rises. Nothing is lost
- **maxConnections full:** new clients wait in the backlog, then are refused
- **acceptCount full:** new connections are refused at the OS level

</div>
</div>

<div class="note-box mt-6">

Lab 3 shows the first case with thread pools and the second with maxConnections. acceptCount changes nothing while maxConnections is not reached.

</div>
