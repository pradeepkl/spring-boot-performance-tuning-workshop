<script setup lang="ts">
import { ref, computed } from 'vue'
const calls = ref(5)
const q = ref(1)   // percent chance that one downstream call is slow
const prob = computed(() => 1 - Math.pow(1 - q.value / 100, calls.value))
const W = 520, H = 230, pad = 40
const xs = (n: number) => pad + ((n - 1) / 19) * (W - 2 * pad)
const ys = (v: number) => H - pad - v * (H - 2 * pad)
const curve = computed(() => {
  const pts: string[] = []
  for (let n = 1; n <= 20; n++) pts.push(`${xs(n)},${ys(1 - Math.pow(1 - q.value / 100, n))}`)
  return pts.join(' ')
})
</script>

<template>
  <div class="lab">
    <div class="lab-controls">
      <label>Downstream calls per user request: <b>{{ calls }}</b>
        <input type="range" min="1" max="20" v-model.number="calls" />
      </label>
      <label>Chance that one call is slow: <b>{{ q }}%</b>
        <input type="range" min="0.1" max="10" step="0.1" v-model.number="q" />
      </label>
    </div>
    <div class="big">{{ (prob * 100).toFixed(1) }}% <small>of user requests hit at least one slow call</small></div>
    <div class="formula-line">P(at least one slow) = 1 - (1 - {{ (q / 100).toFixed(3) }})^{{ calls }}</div>
    <svg :viewBox="`0 0 ${W} ${H}`" class="chart">
      <line :x1="pad" :y1="H - pad" :x2="W - pad" :y2="H - pad" class="axis" />
      <line :x1="pad" :y1="pad" :x2="pad" :y2="H - pad" class="axis" />
      <text :x="W / 2" :y="H - 8" class="lbl">calls per request</text>
      <text :x="6" :y="pad - 8" class="lbl">%</text>
      <polyline :points="curve" class="series s2" />
      <circle :cx="xs(calls)" :cy="ys(prob)" r="6" class="dot" />
    </svg>
    <div class="note-small">Each call is slow independently with the chance shown. Real calls are correlated, so treat this as a first estimate.</div>
  </div>
</template>
