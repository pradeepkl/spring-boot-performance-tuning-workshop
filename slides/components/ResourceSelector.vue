<script setup lang="ts">
import { ref, computed } from 'vue'
const scenarios = [
  { name: 'Healthy', cpu: 40, memory: 45, threads: 50, io: 30, symptom: 'Latency is stable and every resource has headroom.', check: 'Nothing to fix yet. Record it as the baseline.' },
  { name: 'CPU-bound (/api/cpu)', cpu: 95, memory: 40, threads: 70, io: 10, symptom: 'CPU is pinned. Latency rises for every request.', check: 'JFR CPU profile: look for hot methods.' },
  { name: 'I/O-bound (/api/io)', cpu: 15, memory: 35, threads: 100, io: 90, symptom: 'CPU is low, threads are busy, latency is high.', check: 'Thread dump: many threads waiting for a downstream response.' },
  { name: 'Allocation-heavy (/api/report)', cpu: 70, memory: 90, threads: 40, io: 10, symptom: 'Frequent GC pauses cause p99 spikes.', check: 'GC log with -Xlog:gc and an allocation profile.' },
  { name: 'Thread-starved (/api/slow)', cpu: 20, memory: 35, threads: 100, io: 5, symptom: 'The thread pool is full and requests queue.', check: 'tomcat.threads.busy at the configured maximum.' },
]
const sel = ref(0)
const s = computed(() => scenarios[sel.value])
const bars = computed(() => [
  { k: 'CPU', v: s.value.cpu, cls: 'b-cpu' },
  { k: 'Memory (heap)', v: s.value.memory, cls: 'b-mem' },
  { k: 'Threads (of pool)', v: s.value.threads, cls: 'b-thr' },
  { k: 'I/O wait', v: s.value.io, cls: 'b-io' },
])
</script>

<template>
  <div class="lab">
    <div class="pick">
      <button v-for="(sc, i) in scenarios" :key="i" class="tog" :class="{ on: sel === i }" @click="sel = i">{{ sc.name }}</button>
    </div>
    <div v-for="b in bars" :key="b.k" class="gauge-row">
      <span class="gk">{{ b.k }}</span>
      <div class="gauge"><div :class="['gfill', b.cls]" :style="{ width: b.v + '%' }" /></div>
      <span class="gv">{{ b.v }}%</span>
    </div>
    <div class="two-col mt-4">
      <div class="note-box"><b>Symptom:</b> {{ s.symptom }}</div>
      <div class="note-box"><b>Check first:</b> {{ s.check }}</div>
    </div>
    <div class="note-small">Illustrative values for teaching. Measure your own system with the monitor from the lab.</div>
  </div>
</template>
