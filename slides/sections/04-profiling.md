---
layout: section
---

# Part 4
## Profiling and diagnosis

---

# Why profile at all?

<svg viewBox="0 0 900 300" class="ladder">
  <rect x="30" y="10" width="300" height="50" rx="8" class="lv l1"/><text x="180" y="40">Symptom: checkout is slow</text>
  <rect x="60" y="78" width="300" height="50" rx="8" class="lv l2"/><text x="210" y="108">Metric: p99 up, CPU low, threads busy</text>
  <rect x="90" y="146" width="300" height="50" rx="8" class="lv l3"/><text x="240" y="176">Profile: where threads spend time</text>
  <rect x="120" y="214" width="300" height="50" rx="8" class="lv l4"/><text x="270" y="244">Code: the method or wait to change</text>
  <path d="M600 35 L840 35" class="down"/><text x="720" y="28">Each step narrows the search</text>
  <path d="M600 240 L840 240" class="down"/><text x="720" y="264">Skipping steps leads to guessing</text>
</svg>

<style>
.ladder .lv { stroke-width: 2; }
.ladder .l1 { fill: rgba(239,91,91,0.15); stroke: #ef5b5b; }
.ladder .l2 { fill: rgba(245,184,61,0.15); stroke: #f5b83d; }
.ladder .l3 { fill: rgba(74,163,255,0.15); stroke: #4aa3ff; }
.ladder .l4 { fill: rgba(109,179,63,0.15); stroke: #6db33f; }
.ladder .down { stroke: #9aa0a6; stroke-width: 2; stroke-dasharray: 5 4; }
.ladder text { font-size: 16px; text-anchor: middle; fill: currentColor; }
</style>

---

# Java Flight Recorder and Mission Control

<div class="two-col">
<div>

**Start a recording on a running app**

```bash
jcmd <pid> JFR.start name=lab duration=60s filename=/tmp/lab.jfr
```

**Or at startup**

```bash
java -XX:StartFlightRecording=duration=60s,filename=lab.jfr -jar app.jar
```

</div>
<div>

- **JFR** records events with low overhead
- **Java Mission Control (JMC)** opens the file and shows the views
- Open the recording in JMC, then check CPU, memory, threads and GC

</div>
</div>

---

# Diagram: the JFR workflow

<svg viewBox="0 0 900 220" class="jfr">
  <rect x="10" y="70" width="170" height="80" rx="8" class="b"/><text x="95" y="110">Running app</text><text x="95" y="132" class="sm">under load</text>
  <rect x="230" y="70" width="170" height="80" rx="8" class="b"/><text x="315" y="110">JFR recording</text><text x="315" y="132" class="sm">events, samples</text>
  <rect x="450" y="70" width="170" height="80" rx="8" class="b"/><text x="535" y="110">.jfr file</text><text x="535" y="132" class="sm">copy it off the box</text>
  <rect x="670" y="70" width="220" height="80" rx="8" class="b hot"/><text x="780" y="110">JMC views</text><text x="780" y="132" class="sm">CPU, memory, threads, GC</text>
  <path d="M185 110 L225 110" class="a"/><path d="M405 110 L445 110" class="a"/><path d="M625 110 L665 110" class="a"/>
  <text x="450" y="190" class="sm">Record during the slow period, not before or after it. Keep the recording to the test window.</text>
</svg>

<style>
.jfr .b { fill: rgba(0,0,0,0.03); stroke: #9aa0a6; stroke-width: 2; }
.jfr .hot { stroke: #6db33f; fill: rgba(109,179,63,0.12); }
.jfr .a { stroke: #6db33f; stroke-width: 3; }
.jfr text { font-size: 17px; text-anchor: middle; fill: currentColor; }
.jfr .sm { font-size: 13px; opacity: 0.75; }
</style>

---

# Which tool answers which question?

<table class="res-table">
<thead><tr><th>Question</th><th>Tool</th></tr></thead>
<tbody>
<tr><td>Which methods use the most CPU?</td><td>JFR CPU profile</td></tr>
<tr><td>Which code allocates the most memory?</td><td>JFR allocation profile</td></tr>
<tr><td>Where are threads waiting or blocked?</td><td>Thread dump (<code>jcmd &lt;pid&gt; Thread.print</code>)</td></tr>
<tr><td>What is using the heap?</td><td>Class histogram or heap dump</td></tr>
<tr><td>How often is GC running?</td><td><code>-Xlog:gc</code> and JFR GC events</td></tr>
<tr><td>What is the trend over time?</td><td>Micrometer metrics and Prometheus</td></tr>
</tbody>
</table>

---

# Quiz: choose the tool

<Quiz
  question="p99 latency rises during a burst. CPU is low and many threads show as BLOCKED. Which tool do you use first?"
  :options="['A heap dump, because memory is the usual cause', 'A thread dump, to see which monitor the threads wait for', 'A CPU profile, because the threads are blocked', 'A load test with more users']"
  :answer="1"
  explain="BLOCKED threads point to a lock. A thread dump shows which monitor they are waiting for and which thread owns it. A CPU profile shows work, not waiting, and a heap dump does not show locks."
/>

---

# Thread states

Every thread in a dump has one state. Click each state to see what it means for performance.

<ThreadStates />

---

# Quiz: BLOCKED or WAITING?

<Quiz
  question="Many threads are in WAITING, parked in a thread pool queue, and the pool has no work. What does this suggest?"
  :options="['A lock is held too long', 'The pool is idle, so the bottleneck is elsewhere, probably upstream', 'The heap is full', 'The CPU is saturated']"
  :answer="1"
  explain="Idle pool threads are normal. They wait for work. If the pool is idle, the slow part is somewhere else in the request path, so look upstream at the callers or at the traffic arriving."
/>

---

# Reading a thread dump

Take a dump while the app is slow:

```bash
jcmd <pid> Thread.print > dump1.txt
```

Look for many threads in the same state, in the same method. Then take two more dumps a few seconds apart. The threads that stay put are the ones that matter.

---

# Example: a dump excerpt (illustrative)

```text
"http-nio-8080-exec-17" #58 RUNNABLE
   at java.net.SocketInputStream.socketRead0(Native Method)
   at ...HttpClient.send(HttpClient.java:412)
   at com.training.perf.io.IoController.io(IoController.java:31)

"http-nio-8080-exec-23" #64 BLOCKED on java.lang.Object@4a7d9c2e
   at com.training.perf.load.LockController.locked(LockController.java:19)
   - waiting to lock <0x000000076ab3d210> (owned by "http-nio-8080-exec-9")
```

<div class="note-box mt-4">

The first thread is RUNNABLE, but it is waiting on a socket. The second is BLOCKED on a monitor owned by another thread. They need different fixes.

</div>

---

# Diagram: three dumps, one question

<svg viewBox="0 0 900 230" class="dumps">
  <text x="30" y="30" class="h">Dump 1 (t = 0 s)</text><text x="330" y="30" class="h">Dump 2 (t = 5 s)</text><text x="630" y="30" class="h">Dump 3 (t = 10 s)</text>
  <rect x="30" y="45" width="250" height="150" rx="8" class="box"/><rect x="330" y="45" width="250" height="150" rx="8" class="box"/><rect x="630" y="45" width="250" height="150" rx="8" class="box"/>
  <rect x="45" y="60" width="220" height="30" class="ok"/><text x="155" y="80">exec-3 in socketRead</text>
  <rect x="45" y="100" width="220" height="30" class="bad"/><text x="155" y="120">exec-9 in lock</text>
  <rect x="345" y="60" width="220" height="30" class="ok"/><text x="455" y="80">exec-7 in socketRead</text>
  <rect x="345" y="100" width="220" height="30" class="bad"/><text x="455" y="120">exec-9 in lock</text>
  <rect x="645" y="60" width="220" height="30" class="ok"/><text x="755" y="80">exec-2 in socketRead</text>
  <rect x="645" y="100" width="220" height="30" class="bad"/><text x="755" y="120">exec-9 in lock</text>
  <text x="450" y="215" class="sm">exec-9 stays in the same frame across dumps: that is the one to study.</text>
</svg>

<style>
.dumps .h { font-size: 15px; font-weight: 700; fill: currentColor; }
.dumps .box { fill: rgba(0,0,0,0.03); stroke: #9aa0a6; stroke-width: 2; }
.dumps .ok { fill: rgba(74,163,255,0.2); stroke: #4aa3ff; }
.dumps .bad { fill: rgba(239,91,91,0.25); stroke: #ef5b5b; }
.dumps text { font-size: 14px; text-anchor: middle; fill: currentColor; }
.dumps .sm { font-size: 14px; opacity: 0.8; }
</style>

---

# CPU profiling and hot methods

<div class="two-col">
<div>

A **hot method** is a method where most CPU samples land.

In JMC, look at the top frames of the CPU profile, then at the call tree above them.

</div>
<div class="note-box">

**In perf-app:** `/api/cpu` spends its time in SHA-256 hashing inside `CpuController.burn`. It should appear as the hot method under load.

</div>
</div>

---

# Interactive: fix the top frame

Turn the cache on. The hashing cost drops, and the other frames move up the list.

<HotMethods />

---

# Quiz: reading a CPU profile

<Quiz
  question="A CPU profile shows 62 percent of samples in one hashing method. Which step makes the most sense next?"
  :options="['Add more cores before changing code', 'Check whether the hashing is needed on every request, and cache or reduce it', 'Increase the heap', 'Ignore it, because 62 percent is normal']"
  :answer="1"
  explain="The hot method is where the CPU goes. Question whether the work is needed each time, then cache, batch or remove it. More cores only spread the same work and do not reduce it."
/>

---

# Allocation profiling

<div class="two-col">
<div>

Allocation profiling shows **which code creates objects**, and how many.

- High allocation rate means frequent young-generation GC
- Compare the allocation view with the GC view in JMC

</div>
<div class="note-box">

**In perf-app:** `/api/report` builds about 1 KB of strings per row on every request. Run it and find those allocations in the recording.

</div>
</div>

---

# Quiz: allocation

<Quiz
  question="An endpoint allocates 500 MB per second, and the young generation is 100 MB. Roughly how many minor GCs per second is that?"
  :options="['0.2 per second', '5 per second', '50 per second', '500 per second']"
  :answer="1"
  explain="Minor GCs per second = allocation rate divided by young generation size = 500 / 100 = 5. Reducing allocations or enlarging the young generation both lower this number."
/>

---

# Heap analysis

<div class="two-col">
<div>

**Quick view: class histogram**

```bash
jcmd <pid> GC.class_histogram
```

**Full view: heap dump**

```bash
jcmd <pid> GC.heap_dump /tmp/heap.hprof
```

</div>
<div>

- Look for classes with very large instance counts
- A leak shows objects that stay alive after GC
- Heap dumps can be large. Take them on a test machine.

</div>
</div>

---

# Example: a class histogram (illustrative)

```text
 num     #instances         #bytes  class name
----------------------------------------------
   1:        812430       38999040  java.lang.String
   2:        812430       19498320  [C
   3:        401220        9628880  java.util.HashMap$Node
   4:         96100        3075200  com.training.perf.domain.OrderView
```

<div class="note-box mt-4">

A large count that grows between two histograms taken minutes apart is a leak candidate. Here, the String and HashMap counts are high. Find who holds them in the heap dump.

</div>

---

# Quiz: is it a leak?

<Quiz
  question="The instance count of one class grows from 100000 to 900000 over one hour, and it stays high after full GCs. What is the best conclusion?"
  :options="['Normal caching, no action needed', 'Probable leak: objects stay reachable, so find the reference chain in a heap dump', 'Only a CPU issue', 'The young generation is too big']"
  :answer="1"
  explain="Objects that keep growing and survive full GCs are reachable from some root. The heap dump shows the reference chain that keeps them alive, which is where the fix goes."
/>

---

# Worked diagnosis in four steps

<div class="flow steps">
  <div class="flow-box">1. Symptom<small>checkout p99 is 4 s at peak</small></div>
  <div class="flow-arrow">→</div>
  <div class="flow-box">2. Evidence<small>busy threads 200 of 200, CPU 30%</small></div>
  <div class="flow-arrow">→</div>
  <div class="flow-box">3. Hypothesis<small>threads wait on the pool</small></div>
  <div class="flow-arrow">→</div>
  <div class="flow-box">4. Fix<small>one change, same test</small></div>
</div>

<div class="mt-8 text-lg">

Write the symptom in the user's words. The evidence comes from metrics and a thread dump. The hypothesis must predict what the dump will show. Only then change code or config.

</div>

---

# Lab 4 and 5: JVM tuning and diagnosis

<div class="lab-card">

**Lab 4:** run `/api/report` with different heap sizes. Compare GC frequency and pause times with `-Xlog:gc`.

**Lab 5:** a "mystery slow" build has three planted problems. Use JFR, JMC and thread dumps to find them. Write a diagnosis in the template: symptom, evidence, hypothesis, fix.

</div>

<div class="mt-6 text-lg opacity-80">

Pairs work best for Lab 5. One person drives the load, the other reads the recording.

</div>
