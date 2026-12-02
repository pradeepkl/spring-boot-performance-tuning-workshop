<script setup lang="ts">
import { ref, computed } from 'vue'
const cores = ref(8)
const cpuMs = ref(10)       // CPU time per request
const threads = ref(200)    // Tomcat worker threads
const dbMs = ref(50)        // database time per request
const pool = ref(10)        // Hikari connections
const downstream = ref(500) // requests/s the downstream service accepts
const baseMs = 50           // non-database work per request (fixed for this model)
const caps = computed(() => {
  const requestS = (baseMs + dbMs.value) / 1000
  return [
    { k: 'Tomcat threads', v: threads.value / requestS },
    { k: 'CPU cores', v: cores.value / (cpuMs.value / 1000) },
    { k: 'DB pool', v: pool.value / (dbMs.value / 1000) },
    { k: 'Downstream service', v: downstream.value },
  ]
})
const system = computed(() => Math.min(...caps.value.map(c => c.v)))
const bottleneck = computed(() => caps.value.find(c => c.v === system.value)!.k)
const maxBar = computed(() => Math.max(...caps.value.map(c => c.v)) * 1.05)
const double = (r: { value: number }, max: number) => { r.value = Math.min(max, r.value * 2) }
const reset = () => { cores.value = 8; cpuMs.value = 10; threads.value = 200; dbMs.value = 50; pool.value = 10; downstream.value = 500 }
</script>

<template>
  <div class="lab">
    <div class="lab-controls grid2">
      <label>CPU cores: <b>{{ cores }}</b><input type="range" min="1" max="32" v-model.number="cores" /></label>
      <label>CPU ms per request: <b>{{ cpuMs }}</b><input type="range" min="1" max="50" v-model.number="cpuMs" /></label>
      <label>Tomcat maxThreads: <b>{{ threads }}</b><input type="range" min="10" max="400" step="10" v-model.number="threads" /></label>
      <label>DB time per request (ms): <b>{{ dbMs }}</b><input type="range" min="5" max="500" step="5" v-model.number="dbMs" /></label>
      <label>Hikari pool size: <b>{{ pool }}</b><input type="range" min="2" max="50" v-model.number="pool" /></label>
      <label>Downstream limit (req/s): <b>{{ downstream }}</b><input type="range" min="100" max="1000" step="10" v-model.number="downstream" /></label>
    </div>
    <div class="pick">
      <button class="tog" @click="double(cores, 32)">Double CPU cores</button>
      <button class="tog" @click="double(pool, 50)">Double DB pool</button>
      <button class="tog" @click="double(threads, 400)">Double threads</button>
      <button class="tog" @click="reset">Reset</button>
    </div>
    <div v-for="c in caps" :key="c.k" class="gauge-row">
      <span class="gk">{{ c.k }}</span>
      <div class="gauge"><div :class="['gfill', c.v === system ? 'b-hot' : 'b-thr']" :style="{ width: Math.min(100, (c.v / maxBar) * 100) + '%' }" /></div>
      <span class="gv">{{ c.v.toFixed(0) }} req/s</span>
    </div>
    <div class="big mt-4">System throughput: {{ system.toFixed(0) }} req/s <small>bottleneck: {{ bottleneck }}</small></div>
    <div class="formula-line">Each capacity: threads / request time, cores / CPU time, pool / DB time, and the downstream limit. System = the smallest one.</div>
    <div class="note-small">Illustrative model. Notice that a slower database also lowers the thread capacity, because each thread is held longer.</div>
  </div>
</template>
