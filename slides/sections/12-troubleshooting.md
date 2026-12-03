---
layout: section
---

# Day 3 · Production performance troubleshooting

Thirteen symptoms you will meet in production. For each one: a realistic case, the first thing to check, and the coding mistakes that cause it.

<div class="topics">
  <div>1 High CPU</div><div>2 High memory</div><div>3 Frequent GC</div><div>4 Rising p99</div>
  <div>5 Tomcat threads</div><div>6 Hikari pool</div><div>7 Slow DB</div><div>8 Slow downstream</div>
  <div>9 HTTP client pool</div><div>10 Executor saturation</div><div>11 CPU throttling</div><div>12 OOM</div><div>13 Traffic spikes</div>
</div>

---

# 1 · High CPU

<div class="two-col">
<div>

**Practical use case**
After a release, CPU sits at 90% while traffic is unchanged. p99 has doubled. A JFR profile shows most samples in one JSON serializer method called inside a loop for every order line.

**Check first:** CPU profile in JFR, and the hottest methods. Do not add pods before you know which method is hot.

</div>
<div>

**Common mistakes to avoid**
- Creating a new `ObjectMapper` for each request. It is expensive. Share one.
- Regular expressions that backtrack on user input.
- Busy-wait loops or polling with no sleep.
- Logging a large object at DEBUG with string concatenation, even when DEBUG is off.

</div>
</div>

---

# 2 · High memory

<div class="two-col">
<div>

**Practical use case**
Container memory rises by 100 MB every hour and never falls. Heap usage after a full GC keeps climbing. A class histogram shows millions of cached objects in a static map.

**Check first:** heap after GC over time, and a heap histogram. Growth after GC means something still holds references.

</div>
<div>

**Common mistakes to avoid**
- A static `Map` used as a cache with no size limit or expiry.
- Loading an entire table into a list (`findAll()` on millions of rows) instead of paging.
- `ThreadLocal` values never removed in pooled threads, so they stay alive with the thread.
- Keeping every response body in a list for "later analysis".

</div>
</div>

---

# 3 · Frequent GC

<div class="two-col">
<div>

**Practical use case**
GC logs show a young collection every few hundred milliseconds. Each one is short, but the total pause time is high and p99 follows the pauses. The allocation rate is several GB per minute.

**Check first:** GC log allocation rate and pause times. Frequent collections mean a high allocation rate; long pauses mean a heap or collector problem.

</div>
<div>

**Common mistakes to avoid**
- Building large strings with `+=` inside loops.
- Allocating a new large buffer for every request instead of reusing one.
- Calling `System.gc()` in application code.
- Setting `-Xmx` far too small for the working set, so the heap is always nearly full.

</div>
</div>

---

# 4 · Increasing p99 latency

<div class="two-col">
<div>

**Practical use case**
Average response time is 120 ms and stable. p99 has risen from 400 ms to 2 s since a feature was released. The slow requests all belong to one tenant, whose accounts have many more rows.

**Check first:** p95 and p99 per endpoint and per tenant, and the slowest traces. An average hides the slow users.

</div>
<div>

**Common mistakes to avoid**
- Reporting only the average.
- Retrying a call with no timeout, so each retry adds its full wait.
- Running a slow query for a subset of users inside the same request path with no limit on rows.
- Adding a percentile metric without a histogram, so p99 cannot be computed later.

</div>
</div>

---

# 5 · Tomcat thread exhaustion

<div class="two-col">
<div>

**Practical use case**
`tomcat.threads.busy` sits at the configured maximum of 200 during peaks. Thread dumps show most threads waiting in a `RestTemplate` call to a partner service that has become slow.

**Check first:** busy threads against the maximum, and a thread dump. If the threads are waiting on I/O, the pool is not the root cause.

</div>
<div>

**Common mistakes to avoid**
- Raising `maxThreads` to hide the problem. More threads waiting on the same slow call make it worse.
- Calling a remote service from a controller with no connect or read timeout.
- `Thread.sleep` inside a request handler.
- Blocking calls inside a reactive pipeline, which hold the event-loop thread.

</div>
</div>

---

# 6 · Hikari pool exhaustion

<div class="two-col">
<div>

**Practical use case**
Logs show `Connection is not available, request timed out after 30000ms`. Active connections are at the pool maximum for most of the time. Some transactions run for seconds because they call an external API inside the transaction.

**Check first:** `hikaricp.connections.active` and `pending`, and the longest transactions. Waiting connections usually mean long-held connections.

</div>
<div>

**Common mistakes to avoid**
- `@Transactional` around a remote HTTP call. The connection is held for the whole call.
- Acquiring a connection and not closing it outside Spring-managed code.
- Setting the Hikari maximum far above what the database can accept, across many pods.
- Thinking a bigger pool fixes slow queries. It only moves the queue.

</div>
</div>

---

# 7 · Slow DB

<div class="two-col">
<div>

**Practical use case**
The order list endpoint took 80 ms with 10,000 orders and now takes 4 s with 2 million. The database log shows a full table scan on the `orders` table, and the application issues one query per order line.

**Check first:** the slowest SQL and its execution plan. Count the queries per request; one request should not produce hundreds.

</div>
<div>

**Common mistakes to avoid**
- N+1 queries: loading a collection lazily inside a loop.
- `SELECT *` on large tables when only two columns are used.
- No index on a column used in `WHERE` or `JOIN`.
- Returning unbounded result sets with no pagination.

</div>
</div>

---

# 8 · Slow downstream service

<div class="two-col">
<div>

**Practical use case**
A payment provider's latency rises from 200 ms to 3 s. Your service makes the call synchronously, so every request waits. Threads, then the connection pool, fill up, and unrelated endpoints start failing.

**Check first:** latency and error rate of each outbound call, separately from your own endpoints.

</div>
<div>

**Common mistakes to avoid**
- No timeouts on outbound calls, or timeouts longer than the caller can afford.
- Retrying immediately with no backoff, which multiplies the load on the struggling service.
- Calling several downstream services one after another when they could run in parallel with a bound.
- Sharing one client pool between critical and optional calls, so the optional ones starve the critical ones.

</div>
</div>

---

# 9 · HTTP client pool exhaustion

<div class="two-col">
<div>

**Practical use case**
The client logs `Timeout waiting for connection from pool` under load, although the downstream service is healthy. The response bodies are read only on the success path, so connections are not returned to the pool after errors.

**Check first:** the client pool's active and pending counts, and the response handling code paths, especially the error paths.

</div>
<div>

**Common mistakes to avoid**
- Not closing or fully consuming the response body, so the connection is not returned.
- Creating a new HTTP client for each request, which defeats connection reuse.
- A per-route connection limit that is too low for the concurrency of the service.
- No timeout on acquiring a connection from the pool.

</div>
</div>

---

# 10 · Executor saturation

<div class="two-col">
<div>

**Practical use case**
Background report generation runs through `@Async`. Under load, the queue grows to hundreds of thousands of tasks, memory rises, and the reports arrive hours late. The executor has an unbounded queue, so nothing pushes back on the producer.

**Check first:** the executor's active count, pool size and queue size, and the rejected-task count if it has one.

</div>
<div>

**Common mistakes to avoid**
- `Executors.newFixedThreadPool` for work that can arrive faster than it runs, because its queue is unbounded.
- `@Async` with no custom executor, which can create a thread per task.
- Ignoring rejected tasks, so the work is silently lost.
- Using `CallerRunsPolicy` on a request thread without understanding that the request thread now does the work.

</div>
</div>

---

# 11 · Container CPU throttling

<div class="two-col">
<div>

**Practical use case**
The pod's CPU usage looks low, around 40% of its limit, yet p99 is high. The container's throttling counter is rising, which means the kernel is pausing the process after it uses its quota in each period. The limit is 500m for a service with heavy GC and JIT activity.

**Check first:** CPU throttling metrics for the container, not just CPU usage.

</div>
<div>

**Common mistakes to avoid**
- Setting a CPU limit far below what the service needs at peak.
- Assuming the JVM sees only the limit. Check what the JVM reports for its processor count in the container.
- Judging CPU need from averages, which hide the short bursts that get throttled.
- Setting the limit and not the request, so scheduling is unpredictable.

</div>
</div>

---

# 12 · OOM

<div class="two-col">
<div>

**Practical use case**
Kubernetes restarts the pod with reason `OOMKilled` (exit code 137). The heap in the metrics stays well below `-Xmx`. The memory used is native: direct buffers, thread stacks and metaspace, all outside the heap.

**Check first:** the container memory breakdown against the limit, not only the heap. `OOMKilled` is decided by the container, not by Java.

</div>
<div>

**Common mistakes to avoid**
- Setting the container memory limit equal to `-Xmx`, which leaves no room for metaspace, threads and direct memory.
- Creating a thread per task without a bound, so thread stacks use the memory.
- Reading a whole file or response into memory.
- Ignoring `java.lang.OutOfMemoryError` in logs. It is a heap event, not a container event, and needs its own diagnosis.

</div>
</div>

---

# 13 · Traffic spikes

<div class="two-col">
<div>

**Practical use case**
A marketing email sends traffic up 10 times in one minute. The autoscaler adds pods, but each new pod takes 90 seconds to warm up and start serving. In the meantime the queues fill, requests time out, and the retries add more load.

**Check first:** how long scaling takes from spike start to new ready pods, and whether the new pods are warm.

</div>
<div>

**Common mistakes to avoid**
- Relying only on autoscaling, which reacts after the spike has started.
- Autoscaling on CPU when the bottleneck is a database pool or a downstream call.
- Retries without a limit, which turn a spike into a flood.
- No rate limit or load shedding, so every request is accepted and then fails slowly.

</div>
</div>

---
