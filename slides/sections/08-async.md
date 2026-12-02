---
layout: section
---

# Part 7
## Async processing and executor tuning

---

# @Async

<div class="two-col">
<div>

`@Async` runs a method on a task executor, so the caller does not wait for it.

```java
@Async
public CompletableFuture<Report> build(long id) { ... }
```

It needs `@EnableAsync` and a bean in another class, called through the proxy. A call from inside the same class skips the proxy and runs synchronously.

</div>
<div class="note-box">

Moving work to another thread does not make the work cheaper. It moves the wait, and it moves the risk of overload to the executor's queue.

</div>
</div>

---

# ThreadPoolTaskExecutor

<div class="two-col">
<div>

The executor that `@Async` uses in most Spring Boot apps. The settings that matter:

- **corePoolSize:** threads kept alive even when idle.
- **maxPoolSize:** the most threads the pool may create.
- **queueCapacity:** how many tasks may wait for a thread.
- **rejection policy:** what happens when all three are full.
- **threadNamePrefix:** makes the threads easy to find in a dump.

</div>
<div class="note-box">

Spring Boot's auto-configured executor has core 8 and an effectively unbounded max and queue. Check the settings you actually run with, not the names in the code.

</div>
</div>

---

# Core and max threads: the order matters

<div class="two-col">
<div>

When a task arrives, the pool does this, in order:

1. Fewer than **core** threads running: start a new thread.
2. Core is full: put the task in the **queue**.
3. Queue is full: start a thread, up to **max**.
4. Max and queue both full: **reject** the task.

</div>
<div class="note-box">

Step 3 surprises people. The pool does not grow past core until the queue is full. With an unbounded queue, max is never reached.

</div>
</div>

---

# Queue capacity

<div class="two-col">
<div>

A queue absorbs short bursts. Its cost is latency: a task waits for every task ahead of it.

```
queue wait ≈ tasks in queue ÷ throughput (tasks/s)
```

Example: 500 queued tasks, processed at 100 per second, wait about 5 s before the first one even starts.

</div>
<div class="note-box">

A queue longer than your latency budget is not buffering. It is hiding a capacity problem until users see timeouts.

</div>
</div>

---

# Rejection policies

<table class="res-table">
<thead>
<tr><th>Policy</th><th>What happens to the new task</th><th>When it fits</th></tr>
</thead>
<tbody>
<tr><td><b>AbortPolicy</b> (default)</td><td>Throws <code>TaskRejectedException</code></td><td>When the caller can handle a failure and retry.</td></tr>
<tr><td><b>CallerRunsPolicy</b></td><td>The caller's thread runs the task itself</td><td>Natural backpressure: the producer slows down.</td></tr>
<tr><td><b>DiscardPolicy</b></td><td>Dropped silently</td><td>Only when losing the task is acceptable.</td></tr>
<tr><td><b>DiscardOldestPolicy</b></td><td>Drops the oldest queued task, then retries</td><td>When fresh work matters more than old work.</td></tr>
</tbody>
</table>

<div class="note-small">CallerRunsPolicy can block a Tomcat thread if the task runs on it. Choose it on purpose, and know which thread will do the work.</div>

---

# Unbounded queues

<div class="two-col">
<div>

An unbounded queue never rejects a task. So the pool never shows an error, even when it cannot keep up.

- The queue grows until memory runs out, or latency passes the user's timeout.
- Each queued task holds its inputs in memory, so the GC works harder.
- Failures arrive late, far from the cause.

</div>
<div class="note-box">

A bounded queue with a clear rejection policy fails early and visibly. That is easier to fix than a slow pile-up.

</div>
</div>

---

# Thread explosion

<div class="two-col">
<div>

A new thread for every task removes any limit on threads. `SimpleAsyncTaskExecutor` works this way, and so does a pool with a large max and a small queue.

- Each thread has its own stack, memory the JVM holds outside the heap.
- Thousands of runnable threads compete for the CPU, so context switching eats the time.
- The GC scans more thread stacks at each pause.

</div>
<div class="note-box">

Check thread count in a thread dump or with `jvm_threads_live_threads` in Prometheus. A count that keeps rising under load is the sign.

</div>
</div>

---

# Backpressure

<div class="two-col">
<div>

Backpressure means a slow consumer slows its producer. Without it, the queue absorbs the difference until something breaks.

Ways to apply it:

- A bounded queue, with a rejection policy.
- `CallerRunsPolicy`, so the caller does the work and stops sending more.
- A limit on requests in flight, returning `503` or `429` when it is reached.

</div>
<div class="note-box">

Backpressure does not add capacity. It makes the overload visible at the edge, where clients can retry or back off.

</div>
</div>

---

# CPU-bound vs I/O-bound workloads

<div class="two-col">
<div>

**CPU-bound** work (hashing, parsing, compression) is limited by the cores. More threads than cores only add switching.

```
threads ≈ number of cores
```

**I/O-bound** work waits for the network or disk. Threads can outnumber cores, because most of them are waiting. Use Little's law:

```
threads needed = request rate × wait time
```

</div>
<div class="note-box">

Example: 200 tasks per second, each waiting 0.5 s, need 100 threads. On 4 cores, a pool of 4 would queue most of the work.

</div>
</div>

---

# Lab: diagnosing an async executor

<div class="two-col">
<div>

The lab runs an endpoint that hands work to an executor, and the executor is set up wrongly. Participants:

1. Read the executor's settings and its queue size under load.
2. Find the thread count in a dump, and the queue wait in the metrics.
3. Change one setting (the queue, the max, or the rejection policy) and run the test again.

</div>
<div class="note-box">

Expect an unbounded queue to show growing latency with no errors, and a bounded one to show rejections early.

</div>
</div>
