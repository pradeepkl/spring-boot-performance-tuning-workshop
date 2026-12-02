<script setup lang="ts">
// 100 requests, sorted from fastest (rank 1) to slowest (rank 100).
// Percentile p = the latency at rank p. The anchors below give exactly
// p50 = 120 ms, p80 = 300 ms, p95 = 800 ms and p99 = 2000 ms.
const anchors: [number, number][] = [
  [1, 40], [50, 120], [80, 300], [95, 800], [99, 2000], [100, 2600],
]

function latencyAt(rank: number): number {
  for (let i = 0; i < anchors.length - 1; i++) {
    const [r0, v0] = anchors[i]
    const [r1, v1] = anchors[i + 1]
    if (rank >= r0 && rank <= r1) {
      return Math.round(v0 + ((rank - r0) / (r1 - r0)) * (v1 - v0))
    }
  }
  return anchors[anchors.length - 1][1]
}

const ranks = Array.from({ length: 100 }, (_, i) => i + 1)
const latencies = ranks.map(latencyAt)

const lanes = [
  { p: 50, color: '#6db33f' },
  { p: 80, color: '#a6c93a' },
  { p: 95, color: '#f5b83d' },
  { p: 99, color: '#ef5b5b' },
]

// Pipeline marbles: fixed sample of latencies, coloured by how slow they are.
const pipeMarbles = Array.from({ length: 24 }, (_, i) => {
  const rank = ((i * 37) % 100) + 1
  const lat = latencyAt(rank)
  const color = lat <= 120 ? '#6db33f' : lat <= 300 ? '#a6c93a' : lat <= 800 ? '#f5b83d' : lat <= 2000 ? '#f08a3c' : '#ef5b5b'
  return { id: i, color, delay: (i * 0.17).toFixed(2) + 's' }
})

function fill(rank: number, p: number, color: string): string {
  return rank <= p ? color : '#d9d9d9'
}
</script>

<template>
  <div class="pm">
    <div class="pm-title">Requests flow through the pipeline. Sort them by speed, then read the percentiles.</div>

    <div class="pipeline">
      <div class="pipe-tube">
        <span
          v-for="m in pipeMarbles"
          :key="m.id"
          class="pipe-marble"
          :style="{ background: m.color, animationDelay: '-' + m.delay }"
        />
      </div>
      <div class="pipe-label">incoming requests</div>
    </div>

    <div class="lanes">
      <div v-for="(lane, li) in lanes" :key="lane.p" class="lane" :style="{ animationDelay: 1.2 + li * 0.9 + 's' }">
        <div class="lane-head">
          <b>p{{ lane.p }}</b>
          <span>{{ latencies[lane.p - 1] }} ms</span>
        </div>
        <div class="tube">
          <span
            v-for="r in ranks"
            :key="r"
            class="marble"
            :style="{
              background: fill(r, lane.p, lane.color),
              animationDelay: (0.04 * r).toFixed(2) + 's',
            }"
          />
          <div class="marker" :style="{ left: lane.p + '%' }" />
        </div>
        <div class="lane-note">
          {{ lane.p }} of 100 requests finished within {{ latencies[lane.p - 1] }} ms
        </div>
      </div>
    </div>

    <div class="pm-foot">Left = fastest. Right = slowest. Coloured marbles are the requests at or below the percentile.</div>
  </div>
</template>

<style scoped>
.pm {
  display: flex;
  flex-direction: column;
  gap: 0.55rem;
  font-size: 0.95rem;
}
.pm-title {
  font-weight: 700;
  color: #6db33f;
}

/* Pipeline */
.pipeline {
  position: relative;
}
.pipe-tube {
  position: relative;
  height: 2.1rem;
  border-radius: 1.1rem;
  border: 3px solid #9aa0a6;
  background: rgba(0, 0, 0, 0.04);
  overflow: hidden;
}
.pipe-marble {
  position: absolute;
  top: 50%;
  width: 0.9rem;
  height: 0.9rem;
  margin-top: -0.45rem;
  border-radius: 50%;
  animation: roll 4s linear infinite;
  left: -4%;
}
@keyframes roll {
  from { left: -4%; opacity: 0; }
  10% { opacity: 1; }
  90% { opacity: 1; }
  to { left: 104%; opacity: 0; }
}
.pipe-label {
  position: absolute;
  right: 0.2rem;
  top: -1.05rem;
  font-size: 0.75rem;
  opacity: 0.7;
}

/* Stacked lanes */
.lanes {
  display: flex;
  flex-direction: column;
  gap: 0.45rem;
}
.lane {
  display: grid;
  grid-template-columns: 6.5rem 1fr;
  grid-template-rows: auto auto;
  column-gap: 0.7rem;
  align-items: center;
  animation: laneIn 0.6s ease-out both;
}
.lane-head {
  grid-row: 1;
  display: flex;
  flex-direction: column;
  line-height: 1.1;
}
.lane-head b {
  font-size: 1.2rem;
}
.lane-head span {
  font-size: 0.8rem;
  opacity: 0.75;
}
.tube {
  grid-column: 2;
  position: relative;
  display: flex;
  gap: 2px;
  height: 1.2rem;
  padding: 3px;
  border-radius: 0.6rem;
  border: 2px solid #9aa0a6;
}
.marble {
  flex: 1;
  border-radius: 50%;
  animation: pop 0.35s ease-out both;
  transform: scale(0);
}
.marker {
  position: absolute;
  top: -0.35rem;
  bottom: -0.35rem;
  width: 3px;
  margin-left: -1.5px;
  background: #101010;
  border-radius: 2px;
  animation: markerIn 0.5s ease-out 0.4s both;
}
.lane-note {
  grid-column: 2;
  font-size: 0.8rem;
  opacity: 0.8;
}

.pm-foot {
  font-size: 0.8rem;
  opacity: 0.7;
}

@keyframes pop {
  to { transform: scale(1); }
}
@keyframes laneIn {
  from { opacity: 0; transform: translateY(6px); }
  to { opacity: 1; transform: none; }
}
@keyframes markerIn {
  from { opacity: 0; transform: scaleY(0); }
  to { opacity: 1; transform: scaleY(1); }
}
</style>
