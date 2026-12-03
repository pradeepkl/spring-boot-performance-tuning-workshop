---
theme: default
colorSchema: light
title: "Spring Boot Performance & Scalability: Day 1 - Foundations, JVM & Runtime"
info: |
  Corporate training, Day 1 of 3. Companion to the Day 1 lab guide and the perf-app reference application.
class: text-left
transition: fade
mdc: true
lineNumbers: false
drawings:
  enabled: false
editor: false
---

<div class="title-slide">

<img src="/spring-boot-logo.svg" class="title-logo" alt="Spring Boot" />

<div class="title-text">

<div class="title-kicker">DAY 1 OF 3 · PERFORMANCE FOUNDATIONS</div>

# Spring Boot Performance & Scalability

<div class="title-sub">Foundations, the JVM and the Spring Boot runtime</div>

<div class="title-levels">Measure &nbsp;·&nbsp; Understand &nbsp;·&nbsp; Diagnose &nbsp;·&nbsp; Tune one thing at a time</div>

</div>

</div>

---
src: ./sections/00-intro.md
---

# Today's plan

<div class="agenda">
  <div class="ag"><b>1</b><div><b>Performance basics</b><small>Latency, throughput, percentiles, saturation</small></div></div>
  <div class="ag"><b>2</b><div><b>The request path</b><small>Where a request waits inside Spring Boot</small></div></div>
  <div class="ag"><b>3</b><div><b>Tomcat threads</b><small>Pools, queues and why more threads can hurt</small></div></div>
  <div class="ag"><b>4</b><div><b>The JVM</b><small>Memory, garbage collection, heap sizing</small></div></div>
  <div class="ag"><b>5</b><div><b>Profiling</b><small>JFR, thread dumps, finding the real problem</small></div></div>
</div>

<div class="mt-6 text-lg opacity-80">
Five labs along the way. Each one builds on the previous.
</div>

---
src: ./sections/performance-engineering.md
---

---
src: ./sections/02-request-path.md
---

---
src: ./sections/03-jvm.md
---

---
src: ./sections/04-profiling.md
---

---
src: ./sections/06-database.md
---

---
src: ./sections/07-reactive.md
---

---
src: ./sections/08-async.md
---

---
src: ./sections/05-closing.md
---

---
src: ./sections/09-testing-types.md
---

---
src: ./sections/10-test-design.md
---

---
src: ./sections/11-k6-scenarios.md
---

---
src: ./sections/13-observability.md
---

---
src: ./sections/12-troubleshooting.md
---

---
layout: end
---

# Questions?

<div class="mt-6 text-lg opacity-80">

Keep the lab guide and the perf-app README open for the labs.

</div>
