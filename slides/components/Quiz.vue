<script setup lang="ts">
import { ref, computed } from 'vue'
const props = defineProps<{ question: string; options: string[]; answer: number; explain: string }>()
const chosen = ref<number | null>(null)
const correct = computed(() => chosen.value === props.answer)
function cls(i: number) {
  if (chosen.value === null) return ''
  if (i === props.answer) return 'ok'
  if (i === chosen.value) return 'bad'
  return ''
}
</script>

<template>
  <div class="quiz">
    <div class="q-label">Instructor question</div>
    <div class="q-text">{{ question }}</div>
    <div class="q-opts">
      <button v-for="(o, i) in options" :key="i" :class="['q-opt', cls(i)]" @click="chosen = i">
        <b>{{ String.fromCharCode(65 + i) }}</b> {{ o }}
      </button>
    </div>
    <div v-if="chosen !== null" class="q-exp">
      <b>{{ correct ? 'Correct.' : 'Not quite.' }}</b> {{ explain }}
    </div>
    <div v-else class="q-hint">Click an option to check your answer.</div>
  </div>
</template>
