<script setup lang="ts">
import { ref, computed } from 'vue'
// Illustrative TPS values for five identical runs of the same test (not measured data)
const runs: Record<string, number[]> = {
  'none': [150, 172, 128, 185, 160],
  'warmup': [176, 181, 170, 184, 179],
  'quiet': [172, 180, 166, 181, 176],
  'both': [180, 181, 179, 182, 180],
}
const warm = ref(false)
const quiet = ref(false)
const key = computed(() => (warm.value && quiet.value ? 'both' : warm.value ? 'warmup' : quiet.value ? 'quiet' : 'none'))
const vals = computed(() => runs[key.value])
const mean = computed(() => vals.value.reduce((a, b) => a + b, 0) / vals.value.length)
const sd = computed(() => Math.sqrt(vals.value.reduce((a, b) => a + (b - mean.value) ** 2, 0) / (vals.value.length - 1)))
const cv = computed(() => (sd.value / mean.value) * 100)
const verdict = computed(() => (cv.value < 3 ? 'Stable: a usable baseline.' : cv.value < 7 ? 'Borderline: find the noise before trusting small changes.' : 'Unstable: do not compare runs yet.'))
</script>

<template>
  <div class="lab">
    <div class="pick">
      <button class="tog" :class="{ on: warm }" @click="warm = !warm">Warm-up discarded: {{ warm ? 'ON' : 'OFF' }}</button>
      <button class="tog" :class="{ on: quiet }" @click="quiet = !quiet">Other apps closed: {{ quiet ? 'ON' : 'OFF' }}</button>
    </div>
    <div class="runs">
      <div v-for="(v, i) in vals" :key="i" class="run">
        <div class="run-bar" :style="{ height: ((v - 100) / 100) * 100 + '%' }" />
        <small>run {{ i + 1 }}<br/>{{ v }}</small>
      </div>
    </div>
    <div class="stat-row">
      <div class="stat"><small>mean TPS</small><b>{{ mean.toFixed(0) }}</b></div>
      <div class="stat"><small>spread (CV)</small><b>{{ cv.toFixed(1) }}%</b></div>
      <div class="stat hot"><small>verdict</small><b style="font-size:0.95rem">{{ verdict }}</b></div>
    </div>
    <div class="note-small">Illustrative runs. Rule of thumb used here: CV under 3% is stable enough to compare runs.</div>
  </div>
</template>
