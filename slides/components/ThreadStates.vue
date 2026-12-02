<script setup lang="ts">
import { ref, computed } from 'vue'
const states = [
  { k: 'RUNNABLE', c: '#6db33f', what: 'Running on a CPU, or ready to run. Also used while reading a socket.', perf: 'Busy thread. Check the top frame: real CPU work, or a socket read.', dump: 'Shown as RUNNABLE, often with java.net.SocketInputStream in the top frame.' },
  { k: 'BLOCKED', c: '#ef5b5b', what: 'Waiting to enter a synchronized block or method held by another thread.', perf: 'Lock contention. Find the monitor that many threads are waiting for.', dump: 'waiting to lock <0x...> with the owner thread named in the dump.' },
  { k: 'WAITING', c: '#f5b83d', what: 'Waiting with no time limit: Object.wait, LockSupport.park, a future that never completes.', perf: 'Idle in a pool, or waiting for work that has not arrived.', dump: 'parking to wait for <0x...>, often in a thread pool queue.' },
  { k: 'TIMED_WAITING', c: '#4aa3ff', what: 'Waiting with a time limit: Thread.sleep, a timed poll, a timed wait.', perf: 'In /api/slow the sleeping request threads are in this state.', dump: 'sleeping, or parking with a timeout in the frame.' },
  { k: 'NEW / TERMINATED', c: '#9aa0a6', what: 'Created but not started, or finished.', perf: 'Rarely useful for performance.', dump: 'Not usually in a live dump.' },
]
const sel = ref(0)
const s = computed(() => states[sel.value])
</script>

<template>
  <div class="lab">
    <div class="pick">
      <button v-for="(x, i) in states" :key="i" class="tog" :class="{ on: sel === i }" :style="sel === i ? { background: x.c, borderColor: x.c } : {}" @click="sel = i">{{ x.k }}</button>
    </div>
    <div class="step-body" :style="{ borderLeftColor: s.c }">
      <p><b>What it means:</b> {{ s.what }}</p>
      <p><b>What it tells you:</b> {{ s.perf }}</p>
      <p><b>What a dump shows:</b> {{ s.dump }}</p>
    </div>
    <div class="note-small">Take three dumps a few seconds apart. A thread that stays in the same state and frame is the one to study.</div>
  </div>
</template>
