<script setup lang="ts">
import { ref, computed } from 'vue'
const gap = ref(5)          // seconds between two requests from the same client
const timeout = ref(20)     // keep-alive timeout, seconds
const handshake = ref(60)   // ms to open a new TCP and TLS connection
const reuse = computed(() => gap.value <= timeout.value)
const extra = computed(() => (reuse.value ? 0 : handshake.value))
const W = 560, H = 200, pad = 40
const xs = (g: number) => pad + (g / 60) * (W - 2 * pad)
const ys = (ms: number) => H - pad - (ms / Math.max(handshake.value, 1)) * (H - 2 * pad)
const curve = computed(() => {
  const pts: string[] = []
  for (let g = 0; g <= 60; g += 0.5) pts.push(`${xs(g)},${ys(g <= timeout.value ? 0 : handshake.value)}`)
  return pts.join(' ')
})
</script>

<template>
  <div class="lab">
    <div class="lab-controls">
      <label>Gap between requests from one client (s): <b>{{ gap }}</b><input type="range" min="0" max="60" v-model.number="gap" /></label>
      <label>Keep-alive timeout (s): <b>{{ timeout }}</b><input type="range" min="0" max="60" v-model.number="timeout" /></label>
      <label>New connection cost (ms): <b>{{ handshake }}</b><input type="range" min="5" max="200" step="5" v-model.number="handshake" /></label>
    </div>
    <div class="stat-row">
      <div class="stat hot"><small>connection</small><b>{{ reuse ? 'reused' : 'opened again' }}</b></div>
      <div class="stat"><small>extra time per request</small><b>{{ extra }} ms</b></div>
      <div class="stat"><small>rule</small><b style="font-size:0.85rem">reuse when gap is at most timeout</b></div>
    </div>
    <svg :viewBox="`0 0 ${W} ${H}`" class="chart">
      <line :x1="pad" :y1="H - pad" :x2="W - pad" :y2="H - pad" class="axis" />
      <line :x1="pad" :y1="pad" :x2="pad" :y2="H - pad" class="axis" />
      <text :x="W / 2" :y="H - 8" class="lbl">gap between requests (s, 0 to 60)</text>
      <text :x="6" :y="pad - 8" class="lbl">extra ms</text>
      <polyline :points="curve" class="series s2" />
      <circle :cx="xs(gap)" :cy="ys(extra)" r="6" class="dot" />
      <line :x1="xs(timeout)" :y1="pad" :x2="xs(timeout)" :y2="H - pad" class="mark" />
      <text :x="xs(timeout) + 4" :y="pad + 12" class="lbl">timeout</text>
    </svg>
    <div class="note-small">Illustrative: one client sending requests at a steady gap. Pooled clients behave differently.</div>
  </div>
</template>
