<script setup lang="ts">
import { ref, computed } from 'vue'
const steps = [
  { t: '1. Baseline', b: 'Run the agreed test on the current code. Record TPS, p50, p95, p99, CPU, memory and threads. Do this before any change.' },
  { t: '2. Find the bottleneck', b: 'Look at the resources in order: which one is full, and which one has headroom. Use the thread dump and JFR when the symptom is unclear.' },
  { t: '3. Hypothesis', b: 'Write one sentence: "If I change X, then Y will improve because Z." Predict the size of the effect.' },
  { t: '4. Change one thing', b: 'Make a single change. Keep the workload, data and environment the same. Record the change in a log.' },
  { t: '5. Repeat the same test', b: 'Run the same test again, then compare with the baseline. Keep the change only if the numbers move as predicted.' },
]
const i = ref(0)
const cur = computed(() => steps[i.value])
</script>

<template>
  <div class="lab">
    <div class="pick">
      <button v-for="(s, k) in steps" :key="k" class="tog" :class="{ on: k === i }" @click="i = k">{{ s.t }}</button>
    </div>
    <div class="step-body">
      <div class="big">{{ cur.t }}</div>
      <p>{{ cur.b }}</p>
    </div>
    <div class="pick">
      <button class="tog" :disabled="i === 0" @click="i--">Back</button>
      <button class="tog" :disabled="i === steps.length - 1" @click="i++">Next</button>
    </div>
  </div>
</template>
