# What is performance tuning?

<div class="note-box">

**Performance tuning** is changing a system so that it meets its speed and capacity targets, and using measurements as the evidence for every change.

</div>

Think of a motorway. Cars are **requests**, lanes are **capacity**, and a traffic jam is a **slow system**. Tuning is the work of keeping the traffic moving at the speed you promised drivers.

<div class="flow mt-8">
  <div class="flow-box">Measure</div>
  <div class="flow-arrow">→</div>
  <div class="flow-box">Find the narrowest point</div>
  <div class="flow-arrow">→</div>
  <div class="flow-box">Change one thing</div>
  <div class="flow-arrow">→</div>
  <div class="flow-box">Measure again</div>
</div>

---

# Why it matters

<div class="two-col">
<div>

**For users**

- A slow page feels broken. People leave before it loads.
- A checkout that slows at peak time loses orders, even when the code is correct.

</div>
<div>

**For the business**

- Lost orders and abandoned sessions cost money on every busy day.
- Slow pages also reduce repeat visits and can hurt search visibility.

</div>
</div>

<div class="note-box mt-6">

Motorway picture: at rush hour, drivers who see a jam take another route. Users do the same with a slow page.

</div>

---

# Why it is important to engineers

<div class="three-cards">
  <div class="card c1">
    <h3>Cost</h3>
    <p>More servers cost money every month. A fixed bottleneck often costs nothing.</p>
  </div>
  <div class="card c2">
    <h3>Incidents</h3>
    <p>Problems appear at peak load, when the system has the least room to recover.</p>
  </div>
  <div class="card c3">
    <h3>Design</h3>
    <p>Tuning late is expensive. Knowing the limits early lets you design for them.</p>
  </div>
</div>

<div class="note-box mt-6">

Motorway picture: building a new lane costs far more than repairing a broken toll booth. Find the cheap fix first.

</div>

---

# Factors that affect performance

| Factor | Motorway picture | Where in this course |
|---|---|---|
| Code (CPU work) | Each car's own engine speed | Lab 1 (baseline), Lab 5 (diagnosis) |
| Threads and pools | The number of lanes | Lab 3 (saturation) |
| Locks and shared resources | A single toll booth | Amdahl's law slide |
| Database and downstream calls | Roads in the next town | Lab 2 (where requests wait) |
| Memory and garbage collection | Accidents that block a lane for a while | Lab 4 (heap and GC) |
| Network and queues | Traffic lights and ramps | Lab 3 (acceptCount, maxConnections) |
| Load pattern | Rush hour versus a quiet Sunday | Test types slide |

---

# How to measure performance

<div class="three-cards">
  <div class="card c1">
    <h3>Throughput</h3>
    <p>Cars through the toll booth per second. Completed requests per second.</p>
  </div>
  <div class="card c2">
    <h3>Latency</h3>
    <p>How long one car takes to cross. How long one request takes to finish.</p>
  </div>
  <div class="card c3">
    <h3>p95</h3>
    <p>The slowest 5% of trips. Users who suffer the jam are in this group.</p>
  </div>
</div>

<div class="note-box mt-6">

Measure with a load tool such as k6 (Labs 1 to 3), and watch the system while the load runs. Averages hide the jam; percentiles show it.

</div>

---

# Worked example: a motorway for requests

**Setup**

- **4 lanes** = 4 worker threads
- Each **car** (request) keeps a lane for **0.2 s**
- Capacity = lanes ÷ time in lane = 4 ÷ 0.2 = **20 cars per second**

<div class="two-col mt-4">
<div>

**Traffic at rush hour**

- 15 cars per second arrive
- Each car takes 0.2 s to cross
- No queue forms, because 15 is below 20

</div>
<div class="note-box">

The narrowest point sets the speed of the whole motorway. Capacity is never more than the slowest stage can pass.

</div>
</div>

---

# What tolls, accidents and signals do

| Event | What happens on the road | Capacity now | What drivers feel |
|---|---|---|---|
| Nothing (4 lanes, no toll) | Traffic flows | 20 cars/s | 0.2 s trip, no queue |
| **Toll booth**: all cars pay at one booth, 0.1 s each | The booth is the narrowest point | **10 cars/s** | A queue forms at the booth; the trip grows; lanes sit empty |
| **Minor accident**: one lane blocked for 20 s | Traffic shares 3 lanes | **15 cars/s** | A queue for as long as the blockage lasts, then it clears |
| **Traffic signal** at the entry, releasing 8 cars/s | The motorway itself stays clear | 8 cars/s on the road | Wait at the entry; the trip on the road stays 0.2 s |

<div class="note-box mt-4">

In software: lanes are threads, the toll booth is a lock or a single database connection, an accident is a garbage-collection pause or a slow downstream call, and the signal is a rate limit or a bounded queue.

</div>

---

# Adding lanes does not fix a toll booth

With the toll booth still at 10 cars per second:

| Change | Lanes | Road capacity | Booth limit | Real capacity |
|---|---|---|---|---|
| Today | 4 | 20 cars/s | 10 cars/s | **10 cars/s** |
| Add 4 more lanes | 8 | 40 cars/s | 10 cars/s | **10 cars/s**, no change |
| Add a second booth | 4 | 20 cars/s | 20 cars/s | **20 cars/s** |

Real capacity is the **narrowest point**, not the number of lanes. Extra lanes only help when the lanes are the bottleneck. This is why the Amdahl slide and the lab on saturation matter: find the bottleneck first, then add capacity where it is.
