<script setup lang="ts">
import { ref, computed } from 'vue'
const p = ref(90)   // % of the work that can run in parallel
const n = ref(8)    // number of cores or instances
const speed = computed(() => 1 / ((1 - p.value / 100) + (p.value / 100) / n.value))
const limit = computed(() => 1 / (1 - p.value / 100))
const W = 560, H = 260, pad = 44, maxN = 64
const yMax = computed(() => Math.min(64, Math.max(10, limit.value * 1.2)))
const xs = (k: number) => pad + ((k - 1) / (maxN - 1)) * (W - 2 * pad)
const ys = (v: number) => H - pad - (Math.min(v, yMax.value) / yMax.value) * (H - 2 * pad)
const curve = computed(() => {
  const pts: string[] = []
  for (let k = 1; k <= maxN; k++) pts.push(`${xs(k)},${ys(1 / ((1 - p.value / 100) + (p.value / 100) / k))}`)
  return pts.join(' ')
})
const ideal = computed(() => {
  const pts: string[] = []
  for (let k = 1; k <= maxN; k++) pts.push(`${xs(k)},${ys(k)}`)
  return pts.join(' ')
})
</script>

<template>
  <div class="lab">
    <div class="lab-controls">
      <label>Parallel share of the work: <b>{{ p }}%</b>
        <input type="range" min="50" max="99" v-model.number="p" />
      </label>
      <label>Cores or instances: <b>{{ n }}</b>
        <input type="range" min="1" max="64" v-model.number="n" />
      </label>
    </div>
    <div class="stat-row">
      <div class="stat hot"><small>speed-up with {{ n }}</small><b>{{ speed.toFixed(2) }}x</b></div>
      <div class="stat"><small>ideal (if all parallel)</small><b>{{ n }}x</b></div>
      <div class="stat"><small>ceiling, any number of cores</small><b>{{ limit.toFixed(1) }}x</b></div>
    </div>
    <svg :viewBox="`0 0 ${W} ${H}`" class="chart">
      <line :x1="pad" :y1="H - pad" :x2="W - pad" :y2="H - pad" class="axis" />
      <line :x1="pad" :y1="pad" :x2="pad" :y2="H - pad" class="axis" />
      <text :x="W / 2" :y="H - 8" class="lbl">cores or instances</text>
      <text :x="6" :y="pad - 8" class="lbl">speed-up</text>
      <polyline :points="ideal" class="series s3" />
      <polyline :points="curve" class="series s2" />
      <circle :cx="xs(n)" :cy="ys(speed)" r="6" class="dot" />
    </svg>
    <div class="formula-line">Amdahl's law: speed-up = 1 / ((1 - p) + p / n), where p is the parallel share.</div>
    <div class="note-small">Grey line = ideal linear scaling. Orange = Amdahl. The serial part (shared locks, a single database, one queue) sets the ceiling.</div>
  </div>
</template>
