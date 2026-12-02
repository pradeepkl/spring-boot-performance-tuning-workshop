---
layout: section
---

# Day 1 review

Check your understanding across the whole day.

---

# Day 1 takeaways

<div class="takeaways">
  <div class="tk"><b>1</b> Measure first. Record a baseline before any change.</div>
  <div class="tk"><b>2</b> Use percentiles (p95, p99). Averages hide the slow users.</div>
  <div class="tk"><b>3</b> Low CPU and high latency usually means waiting, not working.</div>
  <div class="tk"><b>4</b> Threads are a shared pool. More threads can move the bottleneck, not remove it.</div>
  <div class="tk"><b>5</b> Heap and GC behaviour show up as latency spikes. Read the GC log.</div>
  <div class="tk"><b>6</b> Change one variable at a time, and repeat the same test.</div>
</div>

---

# Self-check 1: measuring and queues

<Quiz
  question="Concurrency is 80 requests in flight and average latency is 400 ms. What is the throughput, if nothing else limits it?"
  :options="['20 req/s', '200 req/s', '32 req/s', '800 req/s']"
  :answer="1"
  explain="Throughput = concurrency / latency = 80 / 0.4 s = 200 req/s. This is Little's law in its simplest form."
/>

---

# Self-check 2: the JVM

<Quiz
  question="A service shows OutOfMemoryError in its log and the container was never OOMKilled. What is the most likely first check?"
  :options="['The heap ceiling (-Xmx) and what fills it, using a class histogram or heap dump', 'The number of CPU cores', 'The network card speed', 'Whether the load test ran on a Friday']"
  :answer="0"
  explain="OutOfMemoryError is a heap event inside the JVM. Check the ceiling and find what is filling the heap. The CPU and network are not the cause of a heap error."
/>

---

# Self-check 3: profiling

<Quiz
  question="During a slow period, threads are BLOCKED on the same monitor in every thread dump. Which evidence would confirm the lock is the cause?"
  :options="['CPU at 100 percent', 'The owner thread holds the monitor for a long time, and removing the contention lowers p99 in a repeat test', 'The heap is 80 percent full', 'The garbage collector ran once']"
  :answer="1"
  explain="A shared lock is confirmed by the owner holding it for a long time, and by a repeat test showing p99 falls when the contention is removed. CPU or heap numbers alone do not prove a lock problem."
/>

---

# Common mistakes

<table class="res-table">
<thead><tr><th>Mistake</th><th>Why it misleads</th><th>What to do instead</th></tr></thead>
<tbody>
<tr><td>Reporting the average</td><td>Hides the slow users</td><td>Report p50, p95 and p99 together</td></tr>
<tr><td>Changing three things at once</td><td>You cannot tell which one helped</td><td>One change, same test, compare with baseline</td></tr>
<tr><td>Adding cores for a DB-bound service</td><td>The bottleneck is the pool, not the CPU</td><td>Find the smallest capacity first</td></tr>
<tr><td>Reading low CPU as an idle app</td><td>Threads may be busy and waiting</td><td>Check busy threads and a thread dump</td></tr>
<tr><td>Trusting one test run</td><td>Noise can exceed the change</td><td>Repeat runs and report the spread</td></tr>
</tbody>
</table>

---

# Concept map: how Day 1 connects

<svg viewBox="0 0 900 330" class="cmap">
  <rect x="330" y="130" width="240" height="60" rx="10" class="c core"/><text x="450" y="166">Load and latency</text>
  <rect x="20" y="20" width="200" height="50" rx="8" class="c"/><text x="120" y="50">Percentiles</text>
  <rect x="350" y="20" width="200" height="50" rx="8" class="c"/><text x="450" y="50">Little's law</text>
  <rect x="680" y="20" width="200" height="50" rx="8" class="c"/><text x="780" y="50">Saturation</text>
  <rect x="20" y="130" width="200" height="50" rx="8" class="c"/><text x="120" y="160">Threads and queue</text>
  <rect x="680" y="130" width="200" height="50" rx="8" class="c"/><text x="780" y="160">Bottleneck</text>
  <rect x="20" y="240" width="200" height="50" rx="8" class="c"/><text x="120" y="270">JVM and GC</text>
  <rect x="350" y="240" width="200" height="50" rx="8" class="c"/><text x="450" y="270">Profiling</text>
  <rect x="680" y="240" width="200" height="50" rx="8" class="c"/><text x="780" y="270">Baseline and tests</text>
  <path d="M120 70 L120 130" class="l"/><path d="M450 70 L450 130" class="l"/><path d="M780 70 L780 130" class="l"/>
  <path d="M220 155 L330 155" class="l"/><path d="M570 155 L680 155" class="l"/>
  <path d="M120 180 L120 240" class="l"/><path d="M450 190 L450 240" class="l"/><path d="M780 180 L780 240" class="l"/>
</svg>

<style>
.cmap .c { fill: rgba(0,0,0,0.03); stroke: #9aa0a6; stroke-width: 2; }
.cmap .core { fill: rgba(109,179,63,0.2); stroke: #6db33f; }
.cmap .l { stroke: #6db33f; stroke-width: 2; }
.cmap text { font-size: 17px; text-anchor: middle; fill: currentColor; }
</style>

---

# Day 2 preview

<div class="takeaways">
  <div class="tk"><b>Database</b> HikariCP, pool sizing, transaction boundaries</div>
  <div class="tk"><b>HTTP clients</b> Connection pooling and timeouts for downstream calls</div>
  <div class="tk"><b>Reactive</b> When non-blocking helps, and when it adds complexity</div>
  <div class="tk"><b>Async</b> Executor sizing, queues and backpressure</div>
</div>

---
layout: end
---

# Questions?

<div class="mt-6 text-lg opacity-80">

Keep the lab guide and the perf-app README open for the labs.

</div>
