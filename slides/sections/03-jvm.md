---
layout: section
---

# Part 3
## The JVM: memory, garbage collection and containers

---

# The JVM memory model

<div class="mem-grid">
  <div class="mem heap">
    <h3>Heap</h3>
    <div class="mem-row">
      <div class="gen young">Young generation<small>new objects</small></div>
      <div class="gen old">Old generation<small>long-lived objects</small></div>
    </div>
    <small>Where your objects live. Garbage collection cleans it.</small>
  </div>
  <div class="mem nonheap">
    <h3>Non-heap</h3>
    <small>Metaspace (class metadata)</small><br/>
    <small>Thread stacks</small><br/>
    <small>Code cache (compiled code)</small>
  </div>
</div>

---

# Diagram: objects move through the generations

<svg viewBox="0 0 900 260" class="jvm">
  <rect x="10" y="60" width="330" height="150" rx="10" class="space eden"/><text x="175" y="50">Young: Eden</text><text x="175" y="130" class="sub">new objects are born here</text>
  <rect x="350" y="60" width="130" height="150" rx="10" class="space surv"/><text x="415" y="50">Survivor S0 / S1</text><text x="415" y="130" class="sub">survived 1 or more GCs</text>
  <rect x="490" y="60" width="400" height="150" rx="10" class="space old"/><text x="690" y="50">Old generation</text><text x="690" y="130" class="sub">promoted after enough GCs</text>
  <path d="M250 135 L270 135" class="flow"/><path d="M490 135 L510 135" class="flow"/>
  <text x="450" y="235" class="sub">Minor GC: Eden and survivors are cleaned often. Major GC: old generation, less often and slower.</text>
</svg>
<div class="note-small">Most objects die young in Eden. The ones that live long move to the old generation, where cleaning costs more.</div>

<style>
.jvm .space { stroke-width: 2; }
.jvm .eden { fill: rgba(109,179,63,0.15); stroke: #6db33f; }
.jvm .surv { fill: rgba(74,163,255,0.15); stroke: #4aa3ff; }
.jvm .old { fill: rgba(245,184,61,0.15); stroke: #f5b83d; }
.jvm .flow { stroke: #9aa0a6; stroke-width: 3; }
.jvm text { font-size: 16px; text-anchor: middle; fill: currentColor; }
.jvm .sub { font-size: 13px; opacity: 0.75; }
</style>

---

# Object allocation and garbage collection

<div class="two-col">
<div>

Every `new` creates an object in the **young generation**.

Most objects die young:

- A request creates a few objects, then no longer uses them
- The garbage collector (GC) reclaims them

</div>
<div>

**Two kinds of collection**

- **Minor GC:** cleans the young generation. Fast and frequent.
- **Major GC:** cleans the old generation. Slower, can pause the app longer.

</div>
</div>

---

# Diagram: one GC cycle

<svg viewBox="0 0 900 230" class="gcc">
  <rect x="20" y="80" width="170" height="70" rx="8" class="box"/><text x="105" y="112">Allocate in Eden</text>
  <rect x="235" y="80" width="170" height="70" rx="8" class="box"/><text x="320" y="112">Eden fills up</text>
  <rect x="450" y="80" width="170" height="70" rx="8" class="box hot"/><text x="535" y="112">Minor GC</text><text x="535" y="132" class="sm">copy live objects</text>
  <rect x="665" y="80" width="210" height="70" rx="8" class="box"/><text x="770" y="112">Old objects: promoted</text><text x="770" y="132" class="sm">old fills, major GC</text>
  <path d="M190 115 L230 115" class="arr"/><path d="M405 115 L445 115" class="arr"/><path d="M620 115 L660 115" class="arr"/>
  <text x="450" y="200" class="sm">The application pauses during GC. Pause length grows with the live objects copied.</text>
</svg>

<style>
.gcc .box { fill: rgba(0,0,0,0.03); stroke: #9aa0a6; stroke-width: 2; }
.gcc .hot { stroke: #ef5b5b; fill: rgba(239,91,91,0.12); }
.gcc .arr { stroke: #6db33f; stroke-width: 3; }
.gcc text { font-size: 15px; text-anchor: middle; fill: currentColor; }
.gcc .sm { font-size: 12px; opacity: 0.75; }
</style>

---

# Interactive: how often does the young generation fill?

Change the young generation size and the allocation rate. The GC time share shows the cost to the application.

<HeapSim />

---

# Quiz: the young generation

<Quiz
  question="The allocation rate stays the same, but the young generation doubles. What happens to minor GC frequency?"
  :options="['It doubles', 'It halves', 'It stays the same', 'It disappears, because the young generation is never collected']"
  :answer="1"
  explain="Minor GCs per second = allocation rate divided by the young generation size. Doubling the size halves the frequency. Each minor GC may take a little longer, so check the GC time share, not only the count."
/>

---

# Reading a GC log

Start the app with GC logging:

```bash
java -Xlog:gc -jar target/perf-app-0.0.1-SNAPSHOT.jar
```

Example lines (illustrative):

```text
[2.512s][info][gc] GC(12) Pause Young (Normal) (G1 Evacuation Pause) 256M->31M(512M) 4.812ms
[9.803s][info][gc] GC(13) Pause Young (Normal) (G1 Evacuation Pause) 256M->33M(512M) 5.104ms
[14.20s][info][gc] GC(14) Pause Full (G1 Compaction Pause) 480M->210M(512M) 812.409ms
```

<div class="note-box mt-4">

Look at three things: how often the pauses occur, how long each takes, and how much memory is left after the collection (the second number). A full pause of 800 ms explains a p99 spike.

</div>

---

# Quiz: read the GC log

<Quiz
  question="In the log above, which line most likely explains a p99 latency spike?"
  :options="['GC(12), a young pause of 4.8 ms', 'GC(13), a young pause of 5.1 ms', 'GC(14), a full pause of 812 ms', 'None of them, GC never affects latency']"
  :answer="2"
  explain="Young pauses of a few milliseconds are rarely visible at p99. A full pause of about 800 ms stops every request for that time, which shows up directly in the tail."
/>

---

# G1 and modern JVM defaults

<div class="two-col">
<div>

**Java 21 defaults**

- **G1 GC** on most server machines
- Heap sized as a percentage of available memory
- **Container-aware:** reads the container's memory and CPU limits

</div>
<div>

**What G1 does**

- Splits the heap into regions
- Aims to meet a pause-time target
- Collects the regions with the most garbage first

</div>
</div>

<div class="mt-6 text-lg">

You rarely need to change the GC. **First check the heap size and the allocation rate.**

</div>

---

# Diagram: G1 splits the heap into regions

<svg viewBox="0 0 900 230" class="g1">
  <rect x="20" y="40" width="120" height="70" class="r e"/><text x="80" y="82">Eden</text>
  <rect x="150" y="40" width="120" height="70" class="r e"/><text x="210" y="82">Eden</text>
  <rect x="280" y="40" width="120" height="70" class="r s"/><text x="340" y="82">Survivor</text>
  <rect x="410" y="40" width="120" height="70" class="r o"/><text x="470" y="82">Old</text>
  <rect x="540" y="40" width="120" height="70" class="r o"/><text x="600" y="82">Old</text>
  <rect x="670" y="40" width="120" height="70" class="r h"/><text x="730" y="82">Humongous</text>
  <rect x="20" y="125" width="120" height="70" class="r f"/><text x="80" y="167">Free</text>
  <rect x="150" y="125" width="120" height="70" class="r f"/><text x="210" y="167">Free</text>
  <rect x="280" y="125" width="120" height="70" class="r o"/><text x="340" y="167">Old</text>
  <rect x="410" y="125" width="120" height="70" class="r f"/><text x="470" y="167">Free</text>
  <rect x="540" y="125" width="120" height="70" class="r e"/><text x="600" y="167">Eden</text>
  <rect x="670" y="125" width="120" height="70" class="r f"/><text x="730" y="167">Free</text>
  <text x="450" y="220" class="sm">Regions have the same size. The GC picks the regions with the most garbage first.</text>
</svg>

<style>
.g1 .r { stroke: #9aa0a6; stroke-width: 1.5; }
.g1 .e { fill: rgba(109,179,63,0.25); } .g1 .s { fill: rgba(74,163,255,0.25); }
.g1 .o { fill: rgba(245,184,61,0.25); } .g1 .h { fill: rgba(239,91,91,0.25); } .g1 .f { fill: rgba(0,0,0,0.04); }
.g1 text { font-size: 15px; text-anchor: middle; fill: currentColor; }
.g1 .sm { font-size: 13px; opacity: 0.75; }
</style>

---

# Heap sizing: -Xms and -Xmx

<div class="two-col">
<div>

<div class="formula small">

`-Xms512m` &nbsp; start size<br/>
`-Xmx1g` &nbsp; maximum size

</div>

**Too small:** frequent GC, then `OutOfMemoryError`.

**Too large:** long GC pauses when the old generation fills.

</div>
<div>

**Set it deliberately**

- Start from the measured live set, not from a guess
- Leave headroom for allocation peaks
- Compare two sizes with the GC log, the way Lab 4 does

</div>
</div>

---

# Containers: the JVM must know its limits

<div class="three-cards">
  <div class="card c1">
    <h3>CPU limit</h3>
    <p>The JVM sizes thread pools and GC threads from the CPU count it sees.</p>
    <small>Over quota, the container is throttled.</small>
  </div>
  <div class="card c2">
    <h3>Memory limit</h3>
    <p>Heap plus non-heap must fit inside the container limit.</p>
    <small>Exceed it and the kernel kills the process (OOMKilled).</small>
  </div>
  <div class="card c3">
    <h3>Heap as a share</h3>
    <p><code>-XX:MaxRAMPercentage</code> sizes the heap from the container memory.</p>
    <small>Or set -Xmx explicitly and measure.</small>
  </div>
</div>

<div class="mt-8 note-box">

The heap is only part of the memory the JVM uses. Thread stacks and native memory come on top.

</div>

---

# Interactive: will the container survive?

Set the container limit, the heap share, and the thread count. The footprint shows whether the JVM fits.

<ContainerSim />

---

# Quiz: which error means which limit

<Quiz
  question="A Java process logs OutOfMemoryError: Java heap space. Another container is restarted with status OOMKilled. Which statement is right?"
  :options="['Both are the same thing', 'The first is the heap limit inside Java, the second is the container memory limit enforced by the kernel', 'Both are caused by too many CPU cores', 'OOMKilled is a Java exception that the app can catch']"
  :answer="1"
  explain="OutOfMemoryError is thrown by the JVM when the heap is full. OOMKilled means the kernel stopped the whole process because its total memory, heap plus everything else, went over the container limit."
/>

---

# CPU saturation on the JVM

<div class="flow steps">
  <div class="flow-box">CPU near 100%<small>process_cpu_usage</small></div>
  <div class="flow-arrow">→</div>
  <div class="flow-box">Find hot methods<small>JFR CPU profile</small></div>
  <div class="flow-arrow">→</div>
  <div class="flow-box">Reduce work<small>or add capacity</small></div>
</div>

<div class="two-col mt-8">
<div>

- Application threads compete with GC and JIT threads for CPU
- Latency rises for every request, not only the slow ones
- Compare with thread waiting: there CPU stays low

</div>
<div class="note-box">

Check CPU and busy threads together. High CPU with busy threads means work. Low CPU with busy threads means waiting.

</div>
</div>

---

# Interactive: CPU limits and throttling

The container may use only a fixed number of cores. When the threads want more, the kernel throttles them.

<CpuThrottle />

---

# Quiz: throttling

<Quiz
  question="A container limit is 2 cores and its threads want 4 cores. What happens?"
  :options="['Nothing, the JVM uses only 2 cores', 'About half of the wanted CPU time is throttled, so requests take about twice as long', 'The JVM automatically increases the limit', 'The heap is resized to use the spare CPU']"
  :answer="1"
  explain="Half of the wanted CPU time is not granted. Work that needs 4 cores of time takes twice as long on 2 cores. The latency rises for every request, even though host CPU graphs may look fine."
/>

---

# GC pauses versus throughput

<div class="tradeoff">
  <div class="t-side">
    <h3>Small pauses</h3>
    <p>Collect often and briefly. Keeps latency steady.</p>
    <small>Costs CPU time for every collection.</small>
  </div>
  <div class="t-mid">vs</div>
  <div class="t-side">
    <h3>High throughput</h3>
    <p>Collect less often. More time for real work.</p>
    <small>Individual pauses can be longer.</small>
  </div>
</div>

<div class="mt-8 note-box">

There is no setting that gives both perfect pauses and maximum throughput. Choose based on the service-level target.

</div>

---

# Quiz: the trade-off

<Quiz
  question="A batch job reports nightly and only cares about total time. A checkout API cares about p99. Which collector setting fits each one?"
  :options="['Both should use the smallest pauses possible', 'The batch job favours throughput; the checkout API favours short pauses', 'Both should use the largest heap with no GC logging', 'Neither matters, only CPU count does']"
  :answer="1"
  explain="Throughput-oriented settings suit batch work, where a few long pauses are fine. Latency-oriented settings suit the API, where a pause adds directly to the tail. Pick the setting from the target you are measured against."
/>

---

# JVM knobs and what they change

<table class="res-table">
<thead><tr><th>Knob</th><th>Changes</th><th>Watch</th></tr></thead>
<tbody>
<tr><td><code>-Xmx</code> and <code>-Xms</code></td><td>Heap ceiling and start size</td><td>GC frequency, OutOfMemoryError</td></tr>
<tr><td><code>MaxRAMPercentage</code></td><td>Heap as a share of the container limit</td><td>OOMKilled, headroom for non-heap</td></tr>
<tr><td><code>-Xlog:gc</code></td><td>Logs each GC event</td><td>Pause length and frequency</td></tr>
<tr><td>GC choice (G1, Parallel)</td><td>Pause and throughput trade-off</td><td>p99 and total time</td></tr>
<tr><td>CPU limit (container)</td><td>Cores available to threads</td><td>Throttling, latency for every request</td></tr>
</tbody>
</table>

<div class="note-box mt-6">

Change one knob, run the same test, compare with the baseline. Lab 4 walks through the heap and GC knobs.
</div>

---
layout: section
---

# Lab 4 · Hands-on
## Heap, collectors and the GC log

Work at your own pace. The full guide is `perf-app/labs/lab4/LAB4-GUIDE.md`.

- Write a memory budget before you test: concurrent users x memory per request
- Run the heap sweep: 256 MB, 512 MB and 1 GB with G1
- Compare G1 and Parallel at 1 GB, and repeat each run three times
- Read five GC log lines by hand, and explain each one

Done when the results table is complete and each question is answered.

---

# Lab 4 · Key objective

<div class="note-box">

**Find how heap size and garbage collector choice change the latency and failure rate of an allocation-heavy endpoint, and read the GC log that explains the change.** Each response holds a large temporary report, so the JVM must keep that data alive while it serves 20 users at once.

</div>

<div class="two-col mt-6">
<div>

**The results table holds**

- Failed requests, throughput, p95 and p99
- Pauses: young and full, mean and maximum
- Share of the test window spent paused
- The three-run median for G1 and Parallel at 1 GB

</div>
<div>

**The endpoint under test**

- `GET /api/report?rows=20000`, 20 users, 30 s
- Heap sizes: 256 MB, 512 MB and 1 GB
- Collectors: G1 (default) and Parallel
- Logs: one GC log per run, from `-Xlog:gc`

</div>
</div>

---

# Lab 4 · What you will learn

<div class="two-col">
<div>

1. **Memory budget:** concurrent users × memory per request must fit in the heap
2. **OutOfMemoryError:** the heap is too small for the live data
3. **G1 log line:** pause type and cause, memory before and after, pause time

</div>
<div>

4. **Pause share:** GC share, mean and maximum pause, and their link to p95 and p99
5. **G1 vs Parallel:** why fewer, longer pauses can give the better p95
6. **Repeat runs:** one run is noisy, so report the median of three

</div>
</div>

---

# Lab 4 · Key terms with an example

<div class="two-col">
<div>

**Memory budget:** concurrent users × memory per response.

**Example:** 20 users × 40 MB (nominal) = 800 MB. The estimate says even 512 MB should fail. In our run only 256 MB failed, so the estimate is an upper bound, not a measurement.

**GC share:** time paused ÷ test window.

**Example:** 18 s paused in a 30 s window = 60%. Our 256 MB run had 90%.

</div>
<div>

**Young pause:** cleans new objects. Frequent, short.

**Full pause:** cleans the whole heap. Frequent full pauses mean the heap is too small for the live data.

**OutOfMemoryError:** the JVM could not find room for a new object. The request fails.

**Median of three:** the middle value of three runs. Our G1 runs at 1 GB gave 99, 101 and 101 req/s; the median is 101.

</div>
</div>

---

# G1 and Parallel: how they differ

<table class="res-table">
<thead><tr><th></th><th>Parallel</th><th>G1</th></tr></thead>
<tbody>
<tr><td>Heap layout</td><td>Two big areas: young and old</td><td>Many equal regions. Any region can be young or old</td></tr>
<tr><td>What a pause does</td><td>Cleans the whole young area in one go. Full pauses clean the whole heap</td><td>Cleans a chosen set of regions, aiming for a target pause time</td></tr>
<tr><td>Goal</td><td>Throughput: as much work done as possible</td><td>Predictable, short pauses</td></tr>
<tr><td>Pause pattern</td><td>Fewer, longer pauses</td><td>Many short pauses</td></tr>
<tr><td>Background work</td><td>Almost none</td><td>Marks old regions while the app runs</td></tr>
<tr><td>Default</td><td>Not the default</td><td>Default on most server machines since Java 9</td></tr>
</tbody>
</table>

<div class="note-box mt-6">

Both collectors free the same memory. The difference is how the work is split: Parallel makes fewer, longer pauses; G1 makes many short ones.

</div>
