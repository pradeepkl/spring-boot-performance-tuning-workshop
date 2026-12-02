---
layout: section
---

# Part 5
## Database performance and HikariCP

---

# Why the database becomes the real bottleneck

<div class="two-col">
<div>

- Many app instances share one database.
- The database has finite CPU, memory, I/O and connection slots.
- Each slow query keeps a connection busy for its whole run.
- The app often looks healthy: its CPU is low while requests wait.

</div>
<div class="note-box">

When requests are slow and CPU is low, look for a wait. A connection pool or the database is the usual place.

</div>
</div>

---

# JDBC connection lifecycle

<div class="two-col">
<div>

A **new** connection costs a TCP handshake, TLS and a login before the first query runs. That can take tens of milliseconds, often more over a network.

A **pooled** connection is opened once and reused:

1. **Borrow:** the request takes an idle connection from the pool.
2. **Use:** it runs its SQL and its transaction.
3. **Return:** it goes back to the pool, ready for the next request.

</div>
<div class="note-box">

Opening a connection per request is slow and can exhaust the database. A pool keeps a fixed set of connections open and reuses them.

</div>
</div>

---

# HikariCP architecture

<svg viewBox="0 0 900 250" class="hk">
  <rect x="20" y="70" width="170" height="110" rx="10" class="box"/><text x="105" y="110">Request thread</text><text x="105" y="135" class="sub">asks for a connection</text>
  <rect x="260" y="40" width="380" height="170" rx="10" class="pool"/><text x="450" y="70">HikariCP pool</text>
  <rect x="285" y="90" width="100" height="50" rx="6" class="conn"/><text x="335" y="120" class="sub">conn 1</text>
  <rect x="400" y="90" width="100" height="50" rx="6" class="conn"/><text x="450" y="120" class="sub">conn 2</text>
  <rect x="515" y="90" width="100" height="50" rx="6" class="conn"/><text x="565" y="120" class="sub">conn ...</text>
  <text x="450" y="185" class="sub">maximumPoolSize caps the number of open connections</text>
  <rect x="710" y="70" width="170" height="110" rx="10" class="box"/><text x="795" y="110">Database</text><text x="795" y="135" class="sub">runs the SQL</text>
  <path d="M190 125 L258 125" class="flow"/><path d="M640 125 L708 125" class="flow"/>
</svg>

<div class="note-small">The pool hands out connections in order. If none is free, the request waits, up to connectionTimeout. Hikari also keeps the pool healthy in the background and exposes metrics under `hikaricp_connections_*`.</div>

<style>
.hk .box { fill: rgba(74,163,255,0.12); stroke: #4aa3ff; stroke-width: 2; }
.hk .pool { fill: rgba(109,179,63,0.10); stroke: #6db33f; stroke-width: 2; }
.hk .conn { fill: rgba(245,184,61,0.18); stroke: #f5b83d; stroke-width: 2; }
.hk .flow { stroke: #9aa0a6; stroke-width: 3; }
.hk text { font-size: 16px; text-anchor: middle; fill: currentColor; }
.hk .sub { font-size: 13px; opacity: 0.75; }
</style>

---

# Maximum pool size: sizing with Little's law

<div class="two-col">
<div>

```
connections needed = arrival rate × hold time
```

The hold time is how long one request keeps one connection. Example: 80 requests per second, each holding a connection for 0.3 s, need 80 × 0.3 = **24 connections** on average.

Start from the number the traffic needs, then add headroom for bursts.

</div>
<div class="note-box">

The default `maximumPoolSize` is **10**. Many apps run with that default and never check it. Compute the number before you change it.

</div>
</div>

---

# Maximum pool size: bigger is not always better

<div class="two-col">
<div>

- More connections means more concurrent queries on the database.
- Past the database's capacity, queries slow each other down: CPU, locks and I/O are shared.
- Each connection is a database session with its own memory.
- Several instances multiply the pool: 4 instances × 50 connections = **200** sessions on the database.

</div>
<div class="note-box">

Check the database limit with `SHOW VARIABLES LIKE 'max_connections';`. The pool size across all instances must stay below it.

</div>
</div>

---

# Minimum idle

<div class="two-col">
<div>

`minimumIdle` is how many connections Hikari keeps open when there is no traffic. The default is the same as `maximumPoolSize`, so the pool never shrinks.

- **High minimum idle:** requests get a connection at once, even after a quiet period.
- **Low minimum idle:** idle connections close, which saves database sessions, but a sudden spike must open new connections first.

</div>
<div class="note-box">

For a lab, keep minimum idle equal to the maximum, so the result is not affected by connections opening during the run.

</div>
</div>

---

# Connection timeout

<div class="two-col">
<div>

`connectionTimeout` is how long a request waits for a free connection before it fails. The default is **30 seconds**.

- A long timeout hides the problem: requests wait 30 s and then fail, and the thread is held the whole time.
- A short timeout shows the problem fast, but can cause failures during short spikes.

</div>
<div class="note-box">

Choose the timeout from your user's patience, not from the database. A request that waited 30 s is already too late for most users.

</div>
</div>

---

# Pool exhaustion

<div class="two-col">
<div>

When every connection is busy, new requests queue. The signs:

- `hikaricp_connections_active` sits at the maximum.
- `hikaricp_connections_pending` grows.
- Acquire time rises.
- Some requests fail with:

```
Connection is not available, request timed out after 5000ms
```

</div>
<div class="note-box">

The database may be healthy. Exhaustion means the pool is too small for the load, or the connections are held too long.

</div>
</div>

---

# Connection leaks

<div class="two-col">
<div>

A **leak** is a connection that is borrowed and never returned. The pool slowly runs out.

Common causes: a connection or statement is not closed after an exception, or code keeps a connection while it waits for something slow.

Turn on leak detection to get a stack trace of where the connection was taken:

```properties
spring.datasource.hikari.leak-detection-threshold=2000
```

</div>
<div class="note-box">

Spring's own repositories and `@Transactional` return connections for you. A leak usually comes from code that opens a connection by hand.

</div>
</div>

---

# Database latency: what the request waits for

<div class="two-col">
<div>

A request's total time is:

```
total = app work + network round trip + database time + time waiting for a connection
```

The **hold time** is the part that keeps the connection: the database time, the round trip, and the transaction.

The pool only controls the last term. Shorter queries and fewer round trips shrink the hold time, which lowers the connections needed.

</div>
<div class="note-box">

A database in another region can add tens of milliseconds to every query. That makes the hold time, and the pool size it needs, larger.

</div>
</div>

---

# Query performance: what makes a query slow

<div class="two-col">
<div>

- **Full table scans:** no index matches the `WHERE` clause.
- **Too many rows:** the query returns more than the page needs.
- **N+1 queries:** one query for a list, then one per item.
- **Locks:** a query waits for another transaction.

Find the slow query with the slow query log and `EXPLAIN`, not by guessing.

</div>
<div class="note-box">

A slow query holds a connection for its whole run. One fix to the query often does more for the pool than any change to its size.

</div>
</div>

---

# Transaction boundaries

<div class="two-col">
<div>

`@Transactional` takes a connection when the transaction starts and returns it when it commits. Everything inside the method holds the connection.

- A remote HTTP call inside a transaction holds a connection for the whole call.
- Keep transactions short: do the slow work outside, then write.
- Use `readOnly = true` for reads, so the database can skip write work.

</div>
<div class="note-box">

Spring Boot's default `open-in-view` keeps a connection for the whole web request. This lab sets it to `false`, so a connection is held only inside the service method.

</div>
</div>

---

# Transaction propagation modes

<table class="res-table">
<thead>
<tr><th>Mode</th><th>What it does</th><th>Connection effect</th><th>When to use it</th></tr>
</thead>
<tbody>
<tr><td><b>REQUIRED</b> (default)</td><td>Joins the running transaction. Starts one if none exists.</td><td>One connection for the whole call chain.</td><td>Most service methods.</td></tr>
<tr><td><b>REQUIRES_NEW</b></td><td>Always starts a new transaction. Suspends the outer one.</td><td>Takes a second connection while the outer one is still held. Can exhaust the pool.</td><td>An audit or log write that must commit even if the outer call rolls back.</td></tr>
<tr><td><b>SUPPORTS</b></td><td>Joins a running transaction if one exists. Otherwise runs without one.</td><td>Uses the outer connection if there is one. Otherwise takes none.</td><td>Read helpers that work either way.</td></tr>
<tr><td><b>NOT_SUPPORTED</b></td><td>Suspends the outer transaction. Runs without one.</td><td>The outer connection stays checked out until the outer method ends.</td><td>A slow, non-transactional step inside a larger call. Rarely needed.</td></tr>
<tr><td><b>MANDATORY</b></td><td>Requires a running transaction. Throws if there is none.</td><td>Uses the outer connection.</td><td>Methods that must only run inside a caller's transaction.</td></tr>
<tr><td><b>NEVER</b></td><td>Throws if a transaction is running.</td><td>Takes no connection.</td><td>Guards a method that must not run in a transaction.</td></tr>
<tr><td><b>NESTED</b></td><td>Runs inside the outer transaction, using a savepoint. Rolls back to the savepoint on failure.</td><td>Uses the outer connection.</td><td>Partial rollback of one step. Needs JDBC savepoint support.</td></tr>
</tbody>
</table>

<div class="note-small">REQUIRES_NEW is the mode to watch for pool sizing: the outer method holds one connection while the inner one waits for a second. If the pool has no free connection, both wait and time out.</div>

---

# Tomcat threads, Hikari connections and database capacity

<svg viewBox="0 0 900 250" class="chain">
  <rect x="20" y="80" width="230" height="90" rx="10" class="t"/><text x="135" y="115">Tomcat threads</text><text x="135" y="140" class="sub">max 200 per instance</text>
  <rect x="335" y="80" width="230" height="90" rx="10" class="h"/><text x="450" y="115">Hikari connections</text><text x="450" y="140" class="sub">max 10 per instance</text>
  <rect x="650" y="80" width="230" height="90" rx="10" class="d"/><text x="765" y="115">Database capacity</text><text x="765" y="140" class="sub">max_connections, CPU, I/O</text>
  <path d="M255 125 L333 125" class="flow"/><path d="M570 125 L648 125" class="flow"/>
  <text x="450" y="215" class="sub">Throughput is limited by the smallest stage. Threads that wait for a connection still hold a Tomcat thread.</text>
</svg>

<style>
.chain .t { fill: rgba(74,163,255,0.12); stroke: #4aa3ff; stroke-width: 2; }
.chain .h { fill: rgba(245,184,61,0.14); stroke: #f5b83d; stroke-width: 2; }
.chain .d { fill: rgba(109,179,63,0.12); stroke: #6db33f; stroke-width: 2; }
.chain .flow { stroke: #9aa0a6; stroke-width: 3; }
.chain text { font-size: 16px; text-anchor: middle; fill: currentColor; }
.chain .sub { font-size: 13px; opacity: 0.75; }
</style>

---

# Sizing the chain

<div class="two-col">
<div>

With 200 Tomcat threads and a pool of 10, up to 190 threads can wait for a connection. Those threads are busy but make no progress.

The rule of thumb:

1. Work out the connections needed (Little's law).
2. Set the pool to that number with headroom.
3. Check that the total across all instances stays below the database limit.
4. Set the Tomcat thread count so that threads waiting for a connection do not block the rest.

</div>
<div class="note-box">

A bigger thread pool does not help when the pool is the limit. Raise the connection pool only after checking the database can take it.

</div>
</div>
