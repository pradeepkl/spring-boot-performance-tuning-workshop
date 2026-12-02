<script setup lang="ts">
import { ref, computed } from 'vue'
const util = ref(60)        // offered load as % of one server's capacity
const S = ref(100)          // service time per request, ms
const addCap = ref(false)   // double the number of servers / threads
const W = 560, H = 260, pad = 44
const yMax = computed(() => 10 * S.value)
const xs = (u: number) => pad + (u / 95) * (W - 2 * pad)
const ys = (v: number) => H - pad - (Math.min(v, yMax.value) / yMax.value) * (H - 2 * pad)
const R1 = (u: number) => S.value / (1 - u / 100)
const R2 = (u: number) => S.value / (1 - u / 200)  // two servers share the same load
const curve = (f: (u: number) => number) => {
  const pts: string[] = []
  for (let u = 0; u <= 95; u += 1) pts.push(`${xs(u)},${ys(f(u))}`)
  return pts.join(' ')
}
const current = computed(() => (addCap.value ? R2(util.value) : R1(util.value)))
const factor = computed(() => R1(util.value) / current.value)
</script>

<template>
  <div class="lab">
    <div class="lab-controls">
      <label>Offered load (% of one server): <b>{{ util }}%</b>
        <input type="range" min="0" max="95" v-model.number="util" />
      </label>
      <label>Service time per request (ms): <b>{{ S }}</b>
        <input type="range" min="20" max="500" step="10" v-model.number="S" />
      </label>
      <button class="tog" :class="{ on: addCap }" @click="addCap = !addCap">
        {{ addCap ? 'Doubled capacity: ON' : 'Doubled capacity: OFF' }}
      </button>
    </div>
    <div class="stat-row">
      <div class="stat hot"><small>response time now</small><b>{{ current.toFixed(0) }} ms</b></div>
      <div class="stat"><small>with one server</small><b>{{ R1(util).toFixed(0) }} ms</b></div>
      <div class="stat"><small>speed-up from doubling</small><b>{{ factor.toFixed(2) }}x</b></div>
    </div>
    <svg :viewBox="`0 0 ${W} ${H}`" class="chart">
      <line :x1="pad" :y1="H - pad" :x2="W - pad" :y2="H - pad" class="axis" />
      <line :x1="pad" :y1="pad" :x2="pad" :y2="H - pad" class="axis" />
      <text :x="W / 2" :y="H - 8" class="lbl">offered load (% of one server)</text>
      <text :x="6" :y="pad - 8" class="lbl">response ms</text>
      <polyline :points="curve(R1)" class="series s2" />
      <polyline :points="curve(R2)" class="series s1" />
      <circle :cx="xs(util)" :cy="ys(current)" r="6" class="dot" />
      <text :x="W - pad" :y="pad + 4" class="lbl" text-anchor="end">green: doubled capacity</text>
      <text :x="W - pad" :y="pad + 18" class="lbl" text-anchor="end">orange: one server</text>
    </svg>
    <div class="note-small">Simplified single-queue model, R = S / (1 - load). Shows the knee: above about 80% load, response time climbs fast.</div>
  </div>
</template>
