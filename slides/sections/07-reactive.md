---
layout: section
---

# Part 6
## Synchronous vs reactive processing

---

# Spring MVC execution model

<div class="two-col">
<div>

Spring MVC uses a **thread per request**. Tomcat gives each request one worker thread. The same thread runs the controller, the service, the repository and the database call, and waits at every blocking step.

- A request that waits 1 s for a downstream call holds its thread for 1 s.
- Throughput per instance is limited by the thread count: 200 threads and 1 s per request means about 200 req/s.

</div>
<div class="note-box">

The model is simple to read and debug. Its cost is that waiting time costs a thread.

</div>
</div>

---

# Blocking I/O

<div class="two-col">
<div>

A blocking call (a socket read, a JDBC query, a `Thread.sleep`) parks the calling thread until the answer arrives. The thread can do nothing else in the meantime.

Blocking I/O is not wrong. It is the right choice when the work is short, or when the number of concurrent waits is small.

</div>
<div class="note-box">

Count the waits, not the CPU. A service with 90% of its time in blocking I/O needs threads for the waits, even though its CPU is low.

</div>
</div>

---

# WebClient

<div class="two-col">
<div>

`WebClient` is Spring's non-blocking HTTP client. Each call returns a `Mono` (one value) or a `Flux` (many values) instead of a result.

- Nothing is sent until someone subscribes to the publisher.
- The response is handled by a callback when it arrives, so no thread waits for it.
- It can be used from Spring MVC too, and it has its own connection pool.

</div>
<div class="note-box">

Calling `.block()` on a `Mono` turns it back into a blocking call. It works, but it gives up the benefit.

</div>
</div>

---

# Reactive, non-blocking processing

<div class="two-col">
<div>

Reactive code describes a pipeline of steps. A step runs when its input is ready, not when a thread is free to wait for it.

```java
webClient.get().uri("/inventory/{id}", id)
    .retrieve().bodyToMono(Stock.class)
    .map(stock -> stock.available())
```

Nothing is called here until the pipeline is subscribed to. The thread returns at once.

</div>
<div class="note-box">

A waiting request now costs a small object in memory, not a thread. Many more requests can be in flight at once.

</div>
</div>

---

# Event-loop model

<div class="two-col">
<div>

A reactive server runs a few **event-loop** threads, usually one per CPU core. Each loop handles many connections, and runs the callbacks for whichever I/O is ready.

- An event loop that runs a slow callback delays every connection on it.
- Blocking an event loop stalls all of its requests, not just one.

</div>
<div class="note-box">

The rule: never block on an event-loop thread. Move slow or blocking work to another scheduler.

</div>
</div>

---

# Blocking vs non-blocking: what changes

<table class="res-table">
<thead>
<tr><th></th><th>Spring MVC (blocking)</th><th>WebFlux (reactive)</th></tr>
</thead>
<tbody>
<tr><td>Thread for each request</td><td>Yes, held for the whole request</td><td>No, a few event-loop threads</td></tr>
<tr><td>Limit on concurrent waits</td><td>Thread count (for example 200)</td><td>Memory and downstream pools</td></tr>
<tr><td>Typical client</td><td>JDBC, RestTemplate, Feign</td><td>WebClient, R2DBC</td></tr>
<tr><td>Debugging</td><td>Simple stack traces</td><td>Harder: the stack shows callbacks</td></tr>
<tr><td>Main risk</td><td>Thread exhaustion under slow I/O</td><td>Blocking code stalls the event loop</td></tr>
</tbody>
</table>

<div class="note-small">Both models have the same limit on the downstream system. Reactive changes how many requests can wait, not how fast the downstream system answers.</div>

---

# When reactive improves scalability

<div class="two-col">
<div>

- **Many concurrent waits:** a request calls several slow services at once, and most of its time is waiting.
- **Fan-out:** one request calls ten services in parallel and combines the results.
- **Streaming:** sending or receiving a long stream of events.
- **Limited threads:** the container or platform cannot give you hundreds of threads.

</div>
<div class="note-box">

Little's law shows the gain: 1000 req/s with 1 s of waiting each needs 1000 requests in flight. That is 1000 threads when blocking, but only 1000 small objects when reactive.

</div>
</div>

---

# When reactive adds unnecessary complexity

<div class="two-col">
<div>

- **CPU-bound work:** more threads do not help when the CPU is the limit.
- **Short, simple calls:** a fast database query with a small pool gains nothing.
- **Blocking database:** JDBC is blocking. A reactive controller over JDBC still blocks, unless you use R2DBC.
- **Team skill:** reactive code is harder to read, test and debug.

</div>
<div class="note-box">

Measure first. If blocking threads are not the limit, a reactive rewrite costs effort and does not change the result.

</div>
</div>

---

# Blocking code inside reactive pipelines

<div class="two-col">
<div>

A blocking call inside a reactive pipeline holds an event-loop thread. Common causes:

- JDBC or JPA calls inside a `map` or `flatMap`,
- `Thread.sleep` or a blocking file read,
- `.block()` inside a reactive method.

The symptom is not an error. All requests slow down together, and the event loop shows as busy.

</div>
<div class="note-box">

Fix it by moving the blocking call to a scheduler for blocking work (`Schedulers.boundedElastic()`). BlockHound can detect blocking calls during tests.

</div>
</div>

---

# MVC + WebClient combinations

<div class="two-col">
<div>

**Combination 1: MVC controller, WebClient call, `.block()`.** The Tomcat thread waits for the HTTP call. You get the cost of reactive code with the thread limit of MVC.

**Combination 2: MVC controller returns a `Mono`.** Spring MVC runs the request asynchronously. The Tomcat thread is released while the call is in flight.

**Combination 3: WebFlux with JDBC.** The event loop blocks on every query. Avoid it.

</div>
<div class="note-box">

The effect on the thread is the important part. Ask which thread waits, and for how long.

</div>
</div>

---

# Lab: blocking vs non-blocking under I/O-heavy load

<div class="two-col">
<div>

The lab compares two implementations of the same endpoint, which calls a slow downstream service:

1. **Blocking:** MVC with a blocking client.
2. **Non-blocking:** WebClient, returning a `Mono`.

Run both under the same concurrent load. Compare throughput, p95 and thread counts.

</div>
<div class="note-box">

Expect the non-blocking version to keep serving at higher concurrency, and the blocking version to reach its thread limit first.

</div>
</div>
