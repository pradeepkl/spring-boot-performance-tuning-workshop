<script setup lang="ts">
import { ref, computed } from 'vue'
const fixed = ref(false)
const base = [
  { k: 'SHA-256 digest (CpuController.burn)', v: 62, hash: true },
  { k: 'JSON serialisation (Jackson)', v: 12, hash: false },
  { k: 'Hikari getConnection', v: 6, hash: false },
  { k: 'Logging', v: 5, hash: false },
  { k: 'Other', v: 15, hash: false },
]
const rows = computed(() => {
  const adj = base.map(b => ({ ...b, v: fixed.value && b.hash ? b.v * 0.2 : b.v }))
  const sum = adj.reduce((a, b) => a + b.v, 0)
  return adj.map(b => ({ ...b, pct: (b.v / sum) * 100 }))
})
const top = computed(() => rows.value.reduce((a, b) => (b.pct > a.pct ? b : a)))
</script>

<template>
  <div class="lab">
    <div class="pick">
      <button class="tog" :class="{ on: fixed }" @click="fixed = !fixed">Cache the hash result: {{ fixed ? 'ON (hashing 80% cheaper)' : 'OFF' }}</button>
    </div>
    <div v-for="r in rows" :key="r.k" class="gauge-row" style="grid-template-columns: 17rem 1fr 4.5rem">
      <span class="gk">{{ r.k }}</span>
      <div class="gauge"><div class="gfill" :class="r.hash ? 'b-hot' : 'b-thr'" :style="{ width: r.pct + '%' }" /></div>
      <span class="gv">{{ r.pct.toFixed(0) }}%</span>
    </div>
    <div class="note-box"><b>Top frame:</b> {{ top.k }} at {{ top.pct.toFixed(0) }}% of samples. Fixing it moves the others up the list.</div>
    <div class="note-small">Illustrative JFR-style sample shares. Real numbers come from your own recording.</div>
  </div>
</template>
