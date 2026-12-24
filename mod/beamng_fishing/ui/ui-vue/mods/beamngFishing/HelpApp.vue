<!-- The phone's Help app: the way out of everything (docs/trip/design.md, 'Stranded'): what's wrong, a lift (you alone), a tow (you and the car), each with where to, how long and what it costs, asked
twice; under it the cars you left behind and the loan. It must always be there and always work, so it asks for nothing else. Data: phone.trip.career's help, left, loan (career.lua's view); what's
pressed goes to beamngFishing_core.uiTrip(what, arg). -->
<template>
  <div class="hp">
    <div class="hp-top" :class="{ bad: h.why }">
      <b>{{ h.why || 'All is well, so far' }}</b>
      <span>{{ h.why ? 'Somebody still drives out here. Call.' : 'If it stops being so: these two come wherever you are.' }}</span>
    </div>

    <div v-if="h.lift" class="hp-card">
      <div class="hp-row"><b>A lift</b><small>{{ hours(h.lift.hours) }}</small></div>
      <p>To {{ h.lift.to }}{{ h.lift.d ? ', ' + h.lift.d : '' }}. You and what is on your back. Your car stays where it is, with all that's in it.</p>
      <button class="hp-btn" :class="{ ask: asked === 'lift' }" @click="call('lift')">{{ asked === 'lift' ? 'Sure? Press again' : 'Call a lift' }}</button>
      <small>{{ h.lift.text }}</small>
    </div>
    <div v-if="h.tow" class="hp-card">
      <div class="hp-row"><b>A tow</b><small>${{ h.tow.price }}</small></div>
      <p>To {{ h.tow.to }}{{ h.tow.d ? ', ' + h.tow.d : '' }}. You and {{ h.tow.car }}, as it is.</p>
      <button class="hp-btn" :class="{ ask: asked === 'tow' }" @click="call('tow')">{{ asked === 'tow' ? 'Sure? Press again' : 'Call the tow truck' }}</button>
      <small v-if="h.tow.wait">You are short: he takes what you have, and comes in {{ h.tow.wait }} hours</small>
    </div>
    <p v-if="!h.lift && !h.tow" class="hp-note">Nobody comes out here right now. Walk to a road, then look again.</p>

    <template v-if="left.length">
      <div class="hp-lab">Left behind</div>
      <div v-for="k in left" :key="k.id" class="hp-card car">
        <div class="hp-row"><b>{{ k.name }}</b><small>{{ k.d }}</small></div>
        <p>{{ k.text }}<template v-if="k.gone">. Somebody was there</template></p>
        <button class="hp-btn" @click="$emit('do', 'car', k.id)">Directions</button>
      </div>
    </template>
    <p v-if="loan" class="hp-note">The loan goes back to {{ loan.name }}{{ loan.d ? ', ' + loan.d : '' }}{{ loan.deposit ? ': your $' + loan.deposit + ' are there' : '' }}.</p>
  </div>
</template>

<script setup>
import { ref, computed, onUnmounted } from "vue"

const props = defineProps({ trip: { type: Object, default: null } })
const emit = defineEmits(["do"])

const c = computed(() => (props.trip && props.trip.career) || {})
const h = computed(() => c.value.help || {})
const left = computed(() => (Array.isArray(c.value.left) ? c.value.left : []))      // (an empty Lua table arrives as {})
const loan = computed(() => c.value.loan)
const hours = n => (n ? (n === 1 ? "an hour" : n + " hours") : "")

// what can't be taken back is asked for twice
const asked = ref(null)
let timer = null
function call(what) {
  clearTimeout(timer)
  if (asked.value === what) { asked.value = null; emit("do", what); return }
  asked.value = what
  timer = setTimeout(() => { asked.value = null }, 4000)
}
onUnmounted(() => clearTimeout(timer))
</script>

<style scoped lang="scss">
$orange: var(--bng-orange-500);
$dim: rgba(235, 238, 245, 0.62);
$head: Overpass, var(--fnt-defs);

button { font: inherit; color: inherit; border: 0; padding: 0; cursor: pointer; }
small { font-size: 13.5px; line-height: 1.35; color: $dim; }
.hp-top { display: flex; flex-direction: column; gap: 6px; padding: 18px; margin-bottom: 12px; border-radius: 22px; background: #1d1f23; font-size: 15px; line-height: 1.35;
  b { font: 800 25px/1.18 $head; } span { color: $dim; }
  &.bad { background: linear-gradient(135deg, #a5372b, #4b211d); span { color: rgba(255, 255, 255, 0.85); } } }
.hp-card { padding: 16px 18px; margin-bottom: 12px; border-radius: 22px; background: #1d1f23; font-size: 15px;
  p { margin: 0; line-height: 1.42; color: rgba(255, 255, 255, 0.86); }
  > small { display: block; margin-top: 10px; }
  &.car { background: linear-gradient(135deg, #31475f, #1e2733); } }
.hp-row { display: flex; align-items: baseline; justify-content: space-between; gap: 10px; margin-bottom: 6px; b { font-size: 19px; font-weight: 600; } small { flex: none; } }
.hp-btn { display: block; width: 100%; box-sizing: border-box; margin-top: 12px; padding: 13px; border-radius: 15px; text-align: center; font-weight: 600; background: rgba(255, 255, 255, 0.12);
  &:hover { background: rgba(255, 255, 255, 0.2); } &.ask { background: $orange; } }
.hp-lab { margin: 20px 6px 8px; font-size: 13.5px; font-weight: 600; color: $dim; }
.hp-note { margin: 10px 6px 14px; font-size: 14px; line-height: 1.42; color: $dim; }
</style>
