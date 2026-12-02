<script setup lang="ts">
import { ref, computed } from 'vue'
const limit = ref(2)     // CPU limit for the container, cores
const demand = ref(4)    // cores the threads want to use
const over = computed(() => Math.max(0, demand.value - limit.value))
const throttled = computed(() => (demand.value > limit.value ? (over.value / demand.value) * 100 : 0))
const slowdown = computed(() => (demand.value > limit.value ? demand.value / limit.value : 1))
const p = (v: number) => Math.min(100, (v / 16) * 100)
</script>

<template>
  <div class="lab">
    <div class="lab-controls">
      <label>CPU limit of the container (cores): <b>{{ limit }}</b><input type="range" min="0.5" max="8" step="0.5" v-model.number="limit" /></label>
      <label>Cores the threads want to use: <b>{{ demand }}</b><input type="range" min="0.5" max="16" step="0.5" v-model.number="demand" /></label>
    </div>
    <div class="gauge-row"><span class="gk">Wanted</span><div class="gauge"><div class="gfill b-thr" :style="{ width: p(demand) + '%' }" /></div><span class="gv">{{ demand }} cores</span></div>
    <div class="gauge-row"><span class="gk">Allowed</span><div class="gauge"><div class="gfill b-mem" :style="{ width: p(limit) + '%' }" /></div><span class="gv">{{ limit }} cores</span></div>
    <div class="stat-row">
      <div class="stat"><small>share of time throttled</small><b>{{ throttled.toFixed(0) }}%</b></div>
      <div class="stat hot"><small>work speed-up/slow-down</small><b>{{ slowdown.toFixed(2) }}x slower</b></div>
      <div class="stat"><small>cores not granted</small><b>{{ over.toFixed(1) }}</b></div>
    </div>
    <div class="formula-line">Throttled share = (demand - limit) / demand when demand is above the limit</div>
    <div class="note-small">Illustrative. Throttling shows up as latency, not as high CPU on the host graph.</div>
  </div>
</template>
