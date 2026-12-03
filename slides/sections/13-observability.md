---
layout: section
---

# Day 3 · Spring Boot performance observability

You cannot tune what you cannot see. This section covers how the application exposes its numbers, how Prometheus collects them and how Grafana shows them.

<div class="topics">
  <div>19 Actuator</div><div>20 Micrometer</div><div>21 JVM metrics</div><div>22 Tomcat metrics</div>
  <div>23 HikariCP metrics</div><div>24 HTTP metrics</div><div>25 Custom metrics</div><div>26 CPU and memory</div>
  <div>27 Prometheus</div><div>28 Grafana dashboards</div><div>29 Correlating symptoms</div>
</div>

---

# 19 · Spring Boot Actuator

<div class="two-col">
<div>

**What it is**
Actuator adds operational endpoints to the application. They report health, configuration and metrics over HTTP, with no code of your own.

**In perf-app**
- `/actuator/health`: the readiness and liveness probes call it.
- `/actuator/prometheus`: the metrics that Prometheus scrapes.

</div>
<div>

**Common mistakes to avoid**
- Exposing every endpoint (`include: "*"`) on a public port. Expose only what you use.
- Leaving `/actuator/env` or `/actuator/heapdump` reachable from outside the cluster.
- Setting the health probe to a path that depends on a slow downstream service, so a slow partner restarts your pods.

</div>
</div>

---

# 20 · Micrometer

<div class="two-col">
<div>

**What it is**
Micrometer is the metrics library inside Spring Boot. Your code and the framework record numbers into it. A registry then sends those numbers to a backend. Prometheus is one such registry.

**The four meter types**
- **Counter:** only goes up, such as requests served.
- **Timer:** counts and times events, such as request duration.
- **Gauge:** a value read now, such as queue size.
- **Distribution summary:** a size, such as response bytes.

</div>
<div>

**Common mistakes to avoid**
- Adding the Prometheus registry without a scrape, then wondering why nothing shows.
- Using a Gauge for a count that only goes up. Use a Counter.
- Writing a metric name in camel case. Micrometer names use dots (`http.server.requests`), and Prometheus turns them into underscores.

</div>
</div>

---

# 21 · JVM metrics

<div class="two-col">
<div>

**What it measures**
- `jvm.memory.used` and `jvm.memory.max`, by area: heap or non-heap.
- `jvm.gc.pause`: how long each garbage collection stopped the application.
- `jvm.threads.live` and `jvm.threads.peak`.
- `jvm.classes.loaded`: classes in memory, which grows slowly with dynamic class loading.

**In the Lab 9 dashboard:** heap used against max, GC pause time, and JVM threads.

</div>
<div>

**Common mistakes to avoid**
- Reading the heap in isolation. Look at it after a full GC: if it keeps rising, something holds references.
- Treating a sawtooth heap as a leak. A sawtooth is normal allocation followed by collection.
- Ignoring GC pauses because the average is small. A few long pauses drive p99.

</div>
</div>

---

# 22 · Tomcat metrics

<div class="two-col">
<div>

**What it measures**
- `tomcat.threads.busy`: request threads doing work right now.
- `tomcat.threads.config.max`: the configured maximum, 200 by default.
- `tomcat.connections.current`: open connections, including idle keep-alive ones.

**The check:** when busy threads sit at the maximum, new requests queue. Latency then rises before CPU does.

</div>
<div>

**Common mistakes to avoid**
- Comparing busy threads with CPU and concluding the server is idle. Busy threads can be waiting on I/O.
- Raising the thread maximum to hide a queue. It only moves the waiting.
- Forgetting that the Prometheus name is `tomcat_threads_busy_threads`.

</div>
</div>

---

# 23 · HikariCP metrics

<div class="two-col">
<div>

**What it measures**
- `hikaricp.connections.active`: connections in use.
- `hikaricp.connections.max`: the pool size.
- `hikaricp.connections.pending`: threads waiting for a connection.
- `hikaricp.connections.acquire` and `hikaricp.connections.usage`: how long a connection is waited for and held.

**The check:** pending above zero while active is at the maximum means the pool is the queue. Look for long transactions, not a bigger pool.

</div>
<div>

**Common mistakes to avoid**
- Setting the pool larger than the database can serve across all pods.
- Watching only active connections. Pending tells you about the wait.
- Keeping a transaction open across a remote HTTP call. The connection is held for the whole call.

</div>
</div>

---

# 24 · HTTP metrics

<div class="two-col">
<div>

**What it measures**
`http.server.requests` is recorded for every request, with tags:
- `uri`: the route, such as `/api/orders/{id}`.
- `method` and `status`: such as `GET` and `503`.
- `outcome`: `SUCCESS`, `CLIENT_ERROR` or `SERVER_ERROR`.

**Percentiles need a histogram.** Enable it in `application.yaml`:

```yaml
management:
  metrics:
    distribution:
      percentiles-histogram:
        http.server.requests: true
```

</div>
<div>

**Common mistakes to avoid**
- Tagging with user or order IDs. Each new value creates a new time series, and Prometheus slows and runs out of memory. Tag with the route, not the value.
- Reporting only the average. Without the histogram, p95 cannot be calculated later.
- Forgetting to set `uri` to the route template. Raw paths make a series for every order.

</div>
</div>

---

# 25 · Custom application metrics

<div class="two-col">
<div>

**What it is**
The framework metrics cover HTTP and the JVM. Your own business numbers, such as orders placed or payments failed, need your own meters.

```java
@Service
class OrderService {
    private final Counter placed;

    OrderService(MeterRegistry registry) {
        this.placed = Counter.builder("orders.placed")
            .description("Orders accepted")
            .register(registry);
    }

    void place(Order o) {
        // ... business logic ...
        placed.increment();
    }
}
```

</div>
<div>

**Common mistakes to avoid**
- Registering a new meter inside a request handler. Build meters once, in the constructor.
- Naming a metric after a value (`orders.placed.42`) instead of using a tag.
- Forgetting the unit in the name. Use `_seconds` for time, `_bytes` for size.

</div>
</div>

---

# 26 · CPU and memory metrics

<div class="two-col">
<div>

**What it measures**
- `process.cpu.usage`: this JVM's share of CPU, from 0 to 1, where 1 is one full core.
- `system.cpu.usage`: the whole machine or container.
- In Kubernetes, the kubelet and cAdvisor report container CPU and memory. `container_cpu_cfs_throttled_periods_total` shows throttling.

**Memory has two views:** the heap, which the JVM reports, and the container's total memory, which the kernel enforces. The container limit is the one that gets a pod OOMKilled.

</div>
<div>

**Common mistakes to avoid**
- Reading CPU usage only. Throttling can hit a pod that looks idle on average, as slide 11 showed.
- Watching the heap and ignoring native memory. Threads, metaspace and direct buffers live outside the heap.
- Comparing the JVM CPU figure with the node figure without knowing which one is the limit.

</div>
</div>

---

# 27 · Prometheus concepts

<div class="two-col">
<div>

**The model**
- **Pull:** Prometheus scrapes each target's `/actuator/prometheus` on a schedule, such as every 15 s.
- **Time series:** a metric name plus its labels, such as `http_server_requests_seconds_count{uri="/api/cpu"}`.
- **PromQL:** the query language. `rate()` turns a counter into a per-second rate, and `histogram_quantile()` computes a percentile from buckets.

```text
histogram_quantile(0.95,
  sum by (le) (rate(http_server_requests_seconds_bucket[1m])))
```

</div>
<div>

**Common mistakes to avoid**
- Graphing a counter directly. Use `rate()`, because the raw count only grows.
- Averaging percentiles across pods. Aggregate the buckets with `sum by (le)` first.
- Using a `rate()` window shorter than two scrape intervals. The result is noisy or empty.

</div>
</div>

---

# 28 · Grafana dashboards

<div class="two-col">
<div>

**What it is**
Grafana reads from Prometheus and draws panels. A dashboard is a set of panels, with variables that change them.

**In the lab:** the perf-app dashboard has a **namespace** variable, so one dashboard shows any participant's app. Dashboards can be stored as ConfigMaps, which the Grafana sidecar loads automatically.

**Useful panels:** request rate, latency percentiles, errors, heap, GC, threads, connections, CPU, and replicas.

</div>
<div>

**Common mistakes to avoid**
- Building one dashboard per pod. Use a variable instead.
- Showing averages only. Put p95 and p99 next to them.
- Setting the time range to hours on a short load test. The burst disappears in the average.

</div>
</div>

---

# 29 · Correlating metrics with performance symptoms

<div class="two-col">
<div>

**Read metrics together.** One metric rarely names the cause. Pairs of signals point to where to look:

| Symptoms together | Likely cause |
|---|---|
| p95 up, Hikari pending up | Slow queries or long transactions |
| p95 up, Tomcat busy at max, CPU low | Threads waiting on I/O |
| p95 up, CPU up, GC pauses up | Allocation or heap pressure |
| Replicas up, p95 unchanged | The bottleneck is downstream, not the app |
| 5xx up, pods restarting | Probes failing under load, or OOMKills |

</div>
<div>

**Common mistakes to avoid**
- Scaling pods when the chart shows a pool or a downstream call at its limit.
- Trusting one panel. Confirm with a second signal before you change code or configuration.
- Comparing charts with different time ranges or different load levels.

</div>
</div>
