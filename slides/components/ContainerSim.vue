<script setup lang="ts">
import { ref, computed } from 'vue'
const limit = ref(2048)     // container memory limit, MB
const pct = ref(75)         // -XX:MaxRAMPercentage
const used = ref(900)      // heap really used, MB
const threads = ref(200)   // live threads
const stack = ref(1)       // MB reserved per thread stack (illustrative)
const other = ref(150)     // metaspace, code cache, GC structures, MB
const heapMax = computed(() => (limit.value * pct.value) / 100)
const nonHeap = computed(() => threads.value * stack.value + other.value)
const total = computed(() => Math.min(used.value, heapMax.value) + nonHeap.value)
const status = computed(() => {
  if (used.value > heapMax.value) return { t: 'Heap limit: OutOfMemoryError in Java code', c: 'bad' }
  if (total.value > limit.value) return { t: 'Container limit: OOMKilled by the kernel', c: 'bad' }
  if (total.value > limit.value * 0.9) return { t: 'Close to the limit: little headroom', c: 'warn' }
  return { t: 'Fits inside the container', c: 'ok' }
})
const p = (v: number) => Math.min(100, (v / limit.value) * 100)
</script>

<template>
  <div class="lab">
    <div class="lab-controls grid2">
      <label>Container memory limit (MB): <b>{{ limit }}</b><input type="range" min="512" max="8192" step="128" v-model.number="limit" /></label>
      <label>MaxRAMPercentage: <b>{{ pct }}%</b><input type="range" min="25" max="90" v-model.number="pct" /></label>
      <label>Heap really used (MB): <b>{{ used }}</b><input type="range" min="100" max="6000" step="50" v-model.number="used" /></label>
      <label>Live threads: <b>{{ threads }}</b><input type="range" min="10" max="400" step="10" v-model.number="threads" /></label>
      <label>Stack per thread (MB): <b>{{ stack }}</b><input type="range" min="0.25" max="2" step="0.25" v-model.number="stack" /></label>
      <label>Metaspace, code cache, GC (MB): <b>{{ other }}</b><input type="range" min="50" max="600" step="10" v-model.number="other" /></label>
    </div>
    <div class="gauge-row"><span class="gk">Heap ceiling</span><div class="gauge"><div class="gfill b-mem" :style="{ width: p(heapMax) + '%' }" /></div><span class="gv">{{ heapMax.toFixed(0) }} MB</span></div>
    <div class="gauge-row"><span class="gk">Total JVM footprint</span><div class="gauge"><div class="gfill b-thr" :style="{ width: p(total) + '%' }" /></div><span class="gv">{{ total.toFixed(0) }} MB</span></div>
    <div class="gauge-row"><span class="gk">Container limit</span><div class="gauge"><div class="gfill b-hot" style="width:100%" /></div><span class="gv">{{ limit }} MB</span></div>
    <div class="note-box" :style="{ borderLeftColor: status.c === 'ok' ? '#6db33f' : status.c === 'warn' ? '#f5b83d' : '#ef5b5b' }"><b>{{ status.t }}</b></div>
    <div class="formula-line">Footprint = min(heap used, heap ceiling) + threads x stack + other</div>
    <div class="note-small">Illustrative numbers. The heap is only part of what the container must hold.</div>
  </div>
</template>
