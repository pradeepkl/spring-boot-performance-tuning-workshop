<script setup lang="ts">
import { ref, computed } from 'vue'
const slowShare = ref(2)      // percent of requests in the slow group
const slowLat = ref(3000)     // ms, typical slow request
const N = 1000
const samples = computed<number[]>(() => {
  const f = slowShare.value / 100
  const out: number[] = []
  for (let i = 0; i < N; i++) {
    const u = (i + 0.5) / N
    if (u < 1 - f) out.push(100 + 150 * (u / (1 - f)))
    else {
      const t = (u - (1 - f)) / f
      out.push(slowLat.value * (0.8 + 0.4 * t))
    }
  }
  return out
})
const pct = (p: number) => samples.value[Math.min(N - 1, Math.ceil(p * N) - 1)]
const avg = computed(() => samples.value.reduce((a, b) => a + b, 0) / N)
const p50 = computed(() => pct(0.5))
const p95 = computed(() => pct(0.95))
const p99 = computed(() => pct(0.99))
const W = 560, H = 260, pad = 44
const yMax = computed(() => slowLat.value * 1.3)
const xs = (p: number) => pad + p * (W - 2 * pad)
const ys = (v: number) => H - pad - (v / yMax.value) * (H - 2 * pad)
const poly = computed(() => samples.value.filter((_, i) => i % 5 === 0).map((v, k) => `${xs((k * 5) / N)},${ys(v)}`).join(' '))
const marks = computed(() => [
  { label: 'p50', v: p50.value, p: 0.5 },
  { label: 'p95', v: p95.value, p: 0.95 },
  { label: 'p99', v: p99.value, p: 0.99 },
])
</script>

<template>
  <div class="lab">
    <div class="lab-controls">
      <label>Slow requests (share): <b>{{ slowShare }}%</b>
        <input type="range" min="0" max="10" step="0.5" v-model.number="slowShare" />
      </label>
      <label>Typical slow request (ms): <b>{{ slowLat }}</b>
        <input type="range" min="500" max="8000" step="100" v-model.number="slowLat" />
      </label>
    </div>
    <div class="stat-row">
      <div class="stat"><small>average</small><b>{{ avg.toFixed(0) }} ms</b></div>
      <div class="stat"><small>p50</small><b>{{ p50.toFixed(0) }} ms</b></div>
      <div class="stat"><small>p95</small><b>{{ p95.toFixed(0) }} ms</b></div>
      <div class="stat hot"><small>p99</small><b>{{ p99.toFixed(0) }} ms</b></div>
    </div>
    <svg :viewBox="`0 0 ${W} ${H}`" class="chart">
      <line :x1="pad" :y1="H - pad" :x2="W - pad" :y2="H - pad" class="axis" />
      <line :x1="pad" :y1="pad" :x2="pad" :y2="H - pad" class="axis" />
      <text :x="W / 2" :y="H - 8" class="lbl">requests sorted from fastest (left) to slowest (right)</text>
      <text :x="6" :y="pad - 8" class="lbl">ms</text>
      <line :x1="pad" :y1="ys(avg)" :x2="W - pad" :y2="ys(avg)" class="avg-line" />
      <text :x="W - pad" :y="ys(avg) - 5" class="lbl" text-anchor="end">average</text>
      <polyline :points="poly" class="series s1" />
      <g v-for="m in marks" :key="m.label">
        <line :x1="xs(m.p)" :y1="H - pad" :x2="xs(m.p)" :y2="ys(m.v)" class="mark" />
        <circle :cx="xs(m.p)" :cy="ys(m.v)" r="5" class="dot" />
        <text :x="xs(m.p) + 6" :y="ys(m.v) - 6" class="lbl strong">{{ m.label }}</text>
      </g>
    </svg>
    <div class="note-small">Illustrative data: 1000 requests, 98% at 100 to 250 ms. Raise the slow share and watch p99 move much more than the average.</div>
  </div>
</template>
