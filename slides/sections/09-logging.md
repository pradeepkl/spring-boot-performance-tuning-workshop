---
layout: section
---

# Part 8
## Logging performance

---

# Cost of logging at high TPS

<div class="two-col">
<div>

Every log line costs CPU to format, a lock or queue to write through, and I/O to store. At low traffic this is invisible. At high TPS it adds up:

- 500 requests per second with 5 log lines each is **2,500 writes per second**.
- Each write may format a timestamp, a thread name and a message before it reaches the disk.
- A write that waits on a shared lock makes the calling thread wait too.

</div>
<div class="note-box">

Logging is part of the request path. A slow appender shows up as slow requests, with low CPU and no error in the log.

</div>
</div>

---

# Log levels: what each level costs

<table class="res-table">
<thead><tr><th>Level</th><th>Use it for</th><th>Typical production setting</th></tr></thead>
<tbody>
<tr><td><b>ERROR</b></td><td>A request or job failed and needs attention</td><td>On</td></tr>
<tr><td><b>WARN</b></td><td>Something unexpected that the system recovered from</td><td>On</td></tr>
<tr><td><b>INFO</b></td><td>One line per significant business event, such as startup or an order placed</td><td>On, but keep it to one line per event</td></tr>
<tr><td><b>DEBUG</b></td><td>Details for diagnosis, such as the branch taken or a query's parameters</td><td>Off, switched on for one package when needed</td></tr>
<tr><td><b>TRACE</b></td><td>Every step, including loop iterations and payloads</td><td>Off</td></tr>
</tbody>
</table>

<div class="note-small">Set levels per package, not for the whole app: <code>logging.level.com.example.orders=DEBUG</code>. Turning on DEBUG for the root logger logs every library too.</div>

---

# Parameterized logging

<div class="two-col">
<div>

Use placeholders, not string concatenation:

```java
// builds the string even when DEBUG is off
log.debug("order " + id + " for user " + userId);

// formats only when DEBUG is on
log.debug("order {} for user {}", id, userId);
```

With placeholders the message is formatted only if the level is enabled. The arguments are still evaluated, so keep them cheap.

</div>
<div class="note-box">

String concatenation runs on every call, even when the line is dropped. Placeholders move that cost behind the level check.

</div>
</div>

---

# Guarding expensive arguments

<div class="two-col">
<div>

Placeholders do not help when an argument is itself expensive, such as a `toString()` on a large object or a method that walks a collection:

```java
if (log.isDebugEnabled()) {
    log.debug("cart {}", cart.summarise());
}
```

With SLF4J 2 the fluent API defers the work until the level is enabled:

```java
log.atDebug()
   .addArgument(() -> cart.summarise())
   .log("cart {}");
```

</div>
<div class="note-box">

Guard the expensive call, not the whole method. A guard around a cheap call only adds noise.

</div>
</div>

---

# Synchronous vs asynchronous logging

<div class="two-col">
<div>

- **Synchronous:** the thread that logs writes the line itself, and waits for the write to finish.
- **Asynchronous:** the thread puts the line on a queue, and a background thread writes it.

Logback's `AsyncAppender` wraps another appender:

```xml
<appender name="ASYNC" class="ch.qos.logback.classic.AsyncAppender">
  <queueSize>8192</queueSize>
  <neverBlock>true</neverBlock>
  <appender-ref ref="FILE"/>
</appender>
```

</div>
<div class="note-box">

Asynchronous logging moves the wait off the request thread, but a full queue has to go somewhere. With `neverBlock=true` it drops lines, so count the drops. With `neverBlock=false` the request thread blocks until there is room.

</div>
</div>

---

# Excessive payload and request logging

<div class="two-col">
<div>

Logging every request and response body is the most common cause of slow logging:

- A 200 KB JSON body logged for each request writes 200 KB per request before any real work.
- Payloads can contain personal data, which then sits in log storage.
- Frameworks with a request-logging filter can log headers and bodies by default.

Log the fields that answer a question: the order ID, the status, the duration.

</div>
<div class="note-box">

Log size is a cost in itself. Truncate large fields to a fixed length, and never log secrets or personal data.

</div>
</div>

---

# Stack traces

<div class="two-col">
<div>

Creating an exception captures the stack, which costs time. Logging its full trace costs more, because the text is formatted and written.

- Log a stack trace **once** where the error is handled, not at every layer that rethrows it.
- Expected failures, such as a validation error, do not need a stack trace at all.
- A failure in a hot loop can write thousands of identical traces in a second.

</div>
<div class="note-box">

If a service logs the same stack trace on every request, the log will grow fast and the request thread will spend its time writing it.

</div>
</div>

---

# Logging and disk and network I/O

<div class="two-col">
<div>

Where the log goes decides what it costs:

- **Console:** cheap to write, but the container runtime may buffer or block on it.
- **File:** a disk write per line, plus rotation. Rotation can pause writes.
- **Remote shipper or collector:** a network call per batch. A slow network backs up the local queue.

Check the disk and network while the test runs, not only the CPU.

</div>
<div class="note-box">

A log that works at 50 requests per second can fill the disk or saturate the network at 500. Measure the bytes written per second, not only the lines.

</div>
</div>

---

# Self-check: logging

<Quiz
  question="A service logs at DEBUG for the whole application. Throughput falls only when the load is high. What is the most likely first change?"
  :options="['Add CPU cores', 'Set the root logger to INFO and enable DEBUG only for the package under investigation', 'Increase the heap', 'Remove all log statements from the code']"
  :answer="1"
  explain="Per-package DEBUG keeps the diagnostic detail where it is needed and cuts the volume from every library. More cores or heap do not reduce the cost of writing each line."
/>

---

# Lab: throughput before and after excessive logging

<div class="two-col">
<div>

Participants run the same load test twice on the same endpoint:

1. **Baseline:** the endpoint logs at INFO, one line per request. Record throughput, p95 and p99.
2. **Excessive:** turn on DEBUG and log the full request and response payloads. Run the same test again.
3. Compare the two runs and find where the extra time went: the log volume, the bytes written, or the thread waiting on the appender.

</div>
<div class="note-box">

Change one thing between the runs. If throughput falls, the drop should match the bytes written per second, not only the number of lines.

</div>
</div>
