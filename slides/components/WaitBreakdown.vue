<script setup lang="ts">
import { ref, computed } from 'vue'
const segs = ref([
  { k: 'Tomcat queue', v: 5, max: 500, color: '#4aa3ff', check: 'Thread pool saturation: busy threads and the executor queue' },
  { k: 'Controller and service', v: 5, max: 100, color: '#9aa0a6', check: 'Code path: a CPU profile shows the hot method' },
  { k: 'Pool wait (Hikari)', v: 10, max: 500, color: '#f5b83d', check: 'hikaricp_connections_pending and pool size' },
  { k: 'Database execution', v: 25, max: 500, color: '#a86ee0', check: 'Query plan, indexes, row counts' },
  { k: 'Downstream call', v: 0, max: 1000, color: '#ef5b5b', check: 'Latency of the outbound call, its timeout and retries' },
])
const total = computed(() => segs.value.reduce((a, s) => a + s.v, 0))
const dominant = computed(() => segs.value.reduce((a, s) => (s.v > a.v ? s : a), segs.value[0]))
function halvePool() { segs.value[2].v = Math.round(segs.value[2].v / 2) }
function reset() { segs.value = [
  { ...segs.value[0], v: 5 }, { ...segs.value[1], v: 5 }, { ...segs.value[2], v: 10 }, { ...segs.value[3], v: 25 }, { ...segs.value[4], v: 0 } ] }
</script>

<template>
  <div class="lab">
    <div class="lab-controls grid2">
      <label v-for="(s, i) in segs" :key="i">{{ s.k }}: <b>{{ s.v }} ms</b>
        <input type="range" min="0" :max="s.max" v-model.number="s.v" />
      </label>
    </div>
    <div class="pick">
      <button class="tog" @click="halvePool">Halve pool wait</button>
      <button class="tog" @click="reset">Reset</button>
    </div>
    <div class="stackbar">
      <div v-for="(s, i) in segs" :key="i" class="seg" :style="{ width: total ? (s.v / total) * 100 + '%' : '0%', background: s.color }" :title="s.k" />
    </div>
    <div class="legend">
      <span v-for="(s, i) in segs" :key="i"><i :style="{ background: s.color }" /> {{ s.k }}</span>
    </div>
    <div class="big">Total response time: {{ total }} ms</div>
    <div class="note-box"><b>Largest part: {{ dominant.k }}</b>. Check first: {{ dominant.check }}</div>
    <div class="note-small">Illustrative numbers. Move one slider at a time and watch which segment changes the most.</div>
  </div>
</template>
