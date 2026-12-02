<script setup lang="ts">
import { ref, computed } from 'vue'
const young = ref(256)       // MB in the young generation
const alloc = ref(200)       // MB allocated per second
const live = ref(80)         // MB of live objects copied at each minor GC
const g1 = ref(true)         // true = G1, false = Parallel
const freq = computed(() => alloc.value / young.value)           // minor GCs per second
const pause = computed(() => (g1.value ? 5 : 8) + 0.05 * live.value) // ms per minor GC (illustrative)
const gcShare = computed(() => (freq.value * pause.value) / 10)  // % of one second spent in GC
const sizes = [64, 256, 512, 1024]
const bars = computed(() => sizes.map(s => ({ s, f: alloc.value / s })))
const maxF = computed(() => Math.max(...bars.value.map(b => b.f)))
</script>

<template>
  <div class="lab">
    <div class="lab-controls grid2">
      <label>Young generation (MB): <b>{{ young }}</b><input type="range" min="32" max="2048" step="32" v-model.number="young" /></label>
      <label>Allocation rate (MB/s): <b>{{ alloc }}</b><input type="range" min="10" max="1000" step="10" v-model.number="alloc" /></label>
      <label>Live objects copied per GC (MB): <b>{{ live }}</b><input type="range" min="5" max="500" step="5" v-model.number="live" /></label>
    </div>
    <div class="pick"><button class="tog" :class="{ on: g1 }" @click="g1 = true">G1</button><button class="tog" :class="{ on: !g1 }" @click="g1 = false">Parallel</button></div>
    <div class="stat-row">
      <div class="stat"><small>minor GCs per second</small><b>{{ freq.toFixed(2) }}</b></div>
      <div class="stat"><small>pause per minor GC</small><b>{{ pause.toFixed(1) }} ms</b></div>
      <div class="stat hot"><small>time spent in GC</small><b>{{ gcShare.toFixed(1) }}%</b></div>
    </div>
    <div class="formula-line">Minor GCs per second = allocation rate / young generation size = {{ alloc }} / {{ young }}</div>
    <div class="runs" style="height:6.5rem">
      <div v-for="b in bars" :key="b.s" class="run">
        <div class="run-bar" :style="{ height: (b.f / maxF) * 100 + '%', background: b.s === young ? '#f08a3c' : '#6db33f' }" />
        <small>young {{ b.s }} MB<br/>{{ b.f.toFixed(2) }}/s</small>
      </div>
    </div>
    <div class="note-small">Illustrative pause model. Bigger young generation means fewer minor GCs, but each copy of live objects can still cost time.</div>
  </div>
</template>
