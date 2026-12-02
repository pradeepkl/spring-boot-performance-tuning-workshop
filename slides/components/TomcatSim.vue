<script setup lang="ts">
import { ref, computed } from 'vue'
const arrivals = ref(200)    // requests per second
const serviceMs = ref(200)   // time a worker thread is held per request
const threads = ref(200)     // maxThreads
const maxConn = ref(300)     // maxConnections: the real refusal limit
// Little's law: requests in the system = arrival rate x time in the system
const inSystem = computed(() => (arrivals.value * serviceMs.value) / 1000)
const busy = computed(() => Math.min(threads.value, inSystem.value))
const queued = computed(() => Math.max(0, inSystem.value - threads.value)) // executor queue: no fixed size
const refused = computed(() => Math.max(0, inSystem.value - maxConn.value))
const capacity = computed(() => (threads.value / serviceMs.value) * 1000)  // requests per second
const served = computed(() => Math.min(arrivals.value, capacity.value))
const waitMs = computed(() => (queued.value * serviceMs.value) / threads.value)
const latency = computed(() => serviceMs.value + waitMs.value)
const pct = (v: number, max: number) => Math.min(100, (v / max) * 100)
const scale = computed(() => Math.max(maxConn.value, inSystem.value, threads.value) * 1.05)
</script>

<template>
  <div class="lab">
    <div class="lab-controls grid2">
      <label>Arrivals (req/s): <b>{{ arrivals }}</b><input type="range" min="10" max="1000" step="10" v-model.number="arrivals" /></label>
      <label>Time held per request (ms): <b>{{ serviceMs }}</b><input type="range" min="10" max="1000" step="10" v-model.number="serviceMs" /></label>
      <label>maxThreads: <b>{{ threads }}</b><input type="range" min="10" max="400" step="10" v-model.number="threads" /></label>
      <label>maxConnections: <b>{{ maxConn }}</b><input type="range" min="10" max="1000" step="10" v-model.number="maxConn" /></label>
    </div>
    <div class="gauge-row"><span class="gk">Worker threads busy</span><div class="gauge"><div class="gfill b-thr" :style="{ width: pct(busy, scale) + '%' }" /></div><span class="gv">{{ busy.toFixed(0) }}</span></div>
    <div class="gauge-row"><span class="gk">Waiting in executor queue</span><div class="gauge"><div class="gfill b-mem" :style="{ width: pct(queued, scale) + '%' }" /></div><span class="gv">{{ queued.toFixed(0) }}</span></div>
    <div class="gauge-row"><span class="gk">Refused (over maxConnections)</span><div class="gauge"><div class="gfill b-cpu" :style="{ width: pct(refused, scale) + '%' }" /></div><span class="gv">{{ refused.toFixed(0) }}</span></div>
    <div class="stat-row">
      <div class="stat hot"><small>latency per request</small><b>{{ latency.toFixed(0) }} ms</b></div>
      <div class="stat"><small>of which queue wait</small><b>{{ waitMs.toFixed(0) }} ms</b></div>
      <div class="stat"><small>served per second (capacity {{ capacity.toFixed(0) }})</small><b>{{ served.toFixed(0) }}</b></div>
    </div>
    <div class="formula-line">Requests in the system = arrivals x time held = {{ inSystem.toFixed(0) }} (Little's law)</div>
    <div class="note-small">Illustrative model. The executor queue has no fixed size, so latency grows while the connection limit still has room.</div>
  </div>
</template>
