<script setup lang="ts">
import { ref, computed } from 'vue'
const users = ref(50)
const latencyMs = ref(200)
const doubled = ref(false)
const L = computed(() => latencyMs.value * (doubled.value ? 2 : 1))
const throughput = computed(() => users.value / (L.value / 1000))
const W = 520, H = 250, pad = 42, maxU = 200
// Two reference lines: current latency and double latency, both vs number of users
const yMax = computed(() => maxU / (latencyMs.value / 1000) * 1.05)
const xs = (u: number) => pad + (u / maxU) * (W - 2 * pad)
const ys = (v: number) => H - pad - (v / yMax.value) * (H - 2 * pad)
const line = (latMs: number) => {
  const pts: string[] = []
  for (let u = 0; u <= maxU; u += 5) pts.push(`${xs(u)},${ys(u / (latMs / 1000))}`)
  return pts.join(' ')
}
const dotX = computed(() => xs(users.value))
const dotY = computed(() => ys(throughput.value))
</script>

<template>
  <div class="lab">
    <div class="lab-controls">
      <label>Users (concurrency): <b>{{ users }}</b>
        <input type="range" min="1" max="200" v-model.number="users" />
      </label>
      <label>Response time, base (ms): <b>{{ latencyMs }}</b>
        <input type="range" min="10" max="2000" step="10" v-model.number="latencyMs" />
      </label>
      <button class="tog" :class="{ on: doubled }" @click="doubled = !doubled">
        {{ doubled ? 'Slower database: ON (response time x2)' : 'Slower database: OFF' }}
      </button>
    </div>
    <div class="lab-out">
      <div class="big">{{ throughput.toFixed(0) }} <small>req/s</small></div>
      <div class="formula-line">Throughput = users / response time = {{ users }} / {{ (L / 1000).toFixed(2) }} s</div>
      <div class="formula-line">Check (Little's law): throughput x response time = {{ (throughput * L / 1000).toFixed(0) }} = users</div>
    </div>
    <svg :viewBox="`0 0 ${W} ${H}`" class="chart">
      <line :x1="pad" :y1="H - pad" :x2="W - pad" :y2="H - pad" class="axis" />
      <line :x1="pad" :y1="pad" :x2="pad" :y2="H - pad" class="axis" />
      <text :x="W / 2" :y="H - 8" class="lbl">users (concurrency)</text>
      <text :x="6" :y="pad - 8" class="lbl">req/s</text>
      <polyline :points="line(latencyMs)" class="series s1" />
      <polyline :points="line(latencyMs * 2)" class="series s2" />
      <circle :cx="dotX" :cy="dotY" r="6" class="dot" />
      <text :x="W - pad - 4" :y="ys(maxU / (latencyMs / 1000)) - 6" class="lbl" text-anchor="end">base latency</text>
      <text :x="W - pad - 4" :y="ys(maxU / (latencyMs * 2 / 1000)) - 6" class="lbl" text-anchor="end">latency x2</text>
    </svg>
    <div class="note-small">Illustrative model: no queueing and no other bottleneck. Real systems bend away from this line as they saturate.</div>
  </div>
</template>
